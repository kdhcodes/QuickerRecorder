//
//  AreaGeometry.swift
//  QuickerRecorderCore
//
//  The area selector's box maths: which handle a point grabs, moving, resizing (with
//  or without an aspect ratio), drawing a new box and typing a size. Rects are in the
//  overlay view's coordinates: bottom-left origin, `bounds` being the whole display.
//

import CoreGraphics

/// An edge or corner of the box that can be dragged, or none.
public enum ResizeHandle: CaseIterable, Sendable {
    case none
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
}

/// Aspect ratios offered by the toolbar's pop-up. The app remembers the raw value.
public enum AreaAspect: String, CaseIterable, Identifiable, Sendable {
    case free, wide = "16:9", standard = "4:3", square = "1:1", portrait = "9:16"

    public var id: String { rawValue }

    /// Width divided by height, or nil for no constraint.
    public var ratio: CGFloat? {
        switch self {
        case .free: return nil
        case .wide: return 16.0 / 9.0
        case .standard: return 4.0 / 3.0
        case .square: return 1
        case .portrait: return 9.0 / 16.0
        }
    }
}

public enum AreaGeometry {
    /// Smallest area that can be recorded, in points. A gesture that leaves a smaller
    /// box restores the one before it (a zero-sized area crashes the writer).
    public static let minimumSelection: CGFloat = 10
    /// Smallest side a handle drag can shrink the box to.
    public static let minimumDragSide: CGFloat = 20
    /// How close to an edge, and to a corner, a point grabs it. Corners win.
    public static let edgeReach: CGFloat = 8
    public static let cornerReach: CGFloat = 16

    public static func isUsable(_ rect: CGRect) -> Bool {
        rect.width >= minimumSelection && rect.height >= minimumSelection
    }

    /// Which edge or corner a point grabs: anywhere within 8pt of an edge, or 16pt of a
    /// corner (corners win), so the box is easy to resize without hunting for the dots.
    public static func handle(at point: CGPoint, in rect: CGRect) -> ResizeHandle {
        let edge = edgeReach, corner = cornerReach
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

    /// The corner or edge midpoint a handle's dot is drawn on.
    public static func center(of handle: ResizeHandle, in rect: CGRect) -> CGPoint? {
        switch handle {
        case .topLeft: return CGPoint(x: rect.minX, y: rect.maxY)
        case .top: return CGPoint(x: rect.midX, y: rect.maxY)
        case .topRight: return CGPoint(x: rect.maxX, y: rect.maxY)
        case .right: return CGPoint(x: rect.maxX, y: rect.midY)
        case .bottomRight: return CGPoint(x: rect.maxX, y: rect.minY)
        case .bottom: return CGPoint(x: rect.midX, y: rect.minY)
        case .bottomLeft: return CGPoint(x: rect.minX, y: rect.minY)
        case .left: return CGPoint(x: rect.minX, y: rect.midY)
        case .none: return nil
        }
    }

    /// Moves the box by the pointer's movement, keeping it on the display.
    public static func moved(_ rect: CGRect, dx: CGFloat, dy: CGFloat, within bounds: CGRect) -> CGRect {
        var r = rect
        r.origin.x = keep(r.origin.x + dx, size: r.width, in: bounds.minX, bounds.maxX)
        r.origin.y = keep(r.origin.y + dy, size: r.height, in: bounds.minY, bounds.maxY)
        return r
    }

    /// Resizes the box by dragging a handle by (dx, dy). The edges the handle doesn't
    /// touch stay put, and neither side goes below `minimumDragSide`. With an aspect
    /// ratio the other side follows (see `constrain`). Clipped to the display.
    public static func resized(_ rect: CGRect, handle: ResizeHandle, dx: CGFloat, dy: CGFloat,
                               ratio: CGFloat?, within bounds: CGRect) -> CGRect {
        var r = rect
        let minSide = minimumDragSide
        let movesLeft = [.topLeft, .bottomLeft, .left].contains(handle)
        let movesRight = [.topRight, .bottomRight, .right].contains(handle)
        let movesTop = [.topLeft, .top, .topRight].contains(handle)
        let movesBottom = [.bottomLeft, .bottom, .bottomRight].contains(handle)
        if movesLeft {
            r.origin.x = min(r.maxX - minSide, r.origin.x + dx)
            r.size.width = max(minSide, r.size.width - dx)
        }
        if movesRight { r.size.width = max(minSide, r.size.width + dx) }
        if movesTop { r.size.height = max(minSide, r.size.height + dy) }
        if movesBottom {
            r.origin.y = min(r.maxY - minSide, r.origin.y + dy)
            r.size.height = max(minSide, r.size.height - dy)
        }
        guard let ratio, handle != .none else { return r.intersection(bounds) }
        r = constrain(r, ratio: ratio, handle: handle)
        // Clipping would lose the ratio, so instead shrink towards the edges that stay
        // put until the box fits on the display.
        if !bounds.contains(r) {
            r = shrunk(r, toward: anchor(of: r, for: handle), toFit: bounds)
            if r.width < minSide || r.height < minSide { return rect }
        }
        return r
    }

    /// The point that stays put while a handle resizes the box with a ratio: the
    /// corner opposite the handle, or for top and bottom, the middle of the other edge.
    static func anchor(of r: CGRect, for handle: ResizeHandle) -> CGPoint {
        switch handle {
        case .top: return CGPoint(x: r.midX, y: r.minY)
        case .bottom: return CGPoint(x: r.midX, y: r.maxY)
        case .topLeft, .left: return CGPoint(x: r.maxX, y: r.minY)
        case .bottomLeft: return CGPoint(x: r.maxX, y: r.maxY)
        case .bottomRight: return CGPoint(x: r.minX, y: r.maxY)
        case .topRight, .right, .none: return CGPoint(x: r.minX, y: r.minY)
        }
    }

    /// `r` scaled about `anchor` (which is inside `bounds`) by the largest factor up to 1
    /// that fits it in `bounds`. Scaling keeps the shape.
    static func shrunk(_ r: CGRect, toward anchor: CGPoint, toFit bounds: CGRect) -> CGRect {
        var scale: CGFloat = 1
        if r.maxX > bounds.maxX, r.maxX > anchor.x { scale = min(scale, (bounds.maxX - anchor.x) / (r.maxX - anchor.x)) }
        if r.minX < bounds.minX, r.minX < anchor.x { scale = min(scale, (anchor.x - bounds.minX) / (anchor.x - r.minX)) }
        if r.maxY > bounds.maxY, r.maxY > anchor.y { scale = min(scale, (bounds.maxY - anchor.y) / (r.maxY - anchor.y)) }
        if r.minY < bounds.minY, r.minY < anchor.y { scale = min(scale, (anchor.y - bounds.minY) / (anchor.y - r.minY)) }
        scale = max(0, scale)
        return CGRect(x: anchor.x + (r.minX - anchor.x) * scale,
                      y: anchor.y + (r.minY - anchor.y) * scale,
                      width: r.width * scale, height: r.height * scale)
    }

    /// Applies an aspect ratio after a handle drag, keeping the edge opposite the handle.
    static func constrain(_ rect: CGRect, ratio: CGFloat, handle: ResizeHandle) -> CGRect {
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

    /// A new box dragged out from `start` to `current`. With an aspect ratio, the shorter
    /// way round wins, so the box stays under the pointer. Clipped to the display.
    public static func drawn(from start: CGPoint, to current: CGPoint, ratio: CGFloat?,
                             within bounds: CGRect) -> CGRect {
        var width = abs(current.x - start.x)
        var height = abs(current.y - start.y)
        if let ratio {
            if width / max(height, 1) > ratio { width = height * ratio } else { height = width / ratio }
        }
        let x = current.x >= start.x ? start.x : start.x - width
        let y = current.y >= start.y ? start.y : start.y - height
        let r = CGRect(x: x, y: y, width: width, height: height)
        // Clipping would lose the ratio: shrink towards where the drag started instead.
        if ratio != nil, !bounds.contains(r) { return shrunk(r, toward: start, toFit: bounds) }
        return r.intersection(bounds)
    }

    /// A size typed in the W or H field (the other is nil). With an aspect ratio the
    /// other side follows. Keeps the top-left corner, moving left or down only to stay
    /// on the display. With no box yet, makes one in the middle of the display, its
    /// other side from the ratio (16:9 when it's free).
    public static func sized(_ rect: CGRect?, width: CGFloat?, height: CGFloat?, ratio: CGFloat?,
                             within bounds: CGRect) -> CGRect {
        guard var r = rect else {
            let ratio = ratio ?? 16 / 9
            let w = min(max(width ?? (height ?? 0) * ratio, minimumSelection), bounds.width)
            let h = min(max(height ?? w / ratio, minimumSelection), bounds.height)
            return CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
        }
        let top = r.maxY
        var w = width ?? r.width
        var h = height ?? r.height
        if let ratio {
            if width != nil { h = w / ratio } else { w = h * ratio }
        }
        w = min(max(w, minimumSelection), bounds.width)
        h = min(max(h, minimumSelection), bounds.height)
        r.size = CGSize(width: w, height: h)
        r.origin.y = keep(top - h, size: h, in: bounds.minY, bounds.maxY)
        r.origin.x = keep(r.origin.x, size: w, in: bounds.minX, bounds.maxX)
        return r
    }

    /// A box reshaped to a new aspect ratio around its centre: keeps its width unless
    /// that would make it taller than 95% of the display (or wider), and stays on it.
    public static func reshaped(_ rect: CGRect, ratio: CGFloat, within bounds: CGRect) -> CGRect {
        var w = rect.width
        var h = w / ratio
        if h > bounds.height * 0.95 { h = bounds.height * 0.95; w = h * ratio }
        if w > bounds.width * 0.95 { w = bounds.width * 0.95; h = w / ratio }
        var r = CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
        r.origin.x = keep(r.origin.x, size: w, in: bounds.minX, bounds.maxX)
        r.origin.y = keep(r.origin.y, size: h, in: bounds.minY, bounds.maxY)
        return r
    }

    /// An origin moved just enough for `size` to fit between `low` and `high`.
    private static func keep(_ origin: CGFloat, size: CGFloat, in low: CGFloat, _ high: CGFloat) -> CGFloat {
        min(max(origin, low), high - size)
    }
}
