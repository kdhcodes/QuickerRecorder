//
//  AreaSelector.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/20.
//  Redesigned for QuickerRecorder (docs/design-handoff, screen 03): a dimmed overlay
//  on every display. The active one (the display last clicked) has the selection, a
//  size badge and the glass toolbar; clicking another display makes it active.
//

import SwiftUI
import ScreenCaptureKit
import AVFoundation
import Quartz
import QuickerRecorderCore

let areaSelectorTitle = "Area Selector".local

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

// MARK: - Model

extension AreaAspect {
    var title: String { self == .free ? "Free".local : rawValue }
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

// MARK: - Toolbar

/// The toolbar's menus. All are AppKit menus opened by ScreenshotOverlayView.openMenu,
/// so they open upward and clicking another one's button switches straight to it.
enum ToolbarMenu {
    case aspect, microphone, camera, timer, more
}

extension View {
    /// Records the button's frame for ToolbarMenu switching.
    func menuButtonFrame(_ menu: ToolbarMenu, in model: AreaSelectionModel) -> some View {
        background(GeometryReader { proxy in
            let frame = proxy.frame(in: .named("toolbar"))
            Color.clear
                .onAppear { model.menuButtonFrames[menu] = frame }
                .onChange(of: frame) { _, frame in model.menuButtonFrames[menu] = frame }
        })
    }
}

struct AreaToolbar: View {
    @ObservedObject var model: AreaSelectionModel

    @AppStorage("recordMic")      private var recordMic = false
    @AppStorage("recordWinSound") private var recordWinSound = true
    @AppStorage("cameraOverlay")  private var cameraOverlay = false
    @AppStorage("countdown")      private var countdown = 0
    @ObservedObject private var options = RecordingOptions.shared

    private var hasSelection: Bool { model.rect != nil }

    var body: some View {
        VStack(spacing: 10) {
            if model.showsPermissionLine {
                // Once granted, hidden but kept in the layout: the toolbar is measured once.
                permissionLine.opacity(model.hasPermission ? 0 : 1)
            }
            HStack(spacing: 8) {
                aspectMenu
                sizeField("W", value: model.rect.map { Int($0.width) }) { model.overlay?.setSize(width: CGFloat($0), height: nil) }
                sizeField("H", value: model.rect.map { Int($0.height) }) { model.overlay?.setSize(width: nil, height: CGFloat($0)) }

                Divider().frame(height: 26).padding(.horizontal, 2)

                HStack(spacing: 0) {
                    toggleButton("mic", label: "Microphone", isOn: $recordMic)
                        .onChange(of: recordMic) { _, _ in Task { await SCContext.performMicCheck() } }
                    deviceMenu("Choose microphone", .microphone)
                }
                toggleButton("speaker.wave.2", label: "System audio", isOn: $recordWinSound)
                HStack(spacing: 0) {
                    toggleButton("video", label: "Camera overlay", isOn: $cameraOverlay)
                        .onChange(of: cameraOverlay) { _, _ in AppDelegate.shared.updateCameraPreview() }
                    deviceMenu("Choose camera", .camera)
                }
                timerMenu

                Divider().frame(height: 26).padding(.horizontal, 2)

                modeButton("macwindow", label: "Record a window", help: "Record a window: click the window to record") {
                    AppDelegate.shared.start(.window)
                }
                modeButton("viewfinder", label: "Record full screen", help: "Record a whole display") {
                    AppDelegate.shared.start(.display)
                }
                Button { model.overlay?.openMenu(.more) } label: { Image(systemName: "ellipsis") }
                    .buttonStyle(GlassCircleButtonStyle(diameter: 36, iconSize: 15))
                    .menuButtonFrame(.more, in: model)
                    .accessibilityLabel("More".local)
                    .help("More modes and options".local)
                    .popover(isPresented: $model.showDevices, arrowEdge: .top) {
                        iDevicePopoverView(closePopover: { model.showDevices = false })
                    }

                Button("Cancel") { model.overlay?.cancel() }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .padding(.leading, 6)
                    .padding(.trailing, 4)
                    .frame(height: 36)
                    .contentShape(Rectangle())
                    .help("Cancel (Esc)".local)
                recordButton
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .frame(height: 60) // as wide as its contents, which never change width
            .glassCapsule()
        }
        .padding(12) // room for the glass shadow
        .fixedSize()
        .coordinateSpace(.named("toolbar"))
    }

    private func modeButton(_ symbol: String, label: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(GlassCircleButtonStyle(diameter: 36, iconSize: 15))
            .disabled(!model.hasPermission)
            .accessibilityLabel(label.local)
            .help(help.local)
    }

    /// Shown until Screen Recording access is granted; nothing can be recorded before.
    private var permissionLine: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.fill").foregroundStyle(.secondary)
            Text("Screen Recording permission needed")
            Button("Grant Access…") {
                // Fetching shareable content triggers the system prompt, or the app's own
                // "open System Settings" alert if access was declined before.
                scPerm = SCContext.updateAvailableContentSync() != nil
                model.hasPermission = scPerm
            }
            .buttonStyle(.glass)
            .controlSize(.small)
        }
        .font(.system(size: 12))
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .frame(height: 32)
        .glassCapsule()
        .allowsHitTesting(!model.hasPermission)
    }

    private var aspectMenu: some View {
        Button { model.overlay?.openMenu(.aspect) } label: {
            HStack(spacing: 4) {
                // Wide enough for any ratio, so the toolbar's width never changes.
                Text(model.aspect.title).monospacedDigit().frame(minWidth: 34)
                Image(systemName: "chevron.up").font(.system(size: 9, weight: .semibold))
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .background(Capsule().fill(Color.primary.opacity(0.08)))
        .menuButtonFrame(.aspect, in: model)
        .help("Aspect ratio".local)
    }

    /// Empty until there's a box; typing a size then draws one, centred.
    private func sizeField(_ label: String, value: Int?, set: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(label).foregroundStyle(.secondary).fixedSize()
            TextField(label, value: Binding(get: { value }, set: { if let v = $0, v > 0 { set(v) } }),
                      format: .number.grouping(.never), prompt: Text("–"))
                .textFieldStyle(.plain)
                .labelsHidden()
                .monospacedDigit()
                .frame(width: 44)
                .onSubmit { model.overlay?.focusOverlay() }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .fixedSize()
        .background(Capsule().fill(Color.primary.opacity(0.08)))
        .accessibilityLabel(label == "W" ? "Width".local : "Height".local)
    }

    /// The small chevron beside the mic and camera buttons that picks the device.
    private func deviceMenu(_ label: String, _ menu: ToolbarMenu) -> some View {
        Button { model.overlay?.openMenu(menu) } label: {
            Image(systemName: "chevron.up")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: 16, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .menuButtonFrame(menu, in: model)
        .accessibilityLabel(label.local)
        .help(label.local)
    }

    private func toggleButton(_ symbol: String, label: String, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: { Image(systemName: symbol) }
            .buttonStyle(GlassCircleButtonStyle(diameter: 36, iconSize: 15, isSelected: isOn.wrappedValue))
            .accessibilityLabel(label.local)
            .accessibilityValue(isOn.wrappedValue ? "On".local : "Off".local)
            .help(label.local)
    }

    private var timerMenu: some View {
        Button { model.overlay?.openMenu(.timer) } label: {
            // The countdown is a badge, so the toolbar's width never changes.
            Image(systemName: "timer")
                .overlay(alignment: .topTrailing) {
                    if countdown > 0 {
                        Text("\(countdown)")
                            .font(.system(size: 8, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 3)
                            .frame(minWidth: 12, minHeight: 12)
                            .background(Capsule().fill(Color.accentColor))
                            .offset(x: 9, y: -7)
                    }
                }
                .frame(width: 36, height: 36)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .background(Capsule().fill(Color.accentColor.opacity(countdown > 0 || options.stopAfter > 0 ? 0.15 : 0)))
        .menuButtonFrame(.timer, in: model)
        .accessibilityLabel("Countdown and stop timer".local)
        .help("Countdown and stop timer".local)
    }

    private var recordButton: some View {
        // A red record button, as in the design handoff's launcher.
        Button { model.overlay?.record() } label: {
            ZStack {
                Circle().fill(Color(nsColor: .systemRed)).frame(width: 40, height: 40)
                Circle().stroke(.white, lineWidth: 2).frame(width: 14, height: 14)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!hasSelection || !model.hasPermission)
        .opacity(hasSelection && model.hasPermission ? 1 : 0.5)
        .accessibilityLabel("Record".local)
        .help("Record (Return)".local)
    }
}

/// The "1280 × 720" badge above the selection's top-left corner.
struct AreaSizeBadge: View {
    @ObservedObject var model: AreaSelectionModel

    var body: some View {
        if let rect = model.rect {
            Text("\(Int(rect.width)) × \(Int(rect.height))")
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(.black.opacity(0.75)))
                .fixedSize()
        }
    }
}

/// A hosting view that never takes mouse events, so the badge doesn't block dragging.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

// MARK: - Overlay

class ScreenshotOverlayView: NSView {
    let model = AreaSelectionModel()
    private var toolbarHost: NSHostingView<AreaToolbar>!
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

    // MARK: Toolbar actions

    // MARK: Toolbar menus

    /// The open toolbar menu, a panel above the toolbar. Our own panel rather than an
    /// NSMenu: a menu fades out on closing and uses up the click that closes it, so
    /// going from one menu to the next took two clicks and a pause.
    private var menuPanel: ToolbarMenuPanel?
    private var openMenuKind: ToolbarMenu?
    var isMenuOpen: Bool { menuPanel != nil }

    /// Opens one of the toolbar's menus above its button; its button again closes it,
    /// another menu's button switches straight to that menu.
    func openMenu(_ which: ToolbarMenu) {
        if openMenuKind == which { closeMenu(); return }
        closeMenu()
        guard let window, let button = model.menuButtonFrames[which] else { return }
        let entries: [ToolbarMenuEntry]
        switch which {
        case .aspect: entries = aspectEntries()
        case .microphone: entries = DeviceMenus.microphones()
        case .camera: entries = DeviceMenus.cameras()
        case .timer: entries = timerEntries()
        case .more: entries = moreEntries()
        }
        let content = ToolbarMenuContent(entries: entries)
        let host = FirstMouseHostingView(rootView: ToolbarMenuView(content: content) { [weak self] entry in
            self?.closeMenu()
            entry.action()
        })
        let size = host.fittingSize
        let panel = ToolbarMenuPanel()
        panel.contentView = host
        // Left edge under the button's, bottom just above the toolbar's capsule (60pt
        // tall, 12pt of padding below it; a permission line, if any, is above it).
        let buttonLeft = window.convertToScreen(toolbarHost.convert(button, to: nil)).minX
        let capsuleTop = window.convertPoint(toScreen: convert(NSPoint(x: 0, y: toolbarHost.frame.minY + 12 + 60), to: nil)).y
        var origin = NSPoint(x: buttonLeft - 6, y: capsuleTop + 6)
        if let screen = window.screen {
            origin.x = min(max(origin.x, screen.frame.minX + 4), screen.frame.maxX - size.width - 4)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        window.addChildWindow(panel, ordered: .above)
        menuPanel = panel
        openMenuKind = which

        // Device lists open straight away with the last list seen (or "Finding…"), and
        // fill in once the devices have been looked up, which can be slow the first time.
        if which == .microphone || which == .camera {
            DeviceMenus.refresh { [weak self, weak panel, weak host] in
                guard let self, let panel, let host, self.menuPanel === panel else { return }
                content.entries = which == .camera ? DeviceMenus.cameras() : DeviceMenus.microphones()
                DispatchQueue.main.async {
                    // Grows upward and rightward from the same bottom-left corner.
                    panel.setFrame(NSRect(origin: panel.frame.origin, size: host.fittingSize), display: true)
                }
            }
        }
    }

    func closeMenu() {
        guard let panel = menuPanel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        menuPanel = nil
        openMenuKind = nil
    }

    /// Whether a point (in this view) is on one of the toolbar's menu buttons.
    func isOnMenuButton(_ point: NSPoint) -> Bool {
        guard !toolbarHost.isHidden else { return false }
        let inToolbar = toolbarHost.convert(point, from: self)
        return model.menuButtonFrames.values.contains { $0.contains(inToolbar) }
    }

    func isOnToolbar(_ point: NSPoint) -> Bool {
        !toolbarHost.isHidden && toolbarHost.frame.contains(point)
    }

    private func aspectEntries() -> [ToolbarMenuEntry] {
        AreaAspect.allCases.map { aspect in
            .item(aspect.title, checked: aspect == model.aspect) { [weak self] in self?.setAspect(aspect) }
        }
    }

    /// Countdown before recording, and "Stop after" for this recording.
    private func timerEntries() -> [ToolbarMenuEntry] {
        let countdown = ud.integer(forKey: "countdown")
        var seconds = [0, 3, 5, 10]
        if !seconds.contains(countdown) { seconds.append(countdown); seconds.sort() }
        var entries: [ToolbarMenuEntry] = [.header("Countdown".local)]
        entries += seconds.map { n in
            .item(n == 0 ? "No countdown".local : String(format: "%d seconds".local, n), checked: n == countdown) {
                ud.set(n, forKey: "countdown")
            }
        }
        entries.append(.header("Stop after".local))
        entries += [0, 1, 5, 10, 15, 30, 60].map { minutes in
            .item(minutes == 0 ? "Don't stop".local : String(format: "%d min".local, minutes), checked: minutes == RecordingOptions.shared.stopAfter) {
                RecordingOptions.shared.stopAfter = minutes
            }
        }
        return entries
    }

    /// The More menu: the less common modes, two switches, Settings and Quit.
    private func moreEntries() -> [ToolbarMenuEntry] {
        let canRecord = model.hasPermission
        func toggle(_ title: String, _ key: String, _ symbol: String) -> ToolbarMenuEntry {
            let on = ud.bool(forKey: key)
            return .item(title.local, symbol: symbol, checked: on) { ud.set(!on, forKey: key) }
        }
        return [
            .header("Also record".local),
            .item("App…".local, symbol: "app", enabled: canRecord) { AppDelegate.shared.start(.app) },
            .item("iPhone/iPad…".local, symbol: "iphone") { [weak self] in self?.model.showDevices = true },
            .item("Audio only".local, symbol: "waveform", enabled: canRecord) { AppDelegate.shared.start(.audio) },
            .item("Choose from a list…".local, symbol: "square.grid.2x2", enabled: canRecord) { AppDelegate.shared.start(.list) },
            .separator,
            toggle("Highlight cursor", "highlightMouse", "cursorarrow.rays"),
            .separator,
            .item("Settings…".local, symbol: "gearshape", shortcut: "⌘,") {
                AppDelegate.shared.closeAreaSelector()
                AppDelegate.shared.openSettingPanel(fromAreaSelection: true)
            },
            .item("Quit QuickerRecorder".local, symbol: "power", shortcut: "⌘Q") { NSApp.terminate(nil) },
        ]
    }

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
            DispatchQueue.main.async {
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

// MARK: - Device menus

/// The toolbar's microphone and camera menus. Looking devices up can take a moment
/// (the camera list especially, the first time), so it's done off the main thread and
/// remembered; the menus show the last lists seen.
enum DeviceMenus {
    private static var micNames: [String]?
    private static var defaultMicName: String?
    private static var cameraNames: [String]?
    private static let queue = DispatchQueue(label: "codes.kdh.QuickerRecorder.devices")

    /// Looks up the microphones and cameras, then calls back on the main thread.
    static func refresh(then done: (() -> Void)? = nil) {
        queue.async {
            let mics = SCContext.getMicrophone().map(\.localizedName)
            let defaultMic = AVCaptureDevice.default(for: .audio)?.localizedName
            let cameras = SCContext.getCameras().map(\.localizedName)
            DispatchQueue.main.async {
                micNames = mics
                defaultMicName = defaultMic
                cameraNames = cameras
                done?()
            }
        }
    }

    static func microphones() -> [ToolbarMenuEntry] {
        guard let mics = micNames else { return [.item("Finding microphones…".local, enabled: false) {}] }
        let chosen = ud.string(forKey: "micDevice") ?? "default"
        let current = mics.contains(chosen) ? chosen : "default"
        let systemDefault = String(format: "System default (%@)".local, defaultMicName ?? "none".local)
        return [.item(systemDefault, checked: current == "default") { ud.set("default", forKey: "micDevice") }]
            + mics.map { name in
                .item(name, checked: name == current) { ud.set(name, forKey: "micDevice") }
            }
    }

    static func cameras() -> [ToolbarMenuEntry] {
        guard let cameras = cameraNames else { return [.item("Finding cameras…".local, enabled: false) {}] }
        guard !cameras.isEmpty else { return [.item("No cameras found".local, enabled: false) {}] }
        let chosen = ud.string(forKey: "cameraDevice") ?? ""
        let current = cameras.contains(chosen) ? chosen : cameras[0]
        return cameras.map { name in
            .item(name, checked: name == current) {
                ud.set(name, forKey: "cameraDevice")
                // Switch the preview to the newly chosen camera.
                if !SCContext.recordCam.isEmpty && SCContext.recordCam != name && SCContext.streamType == nil {
                    AppDelegate.shared.closeCameraOverlay()
                    AppDelegate.shared.updateCameraPreview()
                }
            }
        }
    }
}

// MARK: - Toolbar menu panel

/// One row of a toolbar menu. Titles are passed already localised (device names aren't).
struct ToolbarMenuEntry: Identifiable {
    enum Kind { case header, item, separator }
    let id = UUID()
    var kind: Kind
    var title = ""
    var symbol: String?
    var checked = false
    var enabled = true
    var shortcut: String?
    var action: () -> Void = {}

    static func header(_ title: String) -> Self { Self(kind: .header, title: title) }
    static var separator: Self { Self(kind: .separator) }
    static func item(_ title: String, symbol: String? = nil, checked: Bool = false, enabled: Bool = true,
                     shortcut: String? = nil, action: @escaping () -> Void) -> Self {
        Self(kind: .item, title: title, symbol: symbol, checked: checked, enabled: enabled, shortcut: shortcut, action: action)
    }
}

/// Looks like a menu: section headers, ticks, symbols, shortcuts, a highlighted row
/// under the pointer.
/// A toolbar menu's rows; replaced when a device list has been looked up.
final class ToolbarMenuContent: ObservableObject {
    @Published var entries: [ToolbarMenuEntry]
    init(entries: [ToolbarMenuEntry]) { self.entries = entries }
}

struct ToolbarMenuView: View {
    @ObservedObject var content: ToolbarMenuContent
    let choose: (ToolbarMenuEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(content.entries) { entry in
                switch entry.kind {
                case .header:
                    Text(entry.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                        .padding(.bottom, 2)
                case .separator:
                    Divider().padding(.horizontal, 10).padding(.vertical, 4)
                case .item:
                    ToolbarMenuRow(entry: entry, choose: choose)
                }
            }
        }
        .padding(5)
        .frame(minWidth: 180, alignment: .leading)
        .fixedSize()
        .glassPanel(cornerRadius: 14)
    }
}

private struct ToolbarMenuRow: View {
    let entry: ToolbarMenuEntry
    let choose: (ToolbarMenuEntry) -> Void
    @State private var hovering = false

    private var highlighted: Bool { hovering && entry.enabled }

    var body: some View {
        Button { choose(entry) } label: {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .opacity(entry.checked ? 1 : 0)
                    .frame(width: 12)
                if let symbol = entry.symbol {
                    Image(systemName: symbol).frame(width: 18)
                }
                Text(entry.title).lineLimit(1)
                Spacer(minLength: 20)
                if let shortcut = entry.shortcut {
                    Text(shortcut).foregroundStyle(highlighted ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(highlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 7).fill(highlighted ? Color.accentColor : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!entry.enabled)
        .opacity(entry.enabled ? 1 : 0.4)
        .onHover { hovering = $0 }
    }
}

/// The window a toolbar menu sits in: above the area selector, never key, so the
/// selector keeps the keyboard (Esc closes the menu).
final class ToolbarMenuPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
    }

    override var canBecomeKey: Bool { false }
}

/// Takes the first click even though its window isn't key.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
