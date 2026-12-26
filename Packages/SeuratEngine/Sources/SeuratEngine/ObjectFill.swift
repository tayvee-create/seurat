import Foundation

/// Erases marked objects, filling in what might have been behind them. The filling
/// is done by a model that looks at a 512 × 512 picture with a hole in it, so each
/// object is cut out with some of its surroundings, scaled to that size, filled, and
/// blended back in. Everything away from the marks is left exactly as it was.
public enum ObjectFill {
    /// The model's picture size.
    public static let side = 512

    /// Everything was marked, so there's nothing to go on.
    public struct NothingLeft: Error {}

    /// `picture` with what's marked erased.
    ///
    /// `fill` is the model: it gets a 512 × 512 picture and which of its pixels are
    /// known (1) rather than to be filled (0), and returns the whole picture filled.
    /// `sharpen` enlarges a fill that has to be stretched to fit a big photo, which
    /// would otherwise look soft; without it the fill is just smoothed up to size.
    /// `progress` hears the fraction done after each object.
    public static func erase(_ marks: ObjectMarks, from picture: Bitmap, progress: (Double) -> Void = { _ in },
                             sharpen: ((Bitmap) throws -> Bitmap)? = nil,
                             fill: (Bitmap, [UInt8]) throws -> Bitmap) throws -> Bitmap {
        precondition(marks.width == picture.width && marks.height == picture.height, "The marks are for this picture")
        var out = picture
        var waiting = marks.mask                // what's still to be erased
        let objects = Objects(marks)
        for (number, box) in objects.boxes.enumerated() {
            let area = surroundings(of: box, in: picture)
            let width = area.width, height = area.height
            // The object, and any others in view that haven't been erased yet: the
            // model mustn't take those for background either.
            var own = [UInt8](repeating: 0, count: width * height), others = own
            for y in 0..<height {
                for x in 0..<width {
                    let px = area.minX + x, py = area.minY + y
                    guard waiting[py * picture.width + px] != 0 else { continue }
                    if objects.number(at: px, py) == number { own[y * width + x] = 1 } else { others[y * width + x] = 1 }
                }
            }
            // Outlines are never exact, and a rim of the object left behind would be
            // copied inwards, so take a little more than was marked.
            let grow = min(max(max(box.width, box.height) / 30, 4), 60)
            own = grown(own, width: width, height: height, by: grow)
            others = grown(others, width: width, height: height, by: grow)
            var known = own
            for i in known.indices { known[i] = own[i] | others[i] == 0 ? 1 : 0 }
            guard known.contains(1) else { throw NothingLeft() }

            let small = scaled(out.cropped(to: area), width: side, height: side)
            var filled = try fill(small, shrunk(known, width: width, height: height))
            precondition(filled.width == side && filled.height == side, "The model fills 512 × 512 pictures")
            if let sharpen, max(width, height) * 4 > side * 5 { filled = try sharpen(filled) }
            filled = scaled(filled, width: width, height: height)
            addGrain(to: &filled, where: own, known: known, like: out, at: area, block: max(32, 16 * max(width, height) / side))

            // Softened at the rim, so the join doesn't show.
            let weight = softened(own, width: width, height: height, radius: max(1, max(width, height) / side))
            for y in 0..<height {
                for x in 0..<width where weight[y * width + x] != 0 {
                    let i = (area.minY + y) * picture.width + area.minX + x
                    out.pixels[i] = blend(filled.pixels[y * width + x], over: out.pixels[i], weight[y * width + x])
                }
            }
            for y in box.minY...box.maxY {
                for x in box.minX...box.maxX where objects.number(at: x, y) == number { waiting[y * picture.width + x] = 0 }
            }
            progress(Double(number + 1) / Double(objects.boxes.count))
        }
        return out
    }

    /// The part of the picture the model sees to erase what's in `box`: nearly twice
    /// its size, and never less than the model's own size, so small things are filled
    /// at full sharpness. Slides inwards at the picture's edges.
    static func surroundings(of box: PixelRect, in picture: Bitmap) -> PixelRect {
        let wanted = max(side, max(box.width, box.height) * 9 / 5)
        let width = min(wanted, picture.width), height = min(wanted, picture.height)
        let x = min(max((box.minX + box.maxX + 1 - width) / 2, 0), picture.width - width)
        let y = min(max((box.minY + box.maxY + 1 - height) / 2, 0), picture.height - height)
        return PixelRect(origin: PixelPoint(x: x, y: y), width: width, height: height)
    }

    /// The marks split into separate objects, each filled on its own: two small
    /// things at opposite ends of a photo shouldn't be filled as one enormous one.
    /// Marks near each other count as one object. Worked out on a coarse grid of
    /// squares, which is quick on big photos.
    struct Objects {
        private(set) var boxes: [PixelRect] = []
        private let cell: Int, columns: Int
        private var numbers: [Int]

        init(_ marks: ObjectMarks) {
            cell = max(8, max(marks.width, marks.height) / 256)
            columns = (marks.width + cell - 1) / cell
            let rows = (marks.height + cell - 1) / cell
            var cells = [PixelRect?](repeating: nil, count: columns * rows)
            numbers = [Int](repeating: -1, count: cells.count)
            for y in 0..<marks.height {
                for x in 0..<marks.width where marks.mask[y * marks.width + x] != 0 {
                    let i = y / cell * columns + x / cell, pixel = PixelRect(PixelPoint(x: x, y: y), PixelPoint(x: x, y: y))
                    cells[i] = cells[i].map { $0.union(pixel) } ?? pixel
                }
            }
            for start in cells.indices where cells[start] != nil && numbers[start] < 0 {
                var box = cells[start]!, queue = [start]
                numbers[start] = boxes.count
                while let i = queue.popLast() {
                    box = box.union(cells[i]!)
                    let cx = i % columns, cy = i / columns
                    for ny in max(cy - 1, 0)...min(cy + 1, rows - 1) {
                        for nx in max(cx - 1, 0)...min(cx + 1, columns - 1) {
                            let n = ny * columns + nx
                            if cells[n] != nil, numbers[n] < 0 {
                                numbers[n] = boxes.count
                                queue.append(n)
                            }
                        }
                    }
                }
                boxes.append(box)
            }
        }

        /// Which object the marked pixel at (x, y) belongs to.
        func number(at x: Int, _ y: Int) -> Int { numbers[y / cell * columns + x / cell] }
    }

    /// Gives a fill the fine grain of the photo round it (tarmac, film grain, camera
    /// noise), which the model and the stretching smooth away; without it the fill
    /// shows as a smooth patch. The fill covers the surroundings too, so comparing it
    /// with the photo there shows exactly what was smoothed away. Squares of that are
    /// laid over the hole, each from a random place nearby, overlapping and faded into
    /// each other so no pattern shows.
    private static func addGrain(to filled: inout Bitmap, where hole: [UInt8], known: [UInt8], like picture: Bitmap,
                                 at area: PixelRect, block: Int) {
        let width = filled.width, height = filled.height, half = block / 2
        struct Patch { var x: Int, y: Int, mean: SIMD3<Float>, strength: Float }
        func lost(_ x: Int, _ y: Int) -> SIMD3<Float> {
            let was = picture.pixels[(area.minY + y) * picture.width + area.minX + x], now = filled.pixels[y * width + x]
            func channel(_ shift: UInt32) -> Float { Float(was >> shift & 0xFF) - Float(now >> shift & 0xFF) }
            return SIMD3(channel(16), channel(8), channel(0))
        }
        // Squares of the surroundings with nothing marked in them.
        var patches: [Patch] = []
        for y in stride(from: 0, through: height - block, by: half) {
            search: for x in stride(from: 0, through: width - block, by: half) {
                var sum = SIMD3<Float>.zero, squares = SIMD3<Float>.zero
                for py in y..<y + block {
                    for px in x..<x + block {
                        if known[py * width + px] == 0 { continue search }
                        let value = lost(px, py)
                        sum += value; squares += value * value
                    }
                }
                let n = Float(block * block), mean = sum / n
                patches.append(Patch(x: x, y: y, mean: mean, strength: (squares / n - mean * mean).sum()))
            }
        }
        guard !patches.isEmpty else { return }

        // The same every time, so erasing again after an undo looks the same.
        var seed: UInt64 = 0x5EA7
        func random(_ count: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(count))
        }
        // Neighbouring squares' fades add up evenly for something as random as grain.
        let fade = (0..<block).map { Float(sin(.pi * (Double($0) + 0.5) / Double(block))) }
        var grain = [SIMD3<Float>](repeating: .zero, count: width * height)
        for y in stride(from: -half, to: height, by: half) {
            for x in stride(from: -half, to: width, by: half) {
                let rows = max(y, 0)..<min(y + block, height), columns = max(x, 0)..<min(x + block, width)
                guard rows.contains(where: { row in columns.contains { hole[row * width + $0] != 0 } }) else { continue }
                // From nearby, as grain differs across a photo, and only from squares
                // about as plain as the plainest there: the others hold an edge, such
                // as a door frame's, which would show as a scratch.
                func distance(_ p: Patch) -> Int { (p.x - x) * (p.x - x) + (p.y - y) * (p.y - y) }
                let near = (0..<120).map { _ in patches[random(patches.count)] }.sorted { distance($0) < distance($1) }.prefix(12)
                    .sorted { $0.strength < $1.strength }
                let plain = near[min(2, near.count - 1)].strength * 1.5
                let calm = near.prefix { $0.strength <= plain }
                let from = calm[random(calm.count)]
                // Grain rarely strays far; anything that does is part of something.
                let most = SIMD3<Float>(repeating: 3 * (plain / 3).squareRoot())
                for row in rows {
                    for column in columns where hole[row * width + column] != 0 {
                        grain[row * width + column] += (lost(from.x + column - x, from.y + row - y) - from.mean).clamped(lowerBound: -most, upperBound: most)
                            * (fade[row - y] * fade[column - x])
                    }
                }
            }
        }
        for i in hole.indices where hole[i] != 0 {
            let pixel = filled.pixels[i], extra = grain[i]
            func channel(_ shift: UInt32, _ add: Float) -> UInt32 {
                UInt32(min(max(Float(pixel >> shift & 0xFF) + add, 0), 255).rounded()) << shift
            }
            filled.pixels[i] = pixel & 0xFF00_0000 | channel(16, extra.x) | channel(8, extra.y) | channel(0, extra.z)
        }
    }

    /// `mask` spread outwards by `distance` pixels in every direction.
    static func grown(_ mask: [UInt8], width: Int, height: Int, by distance: Int) -> [UInt8] {
        var across = mask
        for y in 0..<height {
            var left = 0                        // pixels still to be marked after a marked one
            for x in 0..<width {
                if mask[y * width + x] != 0 { left = distance } else if left > 0 { across[y * width + x] = 1; left -= 1 }
            }
            left = 0
            for x in stride(from: width - 1, through: 0, by: -1) {
                if mask[y * width + x] != 0 { left = distance } else if left > 0 { across[y * width + x] = 1; left -= 1 }
            }
        }
        var out = across
        for x in 0..<width {
            var left = 0
            for y in 0..<height {
                if across[y * width + x] != 0 { left = distance } else if left > 0 { out[y * width + x] = 1; left -= 1 }
            }
            left = 0
            for y in stride(from: height - 1, through: 0, by: -1) {
                if across[y * width + x] != 0 { left = distance } else if left > 0 { out[y * width + x] = 1; left -= 1 }
            }
        }
        return out
    }

    /// Which of the model's pixels are known: only those made entirely of known
    /// pixels, so none of the object shows through.
    private static func shrunk(_ known: [UInt8], width: Int, height: Int) -> [UInt8] {
        var out = [UInt8](repeating: 1, count: side * side)
        for y in 0..<side {
            let y0 = y * height / side, y1 = max((y + 1) * height / side, y0 + 1)
            for x in 0..<side {
                let x0 = x * width / side, x1 = max((x + 1) * width / side, x0 + 1)
                search: for sy in y0..<y1 {
                    for sx in x0..<x1 where known[sy * width + sx] == 0 {
                        out[y * side + x] = 0
                        break search
                    }
                }
            }
        }
        return out
    }

    /// Resized smoothly, averaging every pixel when shrinking (a plain resize skips
    /// some, which makes fine detail such as grass shimmer).
    static func scaled(_ bitmap: Bitmap, width: Int, height: Int) -> Bitmap {
        if bitmap.width == width, bitmap.height == height { return bitmap }
        guard bitmap.width > width || bitmap.height > height else {
            return stretched(bitmap, width: width, height: height)
        }
        var out = Bitmap(width: width, height: height)
        for y in 0..<height {
            let y0 = y * bitmap.height / height, y1 = max((y + 1) * bitmap.height / height, y0 + 1)
            for x in 0..<width {
                let x0 = x * bitmap.width / width, x1 = max((x + 1) * bitmap.width / width, x0 + 1)
                var a = 0, r = 0, g = 0, b = 0
                for sy in y0..<y1 {
                    for sx in x0..<x1 {
                        let p = bitmap.pixels[sy * bitmap.width + sx]
                        a += Int(p >> 24); r += Int(p >> 16 & 0xFF); g += Int(p >> 8 & 0xFF); b += Int(p & 0xFF)
                    }
                }
                let n = (y1 - y0) * (x1 - x0), half = n / 2
                out.pixels[y * width + x] = UInt32((a + half) / n) << 24 | UInt32((r + half) / n) << 16
                    | UInt32((g + half) / n) << 8 | UInt32((b + half) / n)
            }
        }
        return out
    }

    /// Enlarged smoothly, holding the edge pixels outwards. A plain resize fades to
    /// see-through at the edges, which would show where an object touched the edge
    /// of the picture.
    private static func stretched(_ bitmap: Bitmap, width: Int, height: Int) -> Bitmap {
        var out = Bitmap(width: width, height: height)
        // Positions in 256ths of a pixel, so it's all whole-number sums.
        func position(_ i: Int, _ from: Int, _ to: Int) -> (Int, Int, Int) {
            let at = max(((2 * i + 1) * from * 256 / to - 256) / 2, 0), low = min(at >> 8, from - 1)
            return (low, min(low + 1, from - 1), at & 0xFF)
        }
        let columns = (0..<width).map { position($0, bitmap.width, width) }
        for y in 0..<height {
            let (y0, y1, ty) = position(y, bitmap.height, height)
            for x in 0..<width {
                let (x0, x1, tx) = columns[x]
                let p00 = bitmap.pixels[y0 * bitmap.width + x0], p10 = bitmap.pixels[y0 * bitmap.width + x1]
                let p01 = bitmap.pixels[y1 * bitmap.width + x0], p11 = bitmap.pixels[y1 * bitmap.width + x1]
                func channel(_ shift: UInt32) -> UInt32 {
                    let top = Int(p00 >> shift & 0xFF) * (256 - tx) + Int(p10 >> shift & 0xFF) * tx
                    let bottom = Int(p01 >> shift & 0xFF) * (256 - tx) + Int(p11 >> shift & 0xFF) * tx
                    return UInt32((top * (256 - ty) + bottom * ty + 32768) >> 16) << shift
                }
                out.pixels[y * width + x] = channel(24) | channel(16) | channel(8) | channel(0)
            }
        }
        return out
    }

    /// A 0-or-1 mask as weights up to 255, blurred by `radius` pixels.
    private static func softened(_ mask: [UInt8], width: Int, height: Int, radius: Int) -> [UInt8] {
        func pass(_ from: [UInt8], count: Int, length: Int, step: Int, next: Int) -> [UInt8] {
            var out = from
            for line in 0..<count {
                let start = line * next
                var sum = 0, n = 0
                for i in 0..<min(radius, length) { sum += Int(from[start + i * step]); n += 1 }
                for i in 0..<length {
                    if i + radius < length { sum += Int(from[start + (i + radius) * step]); n += 1 }
                    if i - radius - 1 >= 0 { sum -= Int(from[start + (i - radius - 1) * step]); n -= 1 }
                    out[start + i * step] = UInt8((sum + n / 2) / n)
                }
            }
            return out
        }
        let full = mask.map { $0 == 0 ? UInt8(0) : 255 }
        let across = pass(full, count: height, length: width, step: 1, next: width)
        return pass(across, count: width, length: height, step: width, next: 1)
    }

    /// `top` laid over `bottom` at `weight`/255 strength.
    @inline(__always)
    static func blend(_ top: UInt32, over bottom: UInt32, _ weight: UInt8) -> UInt32 {
        let w = UInt32(weight), rest = 255 - w
        func channel(_ shift: UInt32) -> UInt32 {
            (((top >> shift & 0xFF) * w + (bottom >> shift & 0xFF) * rest + 127) / 255) << shift
        }
        return channel(24) | channel(16) | channel(8) | channel(0)
    }
}
