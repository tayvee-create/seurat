import CoreML
import CoreVideo
import SeuratEngine

/// Enlarges pictures with Real-ESRGAN's compact general model, converted to Core ML
/// and run on the device (Neural Engine where there is one). The model sharpens
/// detail rather than just smoothing it, so photos and paintings enlarge cleanly.
///
/// Real-ESRGAN (realesr-general-x4v3) © 2021 Xintao Wang, BSD 3-Clause licence.
enum AIEnlarger {
    enum Problem: LocalizedError {
        case missingModel, unexpectedOutput
        var errorDescription: String? {
            switch self {
            case .missingModel: "The enlarging model is missing from Seurat."
            case .unexpectedOutput: "The enlarging model gave an unexpected result."
            }
        }
    }

    /// Loaded once; loading compiles it for this Mac's chips.
    private static let model = Result { () throws -> MLModel in
        guard let url = Bundle.main.url(forResource: "Enlarge4x", withExtension: "mlmodelc") else { throw Problem.missingModel }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        return try MLModel(contentsOf: url, configuration: configuration)
    }

    /// `image` made `factor` (2 or 4) times bigger, keeping any see-through parts.
    /// See-through pixels are given `background` first, as the model sees only colour.
    /// Runs off the main thread; `progress` is called on the main actor.
    static func enlarge(_ image: Bitmap, factor: Int, background: Color32,
                        progress: @escaping @MainActor (Double) -> Void) async throws -> Bitmap {
        try await Task.detached(priority: .userInitiated) {
            let model = try model.get()
            let opaque = image.flattened(onto: background)
            var big = try EnlargeTiles.enlarge(opaque, progress: { fraction in
                Task { @MainActor in progress(fraction) }
            }) { tile in
                try enlargeTile(tile, with: model)
            }
            if factor != EnlargeTiles.scale {
                big = big.resized(width: image.width * factor, height: image.height * factor, smooth: true)
            }
            return EnlargeTiles.withCoverage(of: image, on: big)
        }.value
    }

    /// `image` made four times bigger straight away, for work that's already in the
    /// background: Erase Object sharpens its fills with it.
    static func enlargedNow(_ image: Bitmap) throws -> Bitmap {
        let model = try model.get()
        return try EnlargeTiles.enlarge(image) { try enlargeTile($0, with: model) }
    }

    /// One 256 × 256 tile through the model.
    private static func enlargeTile(_ tile: Bitmap, with model: MLModel) throws -> Bitmap {
        let input = try pixelBuffer(from: tile)
        let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: input)]))
        guard let buffer = output.featureValue(for: "enlarged")?.imageBufferValue else { throw Problem.unexpectedOutput }
        return try bitmap(from: buffer)
    }

    /// Seurat's pixels are 0xAARRGGBB words, which sit in memory as B, G, R, A:
    /// exactly a 32BGRA buffer.
    private static func pixelBuffer(from bitmap: Bitmap) throws -> CVPixelBuffer {
        var made: CVPixelBuffer?
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        guard CVPixelBufferCreate(nil, bitmap.width, bitmap.height, kCVPixelFormatType_32BGRA, attributes, &made) == kCVReturnSuccess,
              let buffer = made else { throw Problem.unexpectedOutput }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let base = CVPixelBufferGetBaseAddress(buffer)!, rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        bitmap.pixels.withUnsafeBytes { source in
            for y in 0..<bitmap.height {
                (base + y * rowBytes).copyMemory(from: source.baseAddress! + y * bitmap.width * 4, byteCount: bitmap.width * 4)
            }
        }
        return buffer
    }

    private static func bitmap(from buffer: CVPixelBuffer) throws -> Bitmap {
        let format = CVPixelBufferGetPixelFormatType(buffer)
        guard format == kCVPixelFormatType_32BGRA || format == kCVPixelFormatType_32ARGB else { throw Problem.unexpectedOutput }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        var pixels = [UInt32](repeating: 0, count: width * height)
        for y in 0..<height {
            let row = base + y * rowBytes
            for x in 0..<width {
                let p = row + x * 4
                let (r, g, b) = format == kCVPixelFormatType_32BGRA ? (p[2], p[1], p[0]) : (p[1], p[2], p[3])
                // Always opaque: the model's alpha means nothing.
                pixels[y * width + x] = 0xFF00_0000 | UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b)
            }
        }
        return Bitmap(width: width, height: height, pixels: pixels)
    }
}
