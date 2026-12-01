import SeuratEngine
import SwiftUI
import UniformTypeIdentifiers

/// Export as JPEG: at the best quality, or the best quality that keeps the file
/// under a size (for websites and stores with upload limits). Shows the size and
/// quality it will save at before saving.
struct ExportJPEGDialog: View {
    let bitmap: Bitmap
    let name: String
    let dismiss: () -> Void

    @AppStorage("jpegKeepsUnderSize") private var keepsUnderSize = false
    @AppStorage("jpegSizeLimitKB") private var limitKB = 300

    private enum Outcome {
        case working
        case ready(data: Data, quality: Double)
        case tooBig
    }

    @State private var outcome = Outcome.working
    @State private var isExporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Export as JPEG").font(.headline)
            Text("\(bitmap.width) × \(bitmap.height)px. JPEG has no see-through parts, so any become white.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker("Quality", selection: $keepsUnderSize) {
                Text("Best quality").tag(false)
                Text("Keep it under a file size").tag(true)
            }
            #if os(macOS)
            .pickerStyle(.radioGroup)
            #else
            .pickerStyle(.segmented)
            #endif
            .labelsHidden()

            if keepsUnderSize {
                HStack(spacing: 6) {
                    Text("Keep it under")
                    NumberField(value: limitBinding)
                    Text("KB").foregroundStyle(.secondary)
                }
            }

            Group {
                switch outcome {
                case .working:
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Working out the size…").foregroundStyle(.secondary)
                    }
                case .ready(let data, let quality):
                    Text("\(Self.size(data.count)) at \(Int((quality * 100).rounded()))% quality")
                case .tooBig:
                    Text("Too big even at the lowest quality. Make the picture smaller with Resize, then try again.")
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(minHeight: 18, alignment: .leading)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: dismiss)
                    .keyboardShortcut(.cancelAction)
                Button("Export…") { isExporting = true }
                    .keyboardShortcut(.defaultAction)
                    .disabled(file == nil)
            }
        }
        .font(.system(size: 12))
        .padding(16)
        .frame(width: 320)
        // Re-encodes when the choice changes, after a pause for typing.
        .task(id: keepsUnderSize ? limitKB : 0) {
            outcome = .working
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let bitmap = bitmap, limit = keepsUnderSize ? limitKB * 1000 : nil
            let result = await Task.detached(priority: .userInitiated) {
                if let limit { return bitmap.jpegData(under: limit) }
                return bitmap.jpegData(quality: 0.92).map { ($0, 0.92) }
            }.value
            guard !Task.isCancelled else { return }
            outcome = result.map { .ready(data: $0.data, quality: $0.quality) } ?? .tooBig
        }
        .fileExporter(isPresented: $isExporting, document: file, contentType: .jpeg, defaultFilename: name) { result in
            if case .success = result { dismiss() }
        }
    }

    private var file: JPEGFile? {
        if case .ready(let data, _) = outcome { return JPEGFile(data: data) }
        return nil
    }

    private var limitBinding: Binding<Int> {
        Binding { limitKB } set: { limitKB = min(max($0, 10), 50_000) }
    }

    /// Sizes as Finder shows them (1 KB = 1,000 bytes), so they match Get Info.
    private static func size(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

/// Ready-made JPEG bytes, for the save panel.
struct JPEGFile: FileDocument {
    static var readableContentTypes: [UTType] { [.jpeg] }
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
