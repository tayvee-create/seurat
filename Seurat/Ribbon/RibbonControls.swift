import SwiftUI

/// The toolbar's colours, with dark-mode counterparts. One flat surface, hairline
/// dividers, grey captions; the selected tool takes the system accent colour.
enum RibbonStyle {
    static let background = Color(light: 0xF6F6F7, dark: 0x2B2B2D)
    static let tabBackground = Color(light: 0xFFFFFF, dark: 0x1F1F21)
    static let separator = Color(light: 0xE2E2E5, dark: 0x3B3B3E)
    static let caption = Color(light: 0x6E6E73, dark: 0x9A9AA0)
    static let hover = Color.primary.opacity(0.07)
    static let hoverBorder = Color.clear
    static let selected = Color.accentColor.opacity(0.16)
    static let selectedBorder = Color.accentColor.opacity(0.55)
    static let swatchBorder = Color.primary.opacity(0.18)
    static let statusBar = Color(light: 0xF0F0F0, dark: 0x252525)
}

/// Sizes shared by every toolbar control, so the gaps all match.
enum ToolbarMetrics {
    /// The height every group's controls sit in, above its caption.
    static let content: CGFloat = 56
    /// A square button.
    static let button: CGFloat = 28
    /// An icon inside a square button.
    static let icon: CGFloat = 20
    /// The gap between buttons.
    static let gap: CGFloat = 4
    static let cornerRadius: CGFloat = 6
}

extension Color {
    /// A colour that follows the system appearance, from 0xRRGGBB values.
    init(light: UInt32, dark: UInt32) {
        func components(_ hex: UInt32) -> (CGFloat, CGFloat, CGFloat) {
            (CGFloat(hex >> 16 & 0xFF) / 255, CGFloat(hex >> 8 & 0xFF) / 255, CGFloat(hex & 0xFF) / 255)
        }
        let (lr, lg, lb) = components(light), (dr, dg, db) = components(dark)
        #if os(macOS)
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: dr, green: dg, blue: db, alpha: 1)
                : NSColor(srgbRed: lr, green: lg, blue: lb, alpha: 1)
        })
        #else
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: dr, green: dg, blue: db, alpha: 1)
                : UIColor(red: lr, green: lg, blue: lb, alpha: 1)
        })
        #endif
    }
}

/// A captioned group of the toolbar, with a short hairline after it.
struct ToolbarGroup<Content: View>: View {
    let title: String
    var divider = true
    @ViewBuilder let content: Content
    @Environment(\.toolbarLayout) private var layout

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 3) {
                content
                    .frame(height: ToolbarMetrics.content)
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(RibbonStyle.caption)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, layout >= .tight ? 7 : 12)
            .padding(.top, 6)
            .padding(.bottom, 5)
            if divider {
                Rectangle()
                    .fill(RibbonStyle.separator)
                    .frame(width: 1, height: ToolbarMetrics.content - 4)
                    .padding(.bottom, 14)
            }
        }
    }
}

/// The hover and selected highlight shared by every toolbar button.
struct RibbonHighlight: ViewModifier {
    var isSelected = false
    var isEnabled = true
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .background(fill, in: RoundedRectangle(cornerRadius: ToolbarMetrics.cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: ToolbarMetrics.cornerRadius).strokeBorder(border, lineWidth: 1))
            .contentShape(Rectangle())
            .onHover { isHovering = $0 && isEnabled }
            .opacity(isEnabled ? 1 : 0.35)
    }

    private var fill: Color {
        isSelected ? RibbonStyle.selected : isHovering ? RibbonStyle.hover : .clear
    }

    private var border: Color {
        isSelected ? RibbonStyle.selectedBorder : .clear
    }
}

extension View {
    func ribbonHighlight(isSelected: Bool = false, isEnabled: Bool = true) -> some View {
        modifier(RibbonHighlight(isSelected: isSelected, isEnabled: isEnabled))
    }
}

/// A square icon button; its name is the tooltip.
struct ToolbarButton<Icon: View>: View {
    let title: String
    var isSelected = false
    var isEnabled = true
    let action: () -> Void
    @ViewBuilder let icon: Icon

    var body: some View {
        Button(action: action) {
            icon
                .frame(width: ToolbarMetrics.icon, height: ToolbarMetrics.icon)
                .frame(width: ToolbarMetrics.button, height: ToolbarMetrics.button)
                .ribbonHighlight(isSelected: isSelected, isEnabled: isEnabled)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .help(title)
        .accessibilityLabel(title)
    }
}

extension ToolbarButton where Icon == AnyView {
    /// A square button with an SF Symbol.
    init(title: String, systemImage: String, isSelected: Bool = false, isEnabled: Bool = true,
         action: @escaping () -> Void) {
        self.init(title: title, isSelected: isSelected, isEnabled: isEnabled, action: action) {
            AnyView(ToolbarSymbol(name: systemImage))
        }
    }
}

/// An SF Symbol drawn at the toolbar's icon weight.
struct ToolbarSymbol: View {
    let name: String
    var size: CGFloat = 15

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(.primary)
    }
}

/// A small down arrow, for buttons that open a menu.
struct MenuChevron: View {
    var body: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 7, weight: .semibold))
            .foregroundStyle(.secondary)
    }
}

/// The look of an icon button that opens a menu: the icon with a small arrow.
struct ToolbarMenuLabel<Icon: View>: View {
    var isSelected = false
    var isEnabled = true
    @ViewBuilder let icon: Icon

    var body: some View {
        HStack(spacing: 2) {
            icon.frame(width: ToolbarMetrics.icon, height: ToolbarMetrics.icon)
            MenuChevron()
        }
        .padding(.leading, 4)
        .padding(.trailing, 5)
        .frame(height: ToolbarMetrics.button)
        .ribbonHighlight(isSelected: isSelected, isEnabled: isEnabled)
    }
}

/// A tall button for a group of its own (Select, Brushes, Size): a big icon with
/// the menu arrow underneath.
struct ToolbarLargeLabel<Icon: View>: View {
    var isSelected = false
    var isEnabled = true
    @ViewBuilder let icon: Icon

    var body: some View {
        VStack(spacing: 4) {
            icon.frame(width: 26, height: 26)
            MenuChevron()
        }
        .frame(width: 42, height: ToolbarMetrics.content - 4)
        .ribbonHighlight(isSelected: isSelected, isEnabled: isEnabled)
    }
}

/// A button that opens a menu, styled for the toolbar.
func toolbarMenu<Items: View, Label: View>(_ title: String, @ViewBuilder items: () -> Items,
                                           @ViewBuilder label: () -> Label) -> some View {
    Menu(content: items, label: label)
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(title)
        .accessibilityLabel(title)
}
