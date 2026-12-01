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

/// A fixed-size grid of pixels. The drawing here is aliased, pixel by pixel, the way
/// classic bitmap painters work; anti-aliased versions live in Bitmap+Smooth.
///
/// Pixels are stored row-major, top row first. In memory each UInt32 is B,G,R,A on
/// little-endian hardware, which maps directly onto Core Graphics' 32-bit-little
/// alpha-first layout with no conversion.
public struct Bitmap: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public internal(set) var pixels: [UInt32]

    /// A bitmap of ready-made premultiplied 0xAARRGGBB pixels, row by row.
    public init(width: Int, height: Int, pixels: [UInt32]) {
        precondition(pixels.count == width * height, "One pixel per place")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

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

    /// A Bresenham line, both endpoints included. Wider lines stamp a pen at every
    /// step: round (see `penOffsets`), or a solid square for the pencil.
    public mutating func drawLine(from a: PixelPoint, to b: PixelPoint, color: Color32, width: Int = 1, squarePen: Bool = false) {
        let pen = squarePen ? Self.squarePenOffsets(size: width) : Self.penOffsets(diameter: width)
        Self.forEachLinePoint(from: a, to: b) { p in
            for offset in pen {
                setPixel(PixelPoint(x: p.x + offset.x, y: p.y + offset.y), to: color)
            }
        }
    }

    /// Fills the rectangle with its top-left at `origin`, clipped to the image.
    public mutating func fillRect(origin: PixelPoint, width w: Int, height h: Int, color: Color32) {
        replaceRect(origin: origin, width: w, height: h, with: color) { _ in true }
    }

    /// Recolours the pixels in the rectangle for which `shouldReplace` is true.
    public mutating func replaceRect(origin: PixelPoint, width w: Int, height h: Int, with color: Color32,
                                     where shouldReplace: (Color32) -> Bool) {
        let x0 = max(origin.x, 0), x1 = min(origin.x + w, width)
        let y0 = max(origin.y, 0), y1 = min(origin.y + h, height)
        guard x0 < x1, y0 < y1 else { return }
        for y in y0..<y1 {
            for x in x0..<x1 where shouldReplace(Color32(argb: pixels[y * width + x])) {
                pixels[y * width + x] = color.argb
            }
        }
    }

    /// Flood-fills the 4-connected area of `start`'s exact colour, as Paint's
    /// fill-with-colour does (no tolerance). Scanline fill, so large areas stay fast.
    public mutating func floodFill(from start: PixelPoint, with color: Color32) {
        guard let target = self[start]?.argb, target != color.argb else { return }
        let fill = color.argb
        var stack = [start]
        while let seed = stack.popLast() {
            let row = seed.y * width
            guard pixels[row + seed.x] == target else { continue }
            var x = seed.x
            while x > 0, pixels[row + x - 1] == target { x -= 1 }
            var spanAbove = false, spanBelow = false
            while x < width, pixels[row + x] == target {
                pixels[row + x] = fill
                if seed.y > 0 {
                    let matches = pixels[row - width + x] == target
                    if matches, !spanAbove { stack.append(PixelPoint(x: x, y: seed.y - 1)) }
                    spanAbove = matches
                }
                if seed.y < height - 1 {
                    let matches = pixels[row + width + x] == target
                    if matches, !spanBelow { stack.append(PixelPoint(x: x, y: seed.y + 1)) }
                    spanBelow = matches
                }
                x += 1
            }
        }
    }

    /// Every pixel on the Bresenham line from `a` to `b`, endpoints included.
    static func forEachLinePoint(from a: PixelPoint, to b: PixelPoint, _ body: (PixelPoint) -> Void) {
        let dx = abs(b.x - a.x), sx = a.x < b.x ? 1 : -1
        let dy = -abs(b.y - a.y), sy = a.y < b.y ? 1 : -1
        var err = dx + dy
        var p = a
        while true {
            body(p)
            if p == b { return }
            let e2 = 2 * err
            if e2 >= dy { err += dy; p.x += sx }
            if e2 <= dx { err += dx; p.y += sy }
        }
    }

    static func squarePenOffsets(size: Int) -> [PixelPoint] {
        (0..<max(size, 1)).flatMap { y in
            (0..<max(size, 1)).map { x in PixelPoint(x: x - size / 2, y: y - size / 2) }
        }
    }

    /// The pixels of a round pen of the given diameter, relative to its hot spot.
    /// Diameters up to 3 are solid squares; 4 and 5 lose their corners.
    static func penOffsets(diameter: Int) -> [PixelPoint] {
        guard diameter > 1 else { return [PixelPoint(x: 0, y: 0)] }
        let centre = Double(diameter - 1) / 2
        let radiusSquared = Double(diameter * diameter) / 4
        var offsets: [PixelPoint] = []
        for y in 0..<diameter {
            for x in 0..<diameter {
                let dx = Double(x) - centre, dy = Double(y) - centre
                if dx * dx + dy * dy <= radiusSquared {
                    offsets.append(PixelPoint(x: x - diameter / 2, y: y - diameter / 2))
                }
            }
        }
        return offsets
    }
}
