//
//  RecordingSummary.swift
//  QuickerRecorderCore
//
//  The line describing a recording in the menu bar menu and the HUD, e.g.
//  "Area 1280 × 720 · Mic + System audio".
//

import Foundation

public enum RecordingKind: Sendable {
    case area(width: Int, height: Int)
    /// An area whose size isn't known.
    case areaUnknownSize
    case fullScreen, window, windows, app, audioOnly, device, camera
}

public enum RecordingSummary {
    public static func text(_ kind: RecordingKind, mic: Bool, systemAudio: Bool) -> String {
        let mode: String
        switch kind {
        case .area(let width, let height): mode = "\(localized("Area")) \(width) × \(height)"
        case .areaUnknownSize: mode = localized("Area")
        case .fullScreen: mode = localized("Full screen")
        case .window: mode = localized("Window")
        case .windows: mode = localized("Windows")
        case .app: mode = localized("App")
        case .audioOnly: mode = localized("Audio only")
        case .device: return localized("iPhone/iPad")
        case .camera: mode = localized("Camera")
        }
        // Audio-only always records system audio.
        let system = systemAudio || { if case .audioOnly = kind { return true }; return false }()
        return "\(mode) · \(audioDescription(mic: mic, systemAudio: system))"
    }

    /// "Mic + System audio", "Mic", "System audio" or "No audio".
    public static func audioDescription(mic: Bool, systemAudio: Bool) -> String {
        switch (mic, systemAudio) {
        case (true, true): return localized("Mic + System audio")
        case (true, false): return localized("Mic")
        case (false, true): return localized("System audio")
        case (false, false): return localized("No audio")
        }
    }
}

/// The app's translation of an English string. The strings live in the app's string
/// catalog, so this looks them up in the main bundle; in tests they come back as is.
func localized(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: nil, table: nil)
}
