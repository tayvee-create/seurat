import Foundation

/// The pixels needed to turn one version of a picture back into another, stored as
/// just the rectangle where they differ. Undo keeps these instead of whole pictures,
/// so a brush stroke on a 4000 × 3000 photo costs kilobytes, not 48 MB.
public struct BitmapPatch: Sendable {
    private enum Storage: Sendable {
        /// Nothing changed.
        case identical
        /// The target's pixels in `rect`; everything else matches.
        case region(PixelRect, Bitmap)
        /// The size changed (crop, resize, paste that grew the picture): keep it all.
        case whole(Bitmap)
    }

    private let storage: Storage

    /// What `target` looks like where it differs from `current`.
    public init(restoring target: Bitmap, from current: Bitmap) {
        guard target.width == current.width, target.height == current.height else {
            storage = .whole(target)
            return
        }
        guard let rect = Self.differingRect(target, current) else {
            storage = .identical
            return
        }
        storage = .region(rect, target.cropped(to: rect))
    }

    /// `current` turned back into the target.
    public func applied(to current: Bitmap) -> Bitmap {
        switch storage {
        case .identical:
            return current
        case .whole(let target):
            return target
        case .region(let rect, let pixels):
            var result = current
            result.copyRows(of: pixels, into: rect)
            return result
        }
    }

    /// Roughly how much memory the patch holds, in bytes.
    public var byteCount: Int {
        switch storage {
        case .identical: 0
        case .region(_, let pixels): pixels.pixels.count * 4
        case .whole(let bitmap): bitmap.pixels.count * 4
        }
    }

    /// The smallest rectangle containing every pixel that differs, or nil if none do.
    static func differingRect(_ a: Bitmap, _ b: Bitmap) -> PixelRect? {
        let width = a.width
        return a.pixels.withUnsafeBufferPointer { pa in
            b.pixels.withUnsafeBufferPointer { pb in
                func rowDiffers(_ y: Int) -> Bool {
                    let start = y * width
                    return memcmp(pa.baseAddress! + start, pb.baseAddress! + start, width * 4) != 0
                }
                guard let top = (0..<a.height).first(where: rowDiffers) else { return nil }
                let bottom = (top..<a.height).reversed().first(where: rowDiffers)!
                var left = width, right = -1
                for y in top...bottom {
                    let row = y * width
                    var x = 0
                    while x < left, pa[row + x] == pb[row + x] { x += 1 }
                    left = min(left, x)
                    var r = width - 1
                    while r > right, pa[row + r] == pb[row + r] { r -= 1 }
                    right = max(right, r)
                }
                return PixelRect(PixelPoint(x: left, y: top), PixelPoint(x: right, y: bottom))
            }
        }
    }
}

extension Bitmap {
    /// Copies `source` (exactly `rect`'s size) into `rect`, row by row.
    mutating func copyRows(of source: Bitmap, into rect: PixelRect) {
        let width = width
        source.pixels.withUnsafeBufferPointer { src in
            pixels.withUnsafeMutableBufferPointer { dst in
                for y in 0..<rect.height {
                    (dst.baseAddress! + (rect.minY + y) * width + rect.minX)
                        .update(from: src.baseAddress! + y * rect.width, count: rect.width)
                }
            }
        }
    }

    /// Copies `rect` (clipped to the picture) from `source`, a picture the same size,
    /// back over this one. Used to undo a preview without copying the whole picture.
    public mutating func restore(_ rect: PixelRect, from source: Bitmap) {
        let x0 = max(rect.minX, 0), x1 = min(rect.maxX, width - 1)
        let y0 = max(rect.minY, 0), y1 = min(rect.maxY, height - 1)
        guard x0 <= x1, y0 <= y1, source.width == width, source.height == height else { return }
        let width = width, count = x1 - x0 + 1
        source.pixels.withUnsafeBufferPointer { src in
            pixels.withUnsafeMutableBufferPointer { dst in
                for y in y0...y1 {
                    (dst.baseAddress! + y * width + x0).update(from: src.baseAddress! + y * width + x0, count: count)
                }
            }
        }
    }
}

extension PixelRect {
    /// The smallest rectangle containing both.
    public func union(_ other: PixelRect) -> PixelRect {
        PixelRect(PixelPoint(x: min(minX, other.minX), y: min(minY, other.minY)),
                  PixelPoint(x: max(maxX, other.maxX), y: max(maxY, other.maxY)))
    }

    /// Grown by `amount` pixels on every side.
    public func expanded(by amount: Int) -> PixelRect {
        PixelRect(PixelPoint(x: minX - amount, y: minY - amount), PixelPoint(x: maxX + amount, y: maxY + amount))
    }
}
