import Foundation

/// Colour accessibility: the WCAG contrast between two colours, the nearest colour
/// to one that reads clearly against another, colours that go with it and still
/// read clearly, and how a colour looks to people with colour blindness.
public enum AccessibleColours {
    // MARK: Contrast (WCAG 2)

    /// How bright a colour is to the eye, 0 (black) to 1 (white), as WCAG measures it.
    public static func relativeLuminance(_ colour: Color32) -> Double {
        func linear(_ channel: UInt8) -> Double {
            let c = Double(channel) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(colour.red) + 0.7152 * linear(colour.green) + 0.0722 * linear(colour.blue)
    }

    /// The contrast ratio between two colours, from 1 (the same) to 21 (black and white).
    public static func contrast(_ a: Color32, _ b: Color32) -> Double {
        let la = relativeLuminance(a), lb = relativeLuminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// The WCAG levels, each with the contrast it needs.
    public enum Level: String, CaseIterable, Sendable {
        case textAA = "Text, AA"
        case textAAA = "Text, AAA"
        case largeTextAA = "Large text, AA"
        case largeTextAAA = "Large text, AAA"
        case graphics = "Buttons and icons"

        public var minimum: Double {
            switch self {
            case .textAA: 4.5
            case .textAAA: 7
            case .largeTextAA: 3
            case .largeTextAAA: 4.5
            case .graphics: 3
            }
        }

        /// What it means, in a sentence.
        public var explanation: String {
            switch self {
            case .textAA: "Ordinary text: the level most websites and apps aim for (4.5:1)."
            case .textAAA: "Ordinary text for the widest range of eyesight (7:1)."
            case .largeTextAA: "Big or bold text, such as headings (3:1)."
            case .largeTextAAA: "Big or bold text for the widest range of eyesight (4.5:1)."
            case .graphics: "Icons, button edges, chart lines and form borders (3:1)."
            }
        }
    }

    // MARK: Fixing a colour

    /// The colour nearest to `colour` that has at least `ratio` contrast with
    /// `other`: same hue, as much of its colourfulness as possible, made only as much
    /// lighter or darker as it needs. Nil if no lightness gets there (a mid grey
    /// against 7:1, say). `colour` itself if it already passes.
    public static func nearest(to colour: Color32, against other: Color32, ratio: Double) -> Color32? {
        if contrast(colour, other) >= ratio { return colour }
        let lch = OKLCH(colour)
        func at(_ lightness: Double) -> Color32 {
            OKLCH(lightness: lightness, chroma: lch.chroma, hue: lch.hue).color
        }
        func passes(_ lightness: Double) -> Bool { contrast(at(lightness), other) >= ratio }
        // Darker: passing lightnesses run from 0 up to some point; lighter: from some point up to 1.
        var candidates: [(lightness: Double, distance: Double)] = []
        if passes(0) {
            var low = 0.0, high = lch.lightness
            for _ in 0..<32 { let mid = (low + high) / 2; if passes(mid) { low = mid } else { high = mid } }
            candidates.append((low, lch.lightness - low))
        }
        if passes(1) {
            var low = lch.lightness, high = 1.0
            for _ in 0..<32 { let mid = (low + high) / 2; if passes(mid) { high = mid } else { low = mid } }
            candidates.append((high, high - lch.lightness))
        }
        guard let best = candidates.min(by: { $0.distance < $1.distance }) else { return nil }
        // Rounding to whole bytes can land a hair short; step on until it passes.
        var lightness = best.lightness
        let step = lightness < lch.lightness ? -0.001 : 0.001
        while !passes(lightness), (0...1).contains(lightness + step) { lightness += step }
        return passes(lightness) ? at(lightness) : nil
    }

    // MARK: Colours that go with it

    /// A colour that goes with the base colour and reads clearly against it.
    public struct Partner: Equatable, Sendable {
        public let name: String
        public let colour: Color32
        public let contrast: Double
    }

    /// Black or white, whichever reads better on `colour`.
    public static func bestTextColour(on colour: Color32) -> Color32 {
        contrast(.black, colour) >= contrast(.white, colour) ? .black : .white
    }

    /// Colours that go with `base` (the best of black and white, a deeper or paler
    /// shade of it, and its colour-wheel partners), each made just light or dark
    /// enough for `ratio` contrast with it. Partners that can't reach it are left out.
    ///
    /// White, black and greys have no hue to find partners for, so with one of those
    /// the partners come from `inspiration` instead, if it's given and has a hue.
    public static func partners(for base: Color32, inspiredBy inspiration: Color32? = nil, ratio: Double = 4.5) -> [Partner] {
        let source = inspiration.flatMap { !ColourHarmony.hasHue(base) && ColourHarmony.hasHue($0) ? $0 : nil } ?? base
        let lch = OKLCH(source)
        let text = bestTextColour(on: base)
        var partners: [Partner] = []
        var seen: Set<Color32> = [base]
        if contrast(text, base) >= ratio {
            partners.append(Partner(name: text == .black ? "Black" : "White", colour: text, contrast: contrast(text, base)))
            seen.insert(text)
        }
        func add(_ name: String, hueOffset: Double) {
            // A touch of colour even from a grey, so the partners aren't all grey.
            let start = OKLCH(lightness: lch.lightness, chroma: max(lch.chroma, 0.04), hue: lch.hue + hueOffset).color
            guard let colour = nearest(to: start, against: base, ratio: ratio), seen.insert(colour).inserted else { return }
            partners.append(Partner(name: name, colour: colour, contrast: contrast(colour, base)))
        }
        add("Same hue", hueOffset: 0)
        if ColourHarmony.hasHue(source) {
            add("Complementary", hueOffset: 180)
            add("Analogous", hueOffset: -30)
            add("Analogous", hueOffset: 30)
            add("Triadic", hueOffset: 120)
            add("Triadic", hueOffset: 240)
        }
        return partners
    }

    // MARK: Colour blindness

    /// The common kinds of colour blindness.
    public enum Vision: String, CaseIterable, Sendable {
        case protanopia = "Protanopia"
        case deuteranopia = "Deuteranopia"
        case tritanopia = "Tritanopia"

        /// Who it affects, in a few words.
        public var description: String {
            switch self {
            case .protanopia: "red-blind, about 1 in 100 men"
            case .deuteranopia: "green-blind, the most common"
            case .tritanopia: "blue-blind, rare"
            }
        }

        /// Machado, Oliveira and Fernandes (2009), full severity, on linear sRGB.
        var matrix: [Double] {
            switch self {
            case .protanopia: [0.152286, 1.052583, -0.204868, 0.114503, 0.786281, 0.099216, -0.003882, -0.048116, 1.051998]
            case .deuteranopia: [0.367322, 0.860646, -0.227968, 0.280085, 0.672501, 0.047413, -0.011820, 0.042940, 0.968881]
            case .tritanopia: [1.255528, -0.076749, -0.178779, -0.078411, 0.930809, 0.147602, 0.004733, 0.691367, 0.303900]
            }
        }
    }

    /// Roughly how `colour` looks to someone with `vision`.
    public static func simulate(_ colour: Color32, as vision: Vision) -> Color32 {
        func linear(_ channel: UInt8) -> Double {
            let c = Double(channel) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        func byte(_ value: Double) -> UInt8 {
            let v = min(max(value, 0), 1)
            let encoded = v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
            return UInt8((encoded * 255).rounded())
        }
        let r = linear(colour.red), g = linear(colour.green), b = linear(colour.blue), m = vision.matrix
        return Color32(red: byte(m[0] * r + m[1] * g + m[2] * b),
                       green: byte(m[3] * r + m[4] * g + m[5] * b),
                       blue: byte(m[6] * r + m[7] * g + m[8] * b))
    }

    /// How different two colours look, in OKLab distance: under about 0.1 they are
    /// easy to mix up if colour alone tells them apart.
    public static func difference(_ a: Color32, _ b: Color32) -> Double {
        let p = OKLCH(a), q = OKLCH(b)
        func lab(_ c: OKLCH) -> (Double, Double, Double) {
            let h = c.hue * .pi / 180
            return (c.lightness, c.chroma * cos(h), c.chroma * sin(h))
        }
        let (l1, a1, b1) = lab(p), (l2, a2, b2) = lab(q)
        return ((l1 - l2) * (l1 - l2) + (a1 - a2) * (a1 - a2) + (b1 - b2) * (b1 - b2)).squareRoot()
    }
}
