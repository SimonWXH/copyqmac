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
            // chevron's place comes from the layout AppKit gives the menu's
            // label, so this reads a real hosting hierarchy rather than a
            // renderer's snapshot of one.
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

    // MARK: - Sidebar pill, card fill and card shadow

    // The expected values below are written out from docs/design.md rather
    // than recomputed here: Selection (the pill's two stops per palette and
    // appearance), the card gradient's 38/20/9 dark stack, and the card's
    // two shadow layers. Each one is the design's mix applied to the stop it
    // names, so a formula that drifts fails here instead of agreeing with
    // itself.
    TestRunner.add("the sidebar pill, card fill and card shadow carry the design's values") {
        // macOS blue as the prototypes render it: #007AFF light, #0A84FF dark.
        let macBlue = NSColor(srgbRed: 0, green: 0x7A / 255.0, blue: 1, alpha: 1)
        let macBlueDark = NSColor(srgbRed: 0x0A / 255.0, green: 0x84 / 255.0, blue: 1, alpha: 1)

        // System pill, light: accent 20% over white 24% -> #5AC8FA 16% over
        // white 18%.
        let systemLight = DesignTokens.Colors.sidebarSelectionStops(for: .system, accent: macBlue, isDark: false)
        expectColor(systemLight.start, (0.4898, 0.7339, 1.0000, 0.3920), "system light start")
        expectColor(systemLight.end, (0.6673, 0.8891, 0.9899, 0.3112), "system light end")

        // System pill, dark: the accent at 30% -> #64D2FF at 22%.
        let systemDark = DesignTokens.Colors.sidebarSelectionStops(for: .system, accent: macBlueDark, isDark: true)
        expectColor(systemDark.start, (0.0392, 0.5176, 1.0000, 0.3000), "system dark start")
        expectColor(systemDark.end, (0.3922, 0.8235, 1.0000, 0.2200), "system dark end")

        // Named pill: Indigo hour samples 25% #403D6E, 50% #826897 and 75%
        // #DBA29E for a light list, and its pill mixes start 18% over white
        // 22% -> end 15% over white 16%.
        let indigoLight = DesignTokens.Colors.sidebarSelectionStops(for: .indigoHour, accent: macBlue, isDark: false)
        expectColor(indigoLight.start, (0.6259, 0.6200, 0.7160, 0.3604), "named light start")
        expectColor(indigoLight.end, (0.9259, 0.8087, 0.8005, 0.2860), "named light end")

        // Named pill, dark: the same palette's 0% #23284F and 75% #DBA29E
        // drawn as bare 28% and 24% tints.
        let indigoDark = DesignTokens.Colors.sidebarSelectionStops(for: .indigoHour, accent: macBlueDark, isDark: true)
        expectColor(indigoDark.start, (0.1373, 0.1569, 0.3098, 0.2800), "named dark start")
        expectColor(indigoDark.end, (0.8588, 0.6353, 0.6196, 0.2400), "named dark end")

        // Card fill, dark named: start 38% over window 58%, mid 20% over
        // window 54% at 55%, end 9% over window 54%.
        let card = DesignTokens.Colors.sidebarCardGradientStops(for: .indigoHour, accent: macBlueDark, isDark: true)
        expectEqual(card.count, 3, "the dark named card is a three-stop gradient")
        if card.count == 3 {
            expectEqual(Double(card[0].location), 0, accuracy: 0.0001, "the first card stop sits at the top")
            expectEqual(Double(card[1].location), 0.55, accuracy: 0.0001, "the middle card stop sits at 55%")
            expectEqual(Double(card[2].location), 1, accuracy: 0.0001, "the last card stop sits at the bottom")
            expectColor(card[0].color, (0.1277, 0.1378, 0.2164, 0.7396), "dark named card start")
            expectColor(card[1].color, (0.1598, 0.1561, 0.2169, 0.6320), "dark named card middle")
            expectColor(card[2].color, (0.2324, 0.1978, 0.1954, 0.5814), "dark named card end")
        }

        // The card's two shadows: `0 8 24` label 10% over `0 1 3` label 6% in
        // light appearance, and black 45% over `0 1 4` black 28% in dark.
        // SwiftUI's radius is half the CSS blur, so 24 draws at 12 and 4 at 2.
        let lightLayers = DesignTokens.Shadow.sidebarCardLayers(isDark: false)
        expectEqual(lightLayers.count, 2, "the card casts two shadow layers")
        if lightLayers.count == 2 {
            expectEqual(Double(lightLayers[0].radius), 12, accuracy: 0.001, "light layer one is the 24 pt blur")
            expectEqual(Double(lightLayers[0].offset.height), 8, accuracy: 0.001, "light layer one drops 8 pt")
            expectEqual(srgbComponents(lightLayers[0].color).a, 0.10, accuracy: 0.001, "light layer one is label 10%")
            expectEqual(Double(lightLayers[1].radius), 1.5, accuracy: 0.001, "light layer two is the 3 pt blur")
            expectEqual(Double(lightLayers[1].offset.height), 1, accuracy: 0.001, "light layer two drops 1 pt")
            expectEqual(srgbComponents(lightLayers[1].color).a, 0.06, accuracy: 0.001, "light layer two is label 6%")
        }
        let darkLayers = DesignTokens.Shadow.sidebarCardLayers(isDark: true)
        expectEqual(darkLayers.count, 2, "the card casts two shadow layers in dark appearance")
        if darkLayers.count == 2 {
            expectEqual(srgbComponents(darkLayers[0].color).a, 0.45, accuracy: 0.001, "dark layer one is black 45%")
            expectEqual(srgbComponents(darkLayers[1].color).a, 0.28, accuracy: 0.001, "dark layer two is black 28%")
            expectEqual(Double(darkLayers[1].radius), 2, accuracy: 0.001, "dark layer two is the 4 pt blur")
            expectEqual(Double(darkLayers[1].offset.height), 1, accuracy: 0.001, "dark layer two drops 1 pt")
            expectEqual(srgbComponents(darkLayers[1].color).r, 0, accuracy: 0.001, "dark layers are black")
        }
    }

    TestRunner.add("a selected sidebar row paints the design's pill in both palettes and appearances") {
        MainActor.assumeIsolated {
            let cases: [(name: String, palette: ThemePaletteID, accent: NSColor, isDark: Bool, backdrop: NSColor)] = [
                ("system light", .system, NSColor(srgbRed: 0, green: 0x7A / 255.0, blue: 1, alpha: 1), false, .white),
                ("system dark", .system, NSColor(srgbRed: 0x0A / 255.0, green: 0x84 / 255.0, blue: 1, alpha: 1), true, SRGBColor.darkWindowBackground.nsColor),
                ("named light", .indigoHour, NSColor(srgbRed: 0, green: 0x7A / 255.0, blue: 1, alpha: 1), false, .white),
                ("named dark", .indigoHour, NSColor(srgbRed: 0x0A / 255.0, green: 0x84 / 255.0, blue: 1, alpha: 1), true, SRGBColor.darkWindowBackground.nsColor)
            ]
            for testCase in cases {
                let stops = DesignTokens.Colors.sidebarSelectionStops(
                    for: testCase.palette,
                    accent: testCase.accent,
                    isDark: testCase.isDark
                )
                guard let shipped = selectedSidebarRowPixels(
                    palette: testCase.palette,
                    accent: testCase.accent,
                    isDark: testCase.isDark,
                    backdrop: testCase.backdrop
                ),
                let reference = pillGradientPixels(
                    start: stops.start,
                    end: stops.end,
                    isDark: testCase.isDark,
                    backdrop: testCase.backdrop
                ) else {
                    TestRunner.fail("the pill did not render for \(testCase.name)")
                    continue
                }
                // The shipped row must paint what the tokens hold, drawn by the
                // same renderer: a row that keeps its own hardcoded pair reads
                // outside this, while the platform's colour management, which
                // moves both renderings alike, cancels out.
                expectClose(
                    shipped.leading,
                    reference.leading,
                    accuracy: 0.01,
                    "\(testCase.name) pill 15% along the diagonal"
                )
                expectClose(
                    shipped.trailing,
                    reference.trailing,
                    accuracy: 0.01,
                    "\(testCase.name) pill 85% along the diagonal"
                )
                let backdrop = srgbComponents(testCase.backdrop)
                expect(
                    channelDistance(reference.leading, backdrop) > 0.02
                        && channelDistance(reference.trailing, backdrop) > 0.02,
                    "\(testCase.name) pill must be painted, not left as bare backdrop"
                )
            }
        }
    }

    TestRunner.add("the sidebar card surface paints the design's dark named fill and adds its second shadow") {
        MainActor.assumeIsolated {
            let darkWindow = SRGBColor.darkWindowBackground.nsColor
            let cardSize = CGSize(width: 210, height: 300)
            let stops = DesignTokens.Colors.sidebarCardGradientStops(
                for: .indigoHour,
                accent: NSColor(srgbRed: 0x0A / 255.0, green: 0x84 / 255.0, blue: 1, alpha: 1),
                isDark: true
            )
            guard let shipped = renderedCard(
                palette: .indigoHour,
                accent: NSColor(srgbRed: 0x0A / 255.0, green: 0x84 / 255.0, blue: 1, alpha: 1),
                isDark: true,
                cardSize: cardSize,
                shadowLayers: [],
                backdrop: darkWindow
            ),
            let reference = renderedCardGradient(stops: stops, cardSize: cardSize, isDark: true, backdrop: darkWindow)
            else {
                TestRunner.fail("the card surface did not render")
                return
            }
            // The surface sits 30 pt inside the rendered frame on every side.
            let cardTop: CGFloat = 30
            let middleX = cardTop + cardSize.width / 2
            for fraction in [0.02, 0.55, 0.98] {
                let point = CGPoint(x: middleX, y: cardTop + cardSize.height * fraction)
                guard let drawn = shipped.components(at: point),
                      let expected = reference.components(at: point)
                else {
                    TestRunner.fail("the card fill did not render at \(fraction) of its height")
                    continue
                }
                expectClose(drawn, expected, accuracy: 0.01, "card fill at \(fraction) of its height")
            }

            // The tight second layer has to reach the pixels: the shipped stack
            // must leave the card's bottom edge darker than the broad layer
            // alone, and the two must agree where the tight layer has none.
            // This one reading goes through ImageRenderer, the only offscreen
            // renderer here that draws SwiftUI's shadows; it is compared
            // against a second rendering, so its colour handling does not
            // matter.
            guard let shippedShadow = imageRenderedCard(
                palette: .indigoHour,
                accent: NSColor(srgbRed: 0, green: 0x7A / 255.0, blue: 1, alpha: 1),
                isDark: false,
                cardSize: CGSize(width: 210, height: 120),
                shadowLayers: nil,
                backdrop: .white
            ),
            let broadOnly = imageRenderedCard(
                palette: .indigoHour,
                accent: NSColor(srgbRed: 0, green: 0x7A / 255.0, blue: 1, alpha: 1),
                isDark: false,
                cardSize: CGSize(width: 210, height: 120),
                shadowLayers: Array(DesignTokens.Shadow.sidebarCardLayers(isDark: false).prefix(1)),
                backdrop: .white
            ) else {
                TestRunner.fail("the card shadows did not render")
                return
            }
            let shadowCardTop: CGFloat = 30
            let cardBottom = shadowCardTop + 120
            let shadowProbeX = shadowCardTop + 210 / 2
            guard let shippedNear = shippedShadow.components(at: CGPoint(x: shadowProbeX, y: cardBottom + 2)),
                  let broadNear = broadOnly.components(at: CGPoint(x: shadowProbeX, y: cardBottom + 2)),
                  let shippedFar = shippedShadow.components(at: CGPoint(x: shadowProbeX, y: cardBottom + 24)),
                  let broadFar = broadOnly.components(at: CGPoint(x: shadowProbeX, y: cardBottom + 24))
            else {
                TestRunner.fail("the card shadow pixels could not be read")
                return
            }
            expect(
                shippedNear.r < broadNear.r - 0.004,
                "2 pt below the card the second layer must darken the edge: shipped \(shippedNear.r) vs broad only \(broadNear.r)"
            )
            expect(
                abs(shippedFar.r - broadFar.r) <= 0.002,
                "24 pt below the card the tight layer must be gone: shipped \(shippedFar.r) vs broad only \(broadFar.r)"
            )
        }
    }
}

// MARK: - Colour readings

private typealias ColorComponents = (r: Double, g: Double, b: Double, a: Double)

private func srgbComponents(_ color: NSColor) -> ColorComponents {
    let resolved = color.usingColorSpace(.sRGB) ?? color
    return (
        Double(resolved.redComponent),
        Double(resolved.greenComponent),
        Double(resolved.blueComponent),
        Double(resolved.alphaComponent)
    )
}

/// How far apart two colours are in their largest channel.
private func channelDistance(_ a: ColorComponents, _ b: ColorComponents) -> Double {
    max(abs(a.r - b.r), max(abs(a.g - b.g), abs(a.b - b.b)))
}

private func expectColor(
    _ color: NSColor,
    _ expected: ColorComponents,
    _ message: String,
    accuracy: Double = 0.0015
) {
    expectClose(srgbComponents(color), expected, accuracy: accuracy, message)
}

private func expectClose(
    _ actual: ColorComponents,
    _ expected: ColorComponents,
    accuracy: Double,
    _ message: String
) {
    expect(
        abs(actual.r - expected.r) <= accuracy
            && abs(actual.g - expected.g) <= accuracy
            && abs(actual.b - expected.b) <= accuracy
            && abs(actual.a - expected.a) <= accuracy,
        "\(message): drew \(describe(actual)), expected \(describe(expected))"
    )
}

private func describe(_ components: ColorComponents) -> String {
    String(
        format: "r %.4f g %.4f b %.4f a %.4f",
        components.r,
        components.g,
        components.b,
        components.a
    )
}

// MARK: - Offscreen renders

/// A rendered view's cached pixels, read back in points from its top-left
/// corner. The glass material is not part of the cache, so the reading is the
/// view's own pixels over the window's opaque background.
@MainActor
private struct RenderedBitmap {
    let rep: NSBitmapImageRep
    let scale: CGFloat

    func components(at point: CGPoint) -> ColorComponents? {
        let x = Int((point.x * scale).rounded())
        let y = Int((point.y * scale).rounded())
        guard x >= 0, x < rep.pixelsWide, y >= 0, y < rep.pixelsHigh,
              let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
        else { return nil }
        return (
            Double(color.redComponent),
            Double(color.greenComponent),
            Double(color.blueComponent),
            Double(color.alphaComponent)
        )
    }
}

@MainActor
private func renderedBitmap(of view: AnyView, size: CGSize, isDark: Bool, backdrop: NSColor) -> RenderedBitmap? {
    let hosting = NSHostingView(rootView: view)
    hosting.frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.isOpaque = true
    window.backgroundColor = backdrop
    window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    window.contentView = hosting
    window.makeKeyAndOrderFront(nil)
    let deadline = Date().addingTimeInterval(0.4)
    while Date() < deadline {
        _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
    }
    hosting.layoutSubtreeIfNeeded()
    defer {
        window.orderOut(nil)
        window.contentView = nil
    }
    guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    return RenderedBitmap(rep: rep, scale: max(CGFloat(rep.pixelsWide) / hosting.bounds.width, 1))
}

/// An image from `ImageRenderer`, for readings the window's cached pixels do
/// not carry (SwiftUI draws its shadows outside the cached content).
@MainActor
private struct RenderedImage {
    let image: CGImage
    let scale: Double

    func components(at point: CGPoint) -> ColorComponents? {
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let x = Int((Double(point.x) * scale).rounded())
        let y = Int((Double(point.y) * scale).rounded())
        guard x >= 0, x < width, y >= 0, y < height else { return nil }
        let index = (y * width + x) * 4
        let alpha = Double(bytes[index + 3]) / 255
        guard alpha > 0 else { return (0, 0, 0, 0) }
        return (
            Double(bytes[index]) / 255 / alpha,
            Double(bytes[index + 1]) / 255 / alpha,
            Double(bytes[index + 2]) / 255 / alpha,
            alpha
        )
    }
}

/// The shipped sidebar row, selected, at the size the list lays it out.
@MainActor
private func selectedSidebarRow(palette: ThemePaletteID, accent: NSColor, backdrop: NSColor) -> AnyView? {
    let store: ClipboardStore
    do { store = try ClipboardStore(inMemory: true) } catch { return nil }
    let history = ClipboardHistory(store: store)
    guard let tab = try? history.addTab(name: "Be") else { return nil }
    let model = AppModel(history: history)
    model.bootstrap()
    model.selectTab(tab.id)
    return AnyView(
        SidebarTabRow(model: model, tab: tab)
            .frame(width: pillRenderWidth, height: SidebarTabRowMetrics.pillHeight)
            .background(Color(nsColor: backdrop))
            .environment(
                \.themeAccent,
                ThemeAccent(paletteID: palette, color: Color(nsColor: accent), textColor: Color(nsColor: accent))
            )
    )
}

/// The design's two stops drawn as the row draws them, for the comparison.
private func pillGradient(stops: (start: NSColor, end: NSColor), backdrop: NSColor) -> AnyView {
    AnyView(
        RoundedRectangle(cornerRadius: SidebarTabRowMetrics.pillRadius, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(nsColor: stops.start), Color(nsColor: stops.end)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: pillRenderWidth, height: SidebarTabRowMetrics.pillHeight)
            .background(Color(nsColor: backdrop))
    )
}

private let pillRenderWidth: CGFloat = 200

/// Both points sit on the pill's own diagonal, inside the empty margin above
/// and below the row's text, where the gradient is at the same place whether
/// its axis is measured in points or in the rect's normalised units: 30 pt of
/// 200 is 15% along, and 170 pt is 85%.
@MainActor
private func pillPoints() -> (leading: CGPoint, trailing: CGPoint) {
    let height = SidebarTabRowMetrics.pillHeight
    func diagonal(atX x: CGFloat) -> CGPoint {
        CGPoint(x: x, y: x * height / pillRenderWidth)
    }
    return (diagonal(atX: 0.15 * pillRenderWidth), diagonal(atX: 0.85 * pillRenderWidth))
}

@MainActor
private func selectedSidebarRowPixels(
    palette: ThemePaletteID,
    accent: NSColor,
    isDark: Bool,
    backdrop: NSColor
) -> (leading: ColorComponents, trailing: ColorComponents)? {
    guard let row = selectedSidebarRow(palette: palette, accent: accent, backdrop: backdrop),
          let bitmap = renderedBitmap(
              of: row,
              size: CGSize(width: pillRenderWidth, height: SidebarTabRowMetrics.pillHeight),
              isDark: isDark,
              backdrop: backdrop
          )
    else { return nil }
    let points = pillPoints()
    guard let leading = bitmap.components(at: points.leading),
          let trailing = bitmap.components(at: points.trailing)
    else { return nil }
    return (leading, trailing)
}

@MainActor
private func pillGradientPixels(
    start: NSColor,
    end: NSColor,
    isDark: Bool,
    backdrop: NSColor
) -> (leading: ColorComponents, trailing: ColorComponents)? {
    let bitmap = renderedBitmap(
        of: pillGradient(stops: (start, end), backdrop: backdrop),
        size: CGSize(width: pillRenderWidth, height: SidebarTabRowMetrics.pillHeight),
        isDark: isDark,
        backdrop: backdrop
    )
    guard let bitmap else { return nil }
    let points = pillPoints()
    guard let leading = bitmap.components(at: points.leading),
          let trailing = bitmap.components(at: points.trailing)
    else { return nil }
    return (leading, trailing)
}

/// The shipped card surface centred in a padded frame over an opaque backdrop.
@MainActor
private func renderedCard(
    palette: ThemePaletteID,
    accent: NSColor,
    isDark: Bool,
    cardSize: CGSize,
    shadowLayers: [DesignTokens.Shadow.Layer]?,
    backdrop: NSColor
) -> RenderedBitmap? {
    let card = SidebarCardSurface(
        paletteID: palette,
        accent: Color(nsColor: accent),
        isDark: isDark,
        shadowLayers: shadowLayers
    )
    .frame(width: cardSize.width, height: cardSize.height)
    return renderedBitmap(
        of: cardPaddedView(AnyView(card), cardSize: cardSize, backdrop: backdrop),
        size: cardFrameSize(cardSize),
        isDark: isDark,
        backdrop: backdrop
    )
}

/// The token's own stops drawn in the card's shape, for the comparison.
@MainActor
private func renderedCardGradient(
    stops: [(color: NSColor, location: CGFloat)],
    cardSize: CGSize,
    isDark: Bool,
    backdrop: NSColor
) -> RenderedBitmap? {
    let gradient = RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
        .fill(
            LinearGradient(
                stops: stops.map { Gradient.Stop(color: Color(nsColor: $0.color), location: $0.location) },
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .frame(width: cardSize.width, height: cardSize.height)
    return renderedBitmap(
        of: cardPaddedView(AnyView(gradient), cardSize: cardSize, backdrop: backdrop),
        size: cardFrameSize(cardSize),
        isDark: isDark,
        backdrop: backdrop
    )
}

private let cardRenderMargin: CGFloat = 30

private func cardFrameSize(_ cardSize: CGSize) -> CGSize {
    CGSize(width: cardSize.width + cardRenderMargin * 2, height: cardSize.height + cardRenderMargin * 2)
}

@MainActor
private func cardPaddedView(_ card: AnyView, cardSize: CGSize, backdrop: NSColor) -> AnyView {
    let frame = cardFrameSize(cardSize)
    return AnyView(
        Color(nsColor: backdrop)
            .frame(width: frame.width, height: frame.height)
            .overlay(card)
    )
}

@MainActor
private func imageRenderedCard(
    palette: ThemePaletteID,
    accent: NSColor,
    isDark: Bool,
    cardSize: CGSize,
    shadowLayers: [DesignTokens.Shadow.Layer]?,
    backdrop: NSColor
) -> RenderedImage? {
    let card = SidebarCardSurface(
        paletteID: palette,
        accent: Color(nsColor: accent),
        isDark: isDark,
        shadowLayers: shadowLayers
    )
    .frame(width: cardSize.width, height: cardSize.height)
    let appearance: ColorScheme = isDark ? .dark : .light
    let view = cardPaddedView(AnyView(card), cardSize: cardSize, backdrop: backdrop)
        .environment(\EnvironmentValues.colorScheme, appearance)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    guard let image = renderer.cgImage else { return nil }
    return RenderedImage(image: image, scale: 2)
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
