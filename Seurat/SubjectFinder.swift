import CoreVideo
import SeuratEngine
import Vision

/// Finds the subject of a picture (people, animals, objects in front) with the
/// system's own subject finder, the one behind lifting a subject out of a photo.
/// It runs on the Mac or iPad itself: nothing is sent anywhere.
enum SubjectFinder {
    /// A mask of the subject, one byte per pixel (255 is subject, 0 background),
    /// or nil if the picture has no clear subject.
    static func mask(for bitmap: Bitmap) async throws -> [UInt8]? {
        let image = bitmap.makeCGImage()
        let width = bitmap.width, height = bitmap.height
        return try await Task.detached(priority: .userInitiated) {
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(cgImage: image)
            try handler.perform([request])
            guard let observation = request.results?.first, !observation.allInstances.isEmpty else { return nil }
            let buffer = try observation.generateScaledMaskForImage(forInstances: observation.allInstances, from: handler)
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
            guard CVPixelBufferGetWidth(buffer) == width, CVPixelBufferGetHeight(buffer) == height,
                  CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float,
                  let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
            let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
            var mask = [UInt8](repeating: 0, count: width * height)
            for y in 0..<height {
                let row = (base + y * rowBytes).assumingMemoryBound(to: Float.self)
                for x in 0..<width {
                    mask[y * width + x] = UInt8((min(max(row[x], 0), 1) * 255).rounded())
                }
            }
            return mask
        }.value
    }
}
