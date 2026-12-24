import CoreVideo
import SeuratEngine
import Vision

/// Finds the edges of the object at a point in the picture, with the system's own
/// object finder. It runs on the Mac or iPad itself. It's new in macOS 27 and
/// iPadOS 27; on older ones, objects are marked by brushing over them.
enum ObjectPicker {
    static var isAvailable: Bool {
        if #available(macOS 27, iOS 27, *) { true } else { false }
    }

    /// Which pixels belong to the object at `point`: one byte each, 255 for the
    /// object. Nil if nothing was found there. The first use may have to wait while
    /// the system downloads the finder.
    static func object(at point: PixelPoint, in bitmap: Bitmap) async throws -> [UInt8]? {
        guard #available(macOS 27, iOS 27, *) else { return nil }
        return try await Task.detached(priority: .userInitiated) {
            // Vision counts from the bottom-left, and from 0 to 1.
            let seed = NormalizedPoint(x: (Double(point.x) + 0.5) / Double(bitmap.width),
                                       y: 1 - (Double(point.y) + 0.5) / Double(bitmap.height))
            let request = GenerateIterativeSegmentationRequest(seedPoint: seed)
            request.qualityLevel = .accurate
            if await request.assetStatus != .ready { try await request.downloadAssets() }
            guard let found = try await request.perform(on: bitmap.makeCGImage()) else { return nil }
            return mask(from: try found.cgImage, width: bitmap.width, height: bitmap.height)
        }.value
    }

    /// The finder's black and white picture as one byte per pixel, stretched to the
    /// picture's size if it comes back smaller.
    private static func mask(from image: CGImage, width: Int, height: Int) -> [UInt8]? {
        var mask = [UInt8](repeating: 0, count: width * height)
        let drawn = mask.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn && mask.contains { $0 >= 128 } ? mask : nil
    }
}
