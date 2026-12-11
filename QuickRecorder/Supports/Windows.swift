//
//  Windows.swift
//  QuickerRecorder
//
//  Window helpers and the countdown panel, moved out of the old ContentView.swift
//  when the main panel was replaced by the launcher.
//

import SwiftUI
import AVFoundation
import ScreenCaptureKit

struct CountdownView: View {
    @State var countdownValue: Int = 00
    @State private var timer: Timer?
    var atEnd: () -> Void

    var body: some View {
        ZStack {
            Color.mypurple.environment(\.colorScheme, .dark)
            Text("\(countdownValue)")
                .font(.system(size: 72))
                .foregroundColor(.white)
                .offset(y: -10)
            Button(action: {
                timer?.invalidate()
                for w in NSApp.windows.filter({
                    $0.title == "Countdown Panel".local ||
                    $0.title == "Area Overlayer".local
                }) { w.close() }
            }, label: {
                ZStack {
                    Color.white.opacity(0.2)
                    Text("Cancel").foregroundColor(.white)
                }.frame(width: 120, height: 24)
            })
            .buttonStyle(.plain)
            .padding(.top, 96)
        }
        .frame(width: 120, height: 120)
        .cornerRadius(10)
        .onAppear{
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
                if countdownValue > 1 {
                    countdownValue -= 1
                } else {
                    timer.invalidate()
                    if let w = NSApp.windows.first(where: { $0.title == "Countdown Panel".local }) { w.close() }
                    atEnd()
                }
            }
        }
    }
}


extension AppDelegate {
    /// Shows the area selector on the display under the pointer, and moves it to another
    /// display when you click there. Upstream also moved it on mouse-over, which made it
    /// jump between displays just from moving the pointer.
    func showAreaSelectorFollowingMouse() {
        closeAreaSelector()
        escapeAreaSelectorToLauncher = false
        ScreenshotOverlayView.sessionAreas.removeAll()
        showAreaSelector()
        var currentDisplay = SCContext.getSCDisplayWithMouse()
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown, .otherMouseDown]) { _ in
            let display = SCContext.getSCDisplayWithMouse()
            guard display != currentDisplay else { return }
            currentDisplay = display
            // Only the overlay moves; the monitors stay for the new display.
            for w in NSApp.windows where w.title == areaSelectorTitle { w.close() }
            self.showAreaSelector()
        }
    }

    /// Opens the area selector overlay (with its toolbar) on the display under the pointer.
    func showAreaSelector() {
        guard let scDisplay = SCContext.getSCDisplayWithMouse(), let screen = scDisplay.nsScreen else { return }
        let overlayWindow = ScreenshotWindow(contentRect: screen.frame)
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp], handler: areaSelectorKeyEvent)
        }
        // Bring the app forward so the overlay gets the keyboard (Esc) and owns the cursor.
        NSApp.activate(ignoringOtherApps: true)
        overlayWindow.orderFrontRegardless()
        overlayWindow.makeKey()
        updateCameraPreview()
        if camWindow.isVisible { camWindow.orderFrontRegardless() }
    }

    /// Closes the area selector on every display and removes its key and mouse monitors.
    func closeAreaSelector() {
        for w in NSApp.windows where w.title == areaSelectorTitle { w.close() }
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        stopGlobalMouseMonitor()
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
