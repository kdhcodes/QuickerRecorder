//
//  WindowHighlighter.swift
//  Topit
//
//  Created by apple on 2024/11/26.
//

import SwiftUI
import ScreenCaptureKit

/// Outlines each display while picking a window.
struct CoverView: View {
    var body: some View {
        Color.clear.overlay { Rectangle().stroke(Color.accentColor.opacity(0.6), lineWidth: 4) }
    }
}

/// The highlight over the window under the pointer while picking one to record.
/// Clicking records that window on its own (its own content, whatever overlaps it).
struct HighlightMask: View {
    let app: String
    let title: String
    let windowID: Int
    @State private var failed = false
    @State private var started = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill((failed ? Color.red : Color.accentColor).opacity(0.15))
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(failed ? Color.red : Color.accentColor, lineWidth: 3)
            VStack(spacing: 2) {
                Text(app).font(.system(size: 15, weight: .semibold))
                Text("Click to record this window · Esc to cancel").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .glassPanel(cornerRadius: 12)
        }
        .help("\(app) – \(title)")
        .onPressGesture {
            guard !started else { return }
            guard let window = WindowHighlighter.shared.getSCWindowWithID(UInt32(windowID)),
                  let display = SCContext.getSCDisplayWithMouse() else {
                failed = true
                withAnimation(.easeInOut(duration: 0.6)) { failed = false }
                return
            }
            started = true
            cancelReturnsToAreaSelection = false
            WindowHighlighter.shared.stopMouseMonitor()
            closeAllWindow()
            AppDelegate.shared.createCountdownPanel(screen: display) {
                SCContext.autoStop = 0
                AppDelegate.shared.prepRecord(type: "window", screens: display, windows: [window], applications: nil)
            }
        }
    }
}

class WindowHighlighter {
    static let shared = WindowHighlighter()
    var mouseMonitor: Any?
    var mouseMonitorL: Any?
    /// Esc while picking a window, wherever the pointer is.
    private var escMonitor: Any?
    var targetWindowID: Int?
    var mask: EscPanel?

    /// Starts picking a window: displays are outlined and the window under the pointer is
    /// highlighted; clicking it records it (see HighlightMask). Upstream also had a mode
    /// that snapped the area selection to a window ("Window Area"), now removed.
    func registerMouseMonitor(mode: Int = 1) {
        closeAllWindow()
        NSApp.activate(ignoringOtherApps: true)
        if escMonitor == nil {
            escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 53 else { return event }
                self?.mask?.close()
                self?.stopMouseMonitor()
                AppDelegate.shared.returnToAreaSelectionIfCancelled()
                return nil
            }
        }

        for screen in NSScreen.screens {
            let cover = EscPanel(contentRect: screen.frame, styleMask: [.nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
            cover.contentView = NSHostingView(rootView: CoverView())
            cover.level = .statusBar
            cover.sharingType = .none
            cover.backgroundColor = .clear
            cover.ignoresMouseEvents = true
            cover.isReleasedWhenClosed = false
            cover.collectionBehavior = [.canJoinAllSpaces, .stationary]
            cover.title = "Screen Cover"
            cover.orderFront(self)
        }
        
        if mouseMonitor == nil {
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { _ in self.updateMask() }
        }
        if mouseMonitorL == nil {
            mouseMonitorL = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { event in
                self.updateMask()
                return event
            }
        }
    }
        
    /// Window picking is under way (its Esc monitor is installed).
    var isPicking: Bool { escMonitor != nil }

    func stopMouseMonitor() {
        if let monitor = escMonitor {
            NSEvent.removeMonitor(monitor)
            escMonitor = nil
        }
        // Synchronously on main: closing later could hit the covers of a new pick.
        let closeCovers = { for w in NSApp.windows.filter({ $0.title == "Screen Cover" }) { w.close() } }
        if Thread.isMainThread { closeCovers() } else { DispatchQueue.main.async(execute: closeCovers) }
        if let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
        if let monitor = mouseMonitorL {
            NSEvent.removeMonitor(monitor)
            mouseMonitorL = nil
        }
    }
    
    func updateMask() {
        guard let targetWindow = getWindowUnderMouse() else {
            mask?.close()
            targetWindowID = nil
            return
        }
        
        if let app = targetWindow["kCGWindowOwnerName"] as? String, app != Bundle.main.appName,
           let windowID = targetWindow["kCGWindowNumber"] as? Int, targetWindowID != windowID {
            mask?.close()
            targetWindowID = windowID
            createMaskWindow(window: targetWindow)
        }
    }
    
    func createMaskWindow(window: [String: Any]) {
        guard let windowID = targetWindowID, let frame = getCGWindowFrame(window: window) else { return }
        let app = window["kCGWindowOwnerName"] as? String ?? ""
        let title = window["kCGWindowName"] as? String ?? ""
        
        mask = EscPanel(contentRect: CGRectTransform(cgRect: frame),
                        styleMask: [.nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        let contentView = NSHostingView(rootView: HighlightMask(app: app, title: title, windowID: windowID))
        mask?.contentView = contentView
        mask?.title = "Mask Window"
        mask?.hasShadow = false
        mask?.sharingType = .none
        mask?.backgroundColor = .clear
        mask?.titleVisibility = .hidden
        mask?.isMovableByWindowBackground = false
        mask?.isReleasedWhenClosed = false
        mask?.collectionBehavior = [.canJoinAllSpaces, .transient]
        mask?.setFrame(CGRectTransform(cgRect: frame), display: true)
        mask?.order(.above, relativeTo: windowID)
        mask?.makeKey()
    }
    
    func getWindowUnderMouse() -> [String: Any]? {
        let mousePosition = NSEvent.mouseLocation
        guard let windowList = getAllCGWindows() else { return nil }

        for window in windowList {
            guard let bounds = getCGWindowFrame(window: window) else { continue }
            if CGRectTransform(cgRect: bounds).contains(mousePosition) {
                return window
            }
        }
        return nil
    }
    
    func getAllCGWindows() -> [[String: Any]]? {
        guard var windowList = CGWindowListCopyWindowInfo([.excludeDesktopElements,.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        
        windowList = windowList.filter({
            !["SystemUIServer", "Window Server"].contains($0["kCGWindowOwnerName"] as? String)
            && $0["kCGWindowAlpha"] as? NSNumber != 0
            && $0["kCGWindowLayer"] as? NSNumber == 0
        })
        
        return windowList
    }
    
    func getSCWindowWithID(_ windowID: UInt32?) -> SCWindow? {
        guard let windowID else { return nil }
        _ = SCContext.updateAvailableContentSync()
        let windows = SCContext.getWindows()
        return windows.first(where: { $0.windowID == windowID })
    }
    
    func getCGWindowFrame(window: [String: Any]) -> CGRect? {
        guard let boundsDict = window["kCGWindowBounds"] as? [String: CGFloat] else { return nil }
        let bounds = CGRect(
            x: boundsDict["X"] ?? 0,
            y: boundsDict["Y"] ?? 0,
            width: boundsDict["Width"] ?? 0,
            height: boundsDict["Height"] ?? 0
        )
        return bounds
    }
    
    func CGRectTransform(cgRect: CGRect) -> NSRect {
        let x = cgRect.origin.x
        let y = cgRect.origin.y
        let w = cgRect.width
        let h = cgRect.height
        if let main = NSScreen.screens.first(where: { $0.isMainScreen }) {
            return NSRect(x: x, y: main.frame.height - y - h, width: w, height: h)
        }
        return cgRect
    }
}

class EscPanel: NSPanel {
    override func cancelOperation(_ sender: Any?) {
        self.close()
        WindowHighlighter.shared.stopMouseMonitor()
    }
    override var canBecomeKey: Bool {
        return true
    }
}

func CGRectTransform(cgRect: CGRect) -> NSRect {
    let x = cgRect.origin.x
    let y = cgRect.origin.y
    let w = cgRect.width
    let h = cgRect.height
    if let main = NSScreen.screens.first(where: { $0.isMainScreen }) {
        return NSRect(x: x, y: main.frame.height - y - h, width: w, height: h)
    }
    return cgRect
}

extension View {
    func onPressGesture(perform: @escaping () -> Void) -> some View {
        self.gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in perform() }
        )
    }
}
