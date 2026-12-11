//
//  StatusBar.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/16.
//  Rewritten for QuickerRecorder (docs/design-handoff, screen 04): the menu bar item is
//  a plain status item with a real NSMenu. Upstream hosted a SwiftUI view inside the
//  status item button, which stopped receiving clicks on macOS 27 and needed a
//  click-routing workaround (PR #294); a menu is opened by the system and isn't affected.
//

import SwiftUI
import AppKit
import AVFoundation
import KeyboardShortcuts
import os

/// TEMPORARY: see RecordingStatusItem.capsuleClicked.
let statusLog = Logger(subsystem: "codes.kdh.QuickerRecorder", category: "statusitem")

class PopoverState: ObservableObject {
    static let shared = PopoverState()
    @Published var isShowing: Bool = false
    @Published var isPaused: Bool = false
}

/// Refreshes the menu bar item for the current state. Called whenever recording starts,
/// stops or the menu bar setting changes; the short delay lets the stream state settle.
func updateStatusBar() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
        RecordingStatusItem.shared.update()
    }
}

/// The menu bar item.
/// - Idle: the template glyph, shown only if "showMenubar" is on; a click opens area
///   selection, a right-click (or Control-click) a menu with Settings and Quit.
/// - Recording: one red capsule, [❚❚ ■ | ● 00:12]. Clicking pause or stop does that;
///   clicking the time opens the recording menu. It's a single image on a plain status
///   item button, with the click's position deciding what it does: a SwiftUI view hosted
///   in the button (upstream's approach) stops getting clicks on macOS 27.
final class RecordingStatusItem: NSObject, NSMenuDelegate {
    static let shared = RecordingStatusItem()

    private let menu = NSMenu()
    private var timer: Timer?

    override init() {
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
    }

    func update() {
        guard let button = statusBarItem.button else { return }
        button.subviews = []
        if SCContext.streamType == nil {
            timer?.invalidate()
            timer = nil
            statusBarItem.menu = nil
            controlPanel.orderOut(nil)
            button.setAccessibilityCustomActions(nil)
            guard ud.bool(forKey: "showMenubar") else {
                statusBarItem.isVisible = false
                return
            }
            let image = NSImage(named: "MenubarIcon")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(idleClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("QuickerRecorder")
            button.toolTip = "QuickerRecorder"
            statusBarItem.isVisible = true
        } else {
            button.target = self
            button.action = #selector(capsuleClicked)
            button.sendAction(on: [.leftMouseUp])
            button.toolTip = nil
            statusBarItem.menu = nil
            statusBarItem.isVisible = true
            button.setAccessibilityCustomActions(accessibilityActions())
            // The item has only just been shown, so macOS may not report it visible yet;
            // don't treat it as hidden (and flash the on-screen controls) meanwhile.
            if timer == nil { hudGraceUntil = Date.now.addingTimeInterval(1.5) }
            tick()
            if timer == nil {
                let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
                RunLoop.main.add(timer, forMode: .common)
                self.timer = timer
            }
        }
    }

    /// Twice a second while recording: redraw the capsule, apply "Stop after…", and show
    /// or hide the on-screen controls.
    private func tick() {
        guard SCContext.streamType != nil, let button = statusBarItem.button else { return }
        let length = SCContext.getRecordingLength()
        button.image = Self.capsuleImage(time: length, paused: SCContext.isPaused,
                                         canPause: SCContext.streamType != .idevice)
        button.setAccessibilityLabel(String(format: (SCContext.isPaused ? "Recording paused, %@" : "Recording, %@").local, length))

        if SCContext.autoStop != 0, let start = SCContext.startTime,
           Date.now.timeIntervalSince(start) / 60 >= Double(SCContext.autoStop) {
            stop()
            return
        }
        updateHUD()
    }

    /// Widths of the capsule's parts, left to right, for drawing and for clicks.
    private static let controlWidth: CGFloat = 22
    private static let leadingInset: CGFloat = 5

    /// The red capsule, 22pt tall: pause (or play) and stop, a divider, then a white dot
    /// (or pause bars) and the elapsed time.
    static func capsuleImage(time: String, paused: Bool, canPause: Bool) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        let text = NSAttributedString(string: time, attributes: [.font: font, .foregroundColor: NSColor.white])
        let textSize = text.size()
        let controls = CGFloat(canPause ? 2 : 1) * controlWidth
        let timeStart = leadingInset + controls + 5 // after the divider
        let size = NSSize(width: timeStart + ceil(textSize.width) + 30, height: 22)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.systemRed.withAlphaComponent(paused ? 0.6 : 1).setFill()
            NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()

            var x = leadingInset
            let symbols = (canPause ? [paused ? "play.fill" : "pause.fill"] : []) + ["stop.fill"]
            for name in symbols {
                if let glyph = Self.whiteSymbol(name) {
                    glyph.draw(in: NSRect(x: x + (controlWidth - glyph.size.width) / 2,
                                          y: (rect.height - glyph.size.height) / 2,
                                          width: glyph.size.width, height: glyph.size.height))
                }
                x += controlWidth
            }
            NSColor.white.withAlphaComponent(0.45).setFill()
            NSRect(x: x + 2, y: 5, width: 1, height: rect.height - 10).fill()

            let dotX = timeStart + 3
            NSColor.white.setFill()
            if paused {
                NSBezierPath(roundedRect: NSRect(x: dotX + 1, y: 7, width: 2.5, height: 8), xRadius: 1, yRadius: 1).fill()
                NSBezierPath(roundedRect: NSRect(x: dotX + 5, y: 7, width: 2.5, height: 8), xRadius: 1, yRadius: 1).fill()
            } else {
                NSBezierPath(ovalIn: NSRect(x: dotX, y: 7, width: 8, height: 8)).fill()
            }
            text.draw(at: NSPoint(x: dotX + 14, y: (rect.height - textSize.height) / 2))
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func whiteSymbol(_ name: String) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 10, weight: .bold)
            .applying(.init(paletteColors: [.white]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
    }

    /// A click on the capsule: pause, stop, or (on the time) the recording menu.
    @objc private func capsuleClicked(_ sender: NSStatusBarButton) {
        guard SCContext.streamType != nil else { return }
        let canPause = SCContext.streamType != .idevice
        // Where the pointer is along the image (centred in the button). Read from the
        // pointer, not the click event: on macOS 27 the event may not carry a position
        // in the button's window.
        var x = -1.0
        let mouse = NSEvent.mouseLocation
        var buttonRect = NSRect.zero
        if let window = sender.window, let image = sender.image {
            buttonRect = window.convertToScreen(sender.convert(sender.bounds, to: nil))
            if mouse.x >= buttonRect.minX && mouse.x <= buttonRect.maxX {
                x = mouse.x - buttonRect.minX - (buttonRect.width - image.size.width) / 2
            }
        }
        // TEMPORARY: which part a click hit, until the buttons are confirmed working.
        let event = NSApp.currentEvent
        statusLog.notice("click x=\(x) mouse=\(NSStringFromPoint(mouse), privacy: .public) button=\(NSStringFromRect(buttonRect), privacy: .public) image=\(sender.image?.size.width ?? 0) event=\(event.map { "\($0.type.rawValue)" } ?? "nil", privacy: .public) sameWindow=\(event?.window === sender.window)")
        let part = Int(floor((x - Self.leadingInset) / Self.controlWidth))
        switch (canPause, part) {
        case (true, 0): togglePause()
        case (true, 1), (false, 0): stop()
        default: showMenu(from: sender)
        }
    }

    private func showMenu(from button: NSStatusBarButton) {
        // Opens below the item, which stays highlighted while it's open, like any menu
        // bar item's menu. popUp returns when the menu closes.
        button.highlight(true)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
        button.highlight(false)
    }

    private func accessibilityActions() -> [NSAccessibilityCustomAction] {
        var actions = [NSAccessibilityCustomAction]()
        if SCContext.streamType != .idevice {
            actions.append(NSAccessibilityCustomAction(name: "Pause or resume recording".local) { [weak self] in self?.togglePause(); return true })
        }
        actions.append(NSAccessibilityCustomAction(name: "Stop recording".local) { [weak self] in self?.stop(); return true })
        actions.append(NSAccessibilityCustomAction(name: "Show recording menu".local) { [weak self] in
            guard let button = statusBarItem.button else { return false }
            self?.showMenu(from: button)
            return true
        })
        return actions
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let type = SCContext.streamType else { return }

        let header = NSMenuItem()
        let headerView = NSHostingView(rootView: RecordingMenuHeader(
            title: String(format: (SCContext.isPaused ? "Paused · %@" : "Recording · %@").local, SCContext.getRecordingLength()),
            subtitle: Self.recordingSummary(for: type)))
        headerView.frame.size = headerView.fittingSize
        header.view = headerView
        menu.addItem(header)
        menu.addItem(.separator())

        if type != .idevice {
            let pause = item(SCContext.isPaused ? "Resume" : "Pause", symbol: SCContext.isPaused ? "play.fill" : "pause.fill", action: #selector(togglePause))
            pause.setShortcut(for: .pauseResume)
            menu.addItem(pause)
        }
        let trims = ud.bool(forKey: "trimAfterRecord")
            && (type != .systemaudio || ud.string(forKey: "audioFormat") != AudioFormat.mp3.rawValue)
        let stop = item(trims ? "Stop and trim" : "Stop",
                        symbol: "stop.fill", action: #selector(stopFromMenu))
        stop.setShortcut(for: .stop)
        menu.addItem(stop)
        menu.addItem(.separator())

        if SCContext.micStarted && type != .idevice {
            let mute = item("Mute microphone", symbol: SCContext.micMuted ? "mic.slash" : "mic", action: #selector(toggleMute))
            mute.state = SCContext.micMuted ? .on : .off
            menu.addItem(mute)
        }
        if ![.systemaudio, .idevice, .window].contains(type) {
            let camera = item("Camera", symbol: "video", action: nil)
            camera.submenu = cameraMenu()
            menu.addItem(camera)
        }
        if type != .systemaudio && type != .idevice {
            let frame = item("Save Frame", symbol: "camera.viewfinder", action: #selector(saveFrame))
            frame.setShortcut(for: .saveFrame)
            menu.addItem(frame)
            let magnifier = item("Magnifier", symbol: "plus.magnifyingglass", action: #selector(toggleMagnifier))
            magnifier.state = SCContext.isMagnifierEnabled ? .on : .off
            magnifier.setShortcut(for: .screenMagnifier)
            menu.addItem(magnifier)
        }
        if type == .idevice {
            let preview = item("Show Device Preview", symbol: "iphone", action: #selector(toggleDevicePreview))
            preview.state = deviceWindow.isVisible ? .on : .off
            menu.addItem(preview)
        }
        menu.addItem(.separator())

        let discard = item("Discard recording…", symbol: "trash", action: #selector(discard))
        discard.attributedTitle = NSAttributedString(string: "Discard recording…".local,
                                                     attributes: [.foregroundColor: NSColor.systemRed, .font: NSFont.menuFont(ofSize: 0)])
        menu.addItem(discard)
    }

    private func item(_ title: String, symbol: String, action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title.local, action: action, keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    private func cameraMenu() -> NSMenu {
        let submenu = NSMenu()
        for camera in SCContext.getCameras() {
            let entry = NSMenuItem(title: camera.localizedName, action: #selector(chooseCamera(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = camera
            entry.state = SCContext.recordCam == camera.localizedName ? .on : .off
            submenu.addItem(entry)
        }
        if submenu.items.isEmpty {
            let none = NSMenuItem(title: "No cameras found".local, action: nil, keyEquivalent: "")
            none.isEnabled = false
            submenu.addItem(none)
        } else if !SCContext.recordCam.isEmpty {
            submenu.addItem(.separator())
            let hide = NSMenuItem(title: "Hide camera".local, action: #selector(hideCamera), keyEquivalent: "")
            hide.target = self
            submenu.addItem(hide)
        }
        return submenu
    }

    /// e.g. "Area 1280 × 720 · Mic + System audio".
    static func recordingSummary(for type: StreamType) -> String {
        var mode: String
        switch type {
        case .screenarea:
            mode = "Area".local
            if let area = SCContext.screenArea { mode += " \(Int(area.width)) × \(Int(area.height))" }
        case .screen: mode = "Full screen".local
        case .window: mode = "Window".local
        case .windows: mode = "Windows".local
        case .application: mode = "App".local
        case .systemaudio: mode = "Audio only".local
        case .idevice: return "iPhone/iPad".local
        case .camera: mode = "Camera".local
        }
        let mic = SCContext.micStarted, system = ud.bool(forKey: "recordWinSound") || type == .systemaudio
        let audio: String
        switch (mic, system) {
        case (true, true): audio = "Mic + System audio".local
        case (true, false): audio = "Mic".local
        case (false, true): audio = "System audio".local
        case (false, false): audio = "No audio".local
        }
        return "\(mode) · \(audio)"
    }

    // MARK: Actions

    @objc private func openAreaSelection() {
        guard SCContext.streamType == nil else { return }
        AppDelegate.shared.showAreaSelectorFollowingMouse()
    }

    @objc private func idleClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        // TEMPORARY: see capsuleClicked.
        statusLog.notice("idle click event=\(event.map { "\($0.type.rawValue)" } ?? "nil", privacy: .public) flags=\(event?.modifierFlags.rawValue ?? 0)")
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showIdleMenu(from: sender)
        } else {
            openAreaSelection()
        }
    }

    private func showIdleMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        let settings = NSMenuItem(title: "Settings…".local, action: #selector(openSettings), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit QuickerRecorder".local, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        quit.target = NSApp
        menu.addItem(quit)
        button.highlight(true)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
        button.highlight(false)
    }

    @objc private func openSettings() { AppDelegate.shared.openSettingPanel() }
    @objc private func togglePause() { SCContext.pauseRecording(); tick() }
    @objc private func stopFromMenu() { stop() }
    @objc private func toggleMute() { SCContext.micMuted.toggle() }
    @objc private func saveFrame() { SCContext.saveFrame = true }
    @objc private func toggleMagnifier() { SCContext.isMagnifierEnabled.toggle() }

    @objc private func toggleDevicePreview() {
        if deviceWindow.isVisible { deviceWindow.close() } else { deviceWindow.orderFront(nil) }
    }

    @objc private func chooseCamera(_ sender: NSMenuItem) {
        guard let camera = sender.representedObject as? AVCaptureDevice else { return }
        if SCContext.recordCam == camera.localizedName { hideCamera(); return }
        SCContext.recordCam = camera.localizedName
        AppDelegate.shared.closeCamera()
        AppDelegate.shared.recordingCamera(with: camera)
    }

    @objc private func hideCamera() {
        SCContext.recordCam = ""
        AppDelegate.shared.closeCamera()
    }

    @objc private func discard() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Discard this recording?".local
        alert.informativeText = "Recording stops and the file is deleted.".local
        let discardButton = alert.addButton(withTitle: "Discard".local)
        discardButton.hasDestructiveAction = true
        alert.addButton(withTitle: "Keep Recording".local)
        // The recording may have stopped while the alert was open.
        guard alert.runModal() == .alertFirstButtonReturn, SCContext.streamType != nil else { return }
        SCContext.discardRecording = true
        stop()
    }

    func stop() {
        guard SCContext.streamType != nil else { return }
        if SCContext.streamType == .idevice {
            AVOutputClass.shared.stopRecording()
        } else {
            // Not yet: between choosing what to record and the capture starting (e.g. while
            // the encoder warning is up) there's no stream or writer to finish.
            guard SCContext.stream != nil else { return }
            SCContext.stopRecording()
        }
    }

    // MARK: On-screen controls (HUD)

    /// Shown when "Show recording controls on screen" is on, and always when the menu bar
    /// item can't be seen (e.g. hidden behind the notch on a full menu bar).
    private var hudGraceUntil: Date?

    private func updateHUD() {
        let settling = hudGraceUntil.map { Date.now < $0 } ?? false
        let itemVisible = settling || (statusBarItem.button?.window?.occlusionState.contains(.visible) ?? false)
        let wanted = ud.bool(forKey: "showRecordingHUD") || !itemVisible
        if wanted && !controlPanel.isVisible {
            showHUD()
        } else if !wanted && controlPanel.isVisible {
            controlPanel.orderOut(nil)
        }
    }

    private func showHUD() {
        let host = NSHostingView(rootView: RecordingHUD())
        let size = host.fittingSize
        controlPanel.contentView = host
        if let screen = SCContext.getScreenWithMouse() ?? NSScreen.main {
            let frame = screen.visibleFrame
            controlPanel.setFrame(NSRect(x: frame.midX - size.width / 2, y: frame.minY + 12,
                                         width: size.width, height: size.height), display: true)
        }
        controlPanel.orderFrontRegardless()
    }
}

/// The recording menu's header: red dot, "Recording · 02:14", and what's being recorded.
struct RecordingMenuHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Color(nsColor: .systemRed))
                .frame(width: 10, height: 10)
                .padding(.top, 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(minWidth: 260, alignment: .leading)
    }
}

/// The optional on-screen recording controls: a small glass capsule with the timer,
/// pause and stop. Lives in `controlPanel`, which the recording excludes with the app's
/// other windows.
struct RecordingHUD: View {
    @StateObject private var state = PopoverState.shared
    @State private var time = SCContext.getRecordingLength()

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Color(nsColor: .systemRed))
                .frame(width: 10, height: 10)
                .opacity(state.isPaused ? 0.4 : 1)
            Text(time)
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
            Spacer()
            if SCContext.streamType != .idevice {
                Button { SCContext.pauseRecording() } label: {
                    Image(systemName: state.isPaused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(GlassCircleButtonStyle(diameter: 36, iconSize: 13))
                .accessibilityLabel(state.isPaused ? "Resume".local : "Pause".local)
                .help(state.isPaused ? "Resume".local : "Pause".local)
            }
            Button { RecordingStatusItem.shared.stop() } label: {
                Image(systemName: "stop.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color(nsColor: .systemRed)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop".local)
            .help("Stop".local)
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(width: 260, height: 48)
        .glassCapsule()
        .contentShape(Capsule())
        .gesture(WindowDragGesture())
        .padding(12)
        .fixedSize()
        .onReceive(updateTimer) { _ in time = SCContext.getRecordingLength() }
    }
}
