import CoreGraphics
import Foundation

/// The brush types in the Brushes menu.
public enum BrushKind: String, CaseIterable, Sendable {
    case brush, calligraphy1, calligraphy2, airbrush, oil, crayon, marker, naturalPencil, watercolour

    public var name: String {
        switch self {
        case .brush: "Brush"
        case .calligraphy1: "Calligraphy brush 1"
        case .calligraphy2: "Calligraphy brush 2"
        case .airbrush: "Airbrush"
        case .oil: "Oil brush"
        case .crayon: "Crayon"
        case .marker: "Marker"
        case .naturalPencil: "Natural pencil"
        case .watercolour: "Watercolour brush"
        }
    }

    /// How wide this brush paints at a given Size setting (1, 3, 5 or 8).
    public func width(for size: Int) -> Double {
        let s = Double(max(size, 1))
        switch self {
        case .brush, .naturalPencil: return s
        case .calligraphy1, .calligraphy2: return s * 2 + 4   // nib length
        case .airbrush: return s * 4 + 8                      // spray diameter
        case .oil: return s * 2 + 4
        case .crayon: return s * 2 + 3
        case .marker: return s * 2 + 4
        case .watercolour: return s * 3 + 6
        }
    }
}

/// One stroke of a brush. Most brushes redraw the whole stroke from the picture as it
/// was before on every move: the stroke's shape is drawn as a coverage stencil, then
/// the colour is blended through it with the brush's texture, so see-through brushes
/// don't darken where a stroke crosses itself. The airbrush adds spray as it goes.
struct BrushStroke {
    let kind: BrushKind
    let color: Color32
    let size: Int
    let smooth: Bool
    let pressureSensitive: Bool
    private(set) var points: [(point: PixelPoint, pressure: Double)] = []
    private let original: Bitmap
    private var random: SplitMix64
    /// The area painted so far, which each redraw puts back from the original first.
    private var drawnRegion: PixelRect?

    init(kind: BrushKind, color: Color32, size: Int, smooth: Bool, pressureSensitive: Bool, original: Bitmap, start: PixelPoint) {
        self.kind = kind
        self.color = color
        self.size = size
        self.smooth = smooth
        self.pressureSensitive = pressureSensitive
        self.original = original
        // Seeded from where the stroke starts, so the same stroke always sprays alike.
        random = SplitMix64(seed: UInt64(bitPattern: Int64(start.x &* 73_856_093 ^ start.y &* 19_349_663)))
    }

    mutating func add(_ point: PixelPoint, pressure: Double, to bitmap: inout Bitmap) {
        if let last = points.last?.point, last == point { return }
        let previous = points.last?.point
        points.append((point, pressure))
        if kind == .airbrush {
            spray(from: previous ?? point, to: point, on: &bitmap)
        } else {
            if let drawnRegion { bitmap.restore(drawnRegion, from: original) }
            render(on: &bitmap)
        }
    }

    /// The width at a point, narrowed by light Apple Pencil pressure.
    private func width(at pressure: Double) -> Double {
        let base = kind.width(for: size)
        guard pressureSensitive else { return base }
        return max(base * (0.25 + 0.75 * min(max(pressure, 0), 1.5)), 1)
    }

    // MARK: Stencil brushes

    private mutating func render(on bitmap: inout Bitmap) {
        guard let first = points.first else { return }
        let maxWidth = points.map { width(at: $0.pressure) }.max() ?? 1
        let pad = Int(maxWidth.rounded(.up)) + 2
        let xs = points.map(\.point.x), ys = points.map(\.point.y)
        let region = PixelRect(PixelPoint(x: max(xs.min()! - pad, 0), y: max(ys.min()! - pad, 0)),
                               PixelPoint(x: min(xs.max()! + pad, bitmap.width - 1), y: min(ys.max()! + pad, bitmap.height - 1)))
        guard region.minX <= region.maxX, region.minY <= region.maxY else { return }
        drawnRegion = region

        // The stencil only covers the stroke's area, not the whole picture.
        var mask = Bitmap.transparent(width: region.width, height: region.height)
        mask.withGraphicsContext(antialiased: smooth || kind != .brush) { context in
            context.translateBy(x: CGFloat(-region.minX), y: CGFloat(-region.minY))
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.setStrokeColor(CGColor(gray: 1, alpha: 1))
            switch kind {
            case .calligraphy1, .calligraphy2:
                drawNib(in: context)
            default:
                context.setLineCap(kind == .marker ? .square : .round)
                context.setLineJoin(.round)
                if points.count == 1 {
                    context.setLineWidth(width(at: first.pressure))
                    context.move(to: first.point.centre)
                    context.addLine(to: first.point.centre)
                    context.strokePath()
                } else if pressureSensitive {
                    // Each piece at its own width; round ends hide the joins.
                    for (a, b) in zip(points, points.dropFirst()) {
                        context.setLineWidth(width(at: (a.pressure + b.pressure) / 2))
                        context.move(to: a.point.centre)
                        context.addLine(to: b.point.centre)
                        context.strokePath()
                    }
                } else {
                    context.setLineWidth(width(at: 1))
                    context.addLines(between: points.map(\.point.centre))
                    context.strokePath()
                }
            }
        }

        let r = Double(color.red), g = Double(color.green), b = Double(color.blue)
        for y in region.minY...region.maxY {
            for x in region.minX...region.maxX {
                let i = y * bitmap.width + x
                let coverage = Double(mask.pixels[(y - region.minY) * region.width + x - region.minX] >> 24) / 255
                guard coverage > 0 else { continue }
                let alpha = opacity(x: x, y: y, coverage: coverage)
                guard alpha > 0 else { continue }
                let under = bitmap.pixels[i]
                func mix(_ value: Double, _ shift: UInt32) -> UInt32 {
                    let old = Double((under >> shift) & 0xFF)
                    return UInt32((old + (value - old) * alpha).rounded()) << shift
                }
                bitmap.pixels[i] = 0xFF00_0000 | mix(r, 16) | mix(g, 8) | mix(b, 0)
            }
        }
    }

    /// How strongly the colour covers a pixel, given the stencil's coverage there:
    /// this is where each brush gets its texture.
    private func opacity(x: Int, y: Int, coverage c: Double) -> Double {
        switch kind {
        case .brush, .calligraphy1, .calligraphy2:
            return c
        case .marker:
            return c * 0.55
        case .watercolour:
            return c * (0.22 + 0.16 * Noise.smooth(x, y, scale: 9))
        case .crayon:
            // Paper grain: some pixels stay untouched.
            return Noise.hash(x, y) > 0.38 ? c * 0.95 : 0
        case .naturalPencil:
            return c * (0.25 + 0.55 * Noise.hash(x, y))
        case .oil:
            // Streaks running diagonally, like bristle marks.
            return c * (0.7 + 0.3 * Noise.hash((x + y) / 2, (x - y) / 6))
        case .airbrush:
            return 0
        }
    }

    /// A flat nib held at 45° ("/" for brush 1, "\" for brush 2), swept along the stroke.
    private func drawNib(in context: CGContext) {
        let half = width(at: points.first?.pressure ?? 1) / 2 / 2.squareRoot()
        let nib = kind == .calligraphy1 ? CGVector(dx: half, dy: -half) : CGVector(dx: half, dy: half)
        context.setLineWidth(1.5)
        func end(_ p: CGPoint, _ sign: CGFloat) -> CGPoint {
            CGPoint(x: p.x + nib.dx * sign, y: p.y + nib.dy * sign)
        }
        for point in points.map(\.point.centre) {
            context.move(to: end(point, -1))
            context.addLine(to: end(point, 1))
        }
        context.strokePath()
        for (a, b) in zip(points.map(\.point.centre), points.dropFirst().map(\.point.centre)) {
            context.addLines(between: [end(a, 1), end(b, 1), end(b, -1), end(a, -1)])
            context.closePath()
        }
        context.fillPath()
    }

    // MARK: Airbrush

    /// Sprays dots in a disc at steps along the movement.
    private mutating func spray(from a: PixelPoint, to b: PixelPoint, on bitmap: inout Bitmap) {
        let radius = width(at: points.last?.pressure ?? 1) / 2
        let distance = hypot(Double(b.x - a.x), Double(b.y - a.y))
        let steps = max(Int(distance / max(radius / 2, 1)), 1)
        let dotsPerStep = max(Int(radius * 1.5), 4)
        for step in 1...steps {
            let t = Double(step) / Double(steps)
            let cx = Double(a.x) + Double(b.x - a.x) * t, cy = Double(a.y) + Double(b.y - a.y) * t
            for _ in 0..<dotsPerStep {
                // Uniform over the disc.
                let angle = random.nextDouble() * 2 * .pi
                let reach = radius * random.nextDouble().squareRoot()
                bitmap.setPixel(PixelPoint(x: Int((cx + cos(angle) * reach).rounded()), y: Int((cy + sin(angle) * reach).rounded())), to: color)
            }
        }
    }
}

/// A small, fast, seedable random number generator.
struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextDouble() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
}

/// Repeatable texture noise for brushes, tied to pixel positions so a brush's grain
/// stays put on the paper.
enum Noise {
    /// 0..<1 per pixel.
    static func hash(_ x: Int, _ y: Int) -> Double {
        var h = UInt64(bitPattern: Int64(x)) &* 0x9E37_79B9_7F4A_7C15 ^ UInt64(bitPattern: Int64(y)) &* 0xC2B2_AE3D_27D4_EB4F
        h ^= h >> 29
        h &*= 0xBF58_476D_1CE4_E5B9
        h ^= h >> 32
        return Double(h >> 11) / Double(1 << 53)
    }

    /// 0..<1, varying smoothly over about `scale` pixels (blended corner hashes).
    static func smooth(_ x: Int, _ y: Int, scale: Int) -> Double {
        let gx = Int((Double(x) / Double(scale)).rounded(.down)), gy = Int((Double(y) / Double(scale)).rounded(.down))
        let fx = Double(x - gx * scale) / Double(scale), fy = Double(y - gy * scale) / Double(scale)
        let top = hash(gx, gy) * (1 - fx) + hash(gx + 1, gy) * fx
        let bottom = hash(gx, gy + 1) * (1 - fx) + hash(gx + 1, gy + 1) * fx
        return top * (1 - fy) + bottom * fy
    }
}
