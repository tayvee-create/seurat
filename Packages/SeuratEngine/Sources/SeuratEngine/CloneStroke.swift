/// One stroke of the Clone tool: paints with what's elsewhere in the picture, a
/// fixed distance from the brush.
///
/// It copies from the picture as it was when the stroke began. Otherwise, brushing
/// towards the source would pick up what had just been painted and repeat it.
struct CloneStroke {
    /// From the brush to what it copies.
    let offset: PixelPoint
    let size: Int
    /// Fades the brush's edge out, so copies blend into their new surroundings.
    let soft: Bool
    private let original: Bitmap
    /// How strongly each pixel has been painted so far. Going over a place again
    /// keeps the strongest, so the soft edge doesn't build up into a hard one.
    private var coverage: [UInt8]

    init(offset: PixelPoint, size: Int, soft: Bool, original: Bitmap) {
        self.offset = offset
        self.size = size
        self.soft = soft
        self.original = original
        coverage = [UInt8](repeating: 0, count: original.pixels.count)
    }

    /// Paints the sweep from `a` to `b`. Nothing's painted where the source is off
    /// the edge of the picture.
    mutating func paint(from a: PixelPoint, to b: PixelPoint, on bitmap: inout Bitmap) {
        let width = original.width, height = original.height
        let radius = max(Double(size) / 2, 0.5), reach = Int(radius.rounded(.up))
        // Kept to where both the brush and its source are on the picture.
        let x0 = max(min(a.x, b.x) - reach, 0, -offset.x), x1 = min(max(a.x, b.x) + reach, width - 1, width - 1 - offset.x)
        let y0 = max(min(a.y, b.y) - reach, 0, -offset.y), y1 = min(max(a.y, b.y) + reach, height - 1, height - 1 - offset.y)
        guard x0 <= x1, y0 <= y1 else { return }
        let dx = Double(b.x - a.x), dy = Double(b.y - a.y), length = dx * dx + dy * dy
        let fade = soft ? max(radius * 0.4, 1) : 0
        for y in y0...y1 {
            for x in x0...x1 {
                let px = Double(x - a.x), py = Double(y - a.y)
                let along = length == 0 ? 0 : min(max((px * dx + py * dy) / length, 0), 1)
                let ex = px - along * dx, ey = py - along * dy
                let inside = radius - (ex * ex + ey * ey).squareRoot()
                guard inside >= 0 else { continue }
                let strength = inside >= fade ? 255 : UInt8((inside / fade * 255).rounded())
                let i = y * width + x
                guard strength > coverage[i] else { continue }
                coverage[i] = strength
                bitmap.pixels[i] = ObjectFill.blend(original.pixels[(y + offset.y) * width + x + offset.x],
                                                    over: original.pixels[i], strength)
            }
        }
    }
}
