import QuartzCore
import SeuratEngine

/// Shows the picture as a grid of tile layers, so after an edit only the tiles it
/// touched are refreshed. On a 4000 × 3000 photo a brush movement then sends a tile
/// or two to the screen rather than all 48 MB.
final class CanvasTiles {
    private static let tileSize = 512

    private weak var parent: CALayer?
    private var tiles: [CALayer] = []
    private var columns = 0
    private var size = (width: 0, height: 0)

    var minificationFilter: CALayerContentsFilter = .nearest {
        didSet { if minificationFilter != oldValue { tiles.forEach { $0.minificationFilter = minificationFilter } } }
    }

    init(in parent: CALayer) {
        self.parent = parent
    }

    /// Brings the tiles up to date with `bitmap`, redrawing only what `redraw` covers.
    func show(_ bitmap: Bitmap, redraw: SeuratDocument.PendingRedraw) {
        var redraw = redraw
        if bitmap.width != size.width || bitmap.height != size.height {
            rebuild(for: bitmap)
            redraw = .everything
        }
        let n = Self.tileSize
        let (cols, rows) = (columns, tiles.count / max(columns, 1))
        let range: (x: ClosedRange<Int>, y: ClosedRange<Int>)
        switch redraw {
        case .nothing:
            return
        case .everything:
            range = (0...cols - 1, 0...rows - 1)
        case .region(let rect):
            let x0 = max(rect.minX, 0) / n, x1 = min(rect.maxX, bitmap.width - 1) / n
            let y0 = max(rect.minY, 0) / n, y1 = min(rect.maxY, bitmap.height - 1) / n
            guard x0 <= x1, y0 <= y1 else { return }
            range = (x0...x1, y0...y1)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for row in range.y {
            for column in range.x {
                let tile = PixelRect(origin: PixelPoint(x: column * n, y: row * n), width: n, height: n)
                tiles[row * cols + column].contents = bitmap.makeCGImage(of: tile)
            }
        }
        CATransaction.commit()
    }

    private func rebuild(for bitmap: Bitmap) {
        tiles.forEach { $0.removeFromSuperlayer() }
        let n = Self.tileSize
        columns = (bitmap.width + n - 1) / n
        let rows = (bitmap.height + n - 1) / n
        size = (bitmap.width, bitmap.height)
        tiles = (0..<rows * columns).map { index in
            let column = index % columns, row = index / columns
            let layer = CALayer()
            layer.frame = CGRect(x: column * n, y: row * n,
                                 width: min(n, bitmap.width - column * n), height: min(n, bitmap.height - row * n))
            layer.magnificationFilter = .nearest
            layer.minificationFilter = minificationFilter
            layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
            layer.zPosition = 0
            parent?.addSublayer(layer)
            return layer
        }
    }
}
