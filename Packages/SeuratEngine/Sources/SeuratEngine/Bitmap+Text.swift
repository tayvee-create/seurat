import CoreGraphics
import CoreText
import Foundation

/// The Text tool's font settings.
public struct TextStyle: Equatable, Sendable {
    public var fontFamily: String
    public var size: Double
    public var bold = false
    public var italic = false
    public var underline = false
    public var strikethrough = false

    public init(fontFamily: String = "Helvetica", size: Double = 18) {
        self.fontFamily = fontFamily
        self.size = size
    }

    public static let sizes: [Double] = [8, 9, 10, 11, 12, 14, 16, 18, 20, 22, 24, 26, 28, 36, 48, 72]

    /// The font, with bold and italic applied where the family has them.
    public var font: CTFont {
        let base = CTFontCreateWithName(fontFamily as CFString, size, nil)
        var traits: CTFontSymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        guard !traits.isEmpty else { return base }
        return CTFontCreateCopyWithSymbolicTraits(base, size, nil, traits, traits) ?? base
    }

    /// The text laid out in a column `width` pixels wide.
    func framesetter(for text: String, color: Color32) -> CTFramesetter {
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
        ]
        if underline {
            attributes[NSAttributedString.Key(kCTUnderlineStyleAttributeName as String)] = CTUnderlineStyle.single.rawValue
        }
        return CTFramesetterCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    /// The height, in whole pixels, that `text` needs in a column `width` pixels wide.
    public func height(of text: String, width: Int) -> Int {
        let size = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter(for: text.isEmpty ? " " : text, color: .black), CFRange(), nil,
            CGSize(width: CGFloat(max(width, 1)), height: .greatestFiniteMagnitude), nil)
        return Int(size.height.rounded(.up))
    }
}

extension Bitmap {
    /// Draws `text` wrapped inside `rect` in `color`, on a `background` fill if given
    /// (the opaque option). Pixel-sharp when `smooth` is false.
    public mutating func drawText(_ text: String, in rect: PixelRect, style: TextStyle, color: Color32,
                                  background: Color32?, smooth: Bool) {
        if let background {
            fillRect(origin: PixelPoint(x: rect.minX, y: rect.minY), width: rect.width, height: rect.height, color: background)
        }
        guard !text.isEmpty else { return }
        let framesetter = style.framesetter(for: text, color: color)
        let height = height
        // Core Text lays out top-down inside a rectangle in y-up coordinates.
        let box = CGRect(x: CGFloat(rect.minX), y: CGFloat(height - rect.maxY - 1), width: CGFloat(rect.width), height: CGFloat(rect.height))
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: box, transform: nil), nil)
        withUnflippedContext { context in
            context.setShouldAntialias(smooth)
            context.setShouldSmoothFonts(false)
            context.clip(to: box)
            CTFrameDraw(frame, context)
            if style.strikethrough {
                Self.strikeThrough(frame, in: box, font: style.font, color: color, context: context)
            }
        }
    }

    /// Core Text doesn't draw strikethrough, so rule a line through each line of text
    /// at half the x-height.
    private static func strikeThrough(_ frame: CTFrame, in box: CGRect, font: CTFont, color: Color32, context: CGContext) {
        let lines = CTFrameGetLines(frame) as! [CTLine]
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(), &origins)
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(max(CTFontGetUnderlineThickness(font), 1))
        for (line, origin) in zip(lines, origins) {
            let width = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
            guard width > 0 else { continue }
            let y = box.minY + origin.y + CTFontGetXHeight(font) / 2
            context.move(to: CGPoint(x: box.minX + origin.x, y: y))
            context.addLine(to: CGPoint(x: box.minX + origin.x + width, y: y))
        }
        context.strokePath()
    }

    /// A Core Graphics context over the pixels in its natural y-up orientation.
    private mutating func withUnflippedContext(_ body: (CGContext) -> Void) {
        let width = width, height = height
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: Self.colorSpace, bitmapInfo: Self.bitmapInfo) else { return }
            body(context)
        }
    }
}
