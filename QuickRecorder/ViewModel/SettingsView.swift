//
//  SettingsView.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/19.
//  Rebuilt for QuickerRecorder (docs/design-handoff, screen 06): a sidebar with
//  coloured icons and grouped forms. Every setting keeps its upstream key, so existing
//  preferences carry over.
//

import SwiftUI
import AVFoundation
import ServiceManagement
import KeyboardShortcuts
import MatrixColorSelector

enum SettingsSection: String, CaseIterable, Identifiable {
    case general, recording, video, audio, shortcuts, excluded

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General".local
        case .recording: return "Recording".local
        case .video: return "Video & Output".local
        case .audio: return "Audio".local
        case .shortcuts: return "Shortcuts".local
        case .excluded: return "Excluded Apps".local
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .recording: return "record.circle"
        case .video: return "play.rectangle.fill"
        case .audio: return "waveform"
        case .shortcuts: return "keyboard"
        case .excluded: return "nosign"
        }
    }

    var color: Color {
        switch self {
        case .general: return .gray
        case .recording: return .red
        case .video: return .blue
        case .audio: return .pink
        case .shortcuts: return .purple
        case .excluded: return .orange
        }
    }

    /// Words the sidebar search matches, besides the title.
    var keywords: [String] {
        switch self {
        case .general: return ["login", "startup", "dock", "menu bar", "folder", "save", "clipboard", "copy"]
        case .recording: return ["frame rate", "fps", "resolution", "retina", "mouse", "pointer", "cursor", "highlight", "desktop", "icons", "trim", "awake", "sleep", "countdown", "controls", "hud", "menu bar", "control center", "presenter", "exclude", "microphone", "mic"]
        case .video: return ["format", "mp4", "mov", "encoder", "h.264", "hevc", "h.265", "quality", "hdr", "alpha", "transparent", "background", "colour", "color"]
        case .audio: return ["format", "mp3", "aac", "alac", "flac", "opus", "quality", "echo", "aec", "ducking"]
        case .shortcuts: return ["hotkey", "keyboard", "shortcut", "stop", "pause", "frame", "magnifier"]
        case .excluded: return ["blocklist", "exclude", "hide", "apps"]
        }
    }
}

struct SettingsView: View {
    @State private var selection: SettingsSection? = .general
    @State private var search = ""

    private var sections: [SettingsSection] {
        guard !search.isEmpty else { return SettingsSection.allCases }
        return SettingsSection.allCases.filter { section in
            section.title.localizedCaseInsensitiveContains(search)
            || section.keywords.contains(where: { $0.localizedCaseInsensitiveContains(search) })
        }
    }

    var body: some View {
        NavigationSplitView {
            List(sections, selection: $selection) { section in
                Label {
                    Text(section.title)
                } icon: {
                    Image(systemName: section.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(RoundedRectangle(cornerRadius: 6).fill(section.color.gradient))
                }
                .tag(section)
            }
            .searchable(text: $search, placement: .sidebar)
            .navigationSplitViewColumnWidth(230)
            .onChange(of: search) { _, _ in
                if let selection, !sections.contains(selection) { self.selection = sections.first }
            }
        } detail: {
            Group {
                switch selection ?? .general {
                case .general: GeneralSettings()
                case .recording: RecordingSettings()
                case .video: VideoSettings()
                case .audio: AudioSettings()
                case .shortcuts: ShortcutSettings()
                case .excluded: ExcludedAppsSettings()
                }
            }
            .formStyle(.grouped)
            .navigationTitle((selection ?? .general).title)
        }
        .frame(minWidth: 760, minHeight: 520)
        .background(SettingsWindowHook())
    }
}

/// Esc closes the Settings window (and goes back to the launcher if it was opened from
/// there), unless a text field, the search field or a shortcut recorder is being
/// edited (the field editor is first responder then), where Esc keeps its usual
/// meaning. A shortcut recorder that's recording consumes Esc itself.
private struct SettingsWindowHook: NSViewRepresentable {
    final class HookView: NSView {
        private var monitor: Any?
        private var closeObserver: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard let window else { return }
            // First time Settings opens: it's not on screen yet, and may be restored to
            // where it last was. Keep it invisible until it's been moved to the
            // pointer's display, so it doesn't flash up on the other one.
            if !window.isVisible {
                window.alphaValue = 0
                DispatchQueue.main.async {
                    AppDelegate.shared.moveToPointerScreen(window)
                    window.alphaValue = 1
                }
            }
            // However Settings closes, the next opening decides where Esc goes.
            if closeObserver == nil {
                closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
                    DispatchQueue.main.async { settingsReturnsToLauncher = false }
                }
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let window = self?.window, event.window === window,
                      event.keyCode == 53, // Esc
                      event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .function, .numericPad]).isEmpty,
                      window.attachedSheet == nil,
                      !(window.firstResponder is NSText),
                      !(window.firstResponder is KeyboardShortcuts.RecorderCocoa)
                else { return event }
                let backToLauncher = settingsReturnsToLauncher
                window.performClose(nil)
                // Opened from the launcher: like Esc everywhere else, go back to it.
                if backToLauncher && SCContext.streamType == nil { AppDelegate.shared.showLauncher() }
                return nil
            }
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
            if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        }
    }

    func makeNSView(context: Context) -> HookView { HookView() }
    func updateNSView(_ nsView: HookView, context: Context) {}
}

// MARK: - General

struct GeneralSettings: View {
    @AppStorage("showOnDock")          private var showOnDock = true
    @AppStorage("showMenubar")         private var showMenubar = false
    @AppStorage("copyToClipboard")     private var copyToClipboard = true
    @AppStorage("saveDirectory")       private var saveDirectory: String?

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            print("Failed to \(enabled ? "enable" : "disable") launch at login: \(error.localizedDescription)")
                        }
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Keep in Dock when idle", isOn: $showOnDock)
                        .onChange(of: showOnDock) { _, _ in DockPolicy.shared.update() }
                    Text("QuickerRecorder always shows in the Dock and app switcher while one of its windows is open.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Toggle("Show in menu bar", isOn: $showMenubar)
                    .onChange(of: showMenubar) { _, _ in updateStatusBar() }
                if !showOnDock && !showMenubar {
                    Text("With both off, open QuickerRecorder from Spotlight or the Applications folder, or use a shortcut.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section("Saving") {
                LabeledContent("Output folder") {
                    HStack {
                        Text(usesTempFolder ? "Temporary folder".local : (saveDirectory ?? "").lastPathComponent)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(saveDirectory ?? "")
                        if !usesTempFolder {
                            Button {
                                saveDirectory = tempSaveDirectory
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.borderless)
                            .help("Use the temporary folder")
                            .accessibilityLabel("Use the temporary folder")
                        }
                        Button("Choose…", action: chooseFolder)
                    }
                }
                Toggle("Copy recording to clipboard when done", isOn: $copyToClipboard)
            }
        }
        .safeAreaInset(edge: .bottom) {
            // The About panel carries the AGPL notices; this reaches it when the app has
            // no Dock icon (and so no menu bar of its own).
            Button(String(format: "About %@".local, Bundle.main.appName), action: showAboutPanel)
                .buttonStyle(.borderless)
                .controlSize(.small)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
        }
    }

    private var usesTempFolder: Bool { (saveDirectory ?? tempSaveDirectory) == tempSaveDirectory }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let path = panel.url?.path { saveDirectory = path }
    }
}

// MARK: - Recording

struct RecordingSettings: View {
    @AppStorage("frameRate")        private var frameRate = 60
    @AppStorage("highRes")          private var highRes = 2
    @AppStorage("showMouse")        private var showMouse = true
    @AppStorage("highlightMouse")   private var highlightMouse = false
    @AppStorage("hideDesktopFiles") private var hideDesktopFiles = false
    @AppStorage("remuxAudio")       private var remuxAudio = true
    @AppStorage("micDevice")        private var micDevice = "default"
    @AppStorage("trimAfterRecord")  private var trimAfterRecord = true
    @AppStorage("preventSleep")     private var preventSleep = true
    @AppStorage("countdown")        private var countdown = 0
    @AppStorage("showRecordingHUD") private var showRecordingHUD = false
    @AppStorage("includeMenuBar")   private var includeMenuBar = true
    @AppStorage("hideCCenter")      private var hideCCenter = false
    @AppStorage("hideSelf")         private var hideSelf = true
    @AppStorage("poSafeDelay")      private var poSafeDelay = 1

    @State private var mics = SCContext.getMicrophone()
    private let frameRates = [240, 144, 120, 90, 60, 30, 24, 15, 10]

    var body: some View {
        Form {
            Section("Capture") {
                Picker("Frame rate", selection: $frameRate) {
                    if !frameRates.contains(frameRate) { Text("\(frameRate) fps").tag(frameRate) }
                    ForEach(frameRates, id: \.self) { Text("\($0) fps").tag($0) }
                }
                Picker("Resolution", selection: $highRes) {
                    Text("Native (Retina)").tag(2)
                    Text("Standard (1×)").tag(1)
                }
                Toggle("Show mouse pointer", isOn: $showMouse)
                Toggle("Highlight cursor", isOn: $highlightMouse)
                    .help("A yellow circle follows the pointer and brightens on click. Not shown when recording a single window.")
                Toggle("Hide desktop icons while recording", isOn: $hideDesktopFiles)
            }
            Section("Audio") {
                Toggle("Record microphone to main track", isOn: $remuxAudio)
                    .help("Off: the microphone is kept as its own track (shown separately in the trim window).")
                Picker("Microphone", selection: $micDevice) {
                    Text(String(format: "System default (%@)".local,
                                AVCaptureDevice.default(for: .audio)?.localizedName ?? "none".local)).tag("default")
                    ForEach(mics, id: \.uniqueID) { Text($0.localizedName).tag($0.localizedName) }
                }
            }
            Section("After recording") {
                Toggle("Open trim window after recording", isOn: $trimAfterRecord)
                Toggle("Keep Mac awake while recording", isOn: $preventSleep)
                Picker("Countdown before recording", selection: $countdown) {
                    Text("Off").tag(0)
                    if ![0, 3, 5, 10].contains(countdown) { Text("\(countdown) seconds").tag(countdown) }
                    Text("3 seconds").tag(3)
                    Text("5 seconds").tag(5)
                    Text("10 seconds").tag(10)
                }
            }
            Section("While recording") {
                Toggle("Show recording controls on screen", isOn: $showRecordingHUD)
                    .help("A small timer with pause and stop at the bottom of the screen. It always appears when the menu bar item is hidden, e.g. behind the notch.")
                Toggle("Include the menu bar in recordings", isOn: $includeMenuBar)
                Toggle("Hide Control Center icons", isOn: $hideCCenter)
                    .help("Hides the clock, Wi-Fi, Bluetooth, volume and other system icons in the menu bar.")
                Toggle("Exclude QuickerRecorder's own windows", isOn: $hideSelf)
                Stepper(value: $poSafeDelay, in: 0...99) {
                    LabeledContent("Presenter Overlay delay", value: String(format: "%d s".local, poSafeDelay))
                }
                .help("If turning on Presenter Overlay makes recording fail, increase this.")
            }
        }
    }
}

// MARK: - Video & Output

struct VideoSettings: View {
    @AppStorage("videoFormat")  private var videoFormat: VideoFormat = .mp4
    @AppStorage("encoder")      private var encoder: Encoder = .h264
    @AppStorage("videoQuality") private var videoQuality = 1.0
    @AppStorage("recordHDR")    private var recordHDR = false
    @AppStorage("withAlpha")    private var withAlpha = false
    @AppStorage("background")   private var background: BackgroundType = .wallpaper

    @State private var userColor = ud.color(forKey: "userColor") ?? .black

    var body: some View {
        Form {
            Section("Video") {
                Picker("Format", selection: $videoFormat) {
                    Text("MP4").tag(VideoFormat.mp4)
                    Text("MOV").tag(VideoFormat.mov)
                }
                .disabled(withAlpha)
                Picker("Encoder", selection: $encoder) {
                    Text("H.264").tag(Encoder.h264)
                    Text("HEVC (H.265)").tag(Encoder.h265)
                }
                .disabled(withAlpha)
                .help("H.264 plays everywhere; HEVC gives smaller files.")
                Picker("Quality", selection: $videoQuality) {
                    Text("High").tag(1.0)
                    Text("Medium").tag(0.7)
                    Text("Low").tag(0.3)
                }
                Toggle("Record HDR", isOn: $recordHDR)
                Toggle("Record with alpha channel", isOn: $withAlpha)
                    .help("For transparent window recordings. Uses MOV and HEVC.")
                    .onChange(of: withAlpha) { _, alpha in
                        if alpha {
                            encoder = .h265
                            videoFormat = .mov
                        } else if background == .clear {
                            background = .wallpaper
                        }
                    }
            }
            Section("Window recordings") {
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
                LabeledContent("Custom background colour") {
                    MatrixColorSelector("", selection: $userColor)
                        .onChange(of: userColor) { _, color in ud.setColor(color, forKey: "userColor") }
                }
            }
        }
    }
}

// MARK: - Audio

struct AudioSettings: View {
    @AppStorage("audioFormat")  private var audioFormat: AudioFormat = .aac
    @AppStorage("audioQuality") private var audioQuality: AudioQuality = .high
    @AppStorage("enableAEC")    private var enableAEC = false
    @AppStorage("AECLevel")     private var AECLevel = "mid"

    private var lossless: Bool { audioFormat == .alac || audioFormat == .flac }

    var body: some View {
        Form {
            Section {
                Picker("Format", selection: $audioFormat) {
                    Text("MP3").tag(AudioFormat.mp3)
                    Text("AAC").tag(AudioFormat.aac)
                    Text("ALAC (lossless)").tag(AudioFormat.alac)
                    Text("FLAC (lossless)").tag(AudioFormat.flac)
                    Text("Opus").tag(AudioFormat.opus)
                }
                Picker("Quality", selection: $audioQuality) {
                    if lossless { Text("Lossless").tag(audioQuality) }
                    Text("Normal · 128 kbps").tag(AudioQuality.normal)
                    Text("Good · 192 kbps").tag(AudioQuality.good)
                    Text("High · 256 kbps").tag(AudioQuality.high)
                    Text("Extreme · 320 kbps").tag(AudioQuality.extreme)
                }
                .disabled(lossless)
            } header: {
                Text("Audio files")
            } footer: {
                Text("Used for audio-only recordings and for the audio in videos.")
            }
            Section("Microphone") {
                Toggle("Echo cancellation", isOn: $enableAEC)
                    .help("Reduces speaker sound picked up by the microphone. Works with the system default microphone.")
                Picker("Ducking level", selection: $AECLevel) {
                    Text("Minimum").tag("min")
                    Text("Medium").tag("mid")
                    Text("Maximum").tag("max")
                }
                .disabled(!enableAEC)
            }
        }
    }
}

// MARK: - Shortcuts

struct ShortcutSettings: View {
    var body: some View {
        Form {
            Section {
                shortcut("Show launcher", .showPanel)
                shortcut("Select area to record", .startWithArea)
                shortcut("Record current screen", .startWithScreen)
                shortcut("Record frontmost window", .startWithWindow)
                shortcut("Record system audio", .startWithAudio)
            } header: {
                Text("Start")
            }
            Section("While recording") {
                shortcut("Stop recording", .stop)
                shortcut("Pause / resume", .pauseResume)
                shortcut("Save current frame", .saveFrame)
                shortcut("Screen magnifier", .screenMagnifier)
            }
        }
    }

    private func shortcut(_ title: String, _ name: KeyboardShortcuts.Name) -> some View {
        LabeledContent(title.local) { KeyboardShortcuts.Recorder("", name: name) }
    }
}

// MARK: - Excluded Apps

struct ExcludedAppsSettings: View {
    var body: some View {
        BundleSelector() // see AppBlockSelector.swift
    }
}

// MARK: - About

/// The standard About panel, with the notices AGPL-3.0 §5(d) asks an interactive UI to
/// show: that this is a modified QuickRecorder, its licence, and that there's no warranty.
func showAboutPanel() {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let base: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
        .foregroundColor: NSColor.labelColor,
        .paragraphStyle: paragraph,
    ]
    func link(_ text: String, _ url: String) -> NSAttributedString {
        var attributes = base
        attributes[.link] = URL(string: url)
        return NSAttributedString(string: text, attributes: attributes)
    }
    func plain(_ text: String) -> NSAttributedString { NSAttributedString(string: text, attributes: base) }

    let credits = NSMutableAttributedString()
    credits.append(plain("QuickerRecorder is a modified version of ".local))
    credits.append(link("QuickRecorder", "https://github.com/lihaoyun6/QuickRecorder"))
    credits.append(plain(" by lihaoyun6.\n\n".local))
    credits.append(plain("It is free software, licensed under the ".local))
    credits.append(link("GNU Affero General Public License v3.0".local, "https://www.gnu.org/licenses/agpl-3.0.html"))
    credits.append(plain(". It comes with ABSOLUTELY NO WARRANTY, to the extent permitted by law.".local))

    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(options: [
        .applicationName: Bundle.main.appName,
        .credits: credits,
        // Replaces the inherited "All rights reserved" (Info.plist), which contradicts the licence.
        NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "Copyright © 2024 lihaoyun6 and contributors".local,
    ])
}

// MARK: - Dock and app switcher

/// Without "Keep in Dock when idle" the app is an accessory (no Dock icon, not in ⌘-Tab).
/// While one of its ordinary windows is open (Settings, a trim window, the capture
/// picker, a player) it's a regular app, so it can be found in the Dock and app switcher;
/// it goes back to accessory when the last one closes. Panels and overlays (launcher,
/// area selector, highlight covers, camera, countdown, recording controls) don't count.
/// Driven by window notifications, so individual windows don't need to know about it.
final class DockPolicy {
    static let shared = DockPolicy()
    private var observers = [NSObjectProtocol]()
    private var updateScheduled = false

    func start() {
        guard observers.isEmpty else { return }
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification,
            NSWindow.didResignKeyNotification, NSWindow.willCloseNotification,
            // Visibility changes, including windows ordered out without closing (Settings).
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
        ]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.scheduleUpdate()
            })
        }
    }

    /// Updates on the next turn of the run loop: a window posts willClose (and resigns key)
    /// while it's still visible.
    private func scheduleUpdate() {
        guard !updateScheduled else { return }
        updateScheduled = true
        DispatchQueue.main.async { [self] in
            updateScheduled = false
            update()
        }
    }

    func update() {
        let regular = ud.bool(forKey: "showOnDock") || NSApp.windows.contains(where: Self.counts)
        let policy: NSApplication.ActivationPolicy = regular ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        let wasActive = NSApp.isActive
        NSApp.setActivationPolicy(policy)
        // Becoming an accessory can deactivate the app. Stay active only if a panel that
        // takes the keyboard is still up (e.g. the area selector after the picker closed);
        // with nothing left, let focus go back to the previous app.
        if policy == .accessory, wasActive,
           NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeKey }) {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private static func counts(_ window: NSWindow) -> Bool {
        !(window is NSPanel)
            && window.styleMask.contains(.titled)
            && (window.isVisible || window.isMiniaturized)
    }
}

// MARK: - Helpers

extension UserDefaults {
    func setColor(_ color: Color?, forKey key: String) {
        guard let color = color else {
            removeObject(forKey: key)
            return
        }
        do {
            let data = try NSKeyedArchiver.archivedData(withRootObject: NSColor(color), requiringSecureCoding: false)
            set(data, forKey: key)
        } catch {
            print("Error archiving color:", error)
        }
    }

    func color(forKey key: String) -> Color? {
        guard let data = data(forKey: key),
              let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) else {
            return nil
        }
        return Color(nsColor)
    }

    func cgColor(forKey key: String) -> CGColor? {
        guard let data = data(forKey: key),
              let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) else {
            return nil
        }
        return nsColor.cgColor
    }
}

extension KeyboardShortcuts.Name {
    static let startWithAudio = Self("startWithAudio")
    static let startWithScreen = Self("startWithScreen")
    static let startWithWindow = Self("startWithWindow")
    static let startWithArea = Self("startWithArea")
    static let screenMagnifier = Self("screenMagnifier")
    static let saveFrame = Self("saveFrame")
    static let pauseResume = Self("pauseResume")
    static let stop = Self("stop")
    static let showPanel = Self("showPanel")
}

extension AppDelegate {
    @objc func setLoginItem(_ sender: NSMenuItem) {
        sender.state = sender.state == .on ? .off : .on
        do {
            if sender.state == .on { try SMAppService.mainApp.register() }
            if sender.state == .off { try SMAppService.mainApp.unregister() }
        } catch {
            print("Failed to \(sender.state == .on ? "enable" : "disable") launch at login: \(error.localizedDescription)")
        }
    }
}
