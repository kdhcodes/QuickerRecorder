//
//  H264Fitting.swift
//  QuickerRecorderCore
//
//  The hardware H.264 encoder refuses some sizes (very large ones, and some odd
//  shapes), and the software one is far slower. This finds the largest size, at the
//  same shape, that the hardware accepts. The check itself is passed in, so the maths
//  can be tested without an encoder.
//

public enum H264Fitting {
    /// Rounds down to an even number of pixels, at least 2: encoders need even sizes.
    public static func even(_ value: Double) -> Int { max(2, Int(value) / 2 * 2) }

    /// The size to record at. Big sizes first get fitted inside 4096 × 2304 (2304 ×
    /// 4096 portrait), then shrink by 10% at a time until `accepts` says yes. If nothing
    /// down to a quarter of the size works, records at full size and lets the system
    /// fall back to the software encoder.
    public static func fit(width: Int, height: Int, accepts: (_ width: Int, _ height: Int) -> Bool) -> (width: Int, height: Int) {
        let w = Double(width), h = Double(height)
        var scale = 1.0
        let limit = w >= h ? (4096.0, 2304.0) : (2304.0, 4096.0)
        if w > limit.0 || h > limit.1 { scale = min(limit.0 / w, limit.1 / h) }
        while scale > 0.25 && !accepts(even(w * scale), even(h * scale)) {
            scale *= 0.9
        }
        if scale <= 0.25 { scale = 1 }
        return (even(w * scale), even(h * scale))
    }
}
