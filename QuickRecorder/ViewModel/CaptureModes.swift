//
//  CaptureModes.swift
//  QuickerRecorder
//
//  The modes started from the area selector's toolbar (Window, Full screen, and the
//  More menu's App, Audio only and Choose from a list), the camera preview while
//  getting ready, and the display picker. Area selection is the app's home: opening
//  the app shows it, and cancelling a mode started from it comes back to it.
//

import SwiftUI
import AVFoundation

/// A mode started from the area selector instead of recording an area.
/// iPhone/iPad isn't here: its device list is a popover on the toolbar.
enum CaptureMode {
    case window, display, app, audio, list
}

/// Area selection is the app's home: a mode or Settings opened from its toolbar comes
/// back to it when cancelled or closed. This remembers which of them was opened from
/// there, in place of a flag for each that had to be set and cleared all over.
enum BackToAreaSelection {
    enum From { case mode, settings }
    private static var armed = Set<From>()

    /// `from` was opened from area selection's toolbar.
    static func arm(_ from: From) { armed.insert(from) }

    /// `from` ended in a way that doesn't go back: a recording started, or area
    /// selection was opened again some other way.
    static func disarm(_ from: From) { armed.remove(from) }

    /// `from` was cancelled or closed: back to area selection if it came from there
    /// (and nothing is recording).
    static func dismissed(_ from: From) {
        guard armed.remove(from) != nil, SCContext.streamType == nil else { return }
        AppDelegate.shared.showAreaSelectorFollowingMouse()
    }
}

extension AppDelegate {
    /// Leaves area selection for another mode. Cancelling that mode (Esc, Cancel)
    /// comes back to area selection.
    func start(_ mode: CaptureMode) {
        closeAreaSelector()
        switch mode {
        case .window:
            // Hover highlights a window, click records just that window (ScreenCaptureKit
            // records its own content, so whatever overlaps it never shows).
            SCContext.updateAvailableContent {
                DispatchQueue.main.async {
                    WindowHighlighter.shared.registerMouseMonitor(mode: 1)
                    BackToAreaSelection.arm(.mode)
                }
            }
        case .display:
            SCContext.updateAvailableContent {
                DispatchQueue.main.async {
                    // With more than one display, click the one to record.
                    if NSScreen.screens.count > 1 {
                        DisplayPicker.shared.start()
                        BackToAreaSelection.arm(.mode)
                        return
                    }
                    guard let display = SCContext.getSCDisplayWithMouse() else { return }
                    self.beginRecording(.display(display))
                }
            }
        case .app:
            showCapturePicker(.apps)
            BackToAreaSelection.arm(.mode)
        case .list:
            showCapturePicker(.windows)
            BackToAreaSelection.arm(.mode)
        case .audio:
            beginRecording(.audio)
        }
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

    /// The camera preview while getting ready to record: open while the area selector,
    /// a picker or the countdown is showing and "Camera overlay" is on, so the camera
    /// can be checked and dragged into place first. Recording keeps it open.
    func updateCameraPreview() {
        guard SCContext.streamType == nil else { return } // recording: the menu controls it
        if ud.bool(forKey: "cameraOverlay") && isPreparing {
            if SCContext.recordCam.isEmpty { openChosenCamera() }
        } else if !SCContext.recordCam.isEmpty {
            // Going from one step to the next (area selector → display picker) briefly has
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
        let preparingTitles = [areaSelectorTitle, capturePickerTitle, displayPickerTitle, "Countdown Panel".local]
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

    /// Starts the chosen camera, or the first one.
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
        AppDelegate.shared.beginRecording(.display(display))
    }

    func cancel() {
        stop()
        BackToAreaSelection.dismissed(.mode)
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
