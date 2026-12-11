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
/// - Idle: the template glyph, shown only if "showMenubar" is on; a click opens the launcher.
/// - Recording: a red capsule with the elapsed time; a click opens the recording menu.
///   Pause and Stop buttons sit beside it as items of their own: plain status item
///   buttons, so they get clicks on macOS 27, unlike views hosted in one.
final class RecordingStatusItem: NSObject, NSMenuDelegate {
    static let shared = RecordingStatusItem()

    private let menu = NSMenu()
    private var timer: Timer?
    private var pauseItem: NSStatusItem?
    private var stopItem: NSStatusItem?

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
            removeButtons()
            guard ud.bool(forKey: "showMenubar") else {
                statusBarItem.isVisible = false
                return
            }
            let image = NSImage(named: "MenubarIcon")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(openLauncher)
            button.setAccessibilityLabel("QuickerRecorder")
            button.toolTip = "QuickerRecorder"
            statusBarItem.isVisible = true
        } else {
            button.target = nil
            button.action = nil
            button.toolTip = nil
            statusBarItem.menu = menu
            statusBarItem.isVisible = true
            addButtons()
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
        button.image = Self.capsuleImage(time: length, paused: SCContext.isPaused)
        updatePauseButton()
        button.setAccessibilityLabel(String(format: (SCContext.isPaused ? "Recording paused, %@" : "Recording, %@").local, length))

        if SCContext.autoStop != 0, let start = SCContext.startTime,
           Date.now.timeIntervalSince(start) / 60 >= Double(SCContext.autoStop) {
            stop()
            return
        }
        updateHUD()
    }

    /// The red capsule: a white dot (or pause bars) and the elapsed time, 22pt tall.
    static func capsuleImage(time: String, paused: Bool) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        let text = NSAttributedString(string: time, attributes: [.font: font, .foregroundColor: NSColor.white])
        let textSize = text.size()
        let size = NSSize(width: ceil(textSize.width) + 30, height: 22)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.systemRed.withAlphaComponent(paused ? 0.6 : 1).setFill()
            NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
            NSColor.white.setFill()
            if paused {
                NSBezierPath(roundedRect: NSRect(x: 9, y: 7, width: 2.5, height: 8), xRadius: 1, yRadius: 1).fill()
                NSBezierPath(roundedRect: NSRect(x: 13, y: 7, width: 2.5, height: 8), xRadius: 1, yRadius: 1).fill()
            } else {
                NSBezierPath(ovalIn: NSRect(x: 8, y: 7, width: 8, height: 8)).fill()
            }
            text.draw(at: NSPoint(x: 22, y: (rect.height - textSize.height) / 2))
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: Pause and Stop buttons

    /// New status items go to the left of existing ones, so this makes
    /// [Pause] [Stop] [● 00:12].
    private func addButtons() {
        if stopItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = Self.symbol("stop.fill")
            item.button?.target = self
            item.button?.action = #selector(stopFromMenu)
            item.button?.setAccessibilityLabel("Stop recording".local)
            item.button?.toolTip = "Stop recording".local
            stopItem = item
        }
        if pauseItem == nil && SCContext.streamType != .idevice {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.target = self
            item.button?.action = #selector(togglePause)
            pauseItem = item
            updatePauseButton()
        }
    }

    private func removeButtons() {
        for item in [pauseItem, stopItem].compactMap({ $0 }) { NSStatusBar.system.removeStatusItem(item) }
        pauseItem = nil
        stopItem = nil
    }

    private func updatePauseButton() {
        guard let button = pauseItem?.button else { return }
        let paused = SCContext.isPaused
        button.image = Self.symbol(paused ? "play.fill" : "pause.fill")
        button.setAccessibilityLabel((paused ? "Resume recording" : "Pause recording").local)
        button.toolTip = (paused ? "Resume recording" : "Pause recording").local
    }

    private static func symbol(_ name: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .semibold))
        image?.isTemplate = true
        return image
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

    @objc private func openLauncher() { AppDelegate.shared.showLauncher() }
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
