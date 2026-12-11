//
//  ToolbarMenus.swift
//  QuickerRecorder
//
//  The area toolbar's menus: what's in each, opening them above their buttons, the
//  microphone and camera lists, and the glass panel they show in.
//

import SwiftUI
import AVFoundation
import QuickerRecorderCore

// MARK: - Opening the menus

extension ScreenshotOverlayView {
    /// Opens one of the toolbar's menus above its button; its button again closes it,
    /// another menu's button switches straight to that menu.
    func openMenu(_ which: ToolbarMenu) {
        if openMenuKind == which { closeMenu(); return }
        closeMenu()
        guard let window, let button = model.menuButtonFrames[which] else { return }
        let entries: [ToolbarMenuEntry]
        switch which {
        case .aspect: entries = aspectEntries()
        case .microphone: entries = DeviceMenus.microphones()
        case .camera: entries = DeviceMenus.cameras()
        case .timer: entries = timerEntries()
        case .more: entries = moreEntries()
        }
        let content = ToolbarMenuContent(entries: entries)
        let host = FirstMouseHostingView(rootView: ToolbarMenuView(content: content) { [weak self] entry in
            self?.closeMenu()
            entry.action()
        })
        let size = host.fittingSize
        let panel = ToolbarMenuPanel()
        panel.contentView = host
        // Left edge under the button's, bottom just above the toolbar's capsule (60pt
        // tall, 12pt of padding below it; a permission line, if any, is above it).
        let buttonLeft = window.convertToScreen(toolbarHost.convert(button, to: nil)).minX
        let capsuleTop = window.convertPoint(toScreen: convert(NSPoint(x: 0, y: toolbarHost.frame.minY + 12 + 60), to: nil)).y
        var origin = NSPoint(x: buttonLeft - 6, y: capsuleTop + 6)
        if let screen = window.screen {
            origin.x = min(max(origin.x, screen.frame.minX + 4), screen.frame.maxX - size.width - 4)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        window.addChildWindow(panel, ordered: .above)
        menuPanel = panel
        openMenuKind = which

        // Device lists open straight away with the last list seen (or "Finding…"), and
        // fill in once the devices have been looked up, which can be slow the first time.
        if which == .microphone || which == .camera {
            DeviceMenus.refresh { [weak self, weak panel, weak host] in
                guard let self, let panel, let host, self.menuPanel === panel else { return }
                content.entries = which == .camera ? DeviceMenus.cameras() : DeviceMenus.microphones()
                DispatchQueue.main.async {
                    // Grows upward and rightward from the same bottom-left corner.
                    panel.setFrame(NSRect(origin: panel.frame.origin, size: host.fittingSize), display: true)
                }
            }
        }
    }

    func closeMenu() {
        guard let panel = menuPanel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        menuPanel = nil
        openMenuKind = nil
    }

    func aspectEntries() -> [ToolbarMenuEntry] {
        AreaAspect.allCases.map { aspect in
            .item(aspect.title, checked: aspect == model.aspect) { [weak self] in self?.setAspect(aspect) }
        }
    }

    /// Countdown before recording, and "Stop after" for this recording.
    func timerEntries() -> [ToolbarMenuEntry] {
        let countdown = ud.integer(forKey: "countdown")
        var seconds = [0, 3, 5, 10]
        if !seconds.contains(countdown) { seconds.append(countdown); seconds.sort() }
        var entries: [ToolbarMenuEntry] = [.header(String(localized: "Countdown"))]
        entries += seconds.map { n in
            .item(n == 0 ? String(localized: "No countdown") : String(format: String(localized: "%d seconds"), n), checked: n == countdown) {
                ud.set(n, forKey: "countdown")
            }
        }
        entries.append(.header(String(localized: "Stop after")))
        entries += [0, 1, 5, 10, 15, 30, 60].map { minutes in
            .item(minutes == 0 ? String(localized: "Don't stop") : String(format: String(localized: "%d min"), minutes), checked: minutes == RecordingOptions.shared.stopAfter) {
                RecordingOptions.shared.stopAfter = minutes
            }
        }
        return entries
    }

    /// The More menu: the less common modes, two switches, Settings and Quit.
    func moreEntries() -> [ToolbarMenuEntry] {
        let canRecord = model.hasPermission
        func toggle(_ title: LocalizedStringResource, _ key: String, _ symbol: String) -> ToolbarMenuEntry {
            let on = ud.bool(forKey: key)
            return .item(String(localized: title), symbol: symbol, checked: on) { ud.set(!on, forKey: key) }
        }
        return [
            .header(String(localized: "Also record")),
            .item(String(localized: "App…"), symbol: "app", enabled: canRecord) { AppDelegate.shared.start(.app) },
            .item(String(localized: "iPhone/iPad…"), symbol: "iphone") { [weak self] in self?.model.showDevices = true },
            .item(String(localized: "Audio only"), symbol: "waveform", enabled: canRecord) { AppDelegate.shared.start(.audio) },
            .item(String(localized: "Choose from a list…"), symbol: "square.grid.2x2", enabled: canRecord) { AppDelegate.shared.start(.list) },
            .separator,
            toggle("Highlight cursor", "highlightMouse", "cursorarrow.rays"),
            .separator,
            .item(String(localized: "Settings…"), symbol: "gearshape", shortcut: "⌘,") {
                AppDelegate.shared.closeAreaSelector()
                AppDelegate.shared.openSettingPanel(fromAreaSelection: true)
            },
            .item(String(localized: "Quit QuickerRecorder"), symbol: "power", shortcut: "⌘Q") { NSApp.terminate(nil) },
        ]
    }
}

// MARK: - Device menus

/// The toolbar's microphone and camera menus. Looking devices up can take a moment
/// (the camera list especially, the first time), so it's done off the main thread and
/// remembered; the menus show the last lists seen.
enum DeviceMenus {
    private static var micNames: [String]?
    private static var defaultMicName: String?
    private static var cameraNames: [String]?
    private static let queue = DispatchQueue(label: "codes.kdh.QuickerRecorder.devices")

    /// Looks up the microphones and cameras, then calls back on the main thread.
    static func refresh(then done: (() -> Void)? = nil) {
        queue.async {
            let mics = SCContext.getMicrophone().map(\.localizedName)
            let defaultMic = AVCaptureDevice.default(for: .audio)?.localizedName
            let cameras = SCContext.getCameras().map(\.localizedName)
            DispatchQueue.main.async {
                micNames = mics
                defaultMicName = defaultMic
                cameraNames = cameras
                done?()
            }
        }
    }

    static func microphones() -> [ToolbarMenuEntry] {
        guard let mics = micNames else { return [.item(String(localized: "Finding microphones…"), enabled: false) {}] }
        let chosen = ud.string(forKey: "micDevice") ?? "default"
        let current = mics.contains(chosen) ? chosen : "default"
        let systemDefault = String(format: String(localized: "System default (%@)"), defaultMicName ?? String(localized: "none"))
        return [.item(systemDefault, checked: current == "default") { ud.set("default", forKey: "micDevice") }]
            + mics.map { name in
                .item(name, checked: name == current) { ud.set(name, forKey: "micDevice") }
            }
    }

    static func cameras() -> [ToolbarMenuEntry] {
        guard let cameras = cameraNames else { return [.item(String(localized: "Finding cameras…"), enabled: false) {}] }
        guard !cameras.isEmpty else { return [.item(String(localized: "No cameras found"), enabled: false) {}] }
        let chosen = ud.string(forKey: "cameraDevice") ?? ""
        let current = cameras.contains(chosen) ? chosen : cameras[0]
        return cameras.map { name in
            .item(name, checked: name == current) {
                ud.set(name, forKey: "cameraDevice")
                // Switch the preview to the newly chosen camera.
                if !SCContext.recordCam.isEmpty && SCContext.recordCam != name && SCContext.streamType == nil {
                    AppDelegate.shared.closeCameraOverlay()
                    AppDelegate.shared.updateCameraPreview()
                }
            }
        }
    }
}

// MARK: - Toolbar menu panel

/// One row of a toolbar menu. Titles are passed already localised (device names aren't).
struct ToolbarMenuEntry: Identifiable {
    enum Kind { case header, item, separator }
    let id = UUID()
    var kind: Kind
    var title = ""
    var symbol: String?
    var checked = false
    var enabled = true
    var shortcut: String?
    var action: () -> Void = {}

    static func header(_ title: String) -> Self { Self(kind: .header, title: title) }
    static var separator: Self { Self(kind: .separator) }
    static func item(_ title: String, symbol: String? = nil, checked: Bool = false, enabled: Bool = true,
                     shortcut: String? = nil, action: @escaping () -> Void) -> Self {
        Self(kind: .item, title: title, symbol: symbol, checked: checked, enabled: enabled, shortcut: shortcut, action: action)
    }
}

/// Looks like a menu: section headers, ticks, symbols, shortcuts, a highlighted row
/// under the pointer.
/// A toolbar menu's rows; replaced when a device list has been looked up.
final class ToolbarMenuContent: ObservableObject {
    @Published var entries: [ToolbarMenuEntry]
    init(entries: [ToolbarMenuEntry]) { self.entries = entries }
}

struct ToolbarMenuView: View {
    @ObservedObject var content: ToolbarMenuContent
    let choose: (ToolbarMenuEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(content.entries) { entry in
                switch entry.kind {
                case .header:
                    Text(entry.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                        .padding(.bottom, 2)
                case .separator:
                    Divider().padding(.horizontal, 10).padding(.vertical, 4)
                case .item:
                    ToolbarMenuRow(entry: entry, choose: choose)
                }
            }
        }
        .padding(5)
        .frame(minWidth: 180, alignment: .leading)
        .fixedSize()
        .glassPanel(cornerRadius: 14)
    }
}

private struct ToolbarMenuRow: View {
    let entry: ToolbarMenuEntry
    let choose: (ToolbarMenuEntry) -> Void
    @State private var hovering = false

    private var highlighted: Bool { hovering && entry.enabled }

    var body: some View {
        Button { choose(entry) } label: {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .opacity(entry.checked ? 1 : 0)
                    .frame(width: 12)
                if let symbol = entry.symbol {
                    Image(systemName: symbol).frame(width: 18)
                }
                Text(entry.title).lineLimit(1)
                Spacer(minLength: 20)
                if let shortcut = entry.shortcut {
                    Text(shortcut).foregroundStyle(highlighted ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(highlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 7).fill(highlighted ? Color.accentColor : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!entry.enabled)
        .opacity(entry.enabled ? 1 : 0.4)
        .onHover { hovering = $0 }
    }
}

/// The window a toolbar menu sits in: above the area selector, never key, so the
/// selector keeps the keyboard (Esc closes the menu).
final class ToolbarMenuPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
    }

    override var canBecomeKey: Bool { false }
}

/// Takes the first click even though its window isn't key.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
