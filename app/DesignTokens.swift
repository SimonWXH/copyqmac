// Design tokens: semantic colours, surfaces, control metrics, spacing scale,
// radius hierarchy, typography, motion, and the shared hover button style.

import AppKit
import SwiftUI

public enum DesignTokens {
    // MARK: - Semantic Colours

    public enum Colors {
        /// Primary label / text colour.
        public static let label = Color.primary
        /// Window background surface colour.
        public static let windowBackground = Color(nsColor: .windowBackgroundColor)
        /// Active accent palette ID. Updated by `AppearanceManager` when preferences change.
        public static var activePaletteID: ThemePaletteID = .system

        /// Dynamic NSColor for the resolved theme accent (or system control accent).
        public static let selectionNSColor = NSColor(name: nil) { appearance in
            resolvedAccentNSColor(
                for: activePaletteID,
                appearance: appearance,
                increaseContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            )
        }

        /// System accent and selection colour, or the active palette's derived accent.
        public static var selection: Color {
            guard activePaletteID != .system else { return Color.accentColor }
            return Color(nsColor: selectionNSColor)
        }

        /// Selection fill colour (14% light / 20% dark over the window background).
        public static let selectionFillNSColor = NSColor(name: nil) { appearance in
            selectionFillNSColor(
                for: activePaletteID,
                appearance: appearance,
                increaseContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast,
                isEmphasized: true
            )
        }

        /// Selection fill colour for SwiftUI surfaces.
        public static var selectionFill: Color {
            Color(nsColor: selectionFillNSColor)
        }

        /// Selection border colour (accent at 45% opacity) for drop targets.
        public static let selectionBorderNSColor = NSColor(name: nil) { appearance in
            resolvedAccentNSColor(
                for: activePaletteID,
                appearance: appearance,
                increaseContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            ).withAlphaComponent(0.45)
        }

        /// Selection border colour for SwiftUI drop targets.
        public static var selectionBorder: Color {
            Color(nsColor: selectionBorderNSColor)
        }

        /// Pin state marker colour (follows the resolved theme accent).
        public static var pin: Color {
            selection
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

        /// Resolves the list-row selection fill `NSColor` (14% light / 20% dark when emphasized,
        /// dimmed to 7% light / 10% dark when the window or list is inactive).
        public static func selectionFillNSColor(
            for paletteID: ThemePaletteID,
            appearance: NSAppearance,
            increaseContrast: Bool,
            isEmphasized: Bool
        ) -> NSColor {
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let alpha: CGFloat
            if isEmphasized {
                alpha = isDark ? 0.20 : 0.14
            } else {
                alpha = isDark ? 0.10 : 0.07
            }
            return resolvedAccentNSColor(
                for: paletteID,
                appearance: appearance,
                increaseContrast: increaseContrast
            ).withAlphaComponent(alpha)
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
        /// Destructive actions and failure text.
        public static let destructive = Color.red
        /// Attention accent for notices, pinned items, and permission reminders.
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
        /// 5pt: Compact inset for chips, the status bar, and the editing toolbar.
        public static let compact: CGFloat = 5
        /// 6pt: Small gap between related inline items.
        public static let small: CGFloat = 6
        /// 8pt: Standard item spacing.
        public static let medium: CGFloat = 8
        /// 10pt: Standard inset and inter-item gap.
        public static let card: CGFloat = 10
        /// 12pt: Section separation.
        public static let large: CGFloat = 12
        /// 14pt: Horizontal inset of the status bar.
        public static let bar: CGFloat = 14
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
        /// 8pt: Panels (sidebar rows and the note editor).
        public static let panel: CGFloat = 8
        /// 6pt: Inline image borders.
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
        /// Panel / inspector toggle transition duration.
        public static let panelToggleDuration: Double = 0.18
        /// Subtle tactile scale on press.
        public static let pressScale: CGFloat = 0.97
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
                .animation(.easeOut(duration: DesignTokens.Motion.hoverDuration), value: isHovering)
                .animation(.easeOut(duration: DesignTokens.Motion.pressDuration), value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == HoverButtonStyle {
    /// Unified hover button style using `DesignTokens.Radius.tag`.
    public static var hover: HoverButtonStyle {
        HoverButtonStyle()
    }
}
