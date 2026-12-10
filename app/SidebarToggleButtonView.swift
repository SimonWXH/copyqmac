import AppKit
import SwiftUI

// MARK: - Sidebar Toggle Button

struct SidebarToggleButton: View {
    @Binding var columnVisibility: NavigationSplitViewVisibility
    let language: AppLanguage

    @Environment(\.themeAccent) private var themeAccent

    var isSidebarVisible: Bool {
        columnVisibility != .detailOnly
    }

    /// Foreground style for the toggle icon. While the sidebar is shown the
    /// button is pressed: accent icon over the hover fill, the same pressed
    /// treatment the inspector toggle uses. Collapsed, it is a plain label.
    static func iconForegroundColor(isSidebarVisible: Bool, accent: Color) -> Color {
        isSidebarVisible ? accent : DesignTokens.Colors.label
    }

    /// Background color for the toggle icon, pressed only while the sidebar
    /// is shown.
    static func iconBackgroundColor(isSidebarVisible: Bool) -> Color {
        isSidebarVisible ? DesignTokens.Colors.hover : Color.clear
    }

    func toggle() {
        columnVisibility = isSidebarVisible ? .detailOnly : .all
    }

    var body: some View {
        Button {
            if NSApp?.currentEvent?.type == .keyDown {
                toggle()
            } else {
                withAnimation(.easeInOut(duration: 0.2)) {
                    toggle()
                }
            }
        } label: {
            Image(systemName: "sidebar.leading")
                .font(.system(size: 15))
                .foregroundStyle(Self.iconForegroundColor(isSidebarVisible: isSidebarVisible, accent: themeAccent.color))
                .frame(
                    width: DesignTokens.ControlMetrics.toolbarControlSize,
                    height: DesignTokens.ControlMetrics.toolbarControlSize
                )
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous)
                        .fill(Self.iconBackgroundColor(isSidebarVisible: isSidebarVisible))
                )
        }
        .buttonStyle(.hover)
        .keyboardShortcut("s", modifiers: [.control, .command])
        .help(Localization.string(.sidebarToggleHelp, language: language))
        .accessibilityLabel(Text(Localization.string(.sidebarToggleHelp, language: language)))
        .accessibilityIdentifier("SidebarToggleButton")
    }
}
