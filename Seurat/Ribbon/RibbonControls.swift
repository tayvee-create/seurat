import SwiftUI

/// Colours for the ribbon, with dark-mode counterparts.
enum RibbonStyle {
    static let background = Color(light: 0xF5F6F7, dark: 0x2B2B2B)
    static let tabBackground = Color(light: 0xFFFFFF, dark: 0x202020)
    static let separator = Color(light: 0xE2E3E4, dark: 0x3C3C3C)
    static let caption = Color(light: 0x6D6D6D, dark: 0xA0A0A0)
    static let hover = Color(light: 0xE5F1FB, dark: 0x3A3F45)
    static let hoverBorder = Color(light: 0xCCE4F7, dark: 0x4A5560)
    static let selected = Color(light: 0xCCE8FF, dark: 0x25465F)
    static let selectedBorder = Color(light: 0x99D1FF, dark: 0x3C7AAB)
    static let swatchBorder = Color(light: 0xA0A0A0, dark: 0x707070)
    static let statusBar = Color(light: 0xF0F0F0, dark: 0x252525)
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

/// A captioned section of the ribbon, with a separator on its trailing edge.
struct RibbonGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 2) {
                content
                    .frame(maxHeight: .infinity)
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(RibbonStyle.caption)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            Rectangle()
                .fill(RibbonStyle.separator)
                .frame(width: 1)
                .padding(.vertical, 4)
        }
    }
}

/// The hover/selected highlight shared by every ribbon button.
struct RibbonHighlight: ViewModifier {
    var isSelected = false
    var isEnabled = true
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .background(fill, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(border, lineWidth: 1))
            .contentShape(Rectangle())
            .onHover { isHovering = $0 && isEnabled }
            .opacity(isEnabled ? 1 : 0.4)
    }

    private var fill: Color {
        isSelected ? RibbonStyle.selected : isHovering ? RibbonStyle.hover : .clear
    }

    private var border: Color {
        isSelected ? RibbonStyle.selectedBorder : isHovering ? RibbonStyle.hoverBorder : .clear
    }
}

extension View {
    func ribbonHighlight(isSelected: Bool = false, isEnabled: Bool = true) -> some View {
        modifier(RibbonHighlight(isSelected: isSelected, isEnabled: isEnabled))
    }
}

/// A tall button: large icon with its label underneath (Paste, Select, Brushes, Size…).
struct RibbonLargeButton<Icon: View>: View {
    let title: String
    var isSelected = false
    var isEnabled = true
    var showsMenuIndicator = false
    let action: () -> Void
    @ViewBuilder let icon: Icon

    var body: some View {
        Button(action: action) { label }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .help(title)
    }

    var label: some View {
        VStack(spacing: 2) {
            icon.frame(width: 32, height: 32)
            Text(title)
                .font(.system(size: 12))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .fixedSize()
            if showsMenuIndicator {
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .frame(minWidth: 44, maxHeight: .infinity, alignment: .top)
        .ribbonHighlight(isSelected: isSelected, isEnabled: isEnabled)
    }
}

/// A one-line button: small icon and an optional label (Cut, Copy, Crop…).
struct RibbonSmallButton<Icon: View>: View {
    let title: String
    var showsTitle = true
    var isSelected = false
    var isEnabled = true
    let action: () -> Void
    @ViewBuilder let icon: Icon

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                icon.frame(width: 20, height: 20)
                if showsTitle {
                    Text(title).font(.system(size: 12)).fixedSize()
                }
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 1)
            .ribbonHighlight(isSelected: isSelected, isEnabled: isEnabled)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// The look of a small ribbon button without the button, for menus.
struct RibbonSmallButtonLabel<Icon: View>: View {
    let title: String
    var showsMenuIndicator = false
    @ViewBuilder let icon: Icon

    var body: some View {
        HStack(spacing: 4) {
            icon.frame(width: 20, height: 20)
            Text(title).font(.system(size: 12)).fixedSize()
            if showsMenuIndicator {
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
            }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 1)
        .ribbonHighlight()
    }
}

extension RibbonSmallButton where Icon == AnyView {
    /// A small button with an SF Symbol icon.
    init(title: String, systemImage: String, showsTitle: Bool = true, isSelected: Bool = false,
         isEnabled: Bool = true, tint: Color = .primary, action: @escaping () -> Void) {
        self.init(title: title, showsTitle: showsTitle, isSelected: isSelected, isEnabled: isEnabled, action: action) {
            AnyView(Image(systemName: systemImage).font(.system(size: 14)).foregroundStyle(tint))
        }
    }
}

/// A tall button split in two, as in Paint: the icon does the main action and the
/// caption with its arrow opens a menu of choices (Paste, Select, Brushes).
struct RibbonSplitButton<Icon: View, Items: View>: View {
    let title: String
    var isSelected = false
    let action: () -> Void
    @ViewBuilder let icon: Icon
    @ViewBuilder let items: Items

    var body: some View {
        VStack(spacing: 0) {
            Button(action: action) {
                icon.frame(width: 32, height: 32)
                    .padding(.horizontal, 5)
                    .padding(.top, 3)
                    .padding(.bottom, 1)
                    .frame(minWidth: 44)
                    .ribbonHighlight()
            }
            .buttonStyle(.plain)
            .help(title)
            Menu {
                items
            } label: {
                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 12))
                        .fixedSize()
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
                }
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 5)
                .padding(.bottom, 3)
                .frame(minWidth: 44)
                .ribbonHighlight()
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .ribbonHighlight(isSelected: isSelected)
    }
}
