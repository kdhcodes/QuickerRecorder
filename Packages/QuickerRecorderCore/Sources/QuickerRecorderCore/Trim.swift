//
//  Trim.swift
//  QuickerRecorderCore
//
//  The trimmer's maths: which files it can open, keeping the in and out points in
//  order, and converting between time and position on the timeline.
//

import CoreGraphics

public enum Trim {
    /// The shortest clip the in and out points can leave, in seconds.
    public static let minimumLength = 0.1

    /// Whether the trimmer can open a file with this extension. AVFoundation can't
    /// write MP3, FLAC or Ogg, and a .qma audio package is a folder.
    public static func canTrim(pathExtension: String) -> Bool {
        ["mp4", "mov", "m4v", "m4a"].contains(pathExtension.lowercased())
    }

    /// Whether stopping the current recording will open the trimmer. Audio-only
    /// recordings end up as .m4a for AAC and ALAC, mixed or not (with the mic unmixed,
    /// its two files are joined into one two-track .m4a), and as MP3, FLAC, Ogg or a
    /// .qma package otherwise, none of which can be trimmed.
    public static func stopWillOpenTrimmer(trimAfterRecord: Bool, recordingPathExtension: String?,
                                           audioOnly: Bool, audioFormat: String) -> Bool {
        guard trimAfterRecord, let ext = recordingPathExtension else { return false }
        if audioOnly { return audioOnlyEndsAsM4A(audioFormat: audioFormat) }
        return canTrim(pathExtension: ext)
    }

    /// Audio-only recordings in these formats end up as one .m4a file.
    public static func audioOnlyEndsAsM4A(audioFormat: String) -> Bool {
        ["aac", "alac"].contains(audioFormat)
    }

    /// A new in point: inside the clip and at least `minimumLength` before the out point.
    public static func start(_ seconds: Double, end: Double, minimumLength: Double = minimumLength) -> Double {
        min(max(seconds, 0), end - minimumLength)
    }

    /// A new out point: inside the clip and at least `minimumLength` after the in point.
    public static func end(_ seconds: Double, start: Double, duration: Double, minimumLength: Double = minimumLength) -> Double {
        max(min(seconds, duration), start + minimumLength)
    }

    /// "1:58.2", or "1:58" without tenths.
    public static func format(_ seconds: Double, tenths: Bool = true) -> String {
        let value = max(0, seconds.isFinite ? seconds : 0)
        let minutes = Int(value) / 60
        let rest = value - Double(minutes * 60)
        return tenths ? String(format: "%d:%04.1f", minutes, rest) : String(format: "%d:%02d", minutes, Int(rest))
    }
}

/// The timeline strip: the clip runs from the left handle's inner edge to the right
/// handle's, the handles sitting outside it, so the strip is inset by a handle's width
/// on each side.
public struct TrimTimelineLayout: Sendable {
    public var width: CGFloat
    public var handleWidth: CGFloat
    public var duration: Double

    public init(width: CGFloat, handleWidth: CGFloat, duration: Double) {
        self.width = width
        self.handleWidth = handleWidth
        self.duration = duration
    }

    /// The width the clip is drawn across.
    public var inner: CGFloat { max(1, width - handleWidth * 2) }

    /// Where on the strip a time is.
    public func x(for seconds: Double) -> CGFloat {
        guard duration > 0 else { return handleWidth }
        return handleWidth + CGFloat(seconds / duration) * inner
    }

    /// The time at a position on the strip; positions outside the clip give its ends.
    public func time(at x: CGFloat) -> Double {
        Double(min(max(x - handleWidth, 0), inner) / inner) * duration
    }
}
