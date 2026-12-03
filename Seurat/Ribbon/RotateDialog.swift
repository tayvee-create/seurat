import SeuratEngine
import SwiftUI

/// Rotate by any angle, with a preview: for straightening a wonky photo or tilting
/// a picture. Applies to the selection if there is one, otherwise the whole picture.
struct RotateDialog: View {
    let editor: CanvasEditor
    let dismiss: () -> Void
    private let original: PixelSize
    /// A small copy of what's being rotated, for the preview.
    private let thumbnail: Bitmap

    @State private var degrees = 0.0
    @AppStorage("rotateTrimsCorners") private var trimsCorners = true

    private static let previewSide = 260

    init(editor: CanvasEditor, dismiss: @escaping () -> Void) {
        self.editor = editor
        self.dismiss = dismiss
        original = editor.transformTargetSize
        let source = editor.selectionImage ?? editor.document.bitmap
        let scale = min(1, Double(Self.previewSide) / Double(max(source.width, source.height)))
        thumbnail = source.resized(width: max(1, Int(Double(source.width) * scale)),
                                   height: max(1, Int(Double(source.height) * scale)), smooth: true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Rotate by Angle").font(.headline)
            Text(editor.hasSelection ? "Applies to the selection (\(original.width) × \(original.height)px)."
                                     : "Applies to the whole picture (\(original.width) × \(original.height)px).")
                .foregroundStyle(.secondary)

            preview

            HStack(spacing: 8) {
                Slider(value: sliderBinding, in: -45...45) {
                    Text("Angle")
                } minimumValueLabel: {
                    Image(systemName: "rotate.left")
                } maximumValueLabel: {
                    Image(systemName: "rotate.right")
                }
                .labelsHidden()
                TextField("", value: angleBinding, format: .number.precision(.fractionLength(0...1)))
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 52)
                Stepper("", value: angleBinding, in: -180...180, step: 0.5).labelsHidden()
                Text("°").foregroundStyle(.secondary)
            }
            Text("Drag to the right to turn clockwise. Line the picture up with the grid.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle("Trim the corners off", isOn: $trimsCorners)
            Text(trimsCorners
                 ? "Keeps the largest straight piece, so there are no empty corners. Best for photos."
                 : editor.hasSelection ? "The picture grows to fit; the corners are see-through."
                                       : "The picture grows to fit; the corners are filled with Colour 2.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text("New size: \(resultSize.width) × \(resultSize.height)px").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel, action: dismiss)
                    .keyboardShortcut(.cancelAction)
                Button("OK", action: apply)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isTooBig)
            }
        }
        .font(.system(size: 12))
        .padding(16)
        .frame(width: 340)
    }

    /// The rotated thumbnail over a checkerboard, with a grid to line things up against.
    private var preview: some View {
        let side = CGFloat(Self.previewSide)
        let image = thumbnail.rotated(byDegrees: degrees, smooth: true, trimmed: trimsCorners)
        return ZStack {
            Checkerboard()
            Image(decorative: image.makeCGImage(), scale: 1)
                .interpolation(.high)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: side, maxHeight: side)
            Canvas { context, size in
                var grid = Path()
                for i in 1..<6 {
                    let x = size.width * CGFloat(i) / 6, y = size.height * CGFloat(i) / 6
                    grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height))
                    grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(.white.opacity(0.7)), lineWidth: 1.5)
                context.stroke(grid, with: .color(.black.opacity(0.35)), lineWidth: 0.5)
            }
            .allowsHitTesting(false)
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
        .frame(maxWidth: .infinity)
    }

    private var resultSize: PixelSize {
        let size = Bitmap.rotatedSize(width: original.width, height: original.height, degrees: degrees, trimmed: trimsCorners)
        return PixelSize(width: size.width, height: size.height)
    }

    private var isTooBig: Bool {
        max(resultSize.width, resultSize.height) > CanvasEditor.maximumSide
    }

    private var sliderBinding: Binding<Double> {
        Binding { min(max(degrees, -45), 45) } set: { degrees = ($0 * 10).rounded() / 10 }
    }

    private var angleBinding: Binding<Double> {
        Binding { degrees } set: { degrees = min(max($0, -180), 180) }
    }

    private func apply() {
        guard !isTooBig else { return }
        let degrees = degrees, trimmed = trimsCorners
        dismiss()
        guard degrees.truncatingRemainder(dividingBy: 360) != 0 else { return }
        let smooth = editor.paint.settings.smoothEdges
        editor.transform("Rotate") { $0.rotated(byDegrees: degrees, smooth: smooth, trimmed: trimmed) }
    }
}

/// Grey and white squares, showing where a picture is see-through.
private struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            let square: CGFloat = 8
            var path = Path()
            for row in 0..<Int(size.height / square) + 1 {
                for column in 0..<Int(size.width / square) + 1 where (row + column) % 2 == 0 {
                    path.addRect(CGRect(x: CGFloat(column) * square, y: CGFloat(row) * square, width: square, height: square))
                }
            }
            context.fill(path, with: .color(Color(white: 0.85)))
        }
    }
}
