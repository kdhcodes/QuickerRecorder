//
//  Updates.swift
//  QuickerRecorder
//
//  Sparkle updates. The feed is the appcast.xml attached to the newest GitHub release
//  (SUFeedURL in Info.plist); the release workflow writes and signs it. Sparkle
//  checks once a day and shows its usual "a new version is available" window.
//
//  Debug builds don't start the updater: a build from Xcode would otherwise be offered
//  the latest release as an update.
//

import SwiftUI
import Sparkle

final class Updates: ObservableObject {
    static let shared = Updates()

    private let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    @Published private(set) var canCheck = false
    private var observation: NSKeyValueObservation?

    /// Whether this build updates itself at all.
    var isEnabled: Bool {
        #if DEBUG
        return false
        #else
        return true
        #endif
    }

    var automaticallyChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set {
            controller.updater.automaticallyChecksForUpdates = newValue
            objectWillChange.send()
        }
    }

    func start() {
        guard isEnabled else { return }
        controller.startUpdater()
        observation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
            DispatchQueue.main.async { self?.canCheck = updater.canCheckForUpdates }
        }
    }

    func checkForUpdates() {
        guard isEnabled else { return }
        // Sparkle's window needs the app in front, e.g. after a menu bar click.
        DockPolicy.shared.willShowWindow()
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }
}

/// Settings › General › Updates.
struct UpdateSettings: View {
    @ObservedObject private var updates = Updates.shared

    var body: some View {
        Section("Updates") {
            if updates.isEnabled {
                Toggle("Check for updates automatically", isOn: Binding(
                    get: { updates.automaticallyChecks },
                    set: { updates.automaticallyChecks = $0 }))
            }
            LabeledContent("Version") {
                HStack {
                    Text(Bundle.main.versionDescription)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    if updates.isEnabled {
                        Button("Check Now") { updates.checkForUpdates() }
                            .disabled(!updates.canCheck)
                    }
                }
            }
        }
    }
}

extension Bundle {
    /// "2.0.0 (57)": the version and the build number Sparkle compares.
    var versionDescription: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(build))"
    }
}
