import CoreGraphics
import CoreText
import Foundation

/// The numbered badges that mark the steps on a screenshot.
extension Bitmap {
    /// How far from its middle pixel a badge can paint, its ring included.
    static func stepReach(diameter: Int) -> Int {
        diameter / 2 + ringWidth(diameter: diameter) + 2
    }

    private static func ringWidth(diameter: Int) -> Int {
        max(diameter / 16, 1)
    }

    /// A disc in `color` with `number` in its middle, in black or white, whichever
    /// reads better, and a thin ring of the same so it stands out on any picture.
    /// Returns the area it may have painted.
    @discardableResult
    public mutating func drawStep(_ number: Int, at centre: PixelPoint, diameter: Int, color: Color32, smooth: Bool) -> PixelRect {
        let ink = color.prefersWhiteText ? Color32.white : .black
        let middle = CGPoint(x: Double(centre.x) + 0.5, y: Double(height - centre.y) - 0.5)
        let radius = Double(diameter) / 2, ring = Double(Self.ringWidth(diameter: diameter))
        let digits = String(number)
        // Longer numbers are set smaller, so three figures still fit the disc.
        let size = Double(diameter) * [0.62, 0.52, 0.4][min(digits.count, 3) - 1]
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: digits, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink.cgColor,
        ]))
        withUnflippedContext { context in
            context.setShouldAntialias(smooth)
            context.setShouldSmoothFonts(false)
            func disc(_ radius: Double, _ color: Color32) {
                context.setFillColor(color.cgColor)
                context.fillEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2))
            }
            disc(radius + ring, ink)
            disc(radius, color)
            // Centred on the figures' own shape, not the line's height.
            let box = CTLineGetImageBounds(line, context)
            context.textPosition = CGPoint(x: middle.x - box.midX, y: middle.y - box.midY)
            CTLineDraw(line, context)
        }
        return PixelRect(centre, centre).expanded(by: Self.stepReach(diameter: diameter))
    }
}

extension Color32 {
    /// Whether white reads better than black on this colour.
    var prefersWhiteText: Bool {
        0.299 * Double(red) + 0.587 * Double(green) + 0.114 * Double(blue) < 150
    }
}
