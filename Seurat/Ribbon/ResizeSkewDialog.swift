import SeuratEngine
import SwiftUI

/// Resize and Skew: applies to the whole picture, or with Include canvas off, to
/// just the image on it (the selection, if there is one).
struct ResizeSkewDialog: View {
    enum Unit: String, CaseIterable {
        case percentage = "Percentage", pixels = "Pixels"
    }

    let editor: CanvasEditor
    let dismiss: () -> Void

    /// On every time the dialog opens: a pasted picture stays selected, and resizing
    /// only that, leaving the canvas behind, is rarely what's wanted.
    @State private var includesCanvas = true
    @State private var unit = Unit.percentage
    @State private var horizontal = 100
    @State private var vertical = 100
    @State private var keepsAspectRatio = true
    @State private var skewHorizontal = 0
    @State private var skewVertical = 0
    /// AI Enlarge's progress while it runs, 0 to 1.
    @State private var enlargeProgress: Double?
    @State private var enlargeProblem: String?

    init(editor: CanvasEditor, dismiss: @escaping () -> Void) {
        self.editor = editor
        self.dismiss = dismiss
    }

    /// The size of what's being resized.
    private var original: PixelSize { editor.resizeTargetSize(includingCanvas: includesCanvas) }

    private var explanation: String {
        let size = "\(original.width) × \(original.height)px"
        if includesCanvas { return "Applies to the whole picture (\(size))." }
        return editor.hasSelection ? "Applies to the selection only (\(size)). The canvas stays the same size."
                                   : "Applies to the image only (\(size)). The canvas stays the same size."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Resize and Skew").font(.headline)
            Text(explanation)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Toggle("Include canvas", isOn: includesCanvasBinding)
                .disabled(enlargeProgress != nil)

            GroupBox("Resize") {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("By", selection: unitBinding) {
                        ForEach(Unit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                        GridRow {
                            Text("Horizontal:")
                            NumberField(value: horizontalBinding)
                            Text(unit == .percentage ? "%" : "px").foregroundStyle(.secondary)
                        }
                        GridRow {
                            Text("Vertical:")
                            NumberField(value: verticalBinding)
                            Text(unit == .percentage ? "%" : "px").foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Maintain aspect ratio", isOn: $keepsAspectRatio)
                }
                .padding(4)
            }

            GroupBox("Skew (degrees)") {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                    GridRow {
                        Text("Horizontal:")
                        NumberField(value: clamped($skewHorizontal, -89...89))
                        Text("°").foregroundStyle(.secondary)
                    }
                    GridRow {
                        Text("Vertical:")
                        NumberField(value: clamped($skewVertical, -89...89))
                        Text("°").foregroundStyle(.secondary)
                    }
                }
                .padding(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            GroupBox("AI enlarge") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Makes it bigger with on-device AI, sharpening detail instead of blurring it. Best for photos.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let enlargeProgress {
                        ProgressView(value: enlargeProgress)
                    } else {
                        HStack {
                            ForEach([2, 4], id: \.self) { factor in
                                Button("\(factor)× (\(original.width * factor) × \(original.height * factor)px)") {
                                    enlarge(factor)
                                }
                                .disabled(max(original.width, original.height) * factor > CanvasEditor.maximumAIEnlargedSide)
                            }
                        }
                    }
                    if let enlargeProblem {
                        Text(enlargeProblem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if isTooBig {
                Text("That would be \(resultSize.width) × \(resultSize.height)px. The most is \(CanvasEditor.maximumSide)px each way.")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: dismiss)
                    .keyboardShortcut(.cancelAction)
                Button("OK", action: apply)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isTooBig)
            }
            .disabled(enlargeProgress != nil)
        }
        .font(.system(size: 12))
        .padding(16)
        .frame(width: 340)
    }

    // MARK: Values

    /// The new size in pixels, at least 1 × 1.
    private var targetSize: PixelSize {
        switch unit {
        case .percentage:
            PixelSize(width: max(Int((Double(original.width) * Double(horizontal) / 100).rounded()), 1),
                      height: max(Int((Double(original.height) * Double(vertical) / 100).rounded()), 1))
        case .pixels:
            PixelSize(width: max(horizontal, 1), height: max(vertical, 1))
        }
    }

    /// The size the result will be: resized, then grown by each skew (see Bitmap.skewed).
    private var resultSize: PixelSize {
        let size = targetSize
        func growth(_ side: Int, _ degrees: Int) -> Int {
            Int((Double(side - 1) * abs(tan(Double(degrees) * .pi / 180))).rounded(.up))
        }
        let width = size.width + growth(size.height, skewHorizontal)
        return PixelSize(width: width, height: size.height + growth(width, skewVertical))
    }

    private var isTooBig: Bool {
        max(resultSize.width, resultSize.height) > CanvasEditor.maximumSide
    }

    private func apply() {
        guard !isTooBig else { return }
        let size = targetSize, skewH = Double(skewHorizontal), skewV = Double(skewVertical)
        dismiss()
        guard size != original || skewH != 0 || skewV != 0 else { return }
        let smooth = editor.paint.settings.smoothEdges
        editor.resize("Resize and Skew", includingCanvas: includesCanvas) { image in
            image.resized(width: size.width, height: size.height, smooth: smooth)
                .skewed(horizontal: skewH, vertical: skewV, smooth: smooth)
        }
    }

    private func enlarge(_ factor: Int) {
        enlargeProblem = nil
        enlargeProgress = 0
        Task { @MainActor in
            do {
                try await editor.enlargeWithAI(factor: factor, includingCanvas: includesCanvas, progress: { enlargeProgress = $0 }, beforeApplying: dismiss)
            } catch {
                enlargeProgress = nil
                enlargeProblem = error.localizedDescription
            }
        }
    }

    // MARK: Bindings

    /// Switching what's resized keeps the same proportions: 50% stays 50%, and a size
    /// in pixels becomes the matching one.
    private var includesCanvasBinding: Binding<Bool> {
        Binding {
            includesCanvas
        } set: { includes in
            let before = original
            includesCanvas = includes
            guard unit == .pixels else { return }
            let after = editor.resizeTargetSize(includingCanvas: includes)
            func converted(_ value: Int, _ from: Int, _ to: Int) -> Int {
                min(max(Int((Double(value) * Double(to) / Double(from)).rounded()), 1), maximum)
            }
            horizontal = converted(horizontal, before.width, after.width)
            vertical = converted(vertical, before.height, after.height)
        }
    }

    /// Switching between percentage and pixels converts the current values.
    private var unitBinding: Binding<Unit> {
        Binding {
            unit
        } set: { newUnit in
            guard newUnit != unit else { return }
            let size = targetSize
            unit = newUnit
            switch newUnit {
            case .pixels:
                horizontal = size.width
                vertical = size.height
            case .percentage:
                horizontal = Int((Double(size.width) / Double(original.width) * 100).rounded())
                vertical = Int((Double(size.height) / Double(original.height) * 100).rounded())
            }
        }
    }

    private var maximum: Int { unit == .percentage ? 1000 : 10_000 }

    private var horizontalBinding: Binding<Int> {
        Binding {
            horizontal
        } set: { value in
            horizontal = min(max(value, 1), maximum)
            if keepsAspectRatio {
                vertical = unit == .percentage ? horizontal
                    : max(Int((Double(horizontal) * Double(original.height) / Double(original.width)).rounded()), 1)
            }
        }
    }

    private var verticalBinding: Binding<Int> {
        Binding {
            vertical
        } set: { value in
            vertical = min(max(value, 1), maximum)
            if keepsAspectRatio {
                horizontal = unit == .percentage ? vertical
                    : max(Int((Double(vertical) * Double(original.width) / Double(original.height)).rounded()), 1)
            }
        }
    }

    private func clamped(_ value: Binding<Int>, _ range: ClosedRange<Int>) -> Binding<Int> {
        Binding { value.wrappedValue } set: { value.wrappedValue = min(max($0, range.lowerBound), range.upperBound) }
    }
}
