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
import os

/// TEMPORARY: see ScreenshotWindow.makeFirstResponder.
let focusLog = Logger(subsystem: "codes.kdh.QuickerRecorder", category: "focus")
import Quartz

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

/// Aspect ratios offered by the toolbar's pop-up. Remembered in `areaAspect`.
enum AreaAspect: String, CaseIterable, Identifiable {
    case free, wide = "16:9", standard = "4:3", square = "1:1", portrait = "9:16"

    var id: String { rawValue }
    var title: String { self == .free ? "Free".local : rawValue }
    /// Width divided by height, or nil for no constraint.
    var ratio: CGFloat? {
        switch self {
        case .free: return nil
        case .wide: return 16.0 / 9.0
        case .standard: return 4.0 / 3.0
        case .square: return 1
        case .portrait: return 9.0 / 16.0
        }
    }
}

/// State shared by one display's overlay and its toolbar.
final class AreaSelectionModel: ObservableObject {
    @Published var rect: NSRect?
    @Published var aspect = AreaAspect(rawValue: ud.string(forKey: "areaAspect") ?? "") ?? .free {
        didSet { ud.set(aspect.rawValue, forKey: "areaAspect") }
    }
    /// "Stop after" minutes for this recording (0 = off), like the old timer popover.
    @Published var autoStop = 0
    weak var overlay: ScreenshotOverlayView?
}

// MARK: - Toolbar

struct AreaToolbar: View {
    @ObservedObject var model: AreaSelectionModel

    @AppStorage("recordMic")      private var recordMic = false
    @AppStorage("recordWinSound") private var recordWinSound = true
    @AppStorage("cameraOverlay")  private var cameraOverlay = false
    @AppStorage("countdown")      private var countdown = 0

    private var hasSelection: Bool { model.rect != nil }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                aspectMenu
                sizeField("W", value: Int(model.rect?.width ?? 0)) { model.overlay?.setSize(width: CGFloat($0), height: nil) }
                sizeField("H", value: Int(model.rect?.height ?? 0)) { model.overlay?.setSize(width: nil, height: CGFloat($0)) }

                Divider().frame(height: 26).padding(.horizontal, 2)

                HStack(spacing: 0) {
                    toggleButton("mic", label: "Microphone", isOn: $recordMic)
                        .onChange(of: recordMic) { _, _ in Task { await SCContext.performMicCheck() } }
                    deviceMenu("Choose microphone") { MicrophonePicker() }
                }
                toggleButton("speaker.wave.2", label: "System audio", isOn: $recordWinSound)
                HStack(spacing: 0) {
                    toggleButton("video", label: "Camera overlay", isOn: $cameraOverlay)
                        .onChange(of: cameraOverlay) { _, _ in AppDelegate.shared.updateCameraPreview() }
                    deviceMenu("Choose camera") { CameraPicker() }
                }
                timerMenu
                Button { model.overlay?.switchToWindowPicking() } label: { Image(systemName: "macwindow") }
                    .buttonStyle(GlassCircleButtonStyle(diameter: 36, iconSize: 15))
                    .accessibilityLabel("Record a window instead".local)
                    .help("Record a window instead: click the window to record".local)

                Spacer(minLength: 4)

                Button("Cancel") { model.overlay?.cancel() }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .contentShape(Rectangle())
                    .help("Cancel (Esc)".local)
                recordButton
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .frame(width: 720, height: 60)
            .glassCapsule()
        }
        .padding(12) // room for the glass shadow
        .fixedSize()
    }

    private var aspectMenu: some View {
        Menu {
            ForEach(AreaAspect.allCases) { aspect in
                Button {
                    model.overlay?.setAspect(aspect)
                } label: {
                    if aspect == model.aspect { Label(aspect.title, systemImage: "checkmark") } else { Text(aspect.title) }
                }
            }
        } label: {
            Text(model.aspect.title).monospacedDigit()
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Capsule().fill(Color.primary.opacity(0.08)))
        .help("Aspect ratio".local)
    }

    private func sizeField(_ label: String, value: Int, set: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(label).foregroundStyle(.secondary).fixedSize()
            TextField(label, value: Binding(get: { value }, set: set), format: .number.grouping(.never))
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
        .disabled(!hasSelection)
        .opacity(hasSelection ? 1 : 0.5)
        .accessibilityLabel(label == "W" ? "Width".local : "Height".local)
    }

    /// The small chevron beside the mic and camera buttons that picks the device.
    private func deviceMenu(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        Menu(content: content) {
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 16, height: 36)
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
        Menu {
            Picker("Countdown", selection: $countdown) {
                Text("No countdown").tag(0)
                if ![0, 3, 5, 10].contains(countdown) { Text("\(countdown) seconds").tag(countdown) }
                Text("3 seconds").tag(3)
                Text("5 seconds").tag(5)
                Text("10 seconds").tag(10)
            }
            .pickerStyle(.inline)
            Picker("Stop after", selection: $model.autoStop) {
                Text("Don't stop").tag(0)
                ForEach([1, 5, 10, 15, 30, 60], id: \.self) { minutes in
                    Text(String(format: "%d min".local, minutes)).tag(minutes)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "timer")
                if countdown > 0 { Text("\(countdown)s").monospacedDigit() }
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(Capsule().fill(Color.accentColor.opacity(countdown > 0 || model.autoStop > 0 ? 0.15 : 0)))
        .help("Countdown and stop timer".local)
    }

    private var recordButton: some View {
        // The launcher's record button, smaller.
        Button { model.overlay?.record() } label: {
            ZStack {
                Circle().fill(Color(nsColor: .systemRed)).frame(width: 40, height: 40)
                Circle().stroke(.white, lineWidth: 2).frame(width: 14, height: 14)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!hasSelection)
        .opacity(hasSelection ? 1 : 0.5)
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
    /// Smallest area that can be recorded, in points.
    let minimumSelection: CGFloat = 10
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

    /// Keeps the toolbar where the launcher bar sits (bottom centre of the display, just
    /// above the Dock), so it replaces the launcher instead of following the box. The
    /// size badge sits above the selection's top-left corner.
    private func layoutAccessories() {
        guard let toolbarHost, let badgeHost else { return }
        toolbarHost.isHidden = !isActive
        let margin: CGFloat = 16
        let toolbarSize = self.toolbarSize ?? toolbarHost.fittingSize
        if self.toolbarSize == nil, toolbarSize.height > 0 { self.toolbarSize = toolbarSize }
        // Centred on where the launcher bar sits: its 84pt capsule's bottom edge is 80pt
        // above the visible frame's bottom (see AppDelegate.showLauncher). The toolbar's
        // capsule is 60pt, inside 12pt of padding.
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
        let edge: CGFloat = 8, corner: CGFloat = 16
        let dLeft = abs(point.x - rect.minX), dRight = abs(point.x - rect.maxX)
        let dBottom = abs(point.y - rect.minY), dTop = abs(point.y - rect.maxY)
        let alongX = point.x >= rect.minX - edge && point.x <= rect.maxX + edge
        let alongY = point.y >= rect.minY - edge && point.y <= rect.maxY + edge
        if dLeft <= corner && dTop <= corner { return .topLeft }
        if dRight <= corner && dTop <= corner { return .topRight }
        if dLeft <= corner && dBottom <= corner { return .bottomLeft }
        if dRight <= corner && dBottom <= corner { return .bottomRight }
        if dTop <= edge && alongX { return .top }
        if dBottom <= edge && alongX { return .bottom }
        if dLeft <= edge && alongY { return .left }
        if dRight <= edge && alongY { return .right }
        return .none
    }

    /// Origin of the handle's dot, centred on the corner or edge midpoint.
    func controlPointForHandle(_ handle: ResizeHandle, inRect rect: NSRect) -> NSPoint? {
        let half = controlPointSize / 2
        let center: NSPoint
        switch handle {
        case .topLeft: center = NSPoint(x: rect.minX, y: rect.maxY)
        case .top: center = NSPoint(x: rect.midX, y: rect.maxY)
        case .topRight: center = NSPoint(x: rect.maxX, y: rect.maxY)
        case .right: center = NSPoint(x: rect.maxX, y: rect.midY)
        case .bottomRight: center = NSPoint(x: rect.maxX, y: rect.minY)
        case .bottom: center = NSPoint(x: rect.midX, y: rect.minY)
        case .bottomLeft: center = NSPoint(x: rect.minX, y: rect.minY)
        case .left: center = NSPoint(x: rect.minX, y: rect.midY)
        case .none: return nil
        }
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

        if (dragIng || spaceDown), var rect = selectionRect {
            // Move: by the pointer's movement since the last event, kept on screen.
            rect.origin.x = min(max(0, rect.origin.x + currentLocation.x - lastLocation.x), bounds.width - rect.width)
            rect.origin.y = min(max(0, rect.origin.y + currentLocation.y - lastLocation.y), bounds.height - rect.height)
            selectionRect = rect
        } else if activeHandle != .none, var newRect = selectionRect {
            let deltaX = currentLocation.x - lastLocation.x
            let deltaY = currentLocation.y - lastLocation.y
            let minSide: CGFloat = 20
            switch activeHandle {
            case .topLeft:
                newRect.origin.x = min(newRect.maxX - minSide, newRect.origin.x + deltaX)
                newRect.size.width = max(minSide, newRect.size.width - deltaX)
                newRect.size.height = max(minSide, newRect.size.height + deltaY)
            case .top:
                newRect.size.height = max(minSide, newRect.size.height + deltaY)
            case .topRight:
                newRect.size.width = max(minSide, newRect.size.width + deltaX)
                newRect.size.height = max(minSide, newRect.size.height + deltaY)
            case .right:
                newRect.size.width = max(minSide, newRect.size.width + deltaX)
            case .bottomRight:
                newRect.origin.y = min(newRect.maxY - minSide, newRect.origin.y + deltaY)
                newRect.size.width = max(minSide, newRect.size.width + deltaX)
                newRect.size.height = max(minSide, newRect.size.height - deltaY)
            case .bottom:
                newRect.origin.y = min(newRect.maxY - minSide, newRect.origin.y + deltaY)
                newRect.size.height = max(minSide, newRect.size.height - deltaY)
            case .bottomLeft:
                newRect.origin.y = min(newRect.maxY - minSide, newRect.origin.y + deltaY)
                newRect.origin.x = min(newRect.maxX - minSide, newRect.origin.x + deltaX)
                newRect.size.width = max(minSide, newRect.size.width - deltaX)
                newRect.size.height = max(minSide, newRect.size.height - deltaY)
            case .left:
                newRect.origin.x = min(newRect.maxX - minSide, newRect.origin.x + deltaX)
                newRect.size.width = max(minSide, newRect.size.width - deltaX)
            case .none:
                break
            }
            if let ratio { newRect = constrain(newRect, ratio: ratio, handle: activeHandle) }
            selectionRect = newRect.intersection(bounds)
        } else {
            // Draw a new box from the mouse-down point.
            var width = abs(currentLocation.x - initialLocation.x)
            var height = abs(currentLocation.y - initialLocation.y)
            if let ratio {
                if width / max(height, 1) > ratio { width = height * ratio } else { height = width / ratio }
            }
            let x = currentLocation.x >= initialLocation.x ? initialLocation.x : initialLocation.x - width
            let y = currentLocation.y >= initialLocation.y ? initialLocation.y : initialLocation.y - height
            selectionRect = NSRect(x: x, y: y, width: width, height: height).intersection(bounds)
        }
        lastMouseLocation = currentLocation
    }

    override func mouseUp(with event: NSEvent) {
        initialLocation = nil
        activeHandle = .none
        dragIng = false
        // A click outside the box (or a tiny drag) starts a new, near-empty selection.
        // Keep the previous one instead; a zero-width area crashes the recorder.
        if let rect = selectionRect, rect.width < minimumSelection || rect.height < minimumSelection {
            selectionRect = rectAtMouseDown // nil if there was no box yet
        }
        rectAtMouseDown = nil
        rememberSelection()
        updateCursor(at: convert(event.locationInWindow, from: nil))
    }

    /// Applies an aspect ratio after a handle drag, keeping the edge opposite the handle.
    private func constrain(_ rect: NSRect, ratio: CGFloat, handle: ResizeHandle) -> NSRect {
        var r = rect
        switch handle {
        case .top, .bottom:
            // Height leads; width follows, centred.
            let width = r.height * ratio
            r.origin.x = r.midX - width / 2
            r.size.width = width
        case .bottomLeft, .bottomRight:
            // Bottom corners: keep the top edge.
            let height = r.width / ratio
            r.origin.y = r.maxY - height
            r.size.height = height
        default:
            // Top handles and left/right: keep the bottom edge.
            r.size.height = r.width / ratio
        }
        return r
    }

    private func rememberSelection() {
        SCContext.screenArea = selectionRect
    }

    /// TEMPORARY, for the focus log.
    var toolbarFrameForLog: NSRect { toolbarHost.isHidden ? .zero : toolbarHost.frame }

    // MARK: Toolbar actions

    func focusOverlay() { window?.makeFirstResponder(self) }

    /// From the W / H fields. With an aspect ratio, the other side follows. Keeps the
    /// top-left corner where it is.
    func setSize(width: CGFloat?, height: CGFloat?) {
        guard var rect = selectionRect else { return }
        let top = rect.maxY
        var w = width ?? rect.width
        var h = height ?? rect.height
        if let ratio = model.aspect.ratio {
            if width != nil { h = w / ratio } else { w = h * ratio }
        }
        w = min(max(w, minimumSelection), bounds.width)
        h = min(max(h, minimumSelection), bounds.height)
        rect.size = CGSize(width: w, height: h)
        rect.origin.y = top - h
        rect.origin.x = min(rect.origin.x, bounds.width - w)
        rect.origin.y = min(max(rect.origin.y, 0), bounds.height - h)
        selectionRect = rect
        rememberSelection()
    }

    /// From the aspect pop-up: reshapes the current box around its centre.
    func setAspect(_ aspect: AreaAspect) {
        model.aspect = aspect
        guard let ratio = aspect.ratio, var rect = selectionRect else { return }
        var w = rect.width
        var h = w / ratio
        if h > bounds.height * 0.95 { h = bounds.height * 0.95; w = h * ratio }
        if w > bounds.width * 0.95 { w = bounds.width * 0.95; h = w / ratio }
        rect = NSRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
        rect.origin.x = min(max(rect.origin.x, 0), bounds.width - w)
        rect.origin.y = min(max(rect.origin.y, 0), bounds.height - h)
        selectionRect = rect
        rememberSelection()
    }

    func cancel() {
        AppDelegate.shared.closeAreaSelector()
        AppDelegate.shared.returnToLauncherIfCancelled()
    }

    func switchToWindowPicking() {
        // Esc while picking still goes back to the launcher if that's where this began.
        let toLauncher = cancelReturnsToLauncher
        AppDelegate.shared.closeAreaSelector()
        WindowHighlighter.shared.registerMouseMonitor(mode: 1)
        cancelReturnsToLauncher = toLauncher
    }

    func record() {
        // A zero-sized area crashes AVAssetWriter, so refuse it while the selector is open.
        guard let area = selectionRect, area.width >= 1, area.height >= 1, let screen = window?.screen
        else { NSSound.beep(); return }
        if let display = SCContext.availableContent?.displays.first(where: { $0.displayID == screen.displayID }) {
            record(area, on: display, screen: screen)
            return
        }
        // The selector opens before the shareable content has been fetched; fetch it now.
        SCContext.updateAvailableContent {
            DispatchQueue.main.async { [weak self] in
                guard let self, let display = SCContext.availableContent?.displays.first(where: { $0.displayID == screen.displayID })
                else { NSSound.beep(); return }
                self.record(area, on: display, screen: screen)
            }
        }
    }

    private func record(_ area: NSRect, on display: SCDisplay, screen: NSScreen) {
        SCContext.screenArea = area
        let autoStop = model.autoStop
        cancelReturnsToLauncher = false
        AppDelegate.shared.closeAreaSelector()
        closeAllWindow()

        let frame = NSRect(x: Int(area.origin.x + screen.frame.minX - 4),
                           y: Int(area.origin.y + screen.frame.minY - 4),
                           width: Int(area.width + 8), height: Int(area.height + 8))
        let dash = NSWindow(contentRect: frame, styleMask: [.fullSizeContentView], backing: .buffered, defer: false)
        dash.hasShadow = false
        dash.level = .screenSaver
        dash.ignoresMouseEvents = true
        dash.isReleasedWhenClosed = false
        dash.title = "Area Overlayer".local
        dash.backgroundColor = .clear
        dash.contentView = NSHostingView(rootView: DashWindow())
        dash.orderFront(nil)
        AppDelegate.shared.createCountdownPanel(screen: display) {
            SCContext.autoStop = autoStop
            AppDelegate.shared.prepRecord(type: "area", screens: display, windows: nil, applications: nil)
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

    // TEMPORARY (W/H fields losing focus): logs who takes the keyboard, with the caller.
    // Read with: /usr/bin/log show --last 5m --predicate 'subsystem == "codes.kdh.QuickerRecorder" && category == "focus"'
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let done = super.makeFirstResponder(responder)
        focusLog.notice("makeFirstResponder \(String(describing: responder.map { type(of: $0) }), privacy: .public) ok=\(done) active=\(NSApp.isActive)\n\(Thread.callStackSymbols.prefix(12).joined(separator: "\n"), privacy: .public)")
        return done
    }

    override func sendEvent(_ event: NSEvent) {
        guard event.type == .leftMouseDown else { return super.sendEvent(event) }
        let point = overlay.convert(event.locationInWindow, from: nil)
        let hit = overlay.hitTest(overlay.convert(point, to: overlay.superview))
        focusLog.notice("CLICK at \(NSStringFromPoint(point), privacy: .public) toolbar=\(NSStringFromRect(self.overlay.toolbarFrameForLog), privacy: .public) hit=\(hit.map { "\(type(of: $0))" } ?? "nil", privacy: .public) key=\(self.isKeyWindow) appActive=\(NSApp.isActive) clickCount=\(event.clickCount)")
        super.sendEvent(event)
        focusLog.notice("CLICK done fr=\(self.firstResponder.map { "\(type(of: $0))" } ?? "nil", privacy: .public) key=\(self.isKeyWindow)")
    }

    override func resignKey() {
        super.resignKey()
        focusLog.notice("resignKey; key window now \(NSApp.keyWindow?.title ?? "none", privacy: .public) active=\(NSApp.isActive)\n\(Thread.callStackSymbols.prefix(12).joined(separator: "\n"), privacy: .public)")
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
        if event.type == .keyDown && !event.isARepeat { overlay.cancel() }
        return nil
    case 36, 76: // Return, Enter
        guard !editingText else { return event }
        if event.type == .keyDown && !event.isARepeat { overlay.record() }
        return nil
    case 49: // Space
        guard !editingText else { return event }
        overlay.spaceDown = event.type == .keyDown
        return nil
    default:
        return event
    }
}

enum ResizeHandle: CaseIterable {
    case none
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

    static var allCases: [ResizeHandle] {
        return [.none, .topLeft, .top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left]
    }
}

#if DEBUG
// TEMPORARY: clicks the W field with synthetic events and prints what happened.
func runAreaFieldSelfTest() {
    func say(_ items: Any...) { focusLog.notice("\(items.map { "\($0)" }.joined(separator: " "), privacy: .public)") }
    func name(_ o: AnyObject?) -> String { o.map { "\(type(of: $0))" } ?? "nil" }
    func find(_ v: NSView) -> NSTextField? {
        if let t = v as? NSTextField, t.isEditable { return t }
        for s in v.subviews { if let f = find(s) { return f } }
        return nil
    }
    AppDelegate.shared.showAreaSelectorFollowingMouse()
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        guard let window = NSApp.windows.compactMap({ $0 as? ScreenshotWindow }).first(where: { $0.overlay.isActive }) else { say("SELFTEST no active overlay"); exit(1) }
        window.overlay.selectionRect = NSRect(x: 200, y: 300, width: 400, height: 300)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let overlay = window.overlay
            say("SELFTEST key=\(window.isKeyWindow) appActive=\(NSApp.isActive) fr=\(name(window.firstResponder))")
            say("SELFTEST windows above:", NSApp.windows.filter { $0.isVisible && $0.level.rawValue >= window.level.rawValue && $0 !== window }.map { "\($0.title) lvl=\($0.level.rawValue) \($0.frame) ignores=\($0.ignoresMouseEvents)" })
            guard let tf = find(overlay) else { say("SELFTEST no editable field"); exit(1) }
            say("SELFTEST field enabled=\(tf.isEnabled) editable=\(tf.isEditable) hidden=\(tf.isHiddenOrHasHiddenAncestor)")
            let c = tf.convert(NSPoint(x: tf.bounds.midX, y: tf.bounds.midY), to: overlay)
            say("SELFTEST hitTest ->", name(overlay.hitTest(overlay.convert(c, to: overlay.superview))))
            let wp = overlay.convert(c, to: nil)
            let screenPoint = window.convertPoint(toScreen: wp)
            say("SELFTEST window under point:", NSWindow.windowNumber(at: screenPoint, belowWindowWithWindowNumber: 0), "ours:", window.windowNumber)
            let t = ProcessInfo.processInfo.systemUptime
            let down = NSEvent.mouseEvent(with: .leftMouseDown, location: wp, modifierFlags: [], timestamp: t, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            let up = NSEvent.mouseEvent(with: .leftMouseUp, location: wp, modifierFlags: [], timestamp: t, windowNumber: window.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 0)!
            NSApp.postEvent(up, atStart: false)
            window.sendEvent(down)
            say("SELFTEST right after click fr=\(name(window.firstResponder))")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                say("SELFTEST 0.5s later fr=\(name(window.firstResponder)) key=\(window.isKeyWindow)")
                exit(0)
            }
        }
    }
}
#endif
