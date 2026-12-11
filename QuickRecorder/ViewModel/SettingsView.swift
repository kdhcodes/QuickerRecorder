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
        case .general: return ["login", "startup", "dock", "menu bar", "folder", "save", "clipboard", "copy", "open", "area", "launcher"]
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
            .safeAreaInset(edge: .bottom) { footer }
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
    }

    /// Keeps the attribution the AGPL asks for visible.
    private var footer: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return Text(.init(String(format: "QuickerRecorder %@ · fork of [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder)".local, version)))
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
    }
}

// MARK: - General

struct GeneralSettings: View {
    @AppStorage("showOnDock")          private var showOnDock = true
    @AppStorage("showMenubar")         private var showMenubar = false
    @AppStorage("openToAreaSelection") private var openToAreaSelection = true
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
                Toggle("Show in Dock", isOn: $showOnDock)
                    .onChange(of: showOnDock) { _, show in
                        NSApp.setActivationPolicy(show ? .regular : .accessory)
                        if !show { NSApp.activate(ignoringOtherApps: true) }
                    }
                Toggle("Show in menu bar", isOn: $showMenubar)
                    .onChange(of: showMenubar) { _, _ in updateStatusBar() }
                if !showOnDock && !showMenubar {
                    Text("With both off, open QuickerRecorder from Spotlight or the Applications folder, or use a shortcut.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section("Opening") {
                Toggle("Start in Screen Area selection when opened", isOn: $openToAreaSelection)
                Text("Esc in area selection shows the launcher, to pick another mode.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("Saving") {
                LabeledContent("Output folder") {
                    HStack {
                        Text(saveDirectory == tempSaveDirectory ? "Temporary folder".local : (saveDirectory ?? "").lastPathComponent)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(saveDirectory ?? "")
                        if saveDirectory != tempSaveDirectory {
                            Button("Use Temporary") { saveDirectory = tempSaveDirectory }
                        }
                        Button("Choose…", action: chooseFolder)
                    }
                }
                Toggle("Copy recording to clipboard when done", isOn: $copyToClipboard)
            }
        }
    }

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
        Form {
            Section {
                BundleSelector()
            } footer: {
                Text("These apps are left out of full screen and area recordings. An app opened after recording starts can't be excluded.")
            }
        }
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
