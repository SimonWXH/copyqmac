// Liquid Glass helpers.
//
// The app targets macOS 26.0, where `.glassEffect` is available.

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
