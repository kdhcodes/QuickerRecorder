//
//  StatusCapsule.swift
//  QuickerRecorderCore
//
//  The menu bar item while recording is one image: [pause] [stop] | 1:23. macOS 27
//  doesn't pass clicks to views inside a status item, so a click is placed by its x
//  position along the image.
//

import CoreGraphics

public enum StatusCapsule {
    /// Width of each control (pause, stop).
    public static let controlWidth: CGFloat = 22
    /// Space before the first control.
    public static let leadingInset: CGFloat = 5

    public enum Part: Equatable, Sendable { case pause, stop, menu }

    /// What a click `x` points from the image's left edge lands on. Without pause
    /// (iPhone recordings) the first control is stop. The time, and anything outside
    /// the image (x < 0), opens the menu.
    public static func part(atX x: CGFloat, canPause: Bool) -> Part {
        guard x >= leadingInset else { return .menu }
        switch (canPause, Int(((x - leadingInset) / controlWidth).rounded(.down))) {
        case (true, 0): return .pause
        case (true, 1), (false, 0): return .stop
        default: return .menu
        }
    }
}
