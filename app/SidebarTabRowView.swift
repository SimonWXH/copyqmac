import AppKit
import SwiftUI

// MARK: - Sidebar Tab Row Metrics

/// The row figures the sidebar design fixes. They live here, as the values the
/// view actually uses, so a layout test can hold the row to them instead of
/// matching literals.
enum SidebarTabRowMetrics {
    /// 16x16 pt slot every row's icon draws in, so names line up.
    static let iconSlot: CGFloat = 16
    /// 16 pt glyph inside that slot.
    static let symbolSize: CGFloat = 16
    /// 8 pt between the icon slot and the name.
    static let iconNameGap: CGFloat = DesignTokens.Spacing.medium
    /// 13 pt name.
    static let nameSize: CGFloat = 13
    /// The name's ink: the rows state the design's label colour through
    /// `Color.primary` (`DesignTokens.Colors.label`), NOT through
    /// `Color(nsColor: .labelColor)`. The dynamic-color bridge lowered
    /// names that shipped early to a pale grey (`primary` composited over
    /// the card's glass gave `#AEB2B6`; `Color(nsColor: .labelColor)` read
    /// `#424B55` on the selection pill), so the colour tracked the layer
    /// instead of the design. `Color.primary` resolves the label against
    /// the hosting appearance every render and composites to the design's
    /// fixed ink on both the card and the pill; a name never reads grey
    /// on one layer and black on the other.
    ///
    /// Verified on the installed app: read off the shipped window's render,
    /// a tab's name came out `#AEB2B6` on the card's glass and `#424B55`
    /// on the selection pill under this bridge, while `Color.primary` (the
    /// design's ".label") reads the same ink on both. The four
    /// pre-existing rows that shipped with the bridge still read pale
    /// grey after the previous fix left the bridge standing, which is
    /// the bug this statement corrects: naming the ink through .primary
    /// makes every row, old and new, read the design's black.
    static let nameColor = DesignTokens.Colors.label
    /// The count's ink: the design's secondary label colour, stated through
    /// SwiftUI's secondary so old and new rows read identically.
    static let countColor = DesignTokens.Colors.secondaryLabel
    /// -0.008 em of tracking on the name: -0.104 pt at 13 pt.
    static let nameKerning: CGFloat = -0.008 * nameSize
    /// 11 pt monospaced-digit count.
    static let countSize: CGFloat = 11
    /// The count reserves 16 pt even when it shows one digit.
    static let countMinimumSlot: CGFloat = 16
    /// 10 pt at the leading and trailing edges.
    static let horizontalPadding: CGFloat = 10
    /// 32 pt band: the design's `--cqm-sidebar-row-band-height`, which the
    /// selection fill, the hover fill and the drop outline all fill whole.
    static let pillHeight: CGFloat = 32
    /// 2 pt of air between two neighbouring bands, as the design's list has.
    static let rowGap: CGFloat = DesignTokens.Spacing.xxSmall
    /// The band the list lays out for one row: the pill plus its share of the
    /// gap above and below, so two pills sit `rowGap` apart.
    static let rowBandHeight: CGFloat = pillHeight + rowGap
    /// 8 pt between the pill's edge and the card's edge, on both sides.
    static let cardInset: CGFloat = DesignTokens.ControlMetrics.sidebarCardInset
    /// 2 pt accent outline while an entry drop on this row is allowed.
    static let dropOutlineWidth: CGFloat = 2
    /// 2 pt accent ring drawn while the sidebar owns the keyboard. It sits on
    /// the pill's own edge, in the same 2 pt band the drop outline uses: the
    /// design's `.sidebar-row:focus-visible` states `outline: 2px` with
    /// `outline-offset: -2px`, and that offset is where the ring starts rather
    /// than an inner margin - CSS draws the outline outward from the offset
    /// path, so the ring covers the pill's outermost 2 pt.
    static let focusRingWidth: CGFloat = 2
    /// 8 pt: the one shape the selection pill, the hover fill and the drop
    /// outline share, so a state change never changes the silhouette.
    static let pillRadius: CGFloat = DesignTokens.Radius.panel
    /// The pill's shape, drawn by every state of the row.
    static var pillShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: pillRadius, style: .continuous)
    }
}

// MARK: - Sidebar Tab Row

struct SidebarTabRow: View {
    @ObservedObject var model: AppModel
    let tab: ClipboardTab
    @State private var isDropTarget = false
    @State private var isHovering = false
    /// The accent the row draws. Reading it from the environment is what makes
    /// a palette change repaint the row: the value changes, and SwiftUI
    /// invalidates every view that read it, without a selection change.
    @Environment(\.themeAccent) private var themeAccent
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var acceptsDrop: Bool { model.canMoveSelection(toTabID: tab.id) }
    private var count: Int { model.tabEntryCounts[tab.id] ?? 0 }
    private var isSelected: Bool { model.selectedTabID == tab.id }
    private var showsDropOutline: Bool { isDropTarget && acceptsDrop }
    /// The row carries the keyboard ring while its list owns the keyboard, the
    /// app's `.sidebar` focus signal, which the list sets from its own focus
    /// state and from a row click. Reading that one signal is what keeps the
    /// list from having a second focus authority to keep in step.
    private var showsFocusRing: Bool { isSelected && model.keyboardFocus == .sidebar }

    var body: some View {
        let lang = model.preferences.language
        HStack(spacing: SidebarTabRowMetrics.iconNameGap) {
            Image(systemName: tab.resolvedIconName)
                .font(.system(size: SidebarTabRowMetrics.symbolSize))
                .foregroundStyle(Self.iconColor(isSelected: isSelected, accent: themeAccent.color))
                .frame(width: SidebarTabRowMetrics.iconSlot, height: SidebarTabRowMetrics.iconSlot)

            Text(tab.name)
                .font(.system(
                    size: SidebarTabRowMetrics.nameSize,
                    weight: isSelected ? .semibold : .regular
                ))
                .lineLimit(1)
                .kerning(SidebarTabRowMetrics.nameKerning)
                .truncationMode(.tail)
                .foregroundStyle(SidebarTabRowMetrics.nameColor)
                // The name is the row's elastic element: it takes the width the
                // row offers and truncates with a trailing ellipsis when the
                // name cannot fit, so the count stays pinned to the trailing
                // edge instead of moving with the name.
                .layoutPriority(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(tab.name)

            Text("\(count)")
                .font(.system(
                    size: SidebarTabRowMetrics.countSize,
                    weight: isSelected ? .semibold : (count == 0 ? .regular : .medium)
                ).monospacedDigit())
                .foregroundStyle(isSelected ? SidebarTabRowMetrics.nameColor : SidebarTabRowMetrics.countColor)
                .fixedSize()
                .frame(minWidth: SidebarTabRowMetrics.countMinimumSlot, alignment: .trailing)
        }
        .padding(.horizontal, SidebarTabRowMetrics.horizontalPadding)
        // The pill fills the design's 32 pt band; the list's row insets are
        // what leave the 2 pt of air between two neighbouring pills.
        .frame(height: SidebarTabRowMetrics.pillHeight)
        .background(rowBackground.clipShape(SidebarTabRowMetrics.pillShape))
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .animation(DesignTokens.Motion.hover(reduceMotion: reduceMotion), value: isHovering)
        .overlay(
            SidebarTabRowMetrics.pillShape
                .strokeBorder(
                    showsDropOutline ? themeAccent.color : Color.clear,
                    lineWidth: SidebarTabRowMetrics.dropOutlineWidth
                )
                .allowsHitTesting(false)
        )
        .overlay(
            SidebarTabRowMetrics.pillShape
                .strokeBorder(
                    showsFocusRing ? themeAccent.color : Color.clear,
                    lineWidth: SidebarTabRowMetrics.focusRingWidth
                )
                .allowsHitTesting(false)
        )
        .background(SidebarSelectionHighlightSuppressor())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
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

    @ViewBuilder
    private var rowBackground: some View {
        let isDark = colorScheme == .dark
        let palette = ThemePalettes.palette(for: themeAccent.paletteID)
        if isSelected {
            let stops = DesignTokens.Colors.sidebarSelectionStops(
                for: themeAccent.paletteID,
                accent: NSColor(themeAccent.color),
                isDark: isDark
            )
            LinearGradient(
                colors: [Color(nsColor: stops.start), Color(nsColor: stops.end)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else if isHovering {
            let midColor: NSColor = palette.map { $0.listGradientStops(isDark: isDark).mid.nsColor } ?? NSColor(themeAccent.color)
            let hoverBase = DesignTokens.Colors.hoverNSColor
            let mixed: NSColor = isDark
                ? DesignTokens.Colors.colorMix(midColor, fraction: 0.12, over: hoverBase)
                : DesignTokens.Colors.colorMix(midColor, fraction: 0.09, over: DesignTokens.Colors.colorMix(.white, fraction: 0.24, over: hoverBase))
            Color(nsColor: mixed)
        } else {
            Color.clear
        }
    }

    /// The icon's foreground: the accent at rest and the system's emphasized
    /// label colour while the row is selected, so the glyph stays legible on
    /// the selection fill.
    static func iconColor(isSelected: Bool, accent: Color) -> Color {
        isSelected ? SidebarTabRowMetrics.nameColor : accent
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
