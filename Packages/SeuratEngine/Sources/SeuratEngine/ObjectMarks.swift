/// Which pixels Erase Object is going to erase: objects picked with a click, and
/// parts marked by brushing over them. Nothing in the picture changes until the
/// marks are erased, so they can be added to and taken away from freely.
public struct ObjectMarks: Equatable, Sendable {
    public let width: Int
    public let height: Int
    /// One byte per pixel: 1 is marked.
    private(set) var mask: [UInt8]
    /// The smallest rectangle holding every mark, or nil if there are none.
    public private(set) var bounds: PixelRect?

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
        mask = [UInt8](repeating: 0, count: width * height)
    }

    public var isEmpty: Bool { bounds == nil }

    public subscript(point: PixelPoint) -> Bool {
        guard point.x >= 0, point.x < width, point.y >= 0, point.y < height else { return false }
        return mask[point.y * width + point.x] != 0
    }

    /// Marks the pixels of `area` that aren't see-through, with its top-left at
    /// `origin`: an area picked with the selection tools.
    public mutating func add(_ area: Bitmap, at origin: PixelPoint) {
        for y in max(origin.y, 0)..<max(min(origin.y + area.height, height), max(origin.y, 0)) {
            for x in max(origin.x, 0)..<max(min(origin.x + area.width, width), max(origin.x, 0))
            where area.pixels[(y - origin.y) * area.width + x - origin.x] >> 24 >= 128 {
                mask[y * width + x] = 1
            }
        }
        findBounds()
    }

    /// Marks an object found in the picture. `found` has one byte per pixel, and
    /// half (128) or more counts as the object.
    public mutating func add(found: [UInt8]) {
        precondition(found.count == mask.count, "One value per pixel")
        for i in mask.indices where found[i] >= 128 { mask[i] = 1 }
        findBounds()
    }

    /// Marks (or unmarks) a round brush's sweep from one pixel to another.
    public mutating func paint(from a: PixelPoint, to b: PixelPoint, size: Int, marking: Bool = true) {
        let radius = max(Double(size) / 2, 0.5), reach = Int(radius.rounded(.up))
        let x0 = max(min(a.x, b.x) - reach, 0), x1 = min(max(a.x, b.x) + reach, width - 1)
        let y0 = max(min(a.y, b.y) - reach, 0), y1 = min(max(a.y, b.y) + reach, height - 1)
        guard x0 <= x1, y0 <= y1 else { return }
        let dx = Double(b.x - a.x), dy = Double(b.y - a.y), length = dx * dx + dy * dy
        for y in y0...y1 {
            for x in x0...x1 {
                let px = Double(x - a.x), py = Double(y - a.y)
                let along = length == 0 ? 0 : min(max((px * dx + py * dy) / length, 0), 1)
                let ex = px - along * dx, ey = py - along * dy
                if ex * ex + ey * ey <= radius * radius { mask[y * width + x] = marking ? 1 : 0 }
            }
        }
        if marking {
            let painted = PixelRect(PixelPoint(x: x0, y: y0), PixelPoint(x: x1, y: y1))
            bounds = bounds.map { $0.union(painted) } ?? painted
        } else {
            findBounds()
        }
    }

    /// Unmarks everything joined on to the mark at `point`: a whole object, however
    /// it was marked.
    public mutating func removeMark(at point: PixelPoint) {
        guard self[point] else { return }
        var waiting = [point.y * width + point.x]
        mask[waiting[0]] = 0
        while let i = waiting.popLast() {
            let x = i % width, y = i / width
            for ny in max(y - 1, 0)...min(y + 1, height - 1) {
                for nx in max(x - 1, 0)...min(x + 1, width - 1) where mask[ny * width + nx] != 0 {
                    mask[ny * width + nx] = 0
                    waiting.append(ny * width + nx)
                }
            }
        }
        findBounds()
    }

    private mutating func findBounds() {
        var x0 = width, x1 = -1, y0 = height, y1 = -1
        for y in 0..<height {
            let row = y * width
            for x in 0..<width where mask[row + x] != 0 {
                x0 = min(x0, x); x1 = max(x1, x)
                y0 = min(y0, y); y1 = y
            }
        }
        bounds = x1 < 0 ? nil : PixelRect(PixelPoint(x: x0, y: y0), PixelPoint(x: x1, y: y1))
    }

    /// The marks as a see-through wash of `color` over `bounds`, for showing on top
    /// of the picture. Made no bigger than `maximumSide`, so it keeps up with the
    /// brush on a big photo; it's only a guide.
    public func highlight(_ color: Color32, opacity: Double, maximumSide: Int = 1500) -> Bitmap? {
        guard let bounds else { return nil }
        let step = max(1, (max(bounds.width, bounds.height) + maximumSide - 1) / maximumSide)
        let wash = SubjectCutout.scaled(color.argb | 0xFF00_0000, by: UInt8((min(max(opacity, 0), 1) * 255).rounded()))
        var out = Bitmap.transparent(width: (bounds.width + step - 1) / step, height: (bounds.height + step - 1) / step)
        for y in 0..<out.height {
            let row = (bounds.minY + y * step) * width + bounds.minX
            for x in 0..<out.width where mask[row + x * step] != 0 { out.pixels[y * out.width + x] = wash }
        }
        return out
    }
}
