//
//  BeginRecording.swift
//  QuickerRecorder
//
//  The one way a recording starts. The area selector, the toolbar's modes, the picker,
//  the window highlighter, the display picker, the start shortcuts and AppleScript all
//  call `beginRecording`, so the toolbar's choices (countdown, Stop after) apply to
//  every kind of recording, not just the one that happened to handle them.
//

import SwiftUI
import ScreenCaptureKit
import AVFoundation

/// What to record.
enum RecordingTarget {
    /// Part of a display, in that display's coordinates (bottom-left origin).
    case area(NSRect, on: SCDisplay)
    case display(SCDisplay)
    /// One window records just that window; several record them together on `display`.
    case windows([SCWindow], on: SCDisplay)
    case apps([SCRunningApplication], on: SCDisplay)
    /// System audio (and the mic, if it's on), no picture.
    case audio
    /// A connected iPhone or iPad's screen.
    case device(AVCaptureDevice, mute: Bool, preset: AVCaptureSession.Preset)

    var display: SCDisplay? {
        switch self {
        case .area(_, let display), .display(let display), .windows(_, let display), .apps(_, let display):
            return display
        case .audio, .device:
            return SCContext.getSCDisplayWithMouse()
        }
    }
}

/// Choices made on the area toolbar or the picker for the next recording. The countdown
/// is a saved setting (`countdown` in UserDefaults); Stop after isn't.
final class RecordingOptions: ObservableObject {
    static let shared = RecordingOptions()
    /// "Stop after", in minutes (0 = don't). Applies to the next recording, whichever
    /// way it starts, and is then cleared, so it doesn't silently cut short a later one.
    @Published var stopAfter = 0
}

extension AppDelegate {
    /// Starts a recording: closes whatever was getting it ready, outlines an area,
    /// counts down (unless `countdown` is false, as for the start shortcuts and
    /// AppleScript), applies Stop after, then records.
    func beginRecording(_ target: RecordingTarget, countdown: Bool = true) {
        guard SCContext.streamType == nil, let display = target.display else { NSSound.beep(); return }
        BackToAreaSelection.disarm(.mode)
        closeAllWindow()
        if case .area(let area, _) = target {
            SCContext.screenArea = area
            showAreaOutline(area, on: display)
        }
        let stopAfter = RecordingOptions.shared.stopAfter
        RecordingOptions.shared.stopAfter = 0
        let record = { [self] in
            SCContext.autoStop = stopAfter
            switch target {
            case .area:
                prepRecord(type: "area", screens: display, windows: nil, applications: nil)
            case .display:
                prepRecord(type: "display", screens: display, windows: nil, applications: nil)
            case .windows(let windows, _):
                prepRecord(type: windows.count < 2 ? "window" : "windows", screens: display, windows: windows, applications: nil)
            case .apps(let apps, _):
                prepRecord(type: "application", screens: display, windows: nil, applications: apps)
            case .audio:
                prepRecord(type: "audio", screens: display, windows: nil, applications: nil)
            case .device(let device, let mute, let preset):
                // The camera preview shares SCContext.captureSession with this.
                closeCameraOverlay()
                DispatchQueue.global().async {
                    AVOutputClass.shared.startRecording(with: device, mute: mute, preset: preset)
                }
            }
        }
        if countdown { createCountdownPanel(screen: display, action: record) } else { record() }
    }

    /// The dashed outline around the area being recorded. Stopping closes it.
    private func showAreaOutline(_ area: NSRect, on display: SCDisplay) {
        guard let screen = display.nsScreen else { return }
        let frame = NSRect(x: Int(area.origin.x + screen.frame.minX - 4),
                           y: Int(area.origin.y + screen.frame.minY - 4),
                           width: Int(area.width + 8), height: Int(area.height + 8))
        let dash = NSWindow(contentRect: frame, styleMask: [.fullSizeContentView], backing: .buffered, defer: false)
        dash.hasShadow = false
        dash.level = .screenSaver
        dash.ignoresMouseEvents = true
        dash.isReleasedWhenClosed = false
        dash.title = "Area Overlayer".local
        dash.identifier = .areaOutline
        dash.backgroundColor = .clear
        dash.contentView = NSHostingView(rootView: DashWindow())
        dash.orderFront(nil)
    }
}

/// Dashed frame shown around the area while it records.
struct DashWindow: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(style: StrokeStyle(lineWidth: 2, dash: [5]))
                        .padding(2)
                        .foregroundColor(.blue.opacity(0.5))
                )
        }
    }
}
