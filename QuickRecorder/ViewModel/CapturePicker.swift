//
//  CapturePicker.swift
//  QuickerRecorder
//
//  One picker for windows, apps and displays (docs/design-handoff, screen 02). It
//  replaces QuickRecorder's three separate selectors. The quick way to record one
//  window is the area toolbar's Window button (hover and click); this is for choosing from a
//  list, several windows at once, apps and specific displays.
//

import SwiftUI
import ScreenCaptureKit

let capturePickerTitle = String(localized: "Capture Picker")

enum CapturePickerTab: String, CaseIterable, Identifiable {
    case windows, apps, displays
    var id: String { rawValue }
    var title: String {
        switch self {
        case .windows: return String(localized: "Windows")
        case .apps: return String(localized: "Apps")
        case .displays: return String(localized: "Displays")
        }
    }
    var heading: String {
        switch self {
        case .windows: return String(localized: "Choose windows")
        case .apps: return String(localized: "Choose apps")
        case .displays: return String(localized: "Choose a display")
        }
    }
}

extension AppDelegate {
    /// Opens the capture picker on a tab (or brings the open one forward on that tab).
    func showCapturePicker(_ tab: CapturePickerTab = .windows) {
        closeAllWindow()
        let model = CapturePickerModel(tab: tab)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 568),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = capturePickerTitle
        window.identifier = .capturePicker
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 760, height: 460)
        window.contentView = NSHostingView(rootView: CapturePickerView(model: model))
        if let screen = SCContext.getScreenWithMouse() ?? NSScreen.main {
            let frame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: frame.midX - 500, y: frame.midY - 284))
        }
        model.window = window
        // Esc closes the picker, unless it's clearing text typed into the search field.
        // (onExitCommand alone only fires while a control has keyboard focus.)
        let escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window, weak model] event in
            guard event.keyCode == 53, let window, event.window === window else { return event }
            if let editor = window.firstResponder as? NSTextView, !editor.string.isEmpty { return event }
            model?.cancel()
            return nil
        }
        var closeObserver: NSObjectProtocol?
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
            // However it closes (Esc, the close button): back to area selection if it was
            // opened from there. Back and recording disarm this first.
            DispatchQueue.main.async { BackToAreaSelection.dismissed(.mode) }
            if let escMonitor { NSEvent.removeMonitor(escMonitor) }
            if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        }
        DockPolicy.shared.willShowWindow()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        model.reload()
    }
}

// MARK: - Model

final class CapturePickerModel: ObservableObject {
    @Published var tab: CapturePickerTab {
        didSet { search = "" }
    }
    @Published var search = ""
    @Published var windows = [SCWindow]()
    @Published var apps = [SCRunningApplication]()
    @Published var displays = [SCDisplay]()
    @Published var windowImages = [CGWindowID: CGImage]()
    @Published var displayImages = [CGDirectDisplayID: CGImage]()
    @Published var selectedWindows = [CGWindowID]()   // in the order picked
    @Published var selectedApps = [pid_t]()
    @Published var selectedDisplay: CGDirectDisplayID?
    weak var window: NSWindow?

    init(tab: CapturePickerTab) {
        self.tab = tab
    }

    func reload() {
        SCContext.updateAvailableContent {
            DispatchQueue.main.async { self.loadContent() }
        }
    }

    private func loadContent() {
        guard SCContext.availableContent != nil else { return }
        windows = SCContext.getWindows().filter {
            $0.title?.isEmpty == false
            && $0.owningApplication?.bundleIdentifier != Bundle.main.bundleIdentifier
            && $0.owningApplication?.applicationName.isEmpty == false
        }
        apps = SCContext.getApps()
        displays = SCContext.availableContent?.displays ?? []
        if selectedDisplay == nil { selectedDisplay = SCContext.getSCDisplayWithMouse()?.displayID ?? displays.first?.displayID }
        let windows = windows, displays = displays
        Task { @MainActor in
            // Thumbnails refresh each time the picker opens; they don't need to be live.
            for display in displays {
                if let image = await Self.snapshot(SCContentFilter(display: display, excludingWindows: []), size: display.frame.size, maxWidth: 480) {
                    displayImages[display.displayID] = image
                }
            }
            for window in windows {
                if let image = await Self.snapshot(SCContentFilter(desktopIndependentWindow: window), size: window.frame.size, maxWidth: 400) {
                    windowImages[window.windowID] = image
                }
            }
        }
    }

    private static func snapshot(_ filter: SCContentFilter, size: CGSize, maxWidth: CGFloat) async -> CGImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let config = SCStreamConfiguration()
        let scale = min(1, maxWidth / size.width) * 2
        config.width = max(2, Int(size.width * scale))
        config.height = max(2, Int(size.height * scale))
        config.showsCursor = false
        config.capturesAudio = false
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    // MARK: Filtering and selection

    var filteredWindows: [SCWindow] {
        guard !search.isEmpty else { return windows }
        return windows.filter {
            ($0.owningApplication?.applicationName ?? "").localizedCaseInsensitiveContains(search)
            || ($0.title ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    var filteredApps: [SCRunningApplication] {
        guard !search.isEmpty else { return apps }
        return apps.filter { $0.applicationName.localizedCaseInsensitiveContains(search) }
    }

    var filteredDisplays: [SCDisplay] {
        guard !search.isEmpty else { return displays }
        return displays.filter { displayName($0).localizedCaseInsensitiveContains(search) }
    }

    func displayName(_ display: SCDisplay) -> String {
        display.nsScreen?.localizedName ?? String(format: String(localized: "Display %d"), display.displayID)
    }

    func toggle(_ window: SCWindow) {
        if let index = selectedWindows.firstIndex(of: window.windowID) { selectedWindows.remove(at: index) } else { selectedWindows.append(window.windowID) }
    }

    func toggle(_ app: SCRunningApplication) {
        if let index = selectedApps.firstIndex(of: app.processID) { selectedApps.remove(at: index) } else { selectedApps.append(app.processID) }
    }

    var selectionCount: Int {
        switch tab {
        case .windows: return selectedWindows.count
        case .apps: return selectedApps.count
        case .displays: return selectedDisplay == nil ? 0 : 1
        }
    }

    var selectionSummary: String {
        let count = selectionCount
        switch tab {
        case .windows: return count == 1 ? String(localized: "1 window selected") : String(format: String(localized: "%d windows selected"), count)
        case .apps: return count == 1 ? String(localized: "1 app selected") : String(format: String(localized: "%d apps selected"), count)
        case .displays: return count == 0 ? "" : String(localized: "1 display selected")
        }
    }

    /// Background only applies when exactly one window is recorded on its own.
    var backgroundApplies: Bool { tab == .windows && selectedWindows.count == 1 }

    // MARK: Recording

    func record() {
        switch tab {
        case .windows:
            let chosen = selectedWindows.compactMap { id in windows.first(where: { $0.windowID == id }) }
            guard let first = chosen.first, let display = display(containing: first.frame) else { NSSound.beep(); return }
            AppDelegate.shared.beginRecording(.windows(chosen, on: display))
        case .apps:
            let chosen = selectedApps.compactMap { pid in apps.first(where: { $0.processID == pid }) }
            // Recorded on the display holding most of the chosen apps' windows.
            let frames = windows.filter { w in chosen.contains(where: { $0.processID == w.owningApplication?.processID }) }.map(\.frame)
            guard !chosen.isEmpty, let display = displays.max(by: { a, b in
                frames.filter { $0.intersects(a.frame) }.count < frames.filter { $0.intersects(b.frame) }.count
            }) ?? SCContext.getSCDisplayWithMouse() else { NSSound.beep(); return }
            AppDelegate.shared.beginRecording(.apps(chosen, on: display))
        case .displays:
            guard let id = selectedDisplay, let display = displays.first(where: { $0.displayID == id }) else { NSSound.beep(); return }
            AppDelegate.shared.beginRecording(.display(display))
        }
    }

    private func display(containing frame: CGRect) -> SCDisplay? {
        displays.max(by: { $0.frame.intersection(frame).area < $1.frame.intersection(frame).area })
            ?? SCContext.getSCDisplayWithMouse()
    }

    func back() {
        BackToAreaSelection.disarm(.mode)
        window?.close()
        AppDelegate.shared.showAreaSelectorFollowingMouse()
    }

    /// Esc: closes the picker, back to area selection if it was opened from there.
    func cancel() {
        window?.close() // goes back to area selection, if that's where it came from
    }
}

private extension CGRect {
    var area: CGFloat { isNull ? 0 : width * height }
}

// MARK: - Views

struct CapturePickerView: View {
    @ObservedObject var model: CapturePickerModel

    @AppStorage("frameRate")      private var frameRate = 60
    @AppStorage("videoQuality")   private var videoQuality = 1.0
    @AppStorage("videoFormat")    private var videoFormat: VideoFormat = .mp4
    @AppStorage("encoder")        private var encoder: Encoder = .h264
    @AppStorage("withAlpha")      private var withAlpha = false
    @AppStorage("background")     private var background: BackgroundType = .wallpaper
    @AppStorage("recordMic")      private var recordMic = false
    @AppStorage("recordWinSound") private var recordWinSound = true
    @AppStorage("cameraOverlay")  private var cameraOverlay = false
    @AppStorage("countdown")      private var countdown = 0
    @ObservedObject private var options = RecordingOptions.shared

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 4)

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    switch model.tab {
                    case .windows:
                        ForEach(model.filteredWindows, id: \.windowID) { window in
                            card(image: model.windowImages[window.windowID].map { Image(decorative: $0, scale: 2) },
                                 icon: nil,
                                 title: window.owningApplication?.applicationName ?? "",
                                 subtitle: window.title ?? "",
                                 selected: model.selectedWindows.contains(window.windowID)) { model.toggle(window) }
                        }
                    case .apps:
                        ForEach(model.filteredApps, id: \.processID) { app in
                            let count = model.windows.filter { $0.owningApplication?.processID == app.processID }.count
                            card(image: nil,
                                 icon: SCContext.getAppIcon(app),
                                 title: app.applicationName,
                                 subtitle: count == 1 ? String(localized: "1 window") : String(format: String(localized: "%d windows"), count),
                                 selected: model.selectedApps.contains(app.processID)) { model.toggle(app) }
                        }
                    case .displays:
                        ForEach(model.filteredDisplays, id: \.displayID) { display in
                            card(image: model.displayImages[display.displayID].map { Image(decorative: $0, scale: 2) },
                                 icon: nil,
                                 title: model.displayName(display),
                                 subtitle: "\(display.width) × \(display.height)",
                                 selected: model.selectedDisplay == display.displayID) { model.selectedDisplay = display.displayID }
                        }
                    }
                }
                .padding(24)
            }
            bottomBar
        }
        .frame(minWidth: 760, minHeight: 460)
        .onExitCommand { model.cancel() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: model.back) { Image(systemName: "chevron.left") }
                .buttonStyle(GlassCircleButtonStyle(diameter: 32, iconSize: 13))
                .accessibilityLabel(String(localized: "Back"))
                .help(String(localized: "Back to area selection"))
            Text(model.tab.heading)
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            Picker("Capture", selection: $model.tab) {
                ForEach(CapturePickerTab.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            TextField("Search", text: $model.search)
                .textFieldStyle(.roundedBorder)
                .frame(width: 200)
        }
        .padding(.leading, 80) // clear of the traffic lights
        .padding(.trailing, 16)
        .frame(height: 56)
    }

    private func card(image: Image?, icon: NSImage?, title: String, subtitle: String, selected: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14).fill(Color.primary.opacity(0.06))
                        if let image {
                            image.resizable().aspectRatio(contentMode: .fit).padding(6)
                        } else if let icon {
                            Image(nsImage: icon).resizable().frame(width: 64, height: 64)
                        } else {
                            ProgressView().controlSize(.small)
                        }
                    }
                    .frame(height: 136)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).fill(Color.accentColor.opacity(selected ? 0.12 : 0)))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentColor, lineWidth: selected ? 2 : 0))
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(.white, Color.accentColor)
                            .padding(8)
                    }
                }
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                Picker("Frame rate", selection: $frameRate) {
                    if ![120, 60, 30, 24, 15].contains(frameRate) { Text("\(frameRate) fps").tag(frameRate) }
                    ForEach([120, 60, 30, 24, 15], id: \.self) { Text("\($0) fps").tag($0) }
                }
                .labelsHidden().fixedSize()
                Picker("Quality", selection: $videoQuality) {
                    Text("High quality").tag(1.0)
                    Text("Medium quality").tag(0.7)
                    Text("Low quality").tag(0.3)
                }
                .labelsHidden().fixedSize()
                Picker("Format", selection: formatBinding) {
                    Text("MP4 · H.264").tag("mp4-h264")
                    Text("MP4 · HEVC").tag("mp4-h265")
                    Text("MOV · H.264").tag("mov-h264")
                    Text("MOV · HEVC").tag("mov-h265")
                }
                .labelsHidden().fixedSize()
                .disabled(withAlpha)
                .help(withAlpha ? String(localized: "Recording with an alpha channel uses MOV · HEVC") : String(localized: "Format"))
                if model.backgroundApplies {
                    Picker("Background", selection: $background) {
                        Text("Wallpaper").tag(BackgroundType.wallpaper)
                        if withAlpha { Text("Transparent").tag(BackgroundType.clear) }
                        Text("Black").tag(BackgroundType.black)
                        Text("White").tag(BackgroundType.white)
                        Text("Gray").tag(BackgroundType.gray)
                        Text("Yellow").tag(BackgroundType.yellow)
                        Text("Orange").tag(BackgroundType.orange)
                        Text("Green").tag(BackgroundType.green)
                        Text("Blue").tag(BackgroundType.blue)
                        Text("Red").tag(BackgroundType.red)
                        Text("Custom").tag(BackgroundType.custom)
                    }
                    .labelsHidden().fixedSize()
                    .help(String(localized: "Background around the window"))
                }
                Divider().frame(height: 24)
                toggle("mic", "Microphone", $recordMic)
                toggle("speaker.wave.2", "System audio", $recordWinSound)
                if model.tab != .windows || model.selectedWindows.count != 1 {
                    toggle("video", "Camera overlay", $cameraOverlay)
                }
                timerMenu
                Spacer()
                Text(model.selectionSummary)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Button(action: model.record) {
                    HStack(spacing: 7) {
                        Circle().fill(.white).frame(width: 9, height: 9)
                        Text("Record").fontWeight(.semibold)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(Capsule().fill(Color(nsColor: .systemRed)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .disabled(model.selectionCount == 0)
                .opacity(model.selectionCount == 0 ? 0.5 : 1)
                .help(String(localized: "Record (Return)"))
            }
            .padding(.horizontal, 20)
            .frame(height: 64)
        }
    }

    private var formatBinding: Binding<String> {
        Binding(get: { "\(videoFormat.rawValue)-\(encoder.rawValue)" }, set: { value in
            let parts = value.split(separator: "-").map(String.init)
            if let format = VideoFormat(rawValue: parts.first ?? "") { videoFormat = format }
            if let codec = Encoder(rawValue: parts.last ?? "") { encoder = codec }
        })
    }

    private func toggle(_ symbol: String, _ label: LocalizedStringResource, _ isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: { Image(systemName: symbol) }
            .buttonStyle(GlassCircleButtonStyle(diameter: 32, iconSize: 13, isSelected: isOn.wrappedValue))
            .accessibilityLabel(Text(label))
            .accessibilityValue(isOn.wrappedValue ? Text("On") : Text("Off"))
            .help(Text(label))
    }

    private var timerMenu: some View {
        Menu {
            Picker("Countdown", selection: $countdown) {
                Text("No countdown").tag(0)
                if ![0, 3, 5, 10].contains(countdown) { Text("\(countdown) seconds").tag(countdown) }
                Text("3 seconds").tag(3)
                Text("5 seconds").tag(5)
                Text("10 seconds").tag(10)
            }
            .pickerStyle(.inline)
            Picker("Stop after", selection: $options.stopAfter) {
                Text("Don't stop").tag(0)
                ForEach([1, 5, 10, 15, 30, 60], id: \.self) { Text(String(format: String(localized: "%d min"), $0)).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "timer")
                if countdown > 0 { Text("\(countdown)s").monospacedDigit() }
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(String(localized: "Countdown and stop timer"))
    }
}
