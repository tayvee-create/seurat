import SeuratEngine
import SwiftUI

/// Cursor position, selection size, image size, the current colour's hex code and
/// the zoom slider along the bottom.
struct StatusBar: View {
    @ObservedObject var document: SeuratDocument
    @ObservedObject var status: StatusModel
    @ObservedObject var paint: PaintState
    @Binding var zoom: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            item(systemImage: "plus.viewfinder", width: 130) {
                Text(status.cursor.map { "\($0.x), \($0.y)px" } ?? "")
            }
            divider
            item(systemImage: "rectangle.dashed", width: 130) {
                Text(status.liveSize.map { "\($0.width) × \($0.height)px" } ?? "")
            }
            divider
            item(systemImage: "photo", width: 150) {
                Text("\(document.bitmap.width) × \(document.bitmap.height)px")
            }
            divider
            colorReadout
            divider
            Spacer(minLength: 8)
            zoomControls
        }
        .font(.system(size: 12).monospacedDigit())
        .frame(height: 26)
        .background(RibbonStyle.statusBar.ignoresSafeArea())
        .overlay(alignment: .top) { Rectangle().fill(RibbonStyle.separator).frame(height: 1) }
    }

    /// The selected colour's hex code, or with the colour picker, the colour under
    /// the pointer, updating live. The code can be selected and copied.
    private var colorReadout: some View {
        let picking = status.colorUnderPointer
        let color = picking ?? paint.activeColor
        return HStack(spacing: 6) {
            Swatch(color: color).frame(width: 14, height: 14)
            Text(color.hexString)
                .font(.system(size: 12).monospaced())
                .textSelection(.enabled)
            Text(picking != nil ? "Picking" : paint.activeSlot == .one ? "Colour 1" : "Colour 2")
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .frame(width: 170, alignment: .leading)
        .help("Hex code of the selected colour, or of the colour under the pointer when using the colour picker")
    }

    private func item(systemImage: String, width: CGFloat, @ViewBuilder text: () -> Text) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage).foregroundStyle(.secondary)
            text().lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(width: width, alignment: .leading)
    }

    private var divider: some View {
        Rectangle().fill(RibbonStyle.separator).frame(width: 1, height: 16)
    }

    private var zoomControls: some View {
        HStack(spacing: 6) {
            Text(Zoom.label(for: zoom)).frame(minWidth: 48, alignment: .trailing)
            Button { zoom = Zoom.previous(below: zoom) } label: { Image(systemName: "minus") }
                .buttonStyle(.borderless)
                .disabled(zoom <= Zoom.levels.first!)
                .accessibilityLabel("Zoom out")
            Slider(value: levelIndex, in: 0...Double(Zoom.levels.count - 1), step: 1)
                .frame(width: 120)
                .controlSize(.mini)
                .accessibilityLabel("Zoom")
            Button { zoom = Zoom.next(above: zoom) } label: { Image(systemName: "plus") }
                .buttonStyle(.borderless)
                .disabled(zoom >= Zoom.levels.last!)
                .accessibilityLabel("Zoom in")
        }
        .padding(.horizontal, 10)
    }

    /// The slider moves between zoom levels rather than continuously.
    private var levelIndex: Binding<Double> {
        Binding {
            Double(Zoom.nearestLevelIndex(to: zoom))
        } set: { index in
            zoom = Zoom.levels[Int(index.rounded())]
        }
    }
}
