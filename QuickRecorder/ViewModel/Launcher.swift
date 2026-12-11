//
//  Launcher.swift
//  QuickerRecorder
//
//  The Kap-style launcher bar that replaces the old main panel
//  (docs/design-handoff, screen 01).
//

import SwiftUI
import AVFoundation
import KeyboardShortcuts

/// A launcher mode. Clicking a mode starts it straight away (as in Kap); Record and
/// Return repeat the last one, which is remembered in `launcherMode` and named in the
/// caption under the bar.
enum LauncherMode: String, CaseIterable {
    case area, window, display, app, idevice, audio

    var title: String {
        switch self {
        case .area: return "Area".local
        case .window: return "Window".local
        case .display: return "Full screen".local
        case .app: return "App".local
        case .idevice: return "iPhone/iPad".local
        case .audio: return "Audio only".local
        }
    }

    /// Modes chosen from the More menu rather than the bar.
    var isMoreMode: Bool { [.app, .idevice, .audio].contains(self) }
}

/// The launcher keeps the old main panel's title, so `closeMainWindow()` and the
/// reopen logic in `AppDelegate` treat it the same way.
let launcherTitle = "QuickRecorder".local

struct LauncherView: View {
    @AppStorage("launcherMode")   private var mode: LauncherMode = .area
    @AppStorage("recordMic")      private var recordMic = false
    @AppStorage("recordWinSound") private var recordWinSound = true

    @State private var showMore = false
    @State private var showDevices = false
    @State private var hasPermission = scPerm

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                modeButton(.area, symbol: "crop", label: "Area")
                Spacer()
                modeButton(.window, symbol: "macwindow", label: "Window")
                Spacer()
                recordButton
                Spacer()
                modeButton(.display, symbol: "viewfinder", label: "Full screen")
                Spacer()
                moreButton
            }
            .padding(.horizontal, 18)
            .frame(width: 520, height: 84)
            .glassCapsule()
            // NSHostingView doesn't let a panel be dragged by its background, so the bar
            // moves the window itself. Buttons still take their own clicks.
            .contentShape(Capsule())
            .gesture(WindowDragGesture())

            // Kept in the layout while hidden, so the bar doesn't jump when More opens.
            caption.opacity(showMore ? 0 : 1)
        }
        .padding(24) // room for the glass shadow
        .fixedSize()
        .onAppear { hasPermission = scPerm }
    }

    // MARK: Bar items

    private func modeButton(_ target: LauncherMode, symbol: String, label: String) -> some View {
        Button { start(target) } label: { Image(systemName: symbol) }
            .buttonStyle(GlassCircleButtonStyle())
            .accessibilityLabel(label.local)
            .help(String(format: "Record %@".local, label.local.lowercased()))
    }

    private var recordButton: some View {
        Button { start(mode) } label: {
            ZStack {
                Circle()
                    .stroke(Color(nsColor: .systemRed).opacity(0.25), lineWidth: 4)
                    .frame(width: 68, height: 68)
                Circle()
                    .fill(Color(nsColor: .systemRed))
                    .frame(width: 60, height: 60)
                    .shadow(color: Color(nsColor: .systemRed).opacity(0.35), radius: 8, y: 2)
                if hasPermission {
                    Circle()
                        .stroke(.white, lineWidth: 2.5)
                        .frame(width: 22, height: 22)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.defaultAction)
        .accessibilityLabel(hasPermission ? "Record".local : "Grant Screen Recording access".local)
        .help(hasPermission ? String(format: "Record %@ again (Return)".local, mode.title.lowercased())
                            : "Grant Screen Recording access…".local)
        .popover(isPresented: $showDevices, arrowEdge: .bottom) {
            iDevicePopoverView(closePopover: { showDevices = false })
        }
    }

    private var moreButton: some View {
        Button { showMore.toggle() } label: { Image(systemName: "ellipsis") }
            .buttonStyle(GlassCircleButtonStyle(isSelected: showMore))
            .accessibilityLabel("More".local)
            .help("More modes and options".local)
            .popover(isPresented: $showMore, arrowEdge: .bottom) {
                LauncherMoreMenu(close: { showMore = false }, pick: { picked in
                    showMore = false
                    // Let the More popover close before the next one (iPhone/iPad) opens.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { start(picked) }
                })
            }
    }

    // MARK: Caption

    private var caption: some View {
        HStack(spacing: 6) {
            if hasPermission {
                Text(mode.title).fontWeight(.semibold)
                Text("·").foregroundStyle(.tertiary)
                Text(audioSummary).foregroundStyle(.secondary)
                if let shortcut = KeyboardShortcuts.getShortcut(for: .showPanel) {
                    Text("·").foregroundStyle(.tertiary)
                    Text(shortcut.description).foregroundStyle(.secondary).monospacedDigit()
                }
            } else {
                Text("Screen Recording permission needed · click Record to grant".local)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 12)
        .frame(height: 28)
        .glassCapsule()
    }

    private var audioSummary: String {
        switch (recordMic, recordWinSound) {
        case (true, true): return "Mic + System audio".local
        case (true, false): return "Mic".local
        case (false, true): return "System audio".local
        case (false, false): return "No audio".local
        }
    }

    // MARK: Actions

    /// Starts a mode and remembers it for Record / Return.
    private func start(_ target: LauncherMode) {
        mode = target
        guard hasPermission else {
            // Fetching shareable content triggers the system prompt, or the app's own
            // "open System Settings" alert if access was declined before.
            scPerm = SCContext.updateAvailableContentSync() != nil
            hasPermission = scPerm
            return
        }
        if target == .idevice {
            showDevices = true
            return
        }
        closeMainWindow()
        AppDelegate.shared.start(target)
    }
}

/// The More popover: the less common modes, audio and overlay switches, Settings, Quit.
struct LauncherMoreMenu: View {
    var close: () -> Void
    /// Starts a mode picked from the menu.
    var pick: (LauncherMode) -> Void

    @AppStorage("recordMic")      private var recordMic = false
    @AppStorage("recordWinSound") private var recordWinSound = true
    @AppStorage("micDevice")      private var micDevice = "default"
    @AppStorage("countdown")      private var countdown = 0
    @AppStorage("highlightMouse") private var highlightMouse = false
    @AppStorage("cameraOverlay")  private var cameraOverlay = false
    @AppStorage("cameraDevice")   private var cameraDevice = ""

    @State private var mics = SCContext.getMicrophone()
    @State private var cameras = SCContext.getCameras()

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Also record")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 4)
            modeRow(.app, symbol: "app")
            modeRow(.idevice, symbol: "iphone")
            modeRow(.audio, symbol: "waveform")
            actionRow("Choose from a list…", symbol: "square.grid.2x2", shortcut: "") {
                close()
                closeMainWindow()
                AppDelegate.shared.showCapturePicker(.windows)
                cancelReturnsToLauncher = true
            }
            .help("Pick windows, apps or a display from a list".local)

            Divider().padding(.vertical, 6)

            switchRow("Microphone", symbol: "mic", isOn: $recordMic) {
                if !mics.isEmpty {
                    Menu {
                        MicrophonePicker()
                    } label: {
                        Text(micName)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.visible)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
            }
            .disabled(mics.isEmpty)
                .onChange(of: recordMic) { _, _ in Task { await SCContext.performMicCheck() } }
            switchRow("System audio", symbol: "speaker.wave.2", isOn: $recordWinSound)
            switchRow("Camera overlay", symbol: "video", isOn: $cameraOverlay) {
                if !cameras.isEmpty {
                    Menu {
                        ForEach(cameras, id: \.uniqueID) { camera in
                            Button(camera.localizedName) { cameraDevice = camera.localizedName }
                        }
                    } label: {
                        Text(cameraName)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.visible)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
            }
            .disabled(cameras.isEmpty)
            .onChange(of: cameraOverlay) { _, _ in AppDelegate.shared.updateCameraPreview() }
            .onChange(of: cameraDevice) { _, _ in
                // Switch the preview to the newly chosen camera.
                if !SCContext.recordCam.isEmpty && SCContext.streamType == nil {
                    AppDelegate.shared.closeCameraOverlay()
                    AppDelegate.shared.updateCameraPreview()
                }
            }
            switchRow("Highlight cursor", symbol: "cursorarrow.rays", isOn: $highlightMouse)
            HStack(spacing: 10) {
                Image(systemName: "timer").frame(width: 18)
                Text("Countdown".local)
                Spacer()
                Picker("Countdown".local, selection: $countdown) {
                    Text("Off").tag(0)
                    if ![0, 3, 5, 10].contains(countdown) { Text("\(countdown) s").tag(countdown) }
                    Text("3 s").tag(3)
                    Text("5 s").tag(5)
                    Text("10 s").tag(10)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
                .controlSize(.small)
            }
            .modifier(MenuRowStyle())
            .help("Countdown before recording starts".local)

            Divider().padding(.vertical, 6)

            actionRow("Settings…", symbol: "gearshape", shortcut: "⌘,") {
                close()
                closeMainWindow()
                AppDelegate.shared.openSettingPanel()
            }
            .keyboardShortcut(",", modifiers: .command)
            actionRow("Quit QuickerRecorder", symbol: "power", shortcut: "⌘Q") {
                NSApp.terminate(nil)
            }
        }
        // Popovers on macOS 26 have large rounded corners; keep the rows well inside them.
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(width: 320)
    }

    private var micName: String {
        if micDevice != "default", mics.contains(where: { $0.localizedName == micDevice }) { return micDevice }
        return AVCaptureDevice.default(for: .audio)?.localizedName ?? "Default".local
    }

    private var cameraName: String {
        cameras.first(where: { $0.localizedName == cameraDevice })?.localizedName
            ?? cameras.first?.localizedName ?? ""
    }

    private func modeRow(_ target: LauncherMode, symbol: String) -> some View {
        Button {
            pick(target)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 18)
                Text(target.title)
                Spacer()
            }
            .modifier(MenuRowStyle())
        }
        .buttonStyle(.plain)
    }

    private func switchRow<Extra: View>(_ title: String, symbol: String, subtitle: String? = nil,
                                        isOn: Binding<Bool>,
                                        @ViewBuilder extra: () -> Extra = { EmptyView() }) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title.local)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                extra()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(title.local, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .fixedSize()
        }
        .modifier(MenuRowStyle())
    }

    private func actionRow(_ title: String, symbol: String, shortcut: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 18)
                Text(title.local)
                Spacer()
                Text(shortcut).foregroundStyle(.secondary)
            }
            .modifier(MenuRowStyle())
        }
        .buttonStyle(.plain)
    }
}

/// Microphone choice for menus: the system default (showing which device that is) or a
/// specific input. Stored in `micDevice` ("default" or the device's name).
/// A device list for a menu: the chosen device ticked. Used for both microphone and
/// camera, so their menus behave the same.
struct DevicePicker: View {
    let title: String
    @Binding var selection: String
    let options: [(tag: String, name: String)]

    var body: some View {
        Picker(title.local, selection: $selection) {
            ForEach(options, id: \.tag) { option in
                Text(option.name).tag(option.tag)
            }
        }
        .pickerStyle(.inline)
    }
}

struct MicrophonePicker: View {
    @AppStorage("micDevice") private var micDevice = "default"
    @State private var mics = SCContext.getMicrophone()

    var body: some View {
        DevicePicker(title: "Microphone", selection: $micDevice, options:
            [("default", String(format: "System default (%@)".local,
                                AVCaptureDevice.default(for: .audio)?.localizedName ?? "none".local))]
            + mics.map { ($0.localizedName, $0.localizedName) })
    }
}

/// The camera overlay's camera. With none chosen yet, the first camera is the one used
/// (see openChosenCamera), so it shows as chosen.
struct CameraPicker: View {
    @AppStorage("cameraDevice") private var cameraDevice = ""
    @State private var cameras = SCContext.getCameras()

    var body: some View {
        DevicePicker(title: "Camera", selection: Binding(
            get: { cameras.first(where: { $0.localizedName == cameraDevice })?.localizedName ?? cameras.first?.localizedName ?? "" },
            set: { name in
                cameraDevice = name
                // Switch the preview to the newly chosen camera.
                if !SCContext.recordCam.isEmpty && SCContext.recordCam != name && SCContext.streamType == nil {
                    AppDelegate.shared.closeCameraOverlay()
                    AppDelegate.shared.updateCameraPreview()
                }
            }), options: cameras.map { ($0.localizedName, $0.localizedName) })
    }
}

/// Shared padding and hover highlight for rows in the More menu.
private struct MenuRowStyle: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 28)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(hovering ? 0.08 : 0)))
            .onHover { hovering = $0 }
    }
}

// MARK: - Showing the launcher and starting modes

extension AppDelegate {
    /// Shows the launcher bar at the bottom centre of the screen under the pointer, just
    /// above the Dock. It can be dragged by its background. Brings an existing one
    /// forward instead of opening a second.
    func showLauncher() {
        if let existing = NSApp.windows.first(where: { $0.title == launcherTitle && $0.isVisible }) {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }
        let host = NSHostingView(rootView: LauncherView())
        let size = host.fittingSize
        let panel = EscPanel(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                             backing: .buffered, defer: false)
        panel.title = launcherTitle
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if let screen = SCContext.getScreenWithMouse() ?? NSScreen.main {
            let frame = screen.visibleFrame
            // The view has 24pt of transparent padding, so this leaves ~40pt above the Dock.
            panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 16))
        }
        PopoverState.shared.isShowing = false
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        updateCameraPreview()
    }

    /// Starts a launcher mode, as its Record button does. iPhone/iPad is handled by the
    /// launcher itself, because its device list is a popover on the bar. Cancelling the
    /// mode (Esc, Cancel) comes back to the launcher.
    func start(_ mode: LauncherMode) {
        switch mode {
        case .area:
            showAreaSelectorFollowingMouse()
            cancelReturnsToLauncher = true
        case .window:
            // Hover highlights a window, click records just that window (ScreenCaptureKit
            // records its own content, so whatever overlaps it never shows).
            SCContext.updateAvailableContent {
                DispatchQueue.main.async {
                    WindowHighlighter.shared.registerMouseMonitor(mode: 1)
                    cancelReturnsToLauncher = true
                }
            }
        case .display:
            SCContext.updateAvailableContent {
                DispatchQueue.main.async {
                    // With more than one display, click the one to record.
                    if NSScreen.screens.count > 1 {
                        DisplayPicker.shared.start()
                        cancelReturnsToLauncher = true
                        return
                    }
                    guard let display = SCContext.getSCDisplayWithMouse() else { return }
                    self.createCountdownPanel(screen: display) {
                        self.prepRecord(type: "display", screens: display, windows: nil, applications: nil)
                    }
                }
            }
        case .app:
            showCapturePicker(.apps)
            cancelReturnsToLauncher = true
        case .audio:
            guard let display = SCContext.getSCDisplayWithMouse() else { return }
            createCountdownPanel(screen: display) {
                self.prepRecord(type: "audio", screens: SCContext.getSCDisplayWithMouse(), windows: nil, applications: nil)
            }
        case .idevice:
            break
        }
    }

    /// After a mode is cancelled: back to the launcher if it was started from there.
    func returnToLauncherIfCancelled() {
        guard cancelReturnsToLauncher else { return }
        cancelReturnsToLauncher = false
        showLauncher()
    }

    /// When recording begins: keeps the camera preview if one is open, or starts the
    /// camera if "Camera overlay" is on. Closes it for modes that can't show it.
    func startCameraOverlayIfEnabled() {
        guard let type = SCContext.streamType else { return }
        if [.systemaudio, .idevice, .window].contains(type) {
            if !SCContext.recordCam.isEmpty { closeCameraOverlay() }
            return
        }
        guard ud.bool(forKey: "cameraOverlay"), SCContext.recordCam.isEmpty else { return }
        openChosenCamera()
    }

    /// The camera preview while getting ready to record: open while the launcher, area
    /// selector, app picker or countdown is showing and "Camera overlay" is on, so the
    /// camera can be checked and dragged into place first. Recording keeps it open.
    func updateCameraPreview() {
        guard SCContext.streamType == nil else { return } // recording: the menu controls it
        if ud.bool(forKey: "cameraOverlay") && isPreparing {
            if SCContext.recordCam.isEmpty { openChosenCamera() }
        } else if !SCContext.recordCam.isEmpty {
            // Going from one step to the next (launcher → area selector) briefly has
            // neither open; wait a moment so the camera isn't turned off and on again.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                guard SCContext.streamType == nil, !SCContext.recordCam.isEmpty,
                      !(ud.bool(forKey: "cameraOverlay") && self.isPreparing) else { return }
                self.closeCameraOverlay()
            }
        }
    }

    /// Something that leads to a recording is on screen.
    private var isPreparing: Bool {
        let preparingTitles = [launcherTitle, areaSelectorTitle, capturePickerTitle, displayPickerTitle, "Countdown Panel".local]
        return WindowHighlighter.shared.isPicking
            || NSApp.windows.contains { preparingTitles.contains($0.title) && $0.isVisible }
    }

    /// Watches for windows closing (to close the preview when getting ready ends) and
    /// for the camera overlay moving (to remember where it was put).
    func installCameraPreviewObservers() {
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] note in
            guard (note.object as? NSWindow) !== camWindow else { return }
            DispatchQueue.main.async { self?.updateCameraPreview() }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: camWindow, queue: .main) { _ in
            ud.set(NSStringFromRect(camWindow.frame), forKey: "cameraOverlayFrame")
        }
    }

    /// Starts the camera chosen in the launcher, or the first one.
    private func openChosenCamera() {
        let cameras = SCContext.getCameras()
        guard let camera = cameras.first(where: { $0.localizedName == ud.string(forKey: "cameraDevice") }) ?? cameras.first
        else { return }
        SCContext.recordCam = camera.localizedName
        recordingCamera(with: camera)
    }

    func closeCameraOverlay() {
        SCContext.recordCam = ""
        closeCamera()
    }
}

// MARK: - Display picker

let displayPickerTitle = "Display Picker"

/// Full screen with more than one display: the display under the pointer lights up;
/// click it to record it. Esc cancels.
final class DisplayPicker {
    static let shared = DisplayPicker()
    private var panels = [NSPanel]()
    private var escMonitor: Any?

    func start() {
        stop()
        closeAllWindow()
        let mouseScreen = SCContext.getScreenWithMouse()
        for screen in NSScreen.screens {
            let panel = AppDelegate.EscPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                             backing: .buffered, defer: false)
            panel.title = displayPickerTitle
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.level = .statusBar
            panel.isReleasedWhenClosed = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let id = screen.displayID
            panel.contentView = NSHostingView(rootView: DisplayPickerCover(name: screen.localizedName) { [weak self] in
                self?.pick(id)
            })
            panel.orderFrontRegardless()
            if screen == mouseScreen { panel.makeKey() }
            panels.append(panel)
        }
        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }
            self?.cancel()
            return nil
        }
        NSApp.activate(ignoringOtherApps: true)
        AppDelegate.shared.updateCameraPreview()
    }

    private func pick(_ id: CGDirectDisplayID?) {
        guard let display = SCContext.availableContent?.displays.first(where: { $0.displayID == id }) else {
            NSSound.beep()
            return
        }
        stop()
        cancelReturnsToLauncher = false
        AppDelegate.shared.createCountdownPanel(screen: display) {
            AppDelegate.shared.prepRecord(type: "display", screens: display, windows: nil, applications: nil)
        }
    }

    func cancel() {
        stop()
        AppDelegate.shared.returnToLauncherIfCancelled()
    }

    func stop() {
        if let escMonitor { NSEvent.removeMonitor(escMonitor) }
        escMonitor = nil
        panels.forEach { $0.close() }
        panels.removeAll()
    }
}

/// One display's cover in the display picker.
private struct DisplayPickerCover: View {
    let name: String
    let pick: () -> Void
    @State private var hovering = false

    var body: some View {
        ZStack {
            // Not fully clear: fully transparent pixels let clicks through to other apps.
            Color.accentColor.opacity(hovering ? 0.15 : 0.01)
            Rectangle().strokeBorder(Color.accentColor.opacity(hovering ? 1 : 0.4), lineWidth: hovering ? 6 : 3)
            VStack(spacing: 6) {
                Image(systemName: "display").font(.system(size: 28))
                Text(name).font(.system(size: 17, weight: .semibold))
                Text("Click to record this display · Esc to cancel".local)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .glassPanel(cornerRadius: 20)
            .opacity(hovering ? 1 : 0.7)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: pick)
    }
}
