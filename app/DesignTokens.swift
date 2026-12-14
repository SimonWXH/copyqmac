// Design tokens: semantic colours (including the resolved theme accent), surfaces,
// control metrics, spacing scale, radius hierarchy, typography, motion, and the
// shared hover button style.

import AppKit
import SwiftUI

public enum DesignTokens {
    // MARK: - Semantic Colours

    public enum Colors {
        /// Primary label / text colour.
        public static let label = Color.primary

        /// Concrete sRGB label colour for the given SwiftUI `ColorScheme`
        /// (`#000000` light, `#FFFFFF` dark). Avoids SwiftUI vibrancy inside
        /// `.listStyle(.sidebar)` and `.ultraThinMaterial`, where `Color.primary`,
        /// `Color.black`, and `Color(nsColor: .labelColor)` all composite to
        /// muted grey.
        public static func resolvedLabelColor(for colorScheme: ColorScheme) -> Color {
            (colorScheme == .dark ? SRGBColor.white : SRGBColor.black).color
        }
        /// Secondary label colour: the design's rest colour for the card
        /// header's icon buttons and for the fact lines beside a label
        /// (docs/design.md, Glass and surfaces ▸ Labels).
        public static let secondaryLabel = Color(nsColor: .secondaryLabelColor)
        /// Tertiary label colour for de-emphasised chrome (for example the
        /// search scope chevron at rest).
        public static let tertiaryLabel = Color(nsColor: .tertiaryLabelColor)
        /// Window background surface colour.
        public static let windowBackground = Color(nsColor: .windowBackgroundColor)
        /// Active accent palette ID. `AppearanceManager` updates it when the
        /// preference changes, and the AppKit draw sites that resolve the accent
        /// themselves read it through `selectionNSColor`. SwiftUI views do not:
        /// they read the published `ThemeAccent` instead.
        public static var activePaletteID: ThemePaletteID = .system

        /// Dynamic NSColor for the resolved theme accent (or system control accent).
        public static let selectionNSColor = NSColor(name: nil) { appearance in
            resolvedAccentNSColor(
                for: activePaletteID,
                appearance: appearance,
                increaseContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            )
        }

        /// Resolves the flat accent `NSColor` for a palette, appearance, and Increase Contrast state.
        public static func resolvedAccentNSColor(
            for paletteID: ThemePaletteID,
            appearance: NSAppearance,
            increaseContrast: Bool
        ) -> NSColor {
            guard let palette = ThemePalettes.palette(for: paletteID) else {
                var resolved: NSColor = .controlAccentColor
                appearance.performAsCurrentDrawingAppearance {
                    resolved = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .controlAccentColor
                }
                return resolved
            }
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return palette.resolvedAccentSRGB(isDark: isDark, increaseContrast: increaseContrast).nsColor
        }

        /// Resolves the window background colour in sRGB for the given appearance.
        public static func resolvedWindowBackgroundNSColor(appearance: NSAppearance) -> NSColor {
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return (isDark ? SRGBColor.darkWindowBackground : SRGBColor.lightWindowBackground).nsColor
        }

        /// A window's frosted-glass tint: the window background at the given
        /// alpha over the blurred desktop behind the window. Each prototype
        /// window states its own surface: the main window 72% light / 66%
        /// dark (`index.html` `.macos-window`), the settings window 74% / 68%
        /// (`settings.html` `.settings-window`). Reduce Transparency (the
        /// system's accessibility setting, read live rather than from a build
        /// flag) makes the surface fully opaque again, so text contrast never
        /// depends on what is behind the window.
        public static func resolvedGlassWindowBackgroundNSColor(
            appearance: NSAppearance,
            reduceTransparency: Bool,
            lightAlpha: CGFloat = 0.72,
            darkAlpha: CGFloat = 0.66
        ) -> NSColor {
            let background = resolvedWindowBackgroundNSColor(appearance: appearance)
            guard !reduceTransparency else { return background }
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return background.withAlphaComponent(isDark ? darkAlpha : lightAlpha)
        }

        /// Whether the system asks apps to reduce transparency (System
        /// Settings ▸ Accessibility ▸ Display ▸ Reduce transparency).
        /// Read at call time so a settings change applies without a relaunch.
        public static var shouldReduceTransparency: Bool {
            NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        }

        /// Resolves the primary label colour (`CanvasText`) in sRGB for the given appearance.
        public static func resolvedLabelNSColor(appearance: NSAppearance) -> NSColor {
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return (isDark ? SRGBColor.white : SRGBColor.black).nsColor
        }

        /// Premultiplied sRGB mix matching CSS `color-mix(in srgb, foreground fraction, color-mix(in srgb, background backgroundOpacity, transparent))`.
        public static func colorMix(
            _ foreground: NSColor,
            fraction: CGFloat,
            over background: NSColor,
            backgroundOpacity: CGFloat = 1.0
        ) -> NSColor {
            let fg = foreground.usingColorSpace(.sRGB) ?? foreground
            let bg = background.usingColorSpace(.sRGB) ?? background
            let p = min(max(fraction, 0), 1)
            let q = 1 - p
            let fgA = fg.alphaComponent
            let bgA = bg.alphaComponent * min(max(backgroundOpacity, 0), 1)
            let alpha = p * fgA + q * bgA
            guard alpha > 0 else { return .clear }
            let r = (p * fgA * fg.redComponent + q * bgA * bg.redComponent) / alpha
            let g = (p * fgA * fg.greenComponent + q * bgA * bg.greenComponent) / alpha
            let b = (p * fgA * fg.blueComponent + q * bgA * bg.blueComponent) / alpha
            return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
        }

        /// The two stops the `.system` selection gradient derives from a resolved
        /// accent: the accent itself, and that accent lightened 30% toward white.
        public static func systemSelectionAccentStops(for accent: NSColor) -> (start: NSColor, end: NSColor) {
            let start = accent.usingColorSpace(.sRGB) ?? accent
            return (start, colorMix(.white, fraction: 0.30, over: start))
        }

        /// The System palette's selected-pill end stop in light appearance:
        /// the cyan the design's pill runs to (docs/design.md, Main window ▸
        /// Sidebar ▸ Selection).
        public static let sidebarSelectionEndLight = NSColor(
            srgbRed: 0x5A / 255,
            green: 0xC8 / 255,
            blue: 0xFA / 255,
            alpha: 1
        )
        /// The same stop in dark appearance: `#64D2FF`.
        public static let sidebarSelectionEndDark = NSColor(
            srgbRed: 0x64 / 255,
            green: 0xD2 / 255,
            blue: 0xFF / 255,
            alpha: 1
        )

        /// The selected sidebar pill's two stops for one palette and
        /// appearance, in the design's own terms: a named palette draws its
        /// list stops over white in light appearance and as bare tints in dark
        /// appearance, and the System palette runs from the resolved accent to
        /// the fixed cyan above, so changing the macOS accent still moves the
        /// pill (docs/design.md, Main window ▸ Sidebar ▸ Selection).
        public static func sidebarSelectionStops(
            for paletteID: ThemePaletteID,
            accent: NSColor,
            isDark: Bool
        ) -> (start: NSColor, end: NSColor) {
            let accentColor = accent.usingColorSpace(.sRGB) ?? accent
            guard let palette = ThemePalettes.palette(for: paletteID) else {
                if isDark {
                    return (
                        colorMix(accentColor, fraction: 0.30, over: .clear),
                        colorMix(sidebarSelectionEndDark, fraction: 0.22, over: .clear)
                    )
                }
                return (
                    colorMix(accentColor, fraction: 0.20, over: .white, backgroundOpacity: 0.24),
                    colorMix(sidebarSelectionEndLight, fraction: 0.16, over: .white, backgroundOpacity: 0.18)
                )
            }
            let stops = palette.listGradientStops(isDark: isDark)
            if isDark {
                return (
                    colorMix(stops.start.nsColor, fraction: 0.28, over: .clear),
                    colorMix(stops.end.nsColor, fraction: 0.24, over: .clear)
                )
            }
            return (
                colorMix(stops.start.nsColor, fraction: 0.18, over: .white, backgroundOpacity: 0.22),
                colorMix(stops.end.nsColor, fraction: 0.15, over: .white, backgroundOpacity: 0.16)
            )
        }

        /// The sidebar card's fill gradient, top to bottom, as the stops and
        /// their locations (docs/design.md, Main window ▸ Sidebar ▸ Card
        /// gradient). The named dark card is the design's 38/20/9 stack, which
        /// keeps the palette legible over the darker glass; the light card and
        /// the System card keep the two-stop fills the prototypes draw.
        public static func sidebarCardGradientStops(
            for paletteID: ThemePaletteID,
            accent: NSColor,
            isDark: Bool
        ) -> [(color: NSColor, location: CGFloat)] {
            let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua) ?? NSAppearance()
            let windowBackground = resolvedWindowBackgroundNSColor(appearance: appearance)
            let label = resolvedLabelNSColor(appearance: appearance)
            let accentColor = accent.usingColorSpace(.sRGB) ?? accent
            if let palette = ThemePalettes.palette(for: paletteID) {
                let stops = palette.listGradientStops(isDark: isDark)
                if isDark {
                    return [
                        (colorMix(stops.start.nsColor, fraction: 0.38, over: windowBackground, backgroundOpacity: 0.58), 0),
                        (colorMix(stops.mid.nsColor, fraction: 0.20, over: windowBackground, backgroundOpacity: 0.54), 0.55),
                        (colorMix(stops.end.nsColor, fraction: 0.09, over: windowBackground, backgroundOpacity: 0.54), 1)
                    ]
                }
                return [
                    (colorMix(stops.start.nsColor, fraction: 0.065, over: windowBackground, backgroundOpacity: 0.68), 0),
                    (colorMix(stops.mid.nsColor, fraction: 0.06, over: windowBackground, backgroundOpacity: 0.64), 0.5),
                    (colorMix(stops.end.nsColor, fraction: 0.10, over: windowBackground, backgroundOpacity: 0.64), 1)
                ]
            }
            if isDark {
                let base1 = colorMix(label, fraction: 0.06, over: windowBackground, backgroundOpacity: 0.62)
                let base2 = colorMix(label, fraction: 0.05, over: windowBackground, backgroundOpacity: 0.58)
                return [
                    (colorMix(accentColor, fraction: 0.14, over: base1), 0),
                    (colorMix(accentColor, fraction: 0.10, over: base2), 1)
                ]
            }
            return [
                (colorMix(accentColor, fraction: 0.05, over: windowBackground, backgroundOpacity: 0.70), 0),
                (colorMix(accentColor, fraction: 0.04, over: windowBackground, backgroundOpacity: 0.66), 1)
            ]
        }

        /// SwiftUI accent colour for a specific palette, appearance, and Increase Contrast state.
        public static func accentColor(
            for paletteID: ThemePaletteID,
            colorScheme: ColorScheme,
            increaseContrast: Bool
        ) -> Color {
            guard let palette = ThemePalettes.palette(for: paletteID) else {
                return Color.accentColor
            }
            return palette.resolvedAccentSRGB(
                isDark: colorScheme == .dark,
                increaseContrast: increaseContrast
            ).color
        }

        /// SwiftUI colour for accent text: the accent when it clears 4.5:1, the
        /// palette's darkest stop when it does not, and `label` when even that
        /// stop falls short.
        public static func textAccentColor(
            for paletteID: ThemePaletteID,
            colorScheme: ColorScheme,
            increaseContrast: Bool
        ) -> Color {
            guard let palette = ThemePalettes.palette(for: paletteID) else {
                return Color.accentColor
            }
            return palette.resolvedTextAccentSRGB(
                isDark: colorScheme == .dark,
                increaseContrast: increaseContrast
            )?.color ?? label
        }

        /// Destructive actions and failure text.
        public static let destructive = Color.red
        /// Attention accent for notices and permission reminders.
        public static let notice = Color.orange
        /// Dynamic NSColor for unified button hover feedback.
        public static let hoverNSColor = NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            if match == .darkAqua {
                return NSColor.labelColor.withAlphaComponent(0.10)
            } else {
                return NSColor.labelColor.withAlphaComponent(0.07)
            }
        }
        /// Neutral hover feedback colour (label at ~7% opacity in light mode, ~10% in dark mode).
        public static let hover = Color(nsColor: hoverNSColor)

        /// Dynamic NSColor for pressed button feedback.
        public static let hoverPressedNSColor = NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            if match == .darkAqua {
                return NSColor.labelColor.withAlphaComponent(0.16)
            } else {
                return NSColor.labelColor.withAlphaComponent(0.12)
            }
        }
        /// Pressed feedback colour (slightly darker shade of the hover colour).
        public static let hoverPressed = Color(nsColor: hoverPressedNSColor)
    }

    // MARK: - Surfaces

    public enum Surface {
        /// Primary editable/content surface background (`textBackgroundColor`).
        public static let contentBackground = Color(nsColor: .textBackgroundColor)
        /// Secondary card/control surface background (`controlBackgroundColor`).
        public static let cardBackground = Color(nsColor: .controlBackgroundColor)
        /// Hairline border and separator colour (`separatorColor`).
        public static let separator = Color(nsColor: .separatorColor)
        /// Subtle badge background.
        public static let badgeBackground = Color(nsColor: .quaternaryLabelColor).opacity(0.25)
        /// Consistent opacity for section dividers.
        public static let dividerOpacity: Double = 0.35
        /// Opacity for a divider over a tinted surface, such as the inspector's
        /// metadata hairline, where the 0.35 `dividerOpacity` disappears.
        public static let dividerStrongOpacity: Double = 0.65
    }

    // MARK: - Shadows

    public enum Shadow {
        /// One layer of a shadow stack, in points. `radius` is SwiftUI's shadow
        /// radius, which is half the design's CSS blur: the design's `0 8 24`
        /// card shadow draws at radius 12.
        public struct Layer: Equatable {
            public let color: NSColor
            public let radius: CGFloat
            public let offset: CGSize

            public init(color: NSColor, radius: CGFloat, offset: CGSize) {
                self.color = color
                self.radius = radius
                self.offset = offset
            }
        }

        /// The sidebar card's stack (docs/design.md, Glass and surfaces ▸
        /// Shadows): a broad `0 8 24` at label 10% over a tight `0 1 3` at
        /// label 6% in light appearance, and black 45% over a `0 1 4` black
        /// 28% in dark. The tight layer is what keeps the card's edge from
        /// reading as a smear of the broad one.
        public static func sidebarCardLayers(isDark: Bool) -> [Layer] {
            // sRGB rather than the generic-grey `NSColor.black`, so a reader
            // of the layer can take its components without a conversion. In
            // light appearance the design's `label` layer colour is black.
            let black = SRGBColor.black.nsColor
            if isDark {
                return [
                    Layer(color: black.withAlphaComponent(0.45), radius: 12, offset: CGSize(width: 0, height: 8)),
                    Layer(color: black.withAlphaComponent(0.28), radius: 2, offset: CGSize(width: 0, height: 1))
                ]
            }
            return [
                Layer(color: black.withAlphaComponent(0.10), radius: 12, offset: CGSize(width: 0, height: 8)),
                Layer(color: black.withAlphaComponent(0.06), radius: 1.5, offset: CGSize(width: 0, height: 1))
            ]
        }
    }

    // MARK: - Control Metrics

    public enum ControlMetrics {
        /// Minimum interactive control size on macOS (20pt).
        public static let minHitTarget: CGFloat = 20
        /// Minimum interactive control width (20pt).
        public static let minHitWidth: CGFloat = 20
        /// Minimum interactive control height (24pt).
        public static let minHitHeight: CGFloat = 24
        /// Target size for compact icon-only action buttons (24pt).
        public static let compactHitTarget: CGFloat = 24
        /// Standard macOS toolbar control size (28pt).
        public static let toolbarControlSize: CGFloat = 28
        /// Height of the main toolbar band (48pt). The toolbar spans the
        /// list column and the inspector, so the inspector's top edge starts
        /// this far below the window top rather than at the top edge; both
        /// sides read the same constant so the two edges cannot drift apart.
        public static let toolbarHeight: CGFloat = 48
        /// Height of the sidebar header row (40pt). The 28pt controls
        /// centred in it sit 28pt below the window top, because the card
        /// keeps the design's 8pt top inset; the window moves the real
        /// traffic lights onto that same line.
        public static let sidebarHeaderHeight: CGFloat = 40
        /// How far above the header row's centre line the collapsed toolbar
        /// puts the real traffic lights and the Show Sidebar button: 2 pt.
        public static let collapsedHeaderLift: CGFloat = 2
        /// The centre line the controls sit on, from the window's top edge.
        /// The header row's centre (28 pt) minus the collapsed lift, for the
        /// collapsed state, whose leading group rides 2 pt above the expanded
        /// card's line.
        public static var collapsedHeaderCenterFromTop: CGFloat {
            sidebarHeaderCenterFromTop - collapsedHeaderLift
        }
        /// 8pt margin of the floating sidebar card from the window edge:
        /// top, leading and bottom. There is no trailing margin, so the
        /// card's right edge meets the detail column flush.
        public static let sidebarCardInset: CGFloat = 8
        /// The header row's centre line, measured from the window's top
        /// edge: the 8pt card inset plus half the 40pt header. The real
        /// traffic lights are moved onto it.
        public static var sidebarHeaderCenterFromTop: CGFloat {
            sidebarCardInset + sidebarHeaderHeight / 2
        }
        /// 13pt from the card's outer leading edge to the first traffic
        /// light's leading edge: the card's 1pt border plus the header's 12pt
        /// leading padding. Measured on the prototype, where the card's left
        /// border sits at x=199 and the first dot starts at x=212. AppKit
        /// puts the real buttons left of that, on the card's own edge.
        public static var sidebarTrafficLightLeadingGap: CGFloat {
            borderWidth + Spacing.large
        }
        /// Large empty-state symbol size (30pt).
        public static let iconLarge: CGFloat = 30
        /// Standard 1pt border / separator stroke width.
        public static let borderWidth: CGFloat = 1
    }

    // MARK: - Spacing Scale

    public enum Spacing {
        /// 1pt: Hairline gap between stacked labels and around badges.
        public static let hairline: CGFloat = 1
        /// 2pt: Micro spacing (sub-element offsets, badges).
        public static let xxSmall: CGFloat = 2
        /// 4pt: Extra small spacing (inner padding, compact gaps).
        public static let xSmall: CGFloat = 4
        /// 5pt: Compact inset for chips, the editing toolbar, and the note
        /// placeholder, which has to match the editor's default 5 pt text
        /// container line fragment padding to sit on the first glyph's edge.
        public static let compact: CGFloat = 5
        /// 6pt: Small gap between related inline items.
        public static let small: CGFloat = 6
        /// 8pt: Standard item spacing.
        public static let medium: CGFloat = 8
        /// 10pt: Standard inset and inter-item gap.
        public static let card: CGFloat = 10
        /// 12pt: Section separation.
        public static let large: CGFloat = 12
        /// 16pt: Window edge inset.
        public static let xLarge: CGFloat = 16
        /// 20pt: Sheet padding.
        public static let xxLarge: CGFloat = 20
    }

    // MARK: - Radius Hierarchy

    public enum Radius {
        /// 12pt: Top-level surfaces (the notice banner plate).
        public static let topLevel: CGFloat = 12
        /// 10pt: Content plates (sync folder card and editor surfaces).
        public static let card: CGFloat = 10
        /// 8pt: Panels (the note editor).
        public static let panel: CGFloat = 8
        /// 6pt: Inline image borders, tab icon tiles, and the bordered push button.
        public static let media: CGFloat = 6
        /// 5pt: Tags (thumbnails, fallback icons, toolbar buttons).
        public static let tag: CGFloat = 5
    }

    // MARK: - Typography

    public enum Typography {
        /// Sheet and major group headings.
        public static let title3 = Font.title3.weight(.semibold)
        /// Section and group headings.
        public static let headline = Font.headline
        /// Secondary section headings.
        public static let subheadline = Font.subheadline
        /// Standard body text (13pt default on macOS).
        public static let body = Font.body
        /// Secondary descriptive text.
        public static let callout = Font.callout
        /// Footnotes and secondary metadata.
        public static let caption = Font.caption
        /// The smallest metadata text.
        public static let caption2 = Font.caption2
        /// Monospaced digits for row index gutters and numeric badges.
        public static let monospaced = Font.caption.monospacedDigit()
        /// 3pt: Extra leading between the inspector preview's wrapped lines,
        /// so a text entry reads as a block rather than a dense paragraph.
        public static let previewLineSpacing: CGFloat = 3

        /// The sidebar footer's shortcut label: 10 pt at weight 500 with
        /// tabular digits (docs/design.md, Main window ▸ Sidebar ▸ Footer).
        public static let sidebarFooterSize: CGFloat = 10

        /// The same label's tracking: 0.02 em at 10 pt, which is 0.2 pt. Letter
        /// spacing is stated in em in the design, so the point figure is
        /// derived here rather than typed, and a size change keeps the ratio.
        public static let sidebarFooterTracking: CGFloat = 0.02 * sidebarFooterSize

        /// Base body font for AppKit rendering.
        public static var defaultBodyFont: NSFont {
            NSFont.preferredFont(forTextStyle: .body)
        }

        /// Resolves an item list font preference into an NSFont.
        public static func resolveItemListFont(preference: FontPreference) -> NSFont {
            let fallback = defaultBodyFont
            let size = preference.pointSize.map { CGFloat($0) } ?? fallback.pointSize
            guard let family = preference.family, !family.isEmpty else {
                return preference.pointSize == nil ? fallback : NSFont.systemFont(ofSize: size)
            }
            return NSFont(name: family, size: size) ?? NSFont.systemFont(ofSize: size)
        }

        /// Resolves an editor font preference into an NSFont? (nil when preference is default).
        public static func resolveEditorFont(preference: FontPreference) -> NSFont? {
            guard !preference.isDefault else { return nil }
            return resolveItemListFont(preference: preference)
        }
    }

    // MARK: - Motion

    public enum Motion {
        /// Hover feedback transition duration.
        public static let hoverDuration: Double = 0.12
        /// Press feedback transition duration.
        public static let pressDuration: Double = 0.08
        /// Panel / inspector toggle transition duration, and the one duration
        /// the collapse button, the View menu and the inspector toggle share
        /// (docs/design.md, Motion ▸ Timing).
        public static let panelToggleDuration: Double = 0.18
        /// Subtle tactile scale on press.
        public static let pressScale: CGFloat = 0.97

        /// Whether the system asks apps to reduce motion (System Settings ▸
        /// Accessibility ▸ Display ▸ Reduce motion). Read at call time, so a
        /// settings change applies without a relaunch. SwiftUI views read the
        /// same setting through `EnvironmentValues.accessibilityReduceMotion`;
        /// this reading is for code that has no view environment, such as a
        /// button action that has to decide whether to animate at all.
        public static var reduceMotionRequested: Bool {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }

        /// `animation`, or nil when the system asks to reduce motion. Nil is
        /// how both `withAnimation` and `.animation(_:value:)` state an instant
        /// cut, so every transition that goes through this stays one place.
        public static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation? {
            reduceMotion ? nil : animation
        }

        /// The sidebar and inspector collapse: `panelToggleDuration` ease-out.
        public static func panelToggle(reduceMotion: Bool) -> Animation? {
            resolved(.easeOut(duration: panelToggleDuration), reduceMotion: reduceMotion)
        }

        /// Hover feedback: `hoverDuration` ease-out.
        public static func hover(reduceMotion: Bool) -> Animation? {
            resolved(.easeOut(duration: hoverDuration), reduceMotion: reduceMotion)
        }

        /// Press feedback: `pressDuration` ease-out.
        public static func press(reduceMotion: Bool) -> Animation? {
            resolved(.easeOut(duration: pressDuration), reduceMotion: reduceMotion)
        }
    }
}

// MARK: - FontPreference Extension

extension FontPreference {
    /// Resolves this preference to an NSFont for rendering, falling back to the system body font.
    public var nsFont: NSFont {
        DesignTokens.Typography.resolveItemListFont(preference: self)
    }

    /// Resolves this preference to an NSFont for surfaces with their own defaults, or nil if untouched.
    public var chosenFont: NSFont? {
        DesignTokens.Typography.resolveEditorFont(preference: self)
    }
}

// MARK: - AppTheme Extensions

extension AppTheme {
    /// The appearance name this theme forces, keeping the system's Increase Contrast variant.
    /// `.system` returns nil so the system decides both scheme and contrast.
    public func appearanceName(increaseContrast: Bool) -> NSAppearance.Name? {
        switch self {
        case .system:
            return nil
        case .light:
            return increaseContrast ? .accessibilityHighContrastAqua : .aqua
        case .dark:
            return increaseContrast ? .accessibilityHighContrastDarkAqua : .darkAqua
        }
    }
}

// MARK: - Hover Button Style

/// A button style providing neutral hover and pressed background feedback.
public struct HoverButtonStyle: ButtonStyle {
    public init() {}

    /// Resolves the background colour for the given hover, pressed, and enabled state.
    public static func backgroundColor(
        isHovering: Bool,
        isPressed: Bool,
        isEnabled: Bool = true
    ) -> Color {
        guard isEnabled else { return Color.clear }
        if isPressed {
            return DesignTokens.Colors.hoverPressed
        } else if isHovering {
            return DesignTokens.Colors.hover
        } else {
            return Color.clear
        }
    }

    public func makeBody(configuration: Configuration) -> some View {
        HoverButtonBody(configuration: configuration)
    }

    private struct HoverButtonBody: View {
        let configuration: Configuration

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous)
                        .fill(HoverButtonStyle.backgroundColor(
                            isHovering: isHovering,
                            isPressed: configuration.isPressed,
                            isEnabled: isEnabled
                        ))
                )
                .scaleEffect(configuration.isPressed && isEnabled ? DesignTokens.Motion.pressScale : 1)
                .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous))
                .onHover { hovering in
                    guard isEnabled else {
                        if isHovering { isHovering = false }
                        return
                    }
                    isHovering = hovering
                }
                .animation(DesignTokens.Motion.hover(reduceMotion: reduceMotion), value: isHovering)
                .animation(DesignTokens.Motion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == HoverButtonStyle {
    /// Unified hover button style using `DesignTokens.Radius.tag`.
    public static var hover: HoverButtonStyle {
        HoverButtonStyle()
    }
}

// MARK: - Push Button Style

/// A bordered push button: the window background at rest, a 1 pt separator
/// border, and the shared hover and pressed fills under the pointer, at the
/// prototype's 6 pt radius and 28 pt height.
public struct PushButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PushButtonBody(configuration: configuration)
    }

    private struct PushButtonBody: View {
        let configuration: Configuration

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var isHovering = false

        private var fill: Color {
            guard isEnabled else { return DesignTokens.Colors.windowBackground }
            if configuration.isPressed {
                return DesignTokens.Colors.hoverPressed
            } else if isHovering {
                return DesignTokens.Colors.hover
            }
            return DesignTokens.Colors.windowBackground
        }

        var body: some View {
            configuration.label
                .font(DesignTokens.Typography.body.weight(.medium))
                .foregroundStyle(DesignTokens.Colors.label)
                .padding(.horizontal, DesignTokens.Spacing.large)
                .frame(height: DesignTokens.ControlMetrics.toolbarControlSize)
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.media, style: .continuous)
                        .fill(fill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.media, style: .continuous)
                        .strokeBorder(
                            DesignTokens.Surface.separator,
                            lineWidth: DesignTokens.ControlMetrics.borderWidth
                        )
                )
                .opacity(isEnabled ? 1 : 0.5)
                .scaleEffect(configuration.isPressed && isEnabled ? DesignTokens.Motion.pressScale : 1)
                .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.media, style: .continuous))
                .onHover { hovering in
                    guard isEnabled else {
                        if isHovering { isHovering = false }
                        return
                    }
                    isHovering = hovering
                }
                .animation(DesignTokens.Motion.hover(reduceMotion: reduceMotion), value: isHovering)
                .animation(DesignTokens.Motion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == PushButtonStyle {
    /// The prototype's bordered push button at `DesignTokens.Radius.media`.
    public static var push: PushButtonStyle {
        PushButtonStyle()
    }
}

// MARK: - Theme Accent Environment

/// The accent the active palette resolves to for one appearance and Increase
/// Contrast setting.
///
/// This is how a palette change reaches SwiftUI. SwiftUI used to resolve the
/// accent from a mutable global, which no view can observe: the value was always
/// right, but nothing invalidated the views that had already drawn with it, so a
/// palette change only repainted a row once something else made it redraw.
/// Publishing the accent as an environment value puts the palette change on the
/// same invalidation path a light/dark switch already uses, and every view that
/// reads it redraws immediately.
public struct ThemeAccent: Equatable, Sendable {
    /// The palette this accent was resolved from.
    public let paletteID: ThemePaletteID
    /// The accent, already resolved for the appearance it was published in.
    public let color: Color
    /// The accent for text: `color` when it clears 4.5:1, otherwise the
    /// palette's darkest stop, or `label` when that stop also falls short.
    public let textColor: Color

    public init(paletteID: ThemePaletteID, colorScheme: ColorScheme, increaseContrast: Bool) {
        self.init(
            paletteID: paletteID,
            color: DesignTokens.Colors.accentColor(
                for: paletteID,
                colorScheme: colorScheme,
                increaseContrast: increaseContrast
            ),
            textColor: DesignTokens.Colors.textAccentColor(
                for: paletteID,
                colorScheme: colorScheme,
                increaseContrast: increaseContrast
            )
        )
    }

    public init(paletteID: ThemePaletteID, color: Color, textColor: Color) {
        self.paletteID = paletteID
        self.color = color
        self.textColor = textColor
    }

    /// The system accent, for a view that is not hosted under a window root that
    /// publishes one.
    public static var system: ThemeAccent {
        ThemeAccent(paletteID: .system, color: Color.accentColor, textColor: Color.accentColor)
    }
}

private struct ThemeAccentKey: EnvironmentKey {
    static let defaultValue = ThemeAccent.system
}

public extension EnvironmentValues {
    /// The active palette's accent, published by the window roots.
    var themeAccent: ThemeAccent {
        get { self[ThemeAccentKey.self] }
        set { self[ThemeAccentKey.self] = newValue }
    }
}

public extension View {
    /// Publishes the active palette's accent, and the tint that follows it, to
    /// this view and everything below it.
    ///
    /// The window roots apply this so one palette change reaches every surface
    /// they host: the value changes, SwiftUI invalidates the readers, and the
    /// rows, icons, and chrome redraw without waiting for a selection.
    func themeAccent(
        paletteID: ThemePaletteID,
        colorScheme: ColorScheme,
        increaseContrast: Bool
    ) -> some View {
        let accent = ThemeAccent(
            paletteID: paletteID,
            colorScheme: colorScheme,
            increaseContrast: increaseContrast
        )
        return environment(\.themeAccent, accent)
            .tint(accent.color)
    }
}
