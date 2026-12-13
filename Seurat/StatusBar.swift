import Combine
import SeuratEngine
import SwiftUI
import UniformTypeIdentifiers

/// Cursor position, selection size, image size, file size, the current colour's hex
/// code and the zoom slider along the bottom.
struct StatusBar: View {
    @ObservedObject var document: SeuratDocument
    @ObservedObject var status: StatusModel
    @ObservedObject var paint: PaintState
    @Binding var zoom: CGFloat
    /// The format the picture saves in: its file's own, or PNG for a new picture.
    let fileType: UTType
    @StateObject private var fileSize = FileSizeModel()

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
            item(systemImage: "doc", width: 150) {
                Text("\(fileType.formatName) · \(fileSize.bytes.map(FileSizeModel.format) ?? "…")")
            }
            .help("How big the file is when saved as \(fileType.formatName). Updates as you draw.")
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
        .onAppear { fileSize.watch(document, as: fileType) }
        .onChange(of: fileType) { _, type in fileSize.watch(document, as: type) }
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

/// The picture's size on disk in its file format, worked out by encoding it in the
/// background exactly as saving does.
final class FileSizeModel: ObservableObject {
    @Published private(set) var bytes: Int?
    private var subscription: AnyCancellable?
    private weak var document: SeuratDocument?
    private var type = UTType.png
    /// Whether an encode is running. Only one runs at a time: on a big picture each
    /// takes seconds and a full copy of the pixels, so they mustn't pile up.
    private var isMeasuring = false
    /// Set when the picture changes during an encode, whose answer is then out of
    /// date: the picture is measured again, as it is by then, once it finishes.
    private var isOutOfDate = false

    /// Measures `document` now, then again whenever drawing pauses (not on every
    /// pointer movement).
    func watch(_ document: SeuratDocument, as type: UTType) {
        self.document = document
        self.type = type
        measure()
        subscription = document.objectWillChange
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.measure() }
    }

    private func measure() {
        guard let bitmap = document?.bitmap else { return }
        guard !isMeasuring else {
            isOutOfDate = true
            return
        }
        isMeasuring = true
        isOutOfDate = false
        let type = type
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let count = bitmap.encoded(as: type)?.count
            DispatchQueue.main.async {
                guard let self else { return }
                self.isMeasuring = false
                if self.isOutOfDate {
                    self.measure()
                } else {
                    self.bytes = count
                }
            }
        }
    }

    static func format(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

extension UTType {
    /// "PNG", "JPEG" and so on.
    var formatName: String {
        (preferredFilenameExtension ?? "png").uppercased()
    }
}
