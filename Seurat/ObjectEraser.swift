import CoreML
import SeuratEngine

/// Fills in what might have been behind an erased object with MI-GAN, a small
/// inpainting model converted to Core ML and run on the device (Neural Engine where
/// there is one): nothing is sent anywhere. The engine's ObjectFill cuts out the
/// pieces to fill and blends them back.
///
/// MI-GAN © 2024 Picsart AI Research (PAIR), MIT licence.
enum ObjectEraser {
    enum Problem: LocalizedError {
        case missingModel, unexpectedOutput
        var errorDescription: String? {
            switch self {
            case .missingModel: "The erasing model is missing from Seurat."
            case .unexpectedOutput: "The erasing model gave an unexpected result."
            }
        }
    }

    /// Loaded once; loading compiles it for this device's chips.
    private static let model = Result { () throws -> MLModel in
        guard let url = Bundle.main.url(forResource: "EraseFill", withExtension: "mlmodelc") else { throw Problem.missingModel }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        return try MLModel(contentsOf: url, configuration: configuration)
    }

    /// `picture` with what's marked erased. Runs off the main thread; `progress` is
    /// called on the main actor.
    static func erase(_ marks: ObjectMarks, from picture: Bitmap,
                      progress: @escaping @MainActor (Double) -> Void) async throws -> Bitmap {
        try await Task.detached(priority: .userInitiated) {
            let model = try model.get()
            return try ObjectFill.erase(marks, from: picture, progress: { fraction in
                Task { @MainActor in progress(fraction) }
            }, sharpen: AIEnlarger.enlargedNow) { try fill($0, known: $1, with: model) }
        }.value
    }

    /// One 512 × 512 picture through the model. It takes four layers: which pixels
    /// are known (½ or -½), then red, green and blue from -1 to 1, with 0 in the hole.
    private static func fill(_ picture: Bitmap, known: [UInt8], with model: MLModel) throws -> Bitmap {
        let side = ObjectFill.side, count = side * side
        var input = MLShapedArray<Float>(repeating: 0, shape: [1, 4, side, side])
        input.withUnsafeMutableShapedBufferPointer { values, _, strides in
            let layer = strides[1], row = strides[2], step = strides[3]
            for y in 0..<side {
                for x in 0..<side {
                    let at = y * row + x * step, i = y * side + x, isKnown = known[i] != 0
                    values[at] = isKnown ? 0.5 : -0.5
                    guard isKnown else { continue }
                    let pixel = picture.pixels[i]
                    values[at + layer] = Float(pixel >> 16 & 0xFF) / 127.5 - 1
                    values[at + 2 * layer] = Float(pixel >> 8 & 0xFF) / 127.5 - 1
                    values[at + 3 * layer] = Float(pixel & 0xFF) / 127.5 - 1
                }
            }
        }
        let features = try MLDictionaryFeatureProvider(dictionary: ["input": MLFeatureValue(multiArray: MLMultiArray(input))])
        guard let output = try model.prediction(from: features).featureValue(for: "filled")?.multiArrayValue,
              output.shape.map(\.intValue) == [1, 3, side, side] else { throw Problem.unexpectedOutput }
        var pixels = [UInt32](repeating: 0, count: count)
        MLShapedArray<Float>(converting: output).withUnsafeShapedBufferPointer { values, _, strides in
            func byte(_ value: Float) -> UInt32 { UInt32(((min(max(value, -1), 1) + 1) * 127.5).rounded()) }
            for y in 0..<side {
                for x in 0..<side {
                    let at = y * strides[2] + x * strides[3]
                    pixels[y * side + x] = 0xFF00_0000 | byte(values[at]) << 16 | byte(values[at + strides[1]]) << 8
                        | byte(values[at + 2 * strides[1]])
                }
            }
        }
        return Bitmap(width: side, height: side, pixels: pixels)
    }
}
