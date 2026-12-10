// Tests for the AppTheme and ThemePaletteID preferences, AppearanceManager, and
// the design-token accent resolution.

import AppKit
import Foundation
import SwiftUI

func registerDesignTokensTests() {
    TestRunner.currentSuite = "DesignTokens"

    TestRunner.add("theme defaults to system in preferences") {
        let preferences = Preferences.defaultValue
        expectEqual(preferences.theme, .system)
    }

    TestRunner.add("older preferences json without theme decodes to system") {
        let json = #"{"defaultMaxItems":250,"language":"en"}"#
        let decoded = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
        expectEqual(decoded.theme, .system)
    }

    TestRunner.add("unknown theme value in preferences json falls back to system") {
        let json = #"{"defaultMaxItems":250,"language":"en","theme":"cyberpunk_neon"}"#
        let decoded = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
        expectEqual(decoded.theme, .system)
    }

    TestRunner.add("known theme values survive json encode and decode") {
        for theme in AppTheme.allCases {
            var prefs = Preferences.defaultValue
            prefs.theme = theme
            let encoded = try JSONEncoder().encode(prefs)
            let decoded = try JSONDecoder().decode(Preferences.self, from: encoded)
            expectEqual(decoded.theme, theme)
        }
    }

    TestRunner.add("theme survives store round-trip") {
        let store = try ClipboardStore(inMemory: true)
        var preferences = try store.preferences()
        preferences.theme = .dark
        try store.setPreferences(preferences)

        let reloaded = try store.preferences()
        expectEqual(reloaded.theme, .dark)

        preferences.theme = .light
        try store.setPreferences(preferences)
        let reloadedLight = try store.preferences()
        expectEqual(reloadedLight.theme, .light)
    }

    TestRunner.add("theme maps to the standard or high contrast appearance") {
        expectNil(AppTheme.system.appearanceName(increaseContrast: false))
        expectNil(AppTheme.system.appearanceName(increaseContrast: true))

        expectEqual(AppTheme.light.appearanceName(increaseContrast: false), .aqua)
        expectEqual(
            AppTheme.light.appearanceName(increaseContrast: true),
            .accessibilityHighContrastAqua
        )
        expectEqual(AppTheme.dark.appearanceName(increaseContrast: false), .darkAqua)
        expectEqual(
            AppTheme.dark.appearanceName(increaseContrast: true),
            .accessibilityHighContrastDarkAqua
        )
    }

    TestRunner.add("AppearanceManager applies theme to NSApp and target window") {
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            let previous = app.appearance
            defer { app.appearance = previous }

            let manager = AppearanceManager.shared
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
                styleMask: [.titled],
                backing: .buffered,
                defer: false
            )

            manager.apply(theme: .dark, to: window)
            expectEqual(window.appearance?.name, manager.resolvedAppearance(for: .dark)?.name)
            expectEqual(NSApp.appearance?.name, manager.resolvedAppearance(for: .dark)?.name)

            manager.apply(theme: .light, to: window)
            expectEqual(window.appearance?.name, manager.resolvedAppearance(for: .light)?.name)
            expectEqual(NSApp.appearance?.name, manager.resolvedAppearance(for: .light)?.name)

            manager.apply(theme: .system, to: window)
            expectNil(window.appearance)
            expectNil(NSApp.appearance)
        }
    }

    TestRunner.add("hover colour resolves expected alpha for light and dark appearance") {
        let aqua = try unwrap(NSAppearance(named: .aqua))
        let darkAqua = try unwrap(NSAppearance(named: .darkAqua))

        var lightHoverAlpha: CGFloat = -1
        var lightPressedAlpha: CGFloat = -1
        aqua.performAsCurrentDrawingAppearance {
            lightHoverAlpha = DesignTokens.Colors.hoverNSColor.usingColorSpace(.deviceRGB)?.alphaComponent ?? -1
            lightPressedAlpha = DesignTokens.Colors.hoverPressedNSColor.usingColorSpace(.deviceRGB)?.alphaComponent ?? -1
        }

        var darkHoverAlpha: CGFloat = -1
        var darkPressedAlpha: CGFloat = -1
        darkAqua.performAsCurrentDrawingAppearance {
            darkHoverAlpha = DesignTokens.Colors.hoverNSColor.usingColorSpace(.deviceRGB)?.alphaComponent ?? -1
            darkPressedAlpha = DesignTokens.Colors.hoverPressedNSColor.usingColorSpace(.deviceRGB)?.alphaComponent ?? -1
        }

        // Light appearance: label opacity in the 6-8% range (0.07)
        expect(lightHoverAlpha >= 0.06 && lightHoverAlpha <= 0.08, "light hover alpha should be 6-8%")
        expectEqual(Double(lightHoverAlpha), 0.07, accuracy: 0.005)
        // Light pressed: deeper tone (0.12)
        expect(lightPressedAlpha > lightHoverAlpha, "light pressed alpha should be deeper than hover")
        expectEqual(Double(lightPressedAlpha), 0.12, accuracy: 0.005)

        // Dark appearance: adjusted for dark mode (~10%)
        expect(darkHoverAlpha >= 0.09 && darkHoverAlpha <= 0.11, "dark hover alpha should be ~10%")
        expectEqual(Double(darkHoverAlpha), 0.10, accuracy: 0.005)
        // Dark pressed: deeper tone (0.16)
        expect(darkPressedAlpha > darkHoverAlpha, "dark pressed alpha should be deeper than hover")
        expectEqual(Double(darkPressedAlpha), 0.16, accuracy: 0.005)
    }

    TestRunner.add("glass window tint is 72 percent light and 66 percent dark, opaque under Reduce Transparency") {
        let aqua = try unwrap(NSAppearance(named: .aqua))
        let darkAqua = try unwrap(NSAppearance(named: .darkAqua))

        // Prototype `--cqm-glass-window-bg`: window background at 72% in
        // light appearance and 66% in dark, over the blurred desktop.
        let light = DesignTokens.Colors.resolvedGlassWindowBackgroundNSColor(appearance: aqua, reduceTransparency: false)
        let dark = DesignTokens.Colors.resolvedGlassWindowBackgroundNSColor(appearance: darkAqua, reduceTransparency: false)
        expectEqual(Double(light.alphaComponent), 0.72, accuracy: 0.005, "light glass tint alpha")
        expectEqual(Double(dark.alphaComponent), 0.66, accuracy: 0.005, "dark glass tint alpha")

        let lightBase = DesignTokens.Colors.resolvedWindowBackgroundNSColor(appearance: aqua)
        let darkBase = DesignTokens.Colors.resolvedWindowBackgroundNSColor(appearance: darkAqua)
        expectEqual(
            Double(light.redComponent), Double(lightBase.redComponent), accuracy: 0.005,
            "light glass tint keeps the light window background colour"
        )
        expectEqual(
            Double(dark.redComponent), Double(darkBase.redComponent), accuracy: 0.005,
            "dark glass tint keeps the dark window background colour"
        )

        // Reduce Transparency: the window surface is the opaque window
        // background in both appearances, so no text sits over the desktop.
        for (appearance, base, name) in [(aqua, lightBase, "light"), (darkAqua, darkBase, "dark")] {
            let opaque = DesignTokens.Colors.resolvedGlassWindowBackgroundNSColor(appearance: appearance, reduceTransparency: true)
            expectEqual(Double(opaque.alphaComponent), 1.0, accuracy: 0.005, "\(name) glass tint under Reduce Transparency")
            expectEqual(Double(opaque.redComponent), Double(base.redComponent), accuracy: 0.005, "\(name) opaque tint colour")
            expectEqual(Double(opaque.greenComponent), Double(base.greenComponent), accuracy: 0.005, "\(name) opaque tint colour")
            expectEqual(Double(opaque.blueComponent), Double(base.blueComponent), accuracy: 0.005, "\(name) opaque tint colour")
        }
    }

    TestRunner.add("hover button style background colour responds to hover, pressed, and disabled states") {
        // Unhovered and unpressed -> transparent (Color.clear)
        expectEqual(
            HoverButtonStyle.backgroundColor(isHovering: false, isPressed: false),
            Color.clear
        )
        // Hovered -> DesignTokens.Colors.hover
        expectEqual(
            HoverButtonStyle.backgroundColor(isHovering: true, isPressed: false),
            DesignTokens.Colors.hover
        )
        // Pressed -> DesignTokens.Colors.hoverPressed (deeper)
        expectEqual(
            HoverButtonStyle.backgroundColor(isHovering: true, isPressed: true),
            DesignTokens.Colors.hoverPressed
        )
        expectEqual(
            HoverButtonStyle.backgroundColor(isHovering: false, isPressed: true),
            DesignTokens.Colors.hoverPressed
        )
        // Disabled -> always transparent
        expectEqual(
            HoverButtonStyle.backgroundColor(isHovering: true, isPressed: false, isEnabled: false),
            Color.clear
        )
        expectEqual(
            HoverButtonStyle.backgroundColor(isHovering: false, isPressed: true, isEnabled: false),
            Color.clear
        )
    }

    TestRunner.add("unhovered hover-style button renders a transparent background") {
        try MainActor.assumeIsolated {
            let label = Color.clear.frame(width: 40, height: 20)

            // Unhovered: background is clear, so rendered pixel alpha at the center is 0.0
            let unhoveredButton = Button(action: {}, label: { label })
                .buttonStyle(.hover)
            let rendererUnhovered = ImageRenderer(content: unhoveredButton)
            let imageUnhovered = try unwrap(rendererUnhovered.nsImage)
            let repUnhovered = try unwrap(NSBitmapImageRep(data: try unwrap(imageUnhovered.tiffRepresentation)))
            let unhoveredAlpha = repUnhovered.colorAt(
                x: repUnhovered.pixelsWide / 2,
                y: repUnhovered.pixelsHigh / 2
            )?.alphaComponent ?? -1
            expectEqual(Double(unhoveredAlpha), 0.0, accuracy: 0.001, "unhovered background should be transparent")
        }
    }

    TestRunner.add("themePalette defaults to system and survives tolerant decoding and store round-trip") {
        expectEqual(Preferences.defaultValue.themePalette, .system)

        let missingJson = #"{"defaultMaxItems":250,"language":"en"}"#
        let decodedMissing = try JSONDecoder().decode(Preferences.self, from: Data(missingJson.utf8))
        expectEqual(decodedMissing.themePalette, .system)

        let unknownJson = #"{"defaultMaxItems":250,"language":"en","themePalette":"neon_grid"}"#
        let decodedUnknown = try JSONDecoder().decode(Preferences.self, from: Data(unknownJson.utf8))
        expectEqual(decodedUnknown.themePalette, .system)

        let store = try ClipboardStore(inMemory: true)
        var prefs = try store.preferences()
        prefs.themePalette = .indigoHour
        try store.setPreferences(prefs)
        expectEqual(try store.preferences().themePalette, .indigoHour)
    }

    TestRunner.add("all twenty palettes are complete") {
        expectEqual(ThemePalettes.all.count, 20)
        expectEqual(ThemePalettes.all.map(\.number), Array(1...20))
        for palette in ThemePalettes.all {
            expectEqual(palette.stops.count, 5, "palette \(palette.englishName) must have 5 stops")
        }

        let moonHaze = try unwrap(ThemePalettes.palette(for: .moonHaze))
        expectEqual(moonHaze.texture, PaletteTexture(kind: .filmGrain, parameter: .lightnessPercent(5)))
        let fujiMorning = try unwrap(ThemePalettes.palette(for: .fujiMorning))
        expectEqual(fujiMorning.texture, PaletteTexture(kind: .contourBands, parameter: .lightnessPercent(5.5)))
        let snowCountry = try unwrap(ThemePalettes.palette(for: .snowCountry))
        expectEqual(snowCountry.texture, PaletteTexture(kind: .ascii, parameter: .asciiRamp(".:-=+*#%@")))
    }

    TestRunner.add("accent palette menu offers Follow system plus all twenty palettes in order") {
        let expectedIDs: [ThemePaletteID] = [
            .system, .indigoHour, .cedarSmoke, .moonHaze, .kyotoDusk, .harborDawn,
            .mossLight, .yuzuGrove, .auroraField, .sageHorizon, .kelpForest, .lowTide,
            .fujiMorning, .snowCountry, .lanternDusk, .tottoriDunes, .autumnRidge,
            .persimmonHaze, .plumEmber, .shrineGate, .redHorizon,
        ]
        let expectedSystemTitle: [AppLanguage: String] = [
            .english: "Follow system",
            .simplifiedChinese: "跟随系统",
        ]
        let expectedFirstPaletteTitle: [AppLanguage: String] = [
            .english: "Indigo hour",
            .simplifiedChinese: "靛蓝时刻",
        ]
        let expectedLastPaletteTitle: [AppLanguage: String] = [
            .english: "Red horizon",
            .simplifiedChinese: "赤霞天际",
        ]

        for language in AppLanguage.allCases {
            let options = accentPalettePickerOptions(language: language)
            expectEqual(options.map(\.id), expectedIDs, "\(language) option order")
            expectEqual(options.count, 21, "\(language) option count")

            let titles = options.map(\.title)
            expect(
                titles.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                "\(language) every option needs a title"
            )
            expectEqual(Set(titles).count, titles.count, "\(language) titles must be distinct")
            expectEqual(options.first?.title, expectedSystemTitle[language], "\(language) Follow system title")
            expectEqual(options[1].title, expectedFirstPaletteTitle[language], "\(language) first palette title")
            expectEqual(options.last?.title, expectedLastPaletteTitle[language], "\(language) last palette title")
        }
    }

    TestRunner.add("twenty-palette derivation matches Appendix A stops and WCAG ratios") {
        let expected: [(ThemePaletteID, String, Double, String, Double)] = [
            (.indigoHour, "#826897", 4.80, "#DBA29E", 7.68),
            (.cedarSmoke, "#685B50", 6.56, "#A09487", 5.62),
            (.moonHaze, "#747883", 4.41, "#A19D98", 6.19),
            (.kyotoDusk, "#0A1633", 17.87, "#EBAE7E", 8.64),
            (.harborDawn, "#62687C", 5.54, "#D9AB9E", 8.15),
            (.mossLight, "#5D765D", 4.98, "#A6B79C", 7.84),
            (.yuzuGrove, "#5B6E3B", 5.62, "#99A454", 6.19),
            (.auroraField, "#487F48", 4.77, "#9BC79F", 8.78),
            (.sageHorizon, "#2B4872", 9.24, "#9DBB87", 7.85),
            (.kelpForest, "#51664D", 6.25, "#A5A36E", 6.40),
            (.lowTide, "#3E767E", 5.13, "#86B1AC", 7.06),
            (.fujiMorning, "#3E5079", 7.99, "#C0B7BE", 8.54),
            (.snowCountry, "#59606B", 6.34, "#9BA2AC", 6.48),
            (.lanternDusk, "#65637A", 5.80, "#C1AC9A", 7.65),
            (.tottoriDunes, "#476285", 6.26, "#B2B4AF", 7.97),
            (.autumnRidge, "#A45631", 5.31, "#D38D5C", 6.14),
            (.persimmonHaze, "#D45530", 4.08, "#E0A68F", 7.95),
            (.plumEmber, "#8F302B", 8.00, "#8CBBC4", 7.95),
            (.shrineGate, "#7C2D32", 9.22, "#C57B71", 5.12),
            (.redHorizon, "#D7585E", 3.86, "#D7585E", 4.32),
        ]

        for (id, expectedL, expectedLRatio, expectedD, expectedDRatio) in expected {
            let palette = try unwrap(ThemePalettes.palette(for: id))
            let light = palette.lightAccent
            let dark = palette.darkAccent
            expectEqual(light.stop.hex, expectedL, "light stop mismatch for \(palette.englishName)")
            expectEqual(light.contrastRatio, expectedLRatio, accuracy: 0.02, "light ratio mismatch for \(palette.englishName)")
            expectEqual(dark.stop.hex, expectedD, "dark stop mismatch for \(palette.englishName)")
            expectEqual(dark.contrastRatio, expectedDRatio, accuracy: 0.02, "dark ratio mismatch for \(palette.englishName)")
        }
    }

    TestRunner.add("increase contrast converges palette accent 20 percent toward label") {
        let cases: [(ThemePaletteID, String, String)] = [
            (.indigoHour, "#685379", "#E2B5B1"),
            (.kyotoDusk, "#081229", "#EFBE98"),
            (.mossLight, "#4A5E4A", "#B8C5B0"),
        ]
        for (id, expectedLightHex, expectedDarkHex) in cases {
            let palette = try unwrap(ThemePalettes.palette(for: id))
            let highLight = palette.resolvedAccentSRGB(isDark: false, increaseContrast: true)
            let highDark = palette.resolvedAccentSRGB(isDark: true, increaseContrast: true)
            expectEqual(highLight.hex, expectedLightHex, "20% light convergence mismatch for \(palette.englishName)")
            expectEqual(highDark.hex, expectedDarkHex, "20% dark convergence mismatch for \(palette.englishName)")
        }
    }

    TestRunner.add("tint-only text accent falls back to darkest stop or nil when under 4.5:1") {
        let moonHaze = try unwrap(ThemePalettes.palette(for: .moonHaze))
        expectEqual(moonHaze.resolvedTextAccentSRGB(isDark: false, increaseContrast: false)?.hex, "#232836")

        let persimmonHaze = try unwrap(ThemePalettes.palette(for: .persimmonHaze))
        expectNil(persimmonHaze.resolvedTextAccentSRGB(isDark: false, increaseContrast: false))
        expectEqual(persimmonHaze.resolvedTextAccentSRGB(isDark: true, increaseContrast: false)?.hex, "#E0A68F")
    }

    TestRunner.add("theme accent publishes the text-safe accent beside the tint accent") {
        let redHorizon = ThemeAccent(paletteID: .redHorizon, colorScheme: .light, increaseContrast: false)
        expectEqual(resolvedHex(redHorizon.color), "#D7585E")
        expectEqual(resolvedHex(redHorizon.textColor), "#0C0B0C")

        let persimmonHaze = ThemeAccent(paletteID: .persimmonHaze, colorScheme: .light, increaseContrast: false)
        expectEqual(resolvedHex(persimmonHaze.color), "#D45530")
        expectEqual(
            resolvedHex(persimmonHaze.textColor),
            resolvedHex(DesignTokens.Colors.label),
            "a palette whose darkest stop also falls short draws accent text in label"
        )
    }

    TestRunner.add("search scope chevron is tertiary label except in the all-tabs scope") {
        let accent = Color.red
        let currentScope = SearchScopeChevronColor.color(isAllTabs: false, accent: accent)
        let allTabsScope = SearchScopeChevronColor.color(isAllTabs: true, accent: accent)

        expectEqual(currentScope, DesignTokens.Colors.tertiaryLabel)
        expectEqual(allTabsScope, accent)

        // The two states resolve to different colours in both appearances.
        for appearanceName in [NSAppearance.Name.aqua, NSAppearance.Name.darkAqua] {
            let appearance = try unwrap(NSAppearance(named: appearanceName))
            var currentHex = ""
            var allHex = ""
            var accentHex = ""
            appearance.performAsCurrentDrawingAppearance {
                currentHex = resolvedHex(currentScope)
                allHex = resolvedHex(allTabsScope)
                accentHex = resolvedHex(accent)
            }
            expect(currentHex != allHex, "chevron colours must resolve differently in \(appearanceName.rawValue)")
            expectEqual(allHex, accentHex, "accent chevron in \(appearanceName.rawValue)")
            expect(currentHex != accentHex, "current-tab chevron must not use the accent in \(appearanceName.rawValue)")
        }
    }

    TestRunner.add("search scope label draws its name before the chevron") {
        // Renders the shipped `SearchScopeLabel`, so the runtime order is what
        // this reads: a `Menu` that reorders its label, or a swapped HStack,
        // puts the chevron's ink left of the name's and fails here.
        MainActor.assumeIsolated {
            let scale: CGFloat = 2
            // Hosted in an NSHostingView rather than an ImageRenderer: the
            // renderer leaves SwiftUI's render state behind for the suites
            // that run after this one, which then compare their own renders.
            let hosting = NSHostingView(
                rootView: SearchScopeLabel(text: "Current", textColor: .red, chevronColor: .blue)
            )
            hosting.layoutSubtreeIfNeeded()
            let size = hosting.fittingSize
            hosting.frame = NSRect(origin: .zero, size: size)
            hosting.layoutSubtreeIfNeeded()
            guard let appearance = NSAppearance(named: .aqua) else {
                TestRunner.fail("could not resolve an aqua appearance for the render")
                return
            }
            var rendered: CGImage?
            appearance.performAsCurrentDrawingAppearance {
                guard let rep = NSBitmapImageRep(
                    bitmapDataPlanes: nil,
                    pixelsWide: Int(size.width * scale),
                    pixelsHigh: Int(size.height * scale),
                    bitsPerSample: 8,
                    samplesPerPixel: 4,
                    hasAlpha: true,
                    isPlanar: false,
                    colorSpaceName: .deviceRGB,
                    bytesPerRow: Int(size.width * scale) * 4,
                    bitsPerPixel: 32
                ) else { return }
                rep.size = size
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                rendered = rep.cgImage
            }
            guard let image = rendered else {
                TestRunner.fail("the search scope label did not render")
                return
            }
            guard let bytes = rgbaBytes(of: image) else {
                TestRunner.fail("could not read the rendered search scope label's pixels")
                return
            }

            let width = image.width
            let height = image.height
            var nameColumns: [Int] = []
            var chevronColumns: [Int] = []
            for y in 0..<height {
                for x in 0..<width {
                    let index = (y * width + x) * 4
                    let r = Int(bytes[index])
                    let g = Int(bytes[index + 1])
                    let b = Int(bytes[index + 2])
                    if r > 120, r - max(g, b) > 40 {
                        nameColumns.append(x)
                    } else if b > 120, b - max(r, g) > 40 {
                        chevronColumns.append(x)
                    }
                }
            }

            guard let nameMin = nameColumns.min(), let nameMax = nameColumns.max() else {
                TestRunner.fail("the scope name's text did not render")
                return
            }
            guard let chevronMin = chevronColumns.min(), let chevronMax = chevronColumns.max() else {
                TestRunner.fail("the scope chevron did not render")
                return
            }

            expect(
                nameMax < chevronMin,
                "the scope name ends at x=\(nameMax) and the chevron starts at x=\(chevronMin); the name must stay left of the chevron"
            )
            let inset = Int(DesignTokens.Spacing.medium * scale)
            expect(
                nameMin >= inset - 1 && nameMin <= inset + 2,
                "the name starts \(inset) px in, keeping the control's horizontal padding (got \(nameMin))"
            )
            // The chevron's ink sits inside the symbol's own side bearing, so
            // the trailing padding is measured with that bearing as slack.
            let symbolBearing = Int(DesignTokens.Spacing.xSmall * scale)
            expect(
                chevronMax <= width - inset + 1 && chevronMax >= width - inset - symbolBearing,
                "the chevron ends within \(inset) px of the trailing edge plus the symbol's bearing (got \(chevronMax) of \(width))"
            )
            expectEqual(
                height, Int(DesignTokens.ControlMetrics.minHitTarget * scale),
                "the control keeps its 20 pt height"
            )
        }
    }

    TestRunner.add("the system selection stops derive from the resolved accent") {
        // A macOS accent that is not the default blue, the way System Settings
        // can choose it: both stops of the plate's gradient must follow it.
        let pink = try unwrap(NSColor(srgbRed: 0.90, green: 0.20, blue: 0.45, alpha: 1).usingColorSpace(.sRGB))
        let stops = DesignTokens.Colors.systemSelectionAccentStops(for: pink)
        let start = try unwrap(stops.start.usingColorSpace(.sRGB))
        let end = try unwrap(stops.end.usingColorSpace(.sRGB))

        expectEqual(Double(start.redComponent), 0.90, accuracy: 0.005, "the first stop is the accent itself")
        expectEqual(Double(start.greenComponent), 0.20, accuracy: 0.005, "the first stop is the accent itself")
        expectEqual(Double(start.blueComponent), 0.45, accuracy: 0.005, "the first stop is the accent itself")
        expect(
            end.redComponent > start.redComponent
                && end.greenComponent > start.greenComponent
                && end.blueComponent > start.blueComponent,
            "the second stop is the accent lightened toward white, not a darker or unrelated colour"
        )

        // The fixed blue pair this used to draw is neither the accent nor
        // lighter than it.
        let fixedStart = try unwrap(NSColor(srgbRed: 0, green: 0x7A / 255.0, blue: 1, alpha: 1).usingColorSpace(.sRGB))
        let fixedEnd = try unwrap(NSColor(srgbRed: 0x5A / 255.0, green: 0xC8 / 255.0, blue: 1, alpha: 1).usingColorSpace(.sRGB))
        expect(srgbDistance(start, fixedStart) > 0.1, "the first stop must follow the accent, not #007AFF")
        expect(srgbDistance(end, fixedEnd) > 0.1, "the second stop must not be #5AC8FA")
    }
}

private func srgbDistance(_ a: NSColor, _ b: NSColor) -> Double {
    let dr = Double(a.redComponent - b.redComponent)
    let dg = Double(a.greenComponent - b.greenComponent)
    let db = Double(a.blueComponent - b.blueComponent)
    return (dr * dr + dg * dg + db * db).squareRoot()
}

/// The pixels of an image as RGBA bytes in device RGB, for tests that need to
/// read what a view actually drew rather than what its source says.
private func rgbaBytes(of image: CGImage) -> [UInt8]? {
    let width = image.width
    let height = image.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    guard let context = CGContext(
        data: &bytes,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return bytes
}

/// The sRGB hex a published SwiftUI colour resolves to, for comparing an accent
/// against the Appendix A stops in docs/design.md.
private func resolvedHex(_ color: Color) -> String {
    let resolved = NSColor(color).usingColorSpace(.sRGB)
    guard let resolved else { return "<unresolvable>" }
    return String(
        format: "#%02X%02X%02X",
        Int((resolved.redComponent * 255).rounded()),
        Int((resolved.greenComponent * 255).rounded()),
        Int((resolved.blueComponent * 255).rounded())
    )
}
