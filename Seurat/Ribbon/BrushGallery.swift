import SeuratEngine
import SwiftUI

/// The Brushes drop-down: every brush type with its name and a sample stroke,
/// painted by the real brush in the current colour and size.
struct BrushGallery: View {
    @ObservedObject var paint: PaintState
    let dismiss: () -> Void

    private static let sampleSize = (width: 140, height: 40)

    var body: some View {
        LazyVGrid(columns: [GridItem(.fixed(150)), GridItem(.fixed(150)), GridItem(.fixed(150))], spacing: 6) {
            ForEach(BrushKind.allCases, id: \.self) { kind in
                Button {
                    paint.selectBrush(kind)
                    dismiss()
                } label: {
                    VStack(spacing: 3) {
                        Image(decorative: sample(of: kind), scale: 1)
                            .interpolation(.none)
                            .border(RibbonStyle.separator)
                        Text(kind.name)
                            .font(.system(size: 11))
                            .foregroundStyle(Color.primary)
                    }
                    .padding(4)
                    .ribbonHighlight(isSelected: paint.tool == .brush && paint.settings.brushKind == kind)
                }
                .buttonStyle(.plain)
                .help(kind.name)
            }
        }
        .padding(8)
        .fixedSize()
    }

    /// A wave across a small white picture, drawn the same way as on the canvas.
    private func sample(of kind: BrushKind) -> CGImage {
        let (width, height) = Self.sampleSize
        var bitmap = Bitmap(width: width, height: height)
        var settings = paint.settings
        settings.brushKind = kind
        settings.lineWidth = min(settings.lineWidth, 5)
        settings.pressureSensitive = false
        let margin = 14.0
        func point(_ x: Double) -> PixelPoint {
            let t = (x - margin) / (Double(width) - 2 * margin)
            return PixelPoint(x: Int(x), y: Int((Double(height) / 2 + sin(t * 2 * .pi) * Double(height) * 0.22).rounded()))
        }
        var stroke = Stroke(tool: .brush, button: .primary, settings: settings, at: point(margin), on: &bitmap)
        for x in stride(from: margin + 2, through: Double(width) - margin, by: 2) {
            stroke.move(to: point(x), on: &bitmap)
        }
        return bitmap.makeCGImage()
    }
}
