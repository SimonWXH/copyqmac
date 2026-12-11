import AppKit
import SwiftUI

// MARK: - Sidebar Header Icon Buttons

/// The card header's two 28x28 icon buttons, the New Tab button and the
/// collapse button (docs/design.md, Main window ▸ Sidebar ▸ Header).
///
/// The design's `.toolbar-icon-btn` states them once for both: flat at rest with
/// the glyph in the secondary label colour, the hover fill and the label colour
/// while hovered, the pressed fill and the 0.97 scale while the mouse is down,
/// and - for the collapse button only - the hover fill and an accent glyph while
/// its state is on. Carrying the colours in one style is what keeps the two
/// buttons from drifting apart, and it puts the state decisions in functions a
/// test can read.
struct SidebarHeaderIconButtonStyle: ButtonStyle {
    /// Whether the button's own state is on, which only the collapse button
    /// has: the card is shown.
    let isActive: Bool
    let accent: Color

    /// The glyph's colour, as the decision itself rather than a resolved
    /// `Color`, so a test can read what each state draws without comparing two
    /// dynamic colours across appearances.
    enum Tone: Equatable {
        case secondaryLabel
        case label
        case accent
    }

    /// The fill behind the glyph.
    enum Fill: Equatable {
        case none
        case hover
        case pressed
    }

    /// The active state wins over the pointer, because it is what the button
    /// reports rather than what the pointer is doing: the sidebar button stays
    /// lit while the card is shown.
    static func tone(isActive: Bool, isHovering: Bool, isPressed: Bool) -> Tone {
        if isActive { return .accent }
        return (isHovering || isPressed) ? .label : .secondaryLabel
    }

    /// A mouse-down is the strongest feedback, then the button's own active
    /// state, then hover.
    static func fill(isActive: Bool, isHovering: Bool, isPressed: Bool) -> Fill {
        if isPressed { return .pressed }
        return (isActive || isHovering) ? .hover : .none
    }

    static func color(for tone: Tone, accent: Color) -> Color {
        switch tone {
        case .secondaryLabel: return DesignTokens.Colors.secondaryLabel
        case .label: return DesignTokens.Colors.label
        case .accent: return accent
        }
    }

    static func color(for fill: Fill) -> Color {
        switch fill {
        case .none: return Color.clear
        case .hover: return DesignTokens.Colors.hover
        case .pressed: return DesignTokens.Colors.hoverPressed
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        HeaderIconButtonBody(configuration: configuration, isActive: isActive, accent: accent)
    }

    private struct HeaderIconButtonBody: View {
        let configuration: Configuration
        let isActive: Bool
        let accent: Color

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var isHovering = false

        private var shape: RoundedRectangle {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous)
        }

        var body: some View {
            configuration.label
                .foregroundStyle(
                    SidebarHeaderIconButtonStyle.color(
                        for: SidebarHeaderIconButtonStyle.tone(
                            isActive: isActive,
                            isHovering: isHovering,
                            isPressed: configuration.isPressed
                        ),
                        accent: accent
                    )
                )
                .frame(
                    width: DesignTokens.ControlMetrics.toolbarControlSize,
                    height: DesignTokens.ControlMetrics.toolbarControlSize
                )
                .background(
                    shape.fill(
                        SidebarHeaderIconButtonStyle.color(
                            for: SidebarHeaderIconButtonStyle.fill(
                                isActive: isActive,
                                isHovering: isHovering,
                                isPressed: configuration.isPressed
                            )
                        )
                    )
                )
                .scaleEffect(configuration.isPressed && isEnabled ? DesignTokens.Motion.pressScale : 1)
                .contentShape(shape)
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

extension ButtonStyle where Self == SidebarHeaderIconButtonStyle {
    /// A card header icon button with no state of its own, such as New Tab.
    static func sidebarHeaderIcon(accent: Color) -> SidebarHeaderIconButtonStyle {
        SidebarHeaderIconButtonStyle(isActive: false, accent: accent)
    }
}

/// The card header's New Tab button.
struct SidebarNewTabButton: View {
    @ObservedObject var model: AppModel
    let language: AppLanguage

    @Environment(\.themeAccent) private var themeAccent

    var body: some View {
        let help = Localization.string(.tabBarNewTabHelp, language: language)
        Button {
            model.addTab(named: "Tab \(model.tabs.count + 1)")
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 15))
        }
        .buttonStyle(.sidebarHeaderIcon(accent: themeAccent.color))
        .help(help)
        .accessibilityLabel(Text(help))
    }
}

// MARK: - Sidebar Toggle Button

struct SidebarToggleButton: View {
    @Binding var columnVisibility: NavigationSplitViewVisibility
    let language: AppLanguage

    @Environment(\.themeAccent) private var themeAccent

    var isSidebarVisible: Bool {
        columnVisibility != .detailOnly
    }

    /// Flips the sidebar. The pointer animates the width over the design's
    /// 0.18 s ease-out; a keyboard shortcut cuts instead, because the key gives
    /// no drag-like continuity to follow, and so does Reduce Motion.
    func toggle() {
        let next: NavigationSplitViewVisibility = isSidebarVisible ? .detailOnly : .all
        if NSApp?.currentEvent?.type == .keyDown {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                columnVisibility = next
            }
        } else {
            withAnimation(DesignTokens.Motion.panelToggle(reduceMotion: DesignTokens.Motion.reduceMotionRequested)) {
                columnVisibility = next
            }
        }
    }

    var body: some View {
        let help = Localization.string(.sidebarToggleHelp, language: language)
        Button {
            toggle()
        } label: {
            Image(systemName: "sidebar.leading")
                .font(.system(size: 15))
        }
        .buttonStyle(SidebarHeaderIconButtonStyle(isActive: isSidebarVisible, accent: themeAccent.color))
        .keyboardShortcut("s", modifiers: [.control, .command])
        .help(help)
        .accessibilityLabel(Text(help))
        .accessibilityIdentifier("SidebarToggleButton")
    }
}
