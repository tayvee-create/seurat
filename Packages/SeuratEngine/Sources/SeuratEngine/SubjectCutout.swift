/// Cutting the subject of a picture out of its background, given a mask of which
/// pixels are the subject (from the system's subject finder, the one behind lifting
/// a subject out of a photo). The mask has one byte per pixel: 255 is subject,
/// 0 is background, and values between are soft edges such as hair.
public enum SubjectCutout {
    /// Below this, a mask value counts as background when finding the subject's box.
    static let threshold: UInt8 = 8

    /// The subject on its own: background pixels made see-through and soft edges
    /// partly see-through. Pixels already see-through stay so.
    public static func subject(of bitmap: Bitmap, mask: [UInt8]) -> Bitmap {
        precondition(mask.count == bitmap.pixels.count, "One mask value per pixel")
        var out = bitmap
        for i in out.pixels.indices {
            out.pixels[i] = scaled(out.pixels[i], by: mask[i])
        }
        return out
    }

    /// The picture with its background replaced by `fill`, keeping soft edges
    /// blended into it. Pixels that were see-through (outside a free-form
    /// selection) stay see-through, so stamping the result changes only the
    /// selected area.
    public static func removingBackground(of bitmap: Bitmap, mask: [UInt8], fill: Color32) -> Bitmap {
        precondition(mask.count == bitmap.pixels.count, "One mask value per pixel")
        var out = bitmap
        let under = fill.argb | 0xFF00_0000
        for i in out.pixels.indices {
            let pixel = out.pixels[i]
            let coverage = UInt8(pixel >> 24)
            // The subject laid over the fill, then cut back to the pixel's own coverage.
            let opaque = Bitmap.composite(scaled(pixel, by: mask[i]), over: under)
            out.pixels[i] = scaled(opaque, by: coverage)
        }
        return out
    }

    /// The smallest rectangle holding the subject, or nil if the mask is empty.
    public static func subjectBounds(of mask: [UInt8], width: Int, height: Int) -> PixelRect? {
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            let row = y * width
            for x in 0..<width where mask[row + x] >= threshold {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return PixelRect(PixelPoint(x: minX, y: minY), PixelPoint(x: maxX, y: maxY))
    }

    /// A premultiplied pixel with every channel, alpha included, scaled by `amount`/255.
    @inline(__always)
    static func scaled(_ pixel: UInt32, by amount: UInt8) -> UInt32 {
        if amount == 255 { return pixel }
        if amount == 0 { return 0 }
        let a = UInt32(amount)
        func channel(_ shift: UInt32) -> UInt32 {
            ((((pixel >> shift) & 0xFF) * a + 127) / 255) << shift
        }
        return channel(24) | channel(16) | channel(8) | channel(0)
    }
}
