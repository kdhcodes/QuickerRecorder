//
//  GifMaker.swift
//  QuickerRecorder
//
//  Turns part of a recording into a looping GIF with macOS's own tools: AVFoundation
//  reads the frames, ImageIO writes the GIF. GifPlan (QuickerRecorderCore) decides
//  which frames and what size.
//

import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import QuickerRecorderCore

enum GifMaker {
    enum Failure: LocalizedError {
        case noVideo, noFrames, cannotWrite
        var errorDescription: String? {
            switch self {
            case .noVideo: return "The recording has no video."
            case .noFrames: return "No frames could be read from the recording."
            case .cannotWrite: return "The GIF couldn't be written."
            }
        }
    }

    /// Writes `start`…`end` (seconds) of `asset` as a looping GIF at `destination`.
    static func make(from asset: AVAsset, start: Double, end: Double, to destination: URL) async throws {
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Failure.noVideo }
        let (size, transform) = try await track.load(.naturalSize, .preferredTransform)
        let shown = size.applying(transform)
        let plan = GifPlan(start: start, end: end, sourceWidth: abs(shown.width), sourceHeight: abs(shown.height))

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: plan.width, height: plan.height)
        // Any frame within half a GIF frame will do: much faster than exact frames.
        let tolerance = CMTime(seconds: plan.delay / 2, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        let times = plan.frameTimes.map { CMTime(seconds: $0, preferredTimescale: 600) }
        guard let gif = CGImageDestinationCreateWithURL(destination as CFURL, UTType.gif.identifier as CFString, times.count, nil)
        else { throw Failure.cannotWrite }
        CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let frameProperties = [kCGImagePropertyGIFDictionary: [
            kCGImagePropertyGIFDelayTime: plan.delay,
            kCGImagePropertyGIFUnclampedDelayTime: plan.delay,
        ]] as CFDictionary

        // Every planned frame gets an image, so the GIF keeps its timing: one that can't
        // be read (past the last video frame, say) repeats the frame before it.
        var previous: CGImage?
        var missingAtStart = 0
        for await result in generator.images(for: times) {
            if let image = try? result.image { previous = image }
            guard let image = previous else { missingAtStart += 1; continue }
            for _ in 0..<missingAtStart { CGImageDestinationAddImage(gif, image, frameProperties) }
            missingAtStart = 0
            CGImageDestinationAddImage(gif, image, frameProperties)
        }
        guard previous != nil else { throw Failure.noFrames }
        guard CGImageDestinationFinalize(gif) else { throw Failure.cannotWrite }
    }
}
