import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension Color32 {
    public var cgColor: CGColor {
        CGColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }

    /// The nearest opaque sRGB colour; alpha is ignored.
    public init?(cgColor: CGColor) {
        guard let srgb = cgColor.converted(to: Bitmap.colorSpace, intent: .defaultIntent, options: nil),
              let c = srgb.components, c.count >= 3 else { return nil }
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(max(v, 0), 1) * 255).rounded()) }
        self.init(red: byte(c[0]), green: byte(c[1]), blue: byte(c[2]))
    }
}

extension Bitmap {
    static let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Decodes any image format ImageIO understands, turned upright as its
    /// orientation tag says (phone photos are often stored sideways and tagged).
    /// Transparent areas are flattened onto white, because a classic bitmap has no
    /// alpha channel.
    public init?(imageData: Data) {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.init(cgImage: image, orientation: Self.orientation(of: source))
    }

    /// The upright size of the image in `imageData`, read from its header without
    /// decoding it, so callers can refuse a huge picture before it fills memory.
    public static func pixelSize(ofImageData imageData: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return orientation(of: source).isQuarterTurn ? (height, width) : (width, height)
    }

    private static func orientation(of source: CGImageSource) -> CGImagePropertyOrientation {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let raw = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        return CGImagePropertyOrientation(rawValue: raw) ?? .up
    }

    /// `image` drawn upright: `orientation` says how its stored pixels must be
    /// turned or mirrored to be seen the right way up. Pixels are moved, never
    /// resampled, so a lossless file keeps its exact colours.
    public init?(cgImage image: CGImage, orientation: CGImagePropertyOrientation = .up) {
        let stored = (width: image.width, height: image.height)
        guard stored.width > 0, stored.height > 0 else { return nil }
        let width = orientation.isQuarterTurn ? stored.height : stored.width
        let height = orientation.isQuarterTurn ? stored.width : stored.height
        var pixels = [UInt32](repeating: Color32.white.argb, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: Self.colorSpace, bitmapInfo: Self.bitmapInfo) else { return false }
            context.interpolationQuality = .none
            // Core Graphics is y-up here; turn first, then mirror, as the tag describes.
            let w = CGFloat(width), h = CGFloat(height)
            var transform = CGAffineTransform.identity
            switch orientation {
            case .down, .downMirrored: transform = transform.translatedBy(x: w, y: h).rotated(by: .pi)
            case .left, .leftMirrored: transform = transform.translatedBy(x: w, y: 0).rotated(by: .pi / 2)
            case .right, .rightMirrored: transform = transform.translatedBy(x: 0, y: h).rotated(by: -.pi / 2)
            default: break
            }
            switch orientation {
            case .upMirrored, .downMirrored: transform = transform.translatedBy(x: w, y: 0).scaledBy(x: -1, y: 1)
            case .leftMirrored, .rightMirrored: transform = transform.translatedBy(x: h, y: 0).scaledBy(x: -1, y: 1)
            default: break
            }
            context.concatenate(transform)
            context.draw(image, in: CGRect(x: 0, y: 0, width: stored.width, height: stored.height))
            return true
        }
        guard drawn else { return nil }
        self.init(width: width, height: height)
        self.pixels = pixels
    }

    /// A Core Graphics image of the current pixels, for display or encoding.
    public func makeCGImage() -> CGImage {
        let data = pixels.withUnsafeBytes { Data($0) }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: Self.colorSpace,
                       bitmapInfo: CGBitmapInfo(rawValue: Self.bitmapInfo),
                       provider: CGDataProvider(data: data as CFData)!,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    /// A Core Graphics image of just `rect` (clipped to the picture), for showing one
    /// tile of a big picture without copying the rest.
    public func makeCGImage(of rect: PixelRect) -> CGImage? {
        let x0 = max(rect.minX, 0), x1 = min(rect.maxX, width - 1)
        let y0 = max(rect.minY, 0), y1 = min(rect.maxY, height - 1)
        guard x0 <= x1, y0 <= y1 else { return nil }
        let w = x1 - x0 + 1, h = y1 - y0 + 1
        var data = Data(count: w * h * 4)
        data.withUnsafeMutableBytes { out in
            pixels.withUnsafeBytes { src in
                for y in 0..<h {
                    (out.baseAddress! + y * w * 4).copyMemory(from: src.baseAddress! + ((y0 + y) * width + x0) * 4, byteCount: w * 4)
                }
            }
        }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: Self.colorSpace, bitmapInfo: CGBitmapInfo(rawValue: Self.bitmapInfo),
                       provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: false,
                       intent: .defaultIntent)
    }

    public func pngData() -> Data? {
        encoded(as: .png)
    }

    /// The picture as an image file of `type`: PNG, BMP, JPEG, GIF, TIFF or HEIC.
    /// JPEG and HEIC are saved at high quality; GIF is reduced to 256 colours by ImageIO.
    public func encoded(as type: UTType) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        let options: [CFString: Any] = type.conforms(to: .jpeg) || type.conforms(to: .heic) ? [kCGImageDestinationLossyCompressionQuality: 0.92] : [:]
        CGImageDestinationAddImage(destination, makeCGImage(), options as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

extension CGImagePropertyOrientation {
    /// Orientations 5 to 8 turn the picture a quarter, swapping width and height.
    var isQuarterTurn: Bool {
        switch self {
        case .left, .leftMirrored, .right, .rightMirrored: true
        default: false
        }
    }
}

extension Bitmap {
    /// The picture as a JPEG at `quality` (0–1). JPEG has no see-through, so
    /// see-through parts become `background`.
    public func jpegData(quality: Double, background: Color32 = .white) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        let options = [kCGImageDestinationLossyCompressionQuality: min(max(quality, 0), 1)] as CFDictionary
        CGImageDestinationAddImage(destination, flattened(onto: background).makeCGImage(), options)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// The best-quality JPEG no bigger than `maximumBytes`, and the quality it took,
    /// or nil if even the lowest quality is too big. Quality is found by halving
    /// the range, to the nearest 1%.
    public func jpegData(under maximumBytes: Int, background: Color32 = .white) -> (data: Data, quality: Double)? {
        let flat = flattened(onto: background)
        if let best = flat.jpegData(quality: 1), best.count <= maximumBytes { return (best, 1) }
        guard let worst = flat.jpegData(quality: 0), worst.count <= maximumBytes else { return nil }
        var found = (data: worst, quality: 0.0)
        var low = 0, high = 100   // percent; `low` always fits, `high` never does
        while high - low > 1 {
            let middle = (low + high) / 2
            guard let data = flat.jpegData(quality: Double(middle) / 100) else { return nil }
            if data.count <= maximumBytes {
                low = middle
                found = (data, Double(middle) / 100)
            } else {
                high = middle
            }
        }
        return found
    }
}
