import AppKit
import SwiftUI

// MARK: - Sidebar Tab Row Metrics

/// The row figures the sidebar design fixes. They live here, as the values the
/// view actually uses, so a layout test can hold the row to them instead of
/// matching literals.
enum SidebarTabRowMetrics {
    /// 16x16 pt slot every row's icon draws in, so names line up.
    static let iconSlot: CGFloat = 16
    /// 12 pt symbol inside that slot.
    static let symbolSize: CGFloat = 12
    /// 8 pt between the icon slot and the name.
    static let iconNameGap: CGFloat = DesignTokens.Spacing.medium
    /// 13 pt name.
    static let nameSize: CGFloat = 13
    /// 11 pt monospaced-digit count.
    static let countSize: CGFloat = 11
    /// 4 pt above and below the row content.
    static let verticalPadding: CGFloat = DesignTokens.Spacing.xSmall
    /// 10 pt at the leading and trailing edges.
    static let horizontalPadding: CGFloat = DesignTokens.Spacing.card
    /// 2 pt accent outline while an entry drop on this row is allowed.
    static let dropOutlineWidth: CGFloat = 2
    /// 6 pt corner radius on that outline.
    static let dropOutlineRadius: CGFloat = DesignTokens.Radius.media
}

// MARK: - Sidebar Tab Row

struct SidebarTabRow: View {
    @ObservedObject var model: AppModel
    let tab: ClipboardTab
    @State private var isDropTarget = false
    /// The accent the row draws. Reading it from the environment is what makes
    /// a palette change repaint the row: the value changes, and SwiftUI
    /// invalidates every view that read it, without a selection change.
    @Environment(\.themeAccent) private var themeAccent

    private var acceptsDrop: Bool { model.canMoveSelection(toTabID: tab.id) }
    private var count: Int { model.tabEntryCounts[tab.id] ?? 0 }
    private var isSelected: Bool { model.selectedTabID == tab.id }
    private var showsDropOutline: Bool { isDropTarget && acceptsDrop }

    var body: some View {
        let lang = model.preferences.language
        HStack(spacing: SidebarTabRowMetrics.iconNameGap) {
            Image(systemName: tab.resolvedIconName)
                .font(.system(size: SidebarTabRowMetrics.symbolSize))
                .foregroundStyle(Self.iconColor(isSelected: isSelected, accent: themeAccent.color))
                .frame(width: SidebarTabRowMetrics.iconSlot, height: SidebarTabRowMetrics.iconSlot)

            Text(tab.name)
                .font(.system(size: SidebarTabRowMetrics.nameSize))
                .lineLimit(1)
                .truncationMode(.tail)
                // The name is the row's elastic element: it takes the width the
                // row offers and truncates with a trailing ellipsis when the
                // name cannot fit, so the count stays pinned to the trailing
                // edge instead of moving with the name.
                .layoutPriority(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(tab.name)

            Text("\(count)")
                .font(.system(size: SidebarTabRowMetrics.countSize).monospacedDigit())
                .foregroundStyle(.secondary)
                // The count keeps its measured width, so a two-digit count
                // never squeezes it into an ellipsis.
                .fixedSize()
        }
        .padding(.vertical, SidebarTabRowMetrics.verticalPadding)
        .padding(.horizontal, SidebarTabRowMetrics.horizontalPadding)
        .contentShape(Rectangle())
        .overlay(
            RoundedRectangle(
                cornerRadius: SidebarTabRowMetrics.dropOutlineRadius,
                style: .continuous
            )
            .strokeBorder(
                showsDropOutline ? themeAccent.color : Color.clear,
                lineWidth: SidebarTabRowMetrics.dropOutlineWidth
            )
            .allowsHitTesting(false)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Self.accessibilityLabel(for: tab, count: count, language: lang)))
        .onTapGesture {
            model.selectTab(tab.id)
            model.setSidebarFocused(true)
        }
        .onDrop(of: [EntryDrag.contentType], isTargeted: $isDropTarget) { _ in
            guard acceptsDrop else { return false }
            Task { @MainActor in
                model.moveSelection(toTabID: tab.id)
            }
            return true
        }
        .contextMenu {
            let titles = TabContextMenu.titles(language: lang)
            Button(titles.rename) {
                model.pendingRenameTabID = tab.id
            }
            Button(titles.moveBackward) {
                model.moveTab(tab, delta: -1)
            }
            Button(titles.moveForward) {
                model.moveTab(tab, delta: 1)
            }
            Divider()
            // A tab may replace the capture arrow with an icon of its own, so
            // the checked menu item is what still says "this is the capture
            // tab" without relying on colour or on the icon.
            Toggle(isOn: Binding(
                get: { tab.isDefault },
                set: { _ in model.setCaptureTab(tab) }
            )) {
                Text(titles.useAsCaptureTab)
            }
            .disabled(tab.isDefault)
            Divider()
            Button(titles.compareSyncFolder) {
                model.requestResyncTab(tab.id)
            }
            .disabled((tab.syncFolder ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button(titles.writeBackToSyncFolder) {
                model.requestWriteBackTab(tab.id)
            }
            .disabled((tab.syncFolder ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Divider()
            Button(titles.removeTab, role: .destructive) {
                model.removeTab(tab)
            }
            .disabled(model.tabs.count <= 1)
        }
    }

    /// The icon's foreground: the accent at rest and the system's emphasized
    /// label colour while the row is selected, so the glyph stays legible on
    /// the selection fill.
    static func iconColor(isSelected: Bool, accent: Color) -> Color {
        isSelected ? DesignTokens.Colors.label : accent
    }

    /// What VoiceOver reads for the row: the tab name and entry count, plus the
    /// capture state that a colour or the tab's own icon may not convey.
    static func accessibilityLabel(for tab: ClipboardTab, count: Int, language: AppLanguage) -> String {
        let countText = Localization.itemCount(count, language: language)
        guard tab.isDefault else {
            return Localization.format(.tabRowAccessibilityLabel, language: language, tab.name, countText)
        }
        return Localization.format(.tabRowCaptureAccessibilityLabel, language: language, tab.name, countText)
    }
}
