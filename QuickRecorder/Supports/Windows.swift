//
//  Windows.swift
//  QuickerRecorder
//
//  Window helpers and the countdown panel, moved out of the old ContentView.swift
//  when the main panel was replaced.
//

import SwiftUI
import AVFoundation
import ScreenCaptureKit

/// Our own windows, by role. Code finds and closes them by this rather than by their
/// titles, which are translated: a title changed by a translation stopped the lookups
/// matching, and closing everything "but" a title was how area selection kept being
/// closed by surprise.
extension NSUserInterfaceItemIdentifier {
    static let areaSelector = Self("QuickerRecorder.areaSelector")
    static let areaOutline = Self("QuickerRecorder.areaOutline")
    static let countdown = Self("QuickerRecorder.countdown")
    static let capturePicker = Self("QuickerRecorder.capturePicker")
    static let displayPicker = Self("QuickerRecorder.displayPicker")
    static let cameraOverlay = Self("QuickerRecorder.cameraOverlay")
    static let deviceOverlay = Self("QuickerRecorder.deviceOverlay")
    static let screenCover = Self("QuickerRecorder.screenCover")
}

extension NSApplication {
    /// The app's windows with any of these roles.
    func windows(_ roles: NSUserInterfaceItemIdentifier...) -> [NSWindow] {
        windows.filter { window in roles.contains { $0 == window.identifier } }
    }

    func closeWindows(_ roles: NSUserInterfaceItemIdentifier...) {
        for window in windows where roles.contains(where: { $0 == window.identifier }) { window.close() }
    }
}

struct CountdownView: View {
    @State var countdownValue: Int = 00
    @State private var timer: Timer?
    var atEnd: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Text("\(countdownValue)")
                .font(.system(size: 60, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .animation(.snappy, value: countdownValue)
            Button("Cancel") {
                timer?.invalidate()
                NSApp.closeWindows(.countdown, .areaOutline)
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .keyboardShortcut(.cancelAction)
        }
        .frame(width: 120, height: 120)
        .glassPanel(cornerRadius: 28)
        .onAppear{
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
                if countdownValue > 1 {
                    countdownValue -= 1
                } else {
                    timer.invalidate()
                    NSApp.closeWindows(.countdown)
                    atEnd()
                }
            }
        }
    }
}


extension AppDelegate {
    /// Opens the area selector: every display is dimmed, and the one under the pointer
    /// gets the toolbar. Clicking another display moves the selection and toolbar there.
    /// Shows straight away; the shareable content it needs to record is fetched
    /// meanwhile (and again on Record if it isn't there yet).
    func showAreaSelectorFollowingMouse() {
        closeAreaSelector()
        BackToAreaSelection.disarm(.mode)
        showAreaSelector()
        SCContext.updateAvailableContent {}
        DeviceMenus.refresh() // so the mic and camera menus open with their lists
    }

    /// Puts an overlay on every display, the one under the pointer active.
    func showAreaSelector() {
        let mouseScreen = SCContext.getScreenWithMouse() ?? NSScreen.main
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp], handler: areaSelectorKeyEvent)
        }
        // Bring the app forward so the overlay gets the keyboard (Esc) and owns the cursor.
        NSApp.activate(ignoringOtherApps: true)
        var active: ScreenshotWindow?
        for screen in NSScreen.screens {
            let overlayWindow = ScreenshotWindow(contentRect: screen.frame)
            overlayWindow.orderFrontRegardless()
            if screen == mouseScreen { active = overlayWindow }
        }
        active?.activate()
        updateCameraPreview()
        if camWindow.isVisible { camWindow.orderFrontRegardless() }
    }

    /// Closes the area selector on every display and removes its key monitor.
    func closeAreaSelector() {
        NSApp.closeWindows(.areaSelector)
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    func createCountdownPanel(screen: SCDisplay, action: @escaping () -> Void) {
        guard let screen = screen.nsScreen else { return }
        let countdown = ud.integer(forKey: "countdown")
        if countdown == 0 {
            action()
        } else {
            let wX = (screen.frame.width - 120) / 2 + screen.frame.minX
            let wY = (screen.frame.height - 120) / 2 + screen.frame.minY
            let frame =  NSRect(x: wX, y: wY, width: 120, height: 120)
            let contentView = NSHostingView(rootView: CountdownView(countdownValue: countdown, atEnd: action))
            contentView.frame = frame
            countdownPanel.contentView = contentView
            countdownPanel.setFrame(frame, display: true)
            countdownPanel.makeKeyAndOrderFront(self)
        }
    }
    
    func createNewWindow(view: some View, title: String, random: Bool = false, only: Bool = true) {
        guard let screen = SCContext.getScreenWithMouse() else { return }
        if only { closeAllWindow() }
        var seed = 0.0
        if random { seed = CGFloat(Int(arc4random_uniform(401)) - 200) }
        let wX = (screen.frame.width - 780) / 2 + seed + screen.frame.minX
        let wY = (screen.frame.height - 555) / 2 + 100 + seed + screen.frame.minY
        let contentView = NSHostingView(rootView: view)
        contentView.frame = NSRect(x: wX, y: wY, width: 780, height: 555)
        let window = NSWindow(contentRect: contentView.frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = title
        window.contentView = contentView
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(self)
        window.orderFrontRegardless()
    }
}

extension View {
    func needScale() -> some View {
        if #available(macOS 14, *) {
            return self.scaleEffect(0.8).padding(.leading, -4)
        } else {
            return self
        }
    }
}


/*#Preview {
    ContentView()
}
*/
