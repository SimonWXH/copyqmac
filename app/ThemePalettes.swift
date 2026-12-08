// Twenty curated theme palettes (Appendix A of docs/design.md), WCAG contrast
// derivation against real window backgrounds (#FFFFFF light, #1E1E1E dark),
// and the textured swatch preview used exclusively in Settings.

import AppKit
import SwiftUI

// MARK: - sRGB Colour & WCAG Contrast

/// An sRGB colour parsed from a `#RRGGBB` hex string.
public struct SRGBColor: Equatable, Sendable {
    public let hex: String
    public let red: Double
    public let green: Double
    public let blue: Double

    public static let lightWindowBackground = SRGBColor(hex: "#FFFFFF")
    public static let darkWindowBackground = SRGBColor(hex: "#1E1E1E")
    public static let black = SRGBColor(hex: "#000000")
    public static let white = SRGBColor(hex: "#FFFFFF")

    public init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        precondition(cleaned.count == 6, "Expected 6-digit hex colour, got \(hex)")
        let value = UInt32(cleaned, radix: 16) ?? 0
        self.hex = "#" + cleaned.uppercased()
        self.red = Double((value >> 16) & 0xFF) / 255.0
        self.green = Double((value >> 8) & 0xFF) / 255.0
        self.blue = Double(value & 0xFF) / 255.0
    }

    public init(red: Double, green: Double, blue: Double) {
        let r = min(max(red, 0), 1)
        let g = min(max(green, 0), 1)
        let b = min(max(blue, 0), 1)
        self.red = r
        self.green = g
        self.blue = b
        self.hex = String(
            format: "#%02X%02X%02X",
            Int((r * 255.0).rounded()),
            Int((g * 255.0).rounded()),
            Int((b * 255.0).rounded())
        )
    }

    public var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1.0)
    }

    public var color: Color {
        Color(nsColor: nsColor)
    }

    /// Relative luminance per WCAG 2.x (IEC 61966-2-1 sRGB transfer).
    public var relativeLuminance: Double {
        func linearize(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(red) + 0.7152 * linearize(green) + 0.0722 * linearize(blue)
    }

    /// WCAG contrast ratio against `background` (1.0 ... 21.0).
    public func contrastRatio(against background: SRGBColor) -> Double {
        let l1 = relativeLuminance
        let l2 = background.relativeLuminance
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// Linearly blends this colour toward `other` by `fraction` (0...1) in sRGB.
    public func blended(toward other: SRGBColor, fraction: Double) -> SRGBColor {
        let t = min(max(fraction, 0), 1)
        return SRGBColor(
            red: red + (other.red - red) * t,
            green: green + (other.green - green) * t,
            blue: blue + (other.blue - blue) * t
        )
    }
}

// MARK: - Texture Metadata

public enum PaletteTextureKind: String, Equatable, Sendable {
    case hatching
    case flowLines
    case filmGrain
    case digits
    case ringHalftone
    case engraving
    case triangleDots
    case ledMatrix
    case hexDots
    case flutedGlass
    case waveLines
    case contourBands
    case ascii
    case braille
    case mezzotint
    case diamondDots
    case bayerDither
    case pixelDither
    case crtScanlines
    case halftone
}

public enum PaletteTextureParameter: Equatable, Sendable {
    case periodPx(Int)
    case layeredPeriodPx(layers: Int, periodPx: Int)
    case lightnessPercent(Double)
    case asciiRamp(String)
    case bayerMatrix(size: Int, periodPx: Int)
    case angledPeriodPx(periodPx: Int, angleDegrees: Int)
}

public struct PaletteTexture: Equatable, Sendable {
    public let kind: PaletteTextureKind
    public let parameter: PaletteTextureParameter

    public init(kind: PaletteTextureKind, parameter: PaletteTextureParameter) {
        self.kind = kind
        self.parameter = parameter
    }
}

// MARK: - Derived Accent

public struct DerivedAccent: Equatable, Sendable {
    public static let minContrastBand: Double = 4.5
    public static let maxContrastBand: Double = 9.0

    public let stop: SRGBColor
    public let contrastRatio: Double
    public let isFallback: Bool
    public let isCollisionReplacement: Bool

    /// True when the accent meets WCAG AA (4.5:1) for normal text.
    /// Accents below 4.5:1 are tint-only.
    public var meetsTextContrast: Bool {
        contrastRatio >= Self.minContrastBand
    }
}

// MARK: - Theme Palette Record

public struct ThemePalette: Equatable, Identifiable, Sendable {
    public let id: ThemePaletteID
    public let number: Int
    public let englishName: String
    public let simplifiedChineseName: String
    public let texture: PaletteTexture
    /// Five sRGB stops at 0%, 25%, 50%, 75%, 100%.
    public let stops: [SRGBColor]
    /// Optional explicit light-mode stop hex when the closest stop collides with a semantic colour.
    public let lightCollisionOverrideHex: String?

    public func name(language: AppLanguage) -> String {
        switch language {
        case .english: return englishName
        case .simplifiedChinese: return simplifiedChineseName
        }
    }

    public var lightAccent: DerivedAccent {
        if let overrideHex = lightCollisionOverrideHex,
           let match = stops.first(where: { $0.hex == overrideHex.uppercased() }) {
            return DerivedAccent(
                stop: match,
                contrastRatio: match.contrastRatio(against: .lightWindowBackground),
                isFallback: false,
                isCollisionReplacement: true
            )
        }
        return Self.deriveAccent(from: stops, against: .lightWindowBackground)
    }

    public var darkAccent: DerivedAccent {
        Self.deriveAccent(from: stops, against: .darkWindowBackground)
    }

    /// The three palette stops (`--cqm-list-grad-start/mid/end`) for the card
    /// list's canvas, hover, and selection gradients.
    public func listGradientStops(isDark: Bool) -> (start: SRGBColor, mid: SRGBColor, end: SRGBColor) {
        let indices: (Int, Int, Int) = switch (id, isDark) {
        case (.moonHaze, false), (.mossLight, false), (.auroraField, false), (.lowTide, false):
            (0, 1, 2)
        case (.snowCountry, false), (.persimmonHaze, false):
            (0, 2, 3)
        case (_, false):
            (1, 2, 3)
        case (.moonHaze, true):
            (4, 0, 1)
        case (.mossLight, true), (.lowTide, true):
            (3, 2, 1)
        case (.yuzuGrove, true):
            (4, 3, 2)
        case (.auroraField, true):
            (3, 2, 0)
        case (.fujiMorning, true), (.snowCountry, true), (.persimmonHaze, true):
            (4, 3, 1)
        case (.lanternDusk, true):
            (0, 1, 2)
        case (_, true):
            (0, 1, 3)
        }
        return (stops[indices.0], stops[indices.1], stops[indices.2])
    }

    /// Derives the flat accent for `background` per docs/design.md:
    /// highest contrast in [4.5, 9.0], or closest to the band (tie-breaking to higher contrast).
    public static func deriveAccent(from stops: [SRGBColor], against background: SRGBColor) -> DerivedAccent {
        let scored = stops.map { ($0, $0.contrastRatio(against: background)) }
        let inBand = scored.filter {
            $0.1 >= DerivedAccent.minContrastBand && $0.1 <= DerivedAccent.maxContrastBand
        }
        if let best = inBand.max(by: { $0.1 < $1.1 }) {
            return DerivedAccent(
                stop: best.0,
                contrastRatio: best.1,
                isFallback: false,
                isCollisionReplacement: false
            )
        }

        func distanceToBand(_ ratio: Double) -> Double {
            if ratio < DerivedAccent.minContrastBand {
                return DerivedAccent.minContrastBand - ratio
            } else if ratio > DerivedAccent.maxContrastBand {
                return ratio - DerivedAccent.maxContrastBand
            } else {
                return 0
            }
        }

        let closest = scored.min { lhs, rhs in
            let d1 = distanceToBand(lhs.1)
            let d2 = distanceToBand(rhs.1)
            if abs(d1 - d2) > 1e-9 {
                return d1 < d2
            }
            return lhs.1 > rhs.1
        }!
        return DerivedAccent(
            stop: closest.0,
            contrastRatio: closest.1,
            isFallback: true,
            isCollisionReplacement: false
        )
    }

    /// Resolves the accent sRGB colour for a given appearance and Increase Contrast setting.
    public func resolvedAccentSRGB(isDark: Bool, increaseContrast: Bool) -> SRGBColor {
        let base = isDark ? darkAccent.stop : lightAccent.stop
        guard increaseContrast else { return base }
        let labelTarget: SRGBColor = isDark ? .white : .black
        return base.blended(toward: labelTarget, fraction: 0.20)
    }

    /// Resolves the text-safe accent sRGB colour for `isDark`, or `nil` when even the
    /// palette's darkest stop is below 4.5:1 (caller should use `Colors.label`).
    /// This branch serves a palette whose stops fall outside the band, so a tint-only
    /// accent still yields readable text.
    public func resolvedTextAccentSRGB(isDark: Bool, increaseContrast: Bool) -> SRGBColor? {
        let derived = isDark ? darkAccent : lightAccent
        let background: SRGBColor = isDark ? .darkWindowBackground : .lightWindowBackground
        let candidate: SRGBColor
        if derived.meetsTextContrast {
            candidate = derived.stop
        } else if let darkest = stops.min(by: { $0.relativeLuminance < $1.relativeLuminance }),
                  darkest.contrastRatio(against: background) >= DerivedAccent.minContrastBand {
            candidate = darkest
        } else {
            return nil
        }
        guard increaseContrast else { return candidate }
        let labelTarget: SRGBColor = isDark ? .white : .black
        return candidate.blended(toward: labelTarget, fraction: 0.20)
    }
}

// MARK: - Twenty-Palette Catalog (Appendix A)

public enum ThemePalettes {
    public static let all: [ThemePalette] = [
        ThemePalette(
            id: .indigoHour,
            number: 1,
            englishName: "Indigo hour",
            simplifiedChineseName: "靛蓝时刻",
            texture: PaletteTexture(kind: .hatching, parameter: .periodPx(11)),
            stops: ["#23284F", "#403D6E", "#826897", "#DBA29E", "#F4C99E"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .cedarSmoke,
            number: 2,
            englishName: "Cedar smoke",
            simplifiedChineseName: "雪松烟岚",
            texture: PaletteTexture(kind: .flowLines, parameter: .periodPx(12)),
            stops: ["#1E1A17", "#3A312A", "#685B50", "#A09487", "#CFC6BA"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .moonHaze,
            number: 3,
            englishName: "Moon haze",
            simplifiedChineseName: "月色微霭",
            texture: PaletteTexture(kind: .filmGrain, parameter: .lightnessPercent(5)),
            stops: ["#3A404E", "#A19D98", "#E2D8C7", "#747883", "#232836"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .kyotoDusk,
            number: 4,
            englishName: "Kyoto dusk",
            simplifiedChineseName: "京都暮色",
            texture: PaletteTexture(kind: .digits, parameter: .periodPx(16)),
            stops: ["#0A1633", "#1E3D6E", "#8294A8", "#EBAE7E", "#E66C27"].map(SRGBColor.init),
            lightCollisionOverrideHex: "#0A1633"
        ),
        ThemePalette(
            id: .harborDawn,
            number: 5,
            englishName: "Harbor dawn",
            simplifiedChineseName: "港湾拂晓",
            texture: PaletteTexture(kind: .ringHalftone, parameter: .periodPx(13)),
            stops: ["#0F1A30", "#263953", "#62687C", "#B28887", "#D9AB9E"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .mossLight,
            number: 6,
            englishName: "Moss light",
            simplifiedChineseName: "苔藓微光",
            texture: PaletteTexture(kind: .engraving, parameter: .layeredPeriodPx(layers: 3, periodPx: 9)),
            stops: ["#DFE3D3", "#A6B79C", "#5D765D", "#223225", "#090D0A"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .yuzuGrove,
            number: 7,
            englishName: "Yuzu grove",
            simplifiedChineseName: "柚林晴影",
            texture: PaletteTexture(kind: .triangleDots, parameter: .periodPx(18)),
            stops: ["#F3EFD2", "#E9DEA1", "#CFC770", "#99A454", "#5B6E3B"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .auroraField,
            number: 8,
            englishName: "Aurora field",
            simplifiedChineseName: "极光原野",
            texture: PaletteTexture(kind: .ledMatrix, parameter: .periodPx(13)),
            stops: ["#8AAEDB", "#9BC79F", "#487F48", "#0F271A", "#050807"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .sageHorizon,
            number: 9,
            englishName: "Sage horizon",
            simplifiedChineseName: "鼠尾草天际",
            texture: PaletteTexture(kind: .hexDots, parameter: .periodPx(13)),
            stops: ["#0E1A31", "#2B4872", "#7C9FC4", "#9DBB87", "#6F9658"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .kelpForest,
            number: 10,
            englishName: "Kelp forest",
            simplifiedChineseName: "海藻幽林",
            texture: PaletteTexture(kind: .flutedGlass, parameter: .periodPx(14)),
            stops: ["#08130F", "#15332F", "#51664D", "#A5A36E", "#E3D7A4"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .lowTide,
            number: 11,
            englishName: "Low tide",
            simplifiedChineseName: "退潮浅湾",
            texture: PaletteTexture(kind: .waveLines, parameter: .periodPx(14)),
            stops: ["#C8D5C7", "#86B1AC", "#3E767E", "#173C4A", "#0A1A24"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .fujiMorning,
            number: 12,
            englishName: "Fuji morning",
            simplifiedChineseName: "富士晨光",
            texture: PaletteTexture(kind: .contourBands, parameter: .lightnessPercent(5.5)),
            stops: ["#F4EAE2", "#ECC8B8", "#C0B7BE", "#7989A7", "#3E5079"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .snowCountry,
            number: 13,
            englishName: "Snow country",
            simplifiedChineseName: "雪国晴岚",
            texture: PaletteTexture(kind: .ascii, parameter: .asciiRamp(".:-=+*#%@")),
            stops: ["#D6DADF", "#C7CDD4", "#9BA2AC", "#59606B", "#252A32"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .lanternDusk,
            number: 14,
            englishName: "Lantern dusk",
            simplifiedChineseName: "灯影黄昏",
            texture: PaletteTexture(kind: .braille, parameter: .periodPx(7)),
            stops: ["#28344F", "#65637A", "#C1AC9A", "#BDA6A3", "#8E939E"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .tottoriDunes,
            number: 15,
            englishName: "Tottori dunes",
            simplifiedChineseName: "鸟取沙丘",
            texture: PaletteTexture(kind: .mezzotint, parameter: .periodPx(4)),
            stops: ["#1A2B4A", "#476285", "#B2B4AF", "#CCA371", "#A9733F"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .autumnRidge,
            number: 16,
            englishName: "Autumn ridge",
            simplifiedChineseName: "秋岭枫烟",
            texture: PaletteTexture(kind: .diamondDots, parameter: .periodPx(13)),
            stops: ["#24160F", "#5D2E1C", "#A45631", "#D38D5C", "#EAC08C"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .persimmonHaze,
            number: 17,
            englishName: "Persimmon haze",
            simplifiedChineseName: "柿染薄雾",
            texture: PaletteTexture(kind: .bayerDither, parameter: .bayerMatrix(size: 8, periodPx: 5)),
            stops: ["#C4CCD3", "#D3BEB8", "#E0A68F", "#E28058", "#D45530"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .plumEmber,
            number: 18,
            englishName: "Plum ember",
            simplifiedChineseName: "梅烬余温",
            texture: PaletteTexture(kind: .pixelDither, parameter: .periodPx(10)),
            stops: ["#2A0E16", "#8F302B", "#BB866C", "#8CBBC4", "#D8D3DC"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .shrineGate,
            number: 19,
            englishName: "Shrine gate",
            simplifiedChineseName: "朱门神社",
            texture: PaletteTexture(kind: .crtScanlines, parameter: .periodPx(18)),
            stops: ["#10121E", "#2D1827", "#7C2D32", "#C57B71", "#E2D3CE"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
        ThemePalette(
            id: .redHorizon,
            number: 20,
            englishName: "Red horizon",
            simplifiedChineseName: "赤霞天际",
            texture: PaletteTexture(kind: .halftone, parameter: .angledPeriodPx(periodPx: 14, angleDegrees: 45)),
            stops: ["#0C0B0C", "#7A2621", "#D7585E", "#EEB0BD", "#C2C6CD"].map(SRGBColor.init),
            lightCollisionOverrideHex: nil
        ),
    ]

    public static func palette(for id: ThemePaletteID) -> ThemePalette? {
        guard id != .system else { return nil }
        return all.first { $0.id == id }
    }
}

// MARK: - Settings Swatch View

/// Textured 5-stop swatch used exclusively in Settings to identify a palette.
struct PaletteSwatchView: View {
    let palette: ThemePalette?

    var body: some View {
        Group {
            if let palette {
                ZStack {
                    LinearGradient(
                        colors: palette.stops.map(\.color),
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    PaletteTextureOverlay(texture: palette.texture)
                }
            } else {
                LinearGradient(
                    colors: [
                        Color.accentColor.opacity(0.65),
                        Color.accentColor,
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
        .frame(width: 44, height: 18)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.5)
        )
    }
}

private struct PaletteTextureOverlay: View {
    let texture: PaletteTexture

    var body: some View {
        Canvas { context, size in
            let overlayColor = Color.white.opacity(0.22)
            switch texture.kind {
            case .hatching, .engraving:
                let step: CGFloat = 5
                var x: CGFloat = -size.height
                while x < size.width + size.height {
                    var path = Path()
                    path.move(to: CGPoint(x: x, y: size.height))
                    path.addLine(to: CGPoint(x: x + size.height, y: 0))
                    context.stroke(path, with: .color(overlayColor), lineWidth: 0.75)
                    if texture.kind == .engraving {
                        var cross = Path()
                        cross.move(to: CGPoint(x: x, y: 0))
                        cross.addLine(to: CGPoint(x: x + size.height, y: size.height))
                        context.stroke(cross, with: .color(Color.black.opacity(0.12)), lineWidth: 0.5)
                    }
                    x += step
                }
            case .digits:
                let text = Text("04")
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundColor(overlayColor)
                context.draw(text, at: CGPoint(x: size.width * 0.25, y: size.height * 0.5))
                context.draw(text, at: CGPoint(x: size.width * 0.75, y: size.height * 0.5))
            default:
                let step: CGFloat = 6
                var x: CGFloat = 3
                while x < size.width {
                    var y: CGFloat = 4
                    while y < size.height {
                        let rect = CGRect(x: x, y: y, width: 1.5, height: 1.5)
                        context.fill(Path(ellipseIn: rect), with: .color(overlayColor))
                        y += step
                    }
                    x += step
                }
            }
        }
        .allowsHitTesting(false)
    }
}
