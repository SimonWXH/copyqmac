import AppKit
import SwiftUI

// MARK: - Sidebar Toggle Button

struct SidebarToggleButton: View {
    @Binding var columnVisibility: NavigationSplitViewVisibility
    let language: AppLanguage

    var isSidebarVisible: Bool {
        columnVisibility != .detailOnly
    }

    /// Foreground style for the toggle icon in any sidebar visibility state.
    static let iconForegroundColor = DesignTokens.Colors.label
    /// Background color for the toggle icon in any sidebar visibility state.
    static let iconBackgroundColor = Color.clear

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
                .foregroundStyle(Self.iconForegroundColor)
                .frame(
                    width: DesignTokens.ControlMetrics.toolbarControlSize,
                    height: DesignTokens.ControlMetrics.toolbarControlSize
                )
                .background(Self.iconBackgroundColor)
        }
        .buttonStyle(.hover)
        .keyboardShortcut("s", modifiers: [.control, .command])
        .help(Localization.string(.sidebarToggleHelp, language: language))
        .accessibilityLabel(Text(Localization.string(.sidebarToggleHelp, language: language)))
        .accessibilityIdentifier("SidebarToggleButton")
    }
}
