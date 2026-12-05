// Theme policy, the active accent palette, and window-level appearance management.

import AppKit

@MainActor
public final class AppearanceManager {
    public static let shared = AppearanceManager()

    private var theme: AppTheme = .system
    private var palette: ThemePaletteID = .system
    private var contrastObserver: NSObjectProtocol?

    public init() {
        contrastObserver = NotificationCenter.default.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.applyToAllWindows(theme: self.theme, palette: self.palette)
            }
        }
    }

    /// Updates the active accent palette and redraws existing windows.
    public func apply(palette: ThemePaletteID) {
        self.palette = palette
        DesignTokens.Colors.activePaletteID = palette
        guard let app = NSApp else { return }
        for window in app.windows {
            window.contentView?.needsDisplay = true
            window.viewsNeedDisplay = true
        }
    }

    /// Applies the theme policy and optional palette to NSApp and an optional target window.
    public func apply(theme: AppTheme, palette: ThemePaletteID? = nil, to window: NSWindow? = nil) {
        self.theme = theme
        if let palette {
            self.palette = palette
            DesignTokens.Colors.activePaletteID = palette
        }
        let appearance = resolvedAppearance(for: theme)
        NSApp?.appearance = appearance
        if let window {
            window.appearance = appearance
            window.viewsNeedDisplay = true
        }
    }

    /// Applies the theme policy and optional palette to NSApp and all currently tracked windows.
    public func applyToAllWindows(theme: AppTheme, palette: ThemePaletteID? = nil) {
        self.theme = theme
        if let palette {
            self.palette = palette
            DesignTokens.Colors.activePaletteID = palette
        }
        let appearance = resolvedAppearance(for: theme)
        guard let app = NSApp else { return }
        app.appearance = appearance
        for window in app.windows {
            window.appearance = appearance
            window.viewsNeedDisplay = true
        }
    }

    /// The appearance a theme resolves to, keeping the system's Increase Contrast setting.
    public func resolvedAppearance(for theme: AppTheme) -> NSAppearance? {
        guard let name = theme.appearanceName(
            increaseContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        ) else { return nil }
        return NSAppearance(named: name)
    }
}
