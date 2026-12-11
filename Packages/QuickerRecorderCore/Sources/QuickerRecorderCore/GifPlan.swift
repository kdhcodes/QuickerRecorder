//
//  GifPlan.swift
//  QuickerRecorderCore
//
//  Which frames of a clip go into a GIF, and at what size. The encoding itself
//  (AVFoundation for the frames, ImageIO for the file) is in the app.
//

public struct GifPlan: Equatable, Sendable {
    /// Frames per second. GIF frame delays are in hundredths of a second, so 15 fps
    /// (about 6.67 hundredths) plays slightly fast; viewers round anyway.
    public static let defaultFPS = 15.0
    /// Widest the GIF gets, in pixels: plenty for chat and issue trackers, and it keeps
    /// the file a manageable size.
    public static let defaultMaxWidth = 800

    public let width: Int
    public let height: Int
    /// Seconds into the clip of each frame, from `start`, one every `delay`.
    public let frameTimes: [Double]
    /// Seconds each frame shows for.
    public let delay: Double

    /// - Parameters:
    ///   - start, end: the part of the clip to use, in seconds.
    ///   - sourceWidth, sourceHeight: the video's size as shown (after rotation).
    public init(start: Double, end: Double, sourceWidth: Double, sourceHeight: Double,
                fps: Double = defaultFPS, maxWidth: Int = defaultMaxWidth) {
        let fps = max(1, fps)
        let scale = sourceWidth > Double(maxWidth) ? Double(maxWidth) / sourceWidth : 1
        width = max(1, Int((sourceWidth * scale).rounded()))
        height = max(1, Int((sourceHeight * scale).rounded()))
        delay = 1 / fps
        let length = max(0, end - start)
        let count = max(1, Int((length * fps).rounded(.up)))
        frameTimes = (0..<count).map { start + Double($0) / fps }
    }
}
