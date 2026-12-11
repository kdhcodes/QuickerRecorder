//
//  AreaSelector.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/20.
//  Redesigned for QuickerRecorder (docs/design-handoff, screen 03): a dimmed overlay
//  on every display. The active one (the display last clicked) has the selection, a
//  size badge and the glass toolbar; clicking another display makes it active.
//
//  This file: the overlay, its window and its keys. The toolbar is in AreaToolbar.swift,
//  its menus in ToolbarMenus.swift, and the box maths in QuickerRecorderCore.
//

import SwiftUI
import ScreenCaptureKit
import QuickerRecorderCore

let areaSelectorTitle = String(localized: "Area Selector")

// MARK: - Model

extension AreaAspect {
    var title: String { self == .free ? String(localized: "Free") : rawValue }
}

/// State shared by one display's overlay and its toolbar.
final class AreaSelectionModel: ObservableObject {
    @Published var rect: NSRect?
    @Published var aspect = AreaAspect(rawValue: ud.string(forKey: "areaAspect") ?? "") ?? .free {
        didSet { ud.set(aspect.rawValue, forKey: "areaAspect") }
    }
    /// The iPhone/iPad device list, a popover on the More button.
    @Published var showDevices = false
    @Published var hasPermission = scPerm
    /// Where each menu's button is, in the toolbar view's coordinates (top-left origin).
    /// Lets a click on one menu's button while another menu is open open it instead.
    var menuButtonFrames: [ToolbarMenu: CGRect] = [:]
    /// Whether the permission line is part of the toolbar: only when it opened without
    /// access. (The toolbar is measured once, and the line's space takes clicks.)
    let showsPermissionLine = !scPerm
    weak var overlay: ScreenshotOverlayView?
}

// MARK: - Overlay

class ScreenshotOverlayView: NSView {
    let model = AreaSelectionModel()
    private(set) var toolbarHost: NSHostingView<AreaToolbar>!
    private var badgeHost: PassthroughHostingView<AreaSizeBadge>!
    /// Measured once: the toolbar must not move when a field starts editing.
    private var toolbarSize: NSSize?

    /// The display being chosen on: it shows the selection and the toolbar. The others
    /// are only dimmed, and keep their box (hidden) in case you click back to them.
    var isActive = false {
        didSet {
            guard isActive != oldValue else { return }
            if !isActive { closeMenu() }
            updateShapes()
            layoutAccessories()
            if isActive {
                SCContext.screenArea = selectionRect
                window?.makeKey()
                window?.makeFirstResponder(self)
            }
        }
    }

    var selectionRect: NSRect? {
        didSet {
            updateShapes()
            model.rect = selectionRect
            layoutAccessories()
        }
    }
    var initialLocation: NSPoint?
    var dragIng: Bool = false
    var activeHandle: ResizeHandle = .none
    var lastMouseLocation: NSPoint?
    /// Selection at mouse down, restored if the gesture leaves an unusably small one.
    var rectAtMouseDown: NSRect?
    /// Space is held: dragging moves the selection instead of resizing or drawing.
    var spaceDown = false

    let controlPointSize: CGFloat = 10.0

    /// Holds the dimming, border and handles, below the toolbar and badge subviews.
    private let shapesLayer = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.insertSublayer(shapesLayer, at: 0)
        model.overlay = self
        badgeHost = PassthroughHostingView(rootView: AreaSizeBadge(model: model))
        toolbarHost = NSHostingView(rootView: AreaToolbar(model: model))
        addSubview(badgeHost)
        addSubview(toolbarHost)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Drawing should start on the very first click, even though the app usually isn't
    // active when the selector opens (hotkey, menu bar).
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }

    // Cursor rects only apply in the active app's key window; a tracking area that is
    // always active keeps the cursor right however the selector was opened.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved, .cursorUpdate], owner: self))
    }
    override func cursorUpdate(with event: NSEvent) { updateCursor(at: convert(event.locationInWindow, from: nil)) }
    override func mouseEntered(with event: NSEvent) { updateCursor(at: convert(event.locationInWindow, from: nil)) }
    override func mouseMoved(with event: NSEvent) { updateCursor(at: convert(event.locationInWindow, from: nil)) }

    /// Arrow over the toolbar; a resize cursor on an edge or corner of the box; an open
    /// hand inside it (or anywhere while Space is held); a crosshair elsewhere, to draw.
    private func updateCursor(at point: NSPoint) {
        if !toolbarHost.isHidden && toolbarHost.frame.contains(point) {
            NSCursor.arrow.set()
        } else if spaceDown {
            NSCursor.openHand.set()
        } else if let cursor = Self.resizeCursor(for: handleForPoint(point)) {
            cursor.set()
        } else if isActive, selectionRect?.contains(point) == true {
            NSCursor.openHand.set()
        } else {
            NSCursor.crosshair.set()
        }
    }

    private static func resizeCursor(for handle: ResizeHandle) -> NSCursor? {
        let position: NSCursor.FrameResizePosition
        switch handle {
        case .none: return nil
        case .topLeft: position = .topLeft
        case .top: position = .top
        case .topRight: position = .topRight
        case .right: position = .right
        case .bottomRight: position = .bottomRight
        case .bottom: position = .bottom
        case .bottomLeft: position = .bottomLeft
        case .left: position = .left
        }
        return NSCursor.frameResize(position: position, directions: .all)
    }

    /// Clicks anywhere on the toolbar's area belong to the toolbar, even between its
    /// controls, so they never start a new box underneath it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        if hit === self, !toolbarHost.isHidden, toolbarHost.frame.contains(convert(point, from: superview)) {
            return toolbarHost
        }
        return hit
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        // No preset box: the screen dims and you drag to draw one straight away.
        selectionRect = nil
        if isActive { window?.makeFirstResponder(self) }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateShapes()
    }

    // MARK: Drawing

    private func updateShapes() {
        // Layer changes animate by default, which made the dimming fade in and the box
        // lag behind the pointer.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        shapesLayer.frame = bounds
        shapesLayer.sublayers?.forEach { $0.removeFromSuperlayer() }

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let dim = CAShapeLayer()
        let path = CGMutablePath()
        path.addRect(bounds)
        let selectionRect = isActive ? self.selectionRect : nil
        if let rect = selectionRect { path.addRect(rect) }
        dim.path = path
        dim.fillRule = .evenOdd
        dim.fillColor = NSColor.black.withAlphaComponent(isDark ? 0.55 : 0.42).cgColor
        shapesLayer.addSublayer(dim)

        guard let rect = selectionRect else { return }
        let border = CAShapeLayer()
        border.path = CGPath(rect: rect, transform: nil)
        // Not fully clear: macOS passes clicks on fully transparent parts of a window
        // through to the app underneath, so the box couldn't be dragged.
        border.fillColor = NSColor.white.withAlphaComponent(0.01).cgColor
        border.strokeColor = NSColor.white.cgColor
        border.lineWidth = 1.5
        shapesLayer.addSublayer(border)

        for handle in ResizeHandle.allCases {
            guard let point = controlPointForHandle(handle, inRect: rect) else { continue }
            let dot = CAShapeLayer()
            dot.path = CGPath(ellipseIn: NSRect(origin: point, size: CGSize(width: controlPointSize, height: controlPointSize)), transform: nil)
            dot.fillColor = NSColor.white.cgColor
            dot.strokeColor = NSColor.black.withAlphaComponent(0.35).cgColor
            dot.lineWidth = 0.5
            shapesLayer.addSublayer(dot)
        }
    }

    /// Keeps the toolbar at the bottom centre of the display, just above the Dock,
    /// rather than following the box. The size badge sits above the selection's
    /// top-left corner.
    private func layoutAccessories() {
        guard let toolbarHost, let badgeHost else { return }
        toolbarHost.isHidden = !isActive
        let margin: CGFloat = 16
        let toolbarSize = self.toolbarSize ?? toolbarHost.fittingSize
        if self.toolbarSize == nil, toolbarSize.height > 0 { self.toolbarSize = toolbarSize }
        // The capsule (60pt, inside 12pt of padding) is centred 122pt above the visible
        // frame's bottom, where the old launcher bar sat.
        let visibleBottom = window?.screen.map { $0.visibleFrame.minY - $0.frame.minY } ?? 0
        var origin = NSPoint(x: bounds.midX - toolbarSize.width / 2,
                             y: visibleBottom + 80 + (84 - 60) / 2 - 12)
        origin.x = min(max(origin.x, margin), bounds.maxX - toolbarSize.width - margin)
        origin.y = min(max(origin.y, margin), bounds.maxY - toolbarSize.height - margin)
        toolbarHost.frame = NSRect(origin: origin, size: toolbarSize)

        let badgeSize = badgeHost.fittingSize
        if isActive, let rect = selectionRect {
            var badgeOrigin = NSPoint(x: rect.minX, y: rect.maxY + 6)
            if badgeOrigin.y + badgeSize.height > bounds.maxY { badgeOrigin.y = rect.maxY - badgeSize.height - 6 }
            badgeOrigin.x = min(max(badgeOrigin.x, 4), bounds.maxX - badgeSize.width - 4)
            badgeHost.frame = NSRect(origin: badgeOrigin, size: badgeSize)
            badgeHost.isHidden = false
        } else {
            badgeHost.isHidden = true
        }
    }

    override func layout() {
        super.layout()
        updateShapes()
        layoutAccessories()
    }

    // MARK: Handles

    /// Which edge or corner a point grabs: anywhere within 8pt of an edge, or 16pt of a
    /// corner (corners win), so the box is easy to resize without hunting for the dots.
    func handleForPoint(_ point: NSPoint) -> ResizeHandle {
        guard isActive, let rect = selectionRect else { return .none }
        return AreaGeometry.handle(at: point, in: rect)
    }

    /// Origin of the handle's dot, centred on the corner or edge midpoint.
    func controlPointForHandle(_ handle: ResizeHandle, inRect rect: NSRect) -> NSPoint? {
        guard let center = AreaGeometry.center(of: handle, in: rect) else { return nil }
        let half = controlPointSize / 2
        return NSPoint(x: center.x - half, y: center.y - half)
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        // A click the toolbar didn't use (between its controls) is passed up to here; it
        // mustn't start a box or take the keyboard from a W / H field being edited.
        if isActive, !toolbarHost.isHidden, toolbarHost.frame.contains(location) { return }
        // A click on another display moves the selector there.
        if !isActive { (window as? ScreenshotWindow)?.activate() }
        initialLocation = location
        lastMouseLocation = location
        rectAtMouseDown = selectionRect
        activeHandle = spaceDown ? .none : handleForPoint(location)
        if activeHandle == .none, let rect = selectionRect, spaceDown || NSPointInRect(location, rect) {
            dragIng = true
            NSCursor.closedHand.set()
        }
        window?.makeFirstResponder(self)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let initialLocation else { return }
        let currentLocation = convert(event.locationInWindow, from: nil)
        let lastLocation = lastMouseLocation ?? currentLocation
        let ratio = model.aspect.ratio

        if (dragIng || spaceDown), let rect = selectionRect {
            // Move: by the pointer's movement since the last event, kept on screen.
            selectionRect = AreaGeometry.moved(rect, dx: currentLocation.x - lastLocation.x,
                                               dy: currentLocation.y - lastLocation.y, within: bounds)
        } else if activeHandle != .none, let rect = selectionRect {
            selectionRect = AreaGeometry.resized(rect, handle: activeHandle,
                                                 dx: currentLocation.x - lastLocation.x,
                                                 dy: currentLocation.y - lastLocation.y,
                                                 ratio: ratio, within: bounds)
        } else {
            // Draw a new box from the mouse-down point.
            selectionRect = AreaGeometry.drawn(from: initialLocation, to: currentLocation, ratio: ratio, within: bounds)
        }
        lastMouseLocation = currentLocation
    }

    override func mouseUp(with event: NSEvent) {
        initialLocation = nil
        activeHandle = .none
        dragIng = false
        // A click outside the box (or a tiny drag) starts a new, near-empty selection.
        // Keep the previous one instead; a zero-width area crashes the recorder.
        if let rect = selectionRect, !AreaGeometry.isUsable(rect) {
            selectionRect = rectAtMouseDown // nil if there was no box yet
        }
        rectAtMouseDown = nil
        rememberSelection()
        updateCursor(at: convert(event.locationInWindow, from: nil))
    }

    private func rememberSelection() {
        SCContext.screenArea = selectionRect
    }

    // MARK: Toolbar menus (opening them is in ToolbarMenus.swift)

    /// The open toolbar menu, a panel above the toolbar. Our own panel rather than an
    /// NSMenu: a menu fades out on closing and uses up the click that closes it, so
    /// going from one menu to the next took two clicks and a pause.
    var menuPanel: ToolbarMenuPanel?
    var openMenuKind: ToolbarMenu?
    var isMenuOpen: Bool { menuPanel != nil }

    /// Whether a point (in this view) is on one of the toolbar's menu buttons.
    func isOnMenuButton(_ point: NSPoint) -> Bool {
        guard !toolbarHost.isHidden else { return false }
        let inToolbar = toolbarHost.convert(point, from: self)
        return model.menuButtonFrames.values.contains { $0.contains(inToolbar) }
    }

    func isOnToolbar(_ point: NSPoint) -> Bool {
        !toolbarHost.isHidden && toolbarHost.frame.contains(point)
    }

    // MARK: Toolbar actions

    func focusOverlay() { window?.makeFirstResponder(self) }

    /// From the W / H fields. With an aspect ratio, the other side follows. Keeps the
    /// top-left corner where it is. With no box yet, draws one in the middle of the
    /// display, its other side from the aspect ratio (16:9 when it's free).
    func setSize(width: CGFloat?, height: CGFloat?) {
        selectionRect = AreaGeometry.sized(selectionRect, width: width, height: height,
                                           ratio: model.aspect.ratio, within: bounds)
        rememberSelection()
    }

    /// From the aspect pop-up: reshapes the current box around its centre.
    func setAspect(_ aspect: AreaAspect) {
        model.aspect = aspect
        guard let ratio = aspect.ratio, let rect = selectionRect else { return }
        selectionRect = AreaGeometry.reshaped(rect, ratio: ratio, within: bounds)
        rememberSelection()
    }

    func cancel() {
        AppDelegate.shared.closeAreaSelector()
    }

    func record() {
        // A zero-sized area crashes AVAssetWriter, so refuse it while the selector is open.
        guard let area = selectionRect, area.width >= 1, area.height >= 1, let screen = window?.screen
        else { NSSound.beep(); return }
        if let display = SCContext.availableContent?.displays.first(where: { $0.displayID == screen.displayID }) {
            AppDelegate.shared.beginRecording(.area(area, on: display))
            return
        }
        // The selector opens before the shareable content has been fetched; fetch it now.
        SCContext.updateAvailableContent {
            DispatchQueue.main.async { [weak self] in
                // Cancelled while the content was being fetched.
                guard self?.window?.isVisible == true else { return }
                guard let display = SCContext.availableContent?.displays.first(where: { $0.displayID == screen.displayID })
                else { NSSound.beep(); return }
                AppDelegate.shared.beginRecording(.area(area, on: display))
            }
        }
    }
}

class ScreenshotWindow: NSPanel {
    let overlay: ScreenshotOverlayView

    init(contentRect: NSRect) {
        overlay = ScreenshotOverlayView(frame: NSRect(origin: .zero, size: contentRect.size))
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = areaSelectorTitle
        identifier = .areaSelector
        isOpaque = false
        hasShadow = false
        level = .statusBar
        backgroundColor = NSColor.clear
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        contentView = overlay
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Borderless panels can't become key by default, so Esc never reached the app. As a
    // non-activating panel it takes the keyboard without activating the app.
    override var canBecomeKey: Bool { true }

    /// With a toolbar menu open, a click closes it, as with a menu. A click on another
    /// menu's button switches menus, and one on the toolbar still works; anywhere else,
    /// the click only closes the menu.
    override func sendEvent(_ event: NSEvent) {
        if [.leftMouseDown, .rightMouseDown].contains(event.type), overlay.isMenuOpen {
            let point = overlay.convert(event.locationInWindow, from: nil)
            if !overlay.isOnMenuButton(point) {
                overlay.closeMenu()
                if !overlay.isOnToolbar(point) { return }
            }
        }
        super.sendEvent(event)
    }

    override func close() {
        overlay.closeMenu()
        super.close()
    }

    /// Makes this display's overlay the one with the selection and toolbar.
    func activate() {
        for case let other as ScreenshotWindow in NSApp.windows where other !== self {
            other.overlay.isActive = false
        }
        overlay.isActive = true
    }
}

/// Keys for the area selector: Esc cancels, Return records, Space held moves the box.
/// Installed as a local monitor while the selector is open. Return and Space are left
/// alone while typing in the W / H fields.
func areaSelectorKeyEvent(_ event: NSEvent) -> NSEvent? {
    guard let overlay = NSApp.windows.lazy
        .compactMap({ ($0 as? ScreenshotWindow)?.overlay })
        .first(where: { $0.isActive && $0.window?.isVisible == true })
    else { return event }
    let editingText = NSApp.keyWindow?.firstResponder is NSTextView
    switch event.keyCode {
    case 53: // Esc
        if event.type == .keyDown && !event.isARepeat {
            if overlay.isMenuOpen { overlay.closeMenu() } else { overlay.cancel() }
        }
        return nil
    case 36, 76: // Return, Enter
        guard !editingText else { return event }
        if event.type == .keyDown && !event.isARepeat {
            if overlay.isMenuOpen { overlay.closeMenu() } else { overlay.record() }
        }
        return nil
    case 49: // Space
        guard !editingText else { return event }
        overlay.spaceDown = event.type == .keyDown
        return nil
    default:
        return event
    }
}

