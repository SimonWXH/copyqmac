// Tests for the AppTheme preference and AppearanceManager.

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

    TestRunner.add("all twenty palettes are complete and only three are selectable in v1") {
        expectEqual(ThemePalettes.all.count, 20)
        expectEqual(ThemePalettes.all.map(\.number), Array(1...20))
        for palette in ThemePalettes.all {
            expectEqual(palette.stops.count, 5, "palette \(palette.englishName) must have 5 stops")
        }
        expectEqual(
            ThemePalettes.selectable.map(\.id),
            [.indigoHour, .kyotoDusk, .mossLight]
        )

        let moonHaze = try unwrap(ThemePalettes.palette(for: .moonHaze))
        expectEqual(moonHaze.texture, PaletteTexture(kind: .filmGrain, parameter: .lightnessPercent(5)))
        let fujiMorning = try unwrap(ThemePalettes.palette(for: .fujiMorning))
        expectEqual(fujiMorning.texture, PaletteTexture(kind: .contourBands, parameter: .lightnessPercent(5.5)))
        let snowCountry = try unwrap(ThemePalettes.palette(for: .snowCountry))
        expectEqual(snowCountry.texture, PaletteTexture(kind: .ascii, parameter: .asciiRamp(".:-=+*#%@")))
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

    TestRunner.add("tint-only text accent falls back to darkest stop or nil when under 4.5:1") {
        let moonHaze = try unwrap(ThemePalettes.palette(for: .moonHaze))
        expectEqual(moonHaze.resolvedTextAccentSRGB(isDark: false, increaseContrast: false)?.hex, "#232836")

        let persimmonHaze = try unwrap(ThemePalettes.palette(for: .persimmonHaze))
        expectNil(persimmonHaze.resolvedTextAccentSRGB(isDark: false, increaseContrast: false))
        expectEqual(persimmonHaze.resolvedTextAccentSRGB(isDark: true, increaseContrast: false)?.hex, "#E0A68F")
    }

    TestRunner.add("increase contrast converges palette accent 20 percent toward label while staying distinct") {
        let indigo = try unwrap(ThemePalettes.palette(for: .indigoHour))
        let baseLight = indigo.resolvedAccentSRGB(isDark: false, increaseContrast: false)
        let highLight = indigo.resolvedAccentSRGB(isDark: false, increaseContrast: true)
        expect(highLight != baseLight, "high-contrast light accent must shift from base")
        expect(highLight.contrastRatio(against: .lightWindowBackground) > baseLight.contrastRatio(against: .lightWindowBackground))
        expect(highLight != .black, "high-contrast light accent must remain distinguishable from label")

        let baseDark = indigo.resolvedAccentSRGB(isDark: true, increaseContrast: false)
        let highDark = indigo.resolvedAccentSRGB(isDark: true, increaseContrast: true)
        expect(highDark != baseDark, "high-contrast dark accent must shift from base")
        expect(highDark.contrastRatio(against: .darkWindowBackground) > baseDark.contrastRatio(against: .darkWindowBackground))
        expect(highDark != .white, "high-contrast dark accent must remain distinguishable from label")
    }

    TestRunner.add("selection fill resolves expected alpha for active and inactive windows") {
        let aqua = try unwrap(NSAppearance(named: .aqua))
        let darkAqua = try unwrap(NSAppearance(named: .darkAqua))

        let lightActive = DesignTokens.Colors.selectionFillNSColor(
            for: .indigoHour,
            appearance: aqua,
            increaseContrast: false,
            isEmphasized: true
        )
        let lightInactive = DesignTokens.Colors.selectionFillNSColor(
            for: .indigoHour,
            appearance: aqua,
            increaseContrast: false,
            isEmphasized: false
        )
        expectEqual(Double(lightActive.alphaComponent), 0.14, accuracy: 0.005)
        expectEqual(Double(lightInactive.alphaComponent), 0.07, accuracy: 0.005)

        let darkActive = DesignTokens.Colors.selectionFillNSColor(
            for: .indigoHour,
            appearance: darkAqua,
            increaseContrast: false,
            isEmphasized: true
        )
        let darkInactive = DesignTokens.Colors.selectionFillNSColor(
            for: .indigoHour,
            appearance: darkAqua,
            increaseContrast: false,
            isEmphasized: false
        )
        expectEqual(Double(darkActive.alphaComponent), 0.20, accuracy: 0.005)
        expectEqual(Double(darkInactive.alphaComponent), 0.10, accuracy: 0.005)
    }
}
