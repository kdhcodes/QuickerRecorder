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

    /// The display recorded on. None for an iPhone or iPad, which doesn't need one (or
    /// Screen Recording access).
    var display: SCDisplay? {
        switch self {
        case .area(_, let display), .display(let display), .windows(_, let display), .apps(_, let display):
            return display
        case .audio:
            return SCContext.getSCDisplayWithMouse()
        case .device:
            return nil
        }
    }
}

/// Choices made on the area toolbar or the picker for the next recording. The countdown
/// is a saved setting (`countdown` in UserDefaults); Stop after isn't.
final class RecordingOptions: ObservableObject {
    static let shared = RecordingOptions()
    /// "Stop after", in minutes (0 = don't). Applies to the recording started from the
    /// toolbar or the picker, and is cleared then and whenever area selection opens
    /// afresh, so a choice left behind by cancelling can't cut short a later recording.
    /// The start shortcuts and AppleScript don't use it.
    @Published var stopAfter = 0
}

extension AppDelegate {
    /// Starts a recording: closes whatever was getting it ready, outlines an area,
    /// counts down (unless `countdown` is false, as for the start shortcuts and
    /// AppleScript), applies Stop after (unless `useStopAfter` is false), then records.
    func beginRecording(_ target: RecordingTarget, countdown: Bool = true, useStopAfter: Bool = true) {
        guard SCContext.streamType == nil else { NSSound.beep(); return }
        let display = target.display
        if case .device = target {} else if display == nil { NSSound.beep(); return }
        // Nothing goes back to area selection now, including Settings, which
        // closeAllWindow closes.
        BackToAreaSelection.disarm(.mode)
        BackToAreaSelection.disarm(.settings)
        closeAllWindow()
        if case .area(let area, let areaDisplay) = target {
            SCContext.screenArea = area
            showAreaOutline(area, on: areaDisplay)
        }
        let stopAfter = useStopAfter ? RecordingOptions.shared.stopAfter : 0
        if useStopAfter { RecordingOptions.shared.stopAfter = 0 }
        let record = { [self] in
            // Another recording started during the countdown (a start shortcut, say).
            guard SCContext.streamType == nil else { return }
            SCContext.autoStop = stopAfter
            switch target {
            case .area(_, let display):
                prepRecord(type: "area", screens: display, windows: nil, applications: nil)
            case .display(let display):
                prepRecord(type: "display", screens: display, windows: nil, applications: nil)
            case .windows(let windows, let display):
                prepRecord(type: windows.count < 2 ? "window" : "windows", screens: display, windows: windows, applications: nil)
            case .apps(let apps, let display):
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
        if countdown, let screen = display?.nsScreen ?? SCContext.getScreenWithMouse() {
            createCountdownPanel(on: screen, action: record)
        } else {
            record()
        }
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
        dash.title = String(localized: "Area Overlayer")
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
