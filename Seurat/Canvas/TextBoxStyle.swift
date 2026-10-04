import SeuratEngine
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Text attributes for the live text box, matching what the engine stamps: the
/// Text tool's font in Colour 1, with underline and strikethrough.
enum TextBoxStyle {
    static func attributes(for settings: ToolSettings) -> [NSAttributedString.Key: Any] {
        let style = settings.textStyle
        #if os(macOS)
        var attributes: [NSAttributedString.Key: Any] = [
            .font: style.font as NSFont,
            .foregroundColor: NSColor(cgColor: settings.foreground.cgColor) ?? .black,
        ]
        #else
        var attributes: [NSAttributedString.Key: Any] = [
            .font: style.font as UIFont,
            .foregroundColor: UIColor(cgColor: settings.foreground.cgColor),
        ]
        #endif
        if style.underline { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if style.strikethrough { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        return attributes
    }
}
