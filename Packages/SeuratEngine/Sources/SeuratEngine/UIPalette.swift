import Foundation

/// A six-colour palette for designing an app or web page from one colour, in the
/// style of the stacked palettes shared by UI designers: a near-black tinted with
/// the colour, a dark, mid and light step of it, a warm pale neutral and one accent.
/// Worked out in OKLCH, so each step looks evenly lighter whatever the hue.
public enum UIPalette {
    /// What each colour is for, darkest first.
    public enum Role: String, CaseIterable, Sendable {
        case nearBlack = "Near-black", dark = "Dark", mid = "Mid", light = "Light"
        case neutral = "Neutral", accent = "Accent"

        /// Where it typically goes in an interface.
        public var use: String {
            switch self {
            case .nearBlack: "Backgrounds and body text"
            case .dark: "Panels, cards and headers"
            case .mid: "The main brand colour"
            case .light: "Highlights and soft fills"
            case .neutral: "Light backgrounds"
            case .accent: "Buttons and anything to notice"
            }
        }
    }

    /// How the accent is chosen.
    public enum Accent: String, CaseIterable, Sendable {
        case complementary = "Complementary"
        case nearComplement = "Near-complement"
        case split = "Split"
        case analogous = "Analogous"
        case earthy = "Earthy ochre"

        /// Degrees round the wheel from the chosen colour; nil for a fixed hue.
        public var hueOffset: Double? {
            switch self {
            case .complementary: 180
            case .nearComplement: 200
            case .split: 150
            case .analogous: 60
            case .earthy: nil
            }
        }

        public var explanation: String {
            switch self {
            case .complementary: "Opposite on the wheel (180°): the strongest contrast."
            case .nearComplement: "Just short of opposite (160° the other way), like teal with orange: strong but less harsh."
            case .split: "Just short of opposite the other way (150°): contrasting, with a softer clash."
            case .analogous: "60° round: a gentle, harmonious accent."
            case .earthy: "A warm ochre whatever the colour, for natural, earthy palettes."
            }
        }
    }

    /// OKLCH lightness of each step, darkest first (the accent's is separate).
    static let lightness: [Role: Double] = [.nearBlack: 0.17, .dark: 0.32, .mid: 0.48, .light: 0.75, .neutral: 0.9]

    /// The palette in Role order. `hueShift` turns the hue this many degrees more at
    /// each lighter step (and the other way for the near-black), as painters do to
    /// keep a ramp lively.
    public static func colours(for base: Color32, accent: Accent, hueShift: Double = 0) -> [Color32] {
        let lch = OKLCH(base)
        // Greys get a hint of colour so the steps still read as a family.
        let chroma = max(lch.chroma, 0.04)
        let accentHue: Double, accentLightness: Double, accentChroma: Double
        if let offset = accent.hueOffset {
            accentHue = lch.hue + offset
            accentLightness = 0.62
            accentChroma = max(chroma, 0.14)
        } else {
            accentHue = 75
            accentLightness = 0.64
            accentChroma = 0.11
        }
        func make(_ lightness: Double, _ chroma: Double, _ hue: Double) -> Color32 {
            var h = hue.truncatingRemainder(dividingBy: 360)
            if h < 0 { h += 360 }
            return OKLCH(lightness: lightness, chroma: chroma, hue: h).color
        }
        // Dark yellows look olive, so yellows warm towards gold as they darken.
        func hue(_ step: Role) -> Double { lch.hue - warming(hue: lch.hue, lightness: lightness[step]!) }
        var palette = [
            make(lightness[.nearBlack]!, min(0.035, chroma * 0.35), hue(.nearBlack) - hueShift),
            make(lightness[.dark]!, chroma * 0.55, hue(.dark)),
            make(lightness[.mid]!, chroma * 0.85, hue(.mid) + hueShift),
            make(lightness[.light]!, chroma * 0.45, hue(.light) + hueShift * 2),
            make(lightness[.neutral]!, 0.03, accentHue),
            make(accentLightness, accentChroma, accentHue + hueShift * 2),
        ]
        // The colour itself takes the place of whichever of the dark, mid and light
        // steps is nearest its lightness, so it's always in the palette.
        let ramp: [Role] = [.dark, .mid, .light]
        let nearest = ramp.min { abs(lightness[$0]! - lch.lightness) < abs(lightness[$1]! - lch.lightness) }!
        palette[Role.allCases.firstIndex(of: nearest)!] = base
        return palette
    }

    /// How many degrees to turn a yellow towards orange at `lightness`: none for
    /// other hues or at the light step, up to 25° for the near-black. OKLCH yellows
    /// sit around 85–115°; the effect fades out over 20° either side.
    static func warming(hue: Double, lightness: Double) -> Double {
        let yellowness: Double
        switch hue {
        case 85...115: yellowness = 1
        case 65..<85: yellowness = (hue - 65) / 20
        case 115..<135: yellowness = (135 - hue) / 20
        default: yellowness = 0
        }
        let darkness = min(max((0.75 - lightness) / 0.58, 0), 1)
        return 25 * yellowness * darkness
    }

    /// A palette kept in one of the save slots: the settings that made it, so it
    /// can be brought back and tweaked, and its six colours.
    public struct Saved: Equatable, Sendable {
        public let reference: Color32
        public let accent: Accent
        public let hueShift: Double
        public let colours: [Color32]

        public init(reference: Color32, accent: Accent, hueShift: Double) {
            self.reference = reference
            self.accent = accent
            self.hueShift = hueShift
            colours = UIPalette.colours(for: reference, accent: accent, hueShift: hueShift)
        }

        /// Whether these are the settings showing now.
        public func matches(reference: Color32, accent: Accent, hueShift: Double) -> Bool {
            self.reference == reference && self.accent == accent && self.hueShift == hueShift
        }
    }

    /// How many palettes can be saved at once.
    public static let slotCount = 3

    /// The palette as text: one "Role  #RRGGBB" line per colour.
    public static func text(_ colours: [Color32]) -> String {
        zip(Role.allCases, colours).map { "\($0.rawValue)  \($1.hexString)" }.joined(separator: "\n")
    }
}
