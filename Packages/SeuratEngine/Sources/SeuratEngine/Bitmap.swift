/// An opaque 32-bit colour, packed as 0xAARRGGBB.
public struct Color32: Hashable, Sendable {
    public var argb: UInt32

    public init(argb: UInt32) {
        self.argb = argb
    }

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        argb = 0xFF00_0000 | UInt32(red) << 16 | UInt32(green) << 8 | UInt32(blue)
    }

    public var red: UInt8 { UInt8(truncatingIfNeeded: argb >> 16) }
    public var green: UInt8 { UInt8(truncatingIfNeeded: argb >> 8) }
    public var blue: UInt8 { UInt8(truncatingIfNeeded: argb) }

    public static let black = Color32(red: 0, green: 0, blue: 0)
    public static let white = Color32(red: 255, green: 255, blue: 255)
}

/// A pixel coordinate; (0, 0) is the top-left of the image.
public struct PixelPoint: Hashable, Sendable {
    public var x: Int
    public var y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }
}

/// A fixed-size grid of pixels. Everything is drawn aliased, pixel by pixel, the way
/// classic bitmap painters work — there is deliberately no anti-aliasing anywhere.
///
/// Pixels are stored row-major, top row first. In memory each UInt32 is B,G,R,A on
/// little-endian hardware, which maps directly onto Core Graphics' 32-bit-little
/// alpha-first layout with no conversion.
public struct Bitmap: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public internal(set) var pixels: [UInt32]

    public init(width: Int, height: Int, fill: Color32 = .white) {
        precondition(width > 0 && height > 0, "Bitmap must be at least 1×1")
        self.width = width
        self.height = height
        pixels = Array(repeating: fill.argb, count: width * height)
    }

    public func contains(_ p: PixelPoint) -> Bool {
        p.x >= 0 && p.y >= 0 && p.x < width && p.y < height
    }

    /// The colour at `p`, or nil if `p` is outside the image.
    public subscript(p: PixelPoint) -> Color32? {
        contains(p) ? Color32(argb: pixels[p.y * width + p.x]) : nil
    }

    /// Sets one pixel. Points outside the image are ignored, so tools can draw
    /// shapes that run off the edge without clipping them first.
    public mutating func setPixel(_ p: PixelPoint, to color: Color32) {
        guard contains(p) else { return }
        pixels[p.y * width + p.x] = color.argb
    }

    /// A one-pixel-wide Bresenham line, both endpoints included.
    public mutating func drawLine(from a: PixelPoint, to b: PixelPoint, color: Color32) {
        let dx = abs(b.x - a.x), sx = a.x < b.x ? 1 : -1
        let dy = -abs(b.y - a.y), sy = a.y < b.y ? 1 : -1
        var err = dx + dy
        var p = a
        while true {
            setPixel(p, to: color)
            if p == b { return }
            let e2 = 2 * err
            if e2 >= dy { err += dy; p.x += sx }
            if e2 <= dx { err += dx; p.y += sy }
        }
    }
}
