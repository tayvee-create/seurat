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

    /// Where the near-black, dark, mid, light and neutral steps sit on OKLCH
    /// lightness before the ladder is fitted round the chosen colour.
    static let ladder: [Double] = [0.18, 0.34, 0.52, 0.74, 0.94]

    /// The palette in Role order, built round `base`:
    /// - The colour takes the step nearest its own lightness (a very pale colour
    ///   becomes the neutral background, a very dark one the near-black), and the
    ///   other steps are spaced evenly between it and the ends of the ladder.
    /// - Every step keeps the colour's relative strength: if it's 60% as vivid as
    ///   its hue can be, so are they.
    /// - The accent sits at the lightness where its hue is most vivid, so yellows
    ///   come out golden rather than khaki and blues stay deep.
    /// `hueShift` turns the hue this many degrees more at each lighter step (and
    /// the other way for the near-black), as painters do to keep a ramp lively.
    public static func colours(for base: Color32, accent: Accent, hueShift: Double = 0) -> [Color32] {
        let lch = OKLCH(base)
        func make(_ lightness: Double, _ chroma: Double, _ hue: Double) -> Color32 {
            var h = hue.truncatingRemainder(dividingBy: 360)
            if h < 0 { h += 360 }
            return OKLCH(lightness: lightness, chroma: chroma, hue: h).color
        }

        // Fit the ladder round the colour.
        let slot = ladder.indices.min { abs(ladder[$0] - lch.lightness) < abs(ladder[$1] - lch.lightness) }!
        var lightness = ladder
        lightness[slot] = lch.lightness
        let bottom = ladder.first!, top = ladder.last!, last = ladder.count - 1
        for i in 0..<slot {
            lightness[i] = bottom + (lch.lightness - bottom) * Double(i) / Double(slot)
        }
        for i in (slot + 1)..<ladder.count {
            lightness[i] = lch.lightness + (top - lch.lightness) * Double(i - slot) / Double(last - slot)
        }

        // How vivid the colour is for its hue; greys get a hint of colour so the
        // steps still read as a family.
        let strength = lch.chroma < 0.02 ? 0.15
            : min(1, lch.chroma / max(OKLCH.maxChroma(lightness: lch.lightness, hue: lch.hue), 0.001))

        // The accent, at the lightness where its hue can be most vivid.
        let accentHue: Double, accentLightness: Double, accentChroma: Double
        if let offset = accent.hueOffset {
            accentHue = lch.hue + offset
            var bestLightness = 0.55, bestChroma = 0.0
            for step in 0...27 {
                let l = 0.55 + Double(step) * 0.01
                let c = OKLCH.maxChroma(lightness: l, hue: accentHue)
                if c > bestChroma { bestChroma = c; bestLightness = l }
            }
            accentLightness = bestLightness
            accentChroma = max(strength, 0.55) * bestChroma
        } else {
            accentHue = 75
            accentLightness = 0.66
            accentChroma = 0.6 * OKLCH.maxChroma(lightness: 0.66, hue: 75)
        }

        // Near-black, dark, mid and light: the colour's hue (yellows warming as they
        // darken) at its relative strength; the near-black only lightly tinted and
        // the light step a touch softer.
        let softening = [0.6, 1, 1, 0.85]
        var palette: [Color32] = (0..<4).map { i in
            if i == slot { return base }
            let hue = lch.hue - warming(hue: lch.hue, lightness: lightness[i]) + hueShift * Double(i - 1)
            var chroma = strength * OKLCH.maxChroma(lightness: lightness[i], hue: hue) * softening[i]
            if i == 0 { chroma = min(chroma, 0.045) }
            return make(lightness[i], chroma, hue)
        }
        // The neutral: nearly grey, tinted towards the accent so the background
        // tones in with it (unless the colour itself is the neutral).
        palette.append(slot == 4 ? base
            : make(lightness[4], min(0.028, 0.4 * OKLCH.maxChroma(lightness: lightness[4], hue: accentHue)), accentHue))
        palette.append(make(accentLightness, accentChroma, accentHue + hueShift * 2))
        return palette
    }

    /// How many degrees to turn a yellow towards orange at `lightness`: none for
    /// other hues or at 75% lightness and above, up to 25° for the near-black. OKLCH yellows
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
