// Liquid Glass helpers.
//
// The app targets macOS 26.0, where `.glassEffect` is available.

import AppKit
import SwiftUI

/// Applies a Liquid Glass surface with the given corner radius.
struct GlassSurface: ViewModifier {
    var cornerRadius: CGFloat = 16
    var tint: Color?
    var interactive: Bool = false

    func body(content: Content) -> some View {
        content.glassEffect(glass, in: .rect(cornerRadius: cornerRadius))
    }

    private var glass: Glass {
        var glass = tint.map { Glass.regular.tint($0) } ?? Glass.regular
        if interactive { glass = glass.interactive() }
        return glass
    }
}

extension View {
    func glassSurface(cornerRadius: CGFloat = 16, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassSurface(cornerRadius: cornerRadius, tint: tint, interactive: interactive))
    }

    /// Opaque content-layer surface with a 1pt separator border (the notice
    /// banner's plate; the inspector draws its own tinted material instead).
    func contentSurface(
        cornerRadius: CGFloat = DesignTokens.Radius.panel,
        fill: Color = DesignTokens.Surface.contentBackground
    ) -> some View {
        background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(fill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(DesignTokens.Surface.separator, lineWidth: DesignTokens.ControlMetrics.borderWidth)
        )
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// A window's frost: an `NSVisualEffectView` behind the window under a
/// translucent tint of the window background.
///
/// The effect view is the only way to blur what is behind the window: a
/// SwiftUI material blurs the window's own content. The tint above it fixes
/// the surface colour each prototype states (the main window 72% light / 66%
/// dark, the settings window 74% / 68%); the blur amount and saturation are the
/// system's. With the system's Reduce Transparency on, the effect view hides
/// and the tint turns opaque, so no text ever sits over the desktop.
struct GlassWindowBackground: NSViewRepresentable {
    var lightAlpha: CGFloat = 0.72
    var darkAlpha: CGFloat = 0.66
    let reduceTransparency: Bool

    func makeNSView(context: Context) -> GlassBackdropView {
        GlassBackdropView()
    }

    func updateNSView(_ nsView: GlassBackdropView, context: Context) {
        nsView.lightAlpha = lightAlpha
        nsView.darkAlpha = darkAlpha
        nsView.reduceTransparency = reduceTransparency
    }

    /// The glass surface itself, exposed to the layer tests so they can verify
    /// that only the system's Reduce Transparency setting hides the
    /// desktop-blurred material.
    final class GlassBackdropView: NSView {
        private let effectView = NSVisualEffectView()
        private let tintView = TintView()

        /// Read by the layer tests: the desktop-blurred material only hides
        /// when the system asks for Reduce Transparency.
        var isEffectHidden: Bool { effectView.isHidden }
        var tintColor: NSColor { tintView.color }

        var lightAlpha: CGFloat = 0.72 { didSet { apply() } }
        var darkAlpha: CGFloat = 0.66 { didSet { apply() } }
        var reduceTransparency = false {
            didSet { apply() }
        }

        init() {
            super.init(frame: .zero)
            effectView.material = .windowBackground
            effectView.blendingMode = .behindWindow
            effectView.state = .active
            // Emphasized raises the material's saturation toward the
            // prototype's saturate(1.55); the blur amount is the system's.
            effectView.isEmphasized = true
            // The tint view above the effect view is our own drawing, not a
            // vibrancy group, so it must inherit the window's appearance rather
            // than the material's. Keep the material on its default appearance
            // so it follows the window's appearance too (an explicit `.aqua`
            // here locked it to the light material in dark appearance).
            addSubview(effectView)
            addSubview(tintView)
            apply()
        }

        @available(*, unavailable)
        required init(coder: NSCoder) { fatalError("init(coder:) is not available") }

        override func layout() {
            super.layout()
            effectView.frame = bounds
            tintView.frame = bounds
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            apply()
        }

        // The glass is the rearmost layer; it must never take a click from the
        // content above it, including where that content is empty.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private func apply() {
            effectView.isHidden = reduceTransparency
            tintView.color = DesignTokens.Colors.resolvedGlassWindowBackgroundNSColor(
                appearance: window?.effectiveAppearance ?? effectiveAppearance,
                reduceTransparency: reduceTransparency,
                lightAlpha: lightAlpha,
                darkAlpha: darkAlpha
            )
        }
    }

    final class TintView: NSView {
        var color: NSColor = .clear {
            didSet { needsDisplay = true }
        }

        override func draw(_ dirtyRect: NSRect) {
            color.setFill()
            bounds.fill()
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// Small icon button that uses the unified hover button style.
struct HoverActionButton: View {
    let systemImage: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(
                    width: DesignTokens.ControlMetrics.compactHitTarget,
                    height: DesignTokens.ControlMetrics.compactHitTarget
                )
        }
        .buttonStyle(.hover)
        .help(help)
    }
}
