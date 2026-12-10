import AppKit
import SwiftUI

// MARK: - Layout B (Floating Sidebar + Main Toolbar + List + Inspector)

/// The search scope chevron's colour: tertiary label at rest, and the theme
/// accent only while the scope spans every tab.
enum SearchScopeChevronColor {
    static func color(isAllTabs: Bool, accent: Color) -> Color {
        isAllTabs ? accent : DesignTokens.Colors.tertiaryLabel
    }
}

/// The scope control's visible contents, deliberately drawn outside any
/// `Menu`: a borderless `Menu` reorders its label at runtime and puts the
/// chevron first, so this view is the only place the order is stated.
struct SearchScopeLabel: View {
    let text: String
    let textColor: Color
    let chevronColor: Color

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xxSmall) {
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(textColor)
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(chevronColor)
        }
        .padding(.horizontal, DesignTokens.Spacing.medium)
        .frame(height: DesignTokens.ControlMetrics.minHitTarget)
        .background(Capsule().fill(DesignTokens.Colors.label.opacity(0.06)))
        .clipShape(Capsule())
    }
}

struct LayoutBView: View {
    @ObservedObject var model: AppModel
    @FocusState.Binding var searchFocused: Bool
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.themeAccent) private var themeAccent

    @State private var columnVisibility = NavigationSplitViewVisibility.all
    @State private var isInspectorVisible = true
    @State private var noteFocused = false
    @State private var dragRatio: Double?
    @State private var sidebarWidth: CGFloat?
    @State private var inspectorWidth: CGFloat?
    @State private var inspectorDragBase: CGFloat?
    @State private var inspectorDebouncer = ColumnWidthDebouncer<InspectorColumnLayout>()
    @State private var scopeMenuTarget: SearchScopeMenuTarget?
    /// The window's titlebar strip above the content layout area. The sidebar
    /// card floats below it so the traffic lights stay on the window, not in
    /// the card's header.
    @State private var windowTopStrip: CGFloat = 0

    private var isSidebarVisible: Bool {
        columnVisibility != .detailOnly
    }

    private var resolvedSidebarWidth: CGFloat {
        CGFloat(SidebarLayout.clampWidth(Double(sidebarWidth ?? CGFloat(model.preferences.sidebarWidth))))
    }

    private var selectedEntry: ClipboardEntry? {
        guard let id = model.selection.selectedEntryID else { return nil }
        return model.entries.first { $0.id == id }
    }

    var body: some View {
        let lang = model.preferences.language
        GeometryReader { geo in
            let containerWidth = max(0, geo.size.width - sidebarOccupiedWidth)
            let clampedInspector = CGFloat(
                InspectorColumnLayout.clampWidth(
                    Double(inspectorWidth ?? CGFloat(model.preferences.inspectorColumnWidth)),
                    containerWidth: containerWidth
                )
            )

            HStack(spacing: 0) {
                if isSidebarVisible {
                    floatingSidebar(language: lang)
                        .frame(width: resolvedSidebarWidth)
                        .padding(.leading, Self.sidebarCardInset)
                        .padding(.top, windowTopStrip + Self.sidebarCardInset)
                        .padding(.bottom, Self.sidebarCardInset)
                }

                detailColumn(language: lang)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if isInspectorVisible {
                    InspectorResizeHandle(
                        width: $inspectorWidth,
                        dragBase: $inspectorDragBase,
                        renderedWidth: clampedInspector,
                        storedWidth: model.preferences.inspectorColumnWidth,
                        isVisible: isInspectorVisible,
                        containerWidth: containerWidth,
                        language: lang,
                        debouncer: inspectorDebouncer
                    ) { committed in
                        model.updatePreferences { $0.inspectorColumnWidth = committed }
                    }
                    .zIndex(5)

                    inspectorContent(language: lang)
                        .frame(width: clampedInspector)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WindowTopStripReader(topStrip: $windowTopStrip))
        .ignoresSafeArea(edges: .top)
        .onReceive(NotificationCenter.default.publisher(for: .copyQmacToggleSidebar)) { _ in
            toggleSidebar(animated: NSApp?.currentEvent?.type != .keyDown)
        }
        .onReceive(NotificationCenter.default.publisher(for: .copyQmacToggleInspector)) { _ in
            toggleInspector(animated: NSApp?.currentEvent?.type != .keyDown)
        }
        .onChange(of: model.focusNoteToken) { _, _ in noteFocused = true }
        .onChange(of: model.noteBlurToken) { _, _ in noteFocused = false }
    }

    /// The width the sidebar card and its trailing handle take out of the
    /// window, so the inspector's clamp measures the container it shares with
    /// the item list rather than the whole window.
    private var sidebarOccupiedWidth: CGFloat {
        guard isSidebarVisible else { return 0 }
        return resolvedSidebarWidth + Self.sidebarCardInset
    }

    /// The card's margin from the window edge. One token keeps the leading,
    /// top and bottom gaps equal; the top gap is measured from the window's
    /// content layout area so the card also clears the traffic lights.
    private static let sidebarCardInset = DesignTokens.Spacing.large

    // MARK: - Floating Sidebar Card

    @ViewBuilder
    private func floatingSidebar(language: AppLanguage) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
        VStack(spacing: 0) {
            // Top row: only the two 28x28 controls. The traffic lights live
            // in the window strip above this card, not inside its header.
            HStack(spacing: DesignTokens.Spacing.xSmall) {
                Button {
                    model.addTab(named: "Tab \(model.tabs.count + 1)")
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15))
                        .foregroundStyle(DesignTokens.Colors.label)
                        .frame(
                            width: DesignTokens.ControlMetrics.toolbarControlSize,
                            height: DesignTokens.ControlMetrics.toolbarControlSize
                        )
                }
                .buttonStyle(.hover)
                .help(Localization.string(.tabBarNewTabHelp, language: language))
                .accessibilityLabel(Text(Localization.string(.tabBarNewTabHelp, language: language)))

                SidebarToggleButton(columnVisibility: $columnVisibility, language: language)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, DesignTokens.Spacing.card)
            .frame(height: DesignTokens.ControlMetrics.sidebarHeaderHeight)

            // Flat tab list with no group header.
            SidebarTabView(model: model)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Bottom area: no divider above it. Summon shortcut at left,
            // accessibility-permission indicator at right.
            sidebarFooter(language: language)
        }
        .background(.ultraThinMaterial)
        .background(sidebarCardGradient)
        .clipShape(cardShape)
        .overlay(
            cardShape
                .strokeBorder(sidebarBorderColor, lineWidth: DesignTokens.ControlMetrics.borderWidth)
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.55))
                .frame(height: DesignTokens.Spacing.hairline)
                .padding(.horizontal, DesignTokens.Radius.card)
        }
        .shadow(
            color: colorScheme == .dark ? Color.black.opacity(0.45) : Color.black.opacity(0.10),
            radius: 12,
            x: 0,
            y: 8
        )
        .overlay(SidebarCardFrameMarker())
    }

    @ViewBuilder
    private func sidebarFooter(language: AppLanguage) -> some View {
        let granted = model.accessibilityGranted
        let dotColor = granted ? Color.green : DesignTokens.Colors.notice
        let tooltipKey: CatalogKey = granted ? .accessibilityIndicatorGranted : .accessibilityIndicatorNotGranted
        let tooltip = Localization.string(tooltipKey, language: language)

        HStack(spacing: DesignTokens.Spacing.medium) {
            Text(Localization.hotKeyLabel(model.preferences.hotKeyDisplayLabel, language: language))
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .help(Localization.string(.sidebarGlobalHotKeyTooltip, language: language))

            Spacer(minLength: 0)

            Button {
                model.grantAccessibility()
            } label: {
                ZStack {
                    Circle()
                        .fill(dotColor.opacity(0.22))
                        .frame(width: 12, height: 12)
                    Circle()
                        .fill(dotColor)
                        .frame(width: 8, height: 8)
                }
                .frame(
                    width: DesignTokens.ControlMetrics.minHitTarget,
                    height: DesignTokens.ControlMetrics.minHitTarget
                )
            }
            .buttonStyle(.hover)
            .help(tooltip)
            .accessibilityLabel(Text(tooltip))
            .accessibilityIdentifier("AccessibilityIndicatorButton")
        }
        .padding(.vertical, DesignTokens.Spacing.medium)
        .padding(.horizontal, DesignTokens.Spacing.card)
    }

    private var sidebarCardGradient: LinearGradient {
        let isDark = colorScheme == .dark
        let windowBg = DesignTokens.Colors.resolvedWindowBackgroundNSColor(
            appearance: NSAppearance(named: isDark ? .darkAqua : .aqua) ?? NSAppearance()
        )
        let labelColor = DesignTokens.Colors.resolvedLabelNSColor(
            appearance: NSAppearance(named: isDark ? .darkAqua : .aqua) ?? NSAppearance()
        )
        let palette = ThemePalettes.palette(for: themeAccent.paletteID)
        if let palette {
            let stops = palette.listGradientStops(isDark: isDark)
            if isDark {
                let base1 = DesignTokens.Colors.colorMix(labelColor, fraction: 0.06, over: windowBg, backgroundOpacity: 0.62)
                let base2 = DesignTokens.Colors.colorMix(labelColor, fraction: 0.05, over: windowBg, backgroundOpacity: 0.58)
                let c1 = DesignTokens.Colors.colorMix(stops.start.nsColor, fraction: 0.14, over: base1)
                let c2 = DesignTokens.Colors.colorMix(stops.end.nsColor, fraction: 0.10, over: base2)
                return LinearGradient(colors: [Color(nsColor: c1), Color(nsColor: c2)], startPoint: .top, endPoint: .bottom)
            } else {
                let c1 = DesignTokens.Colors.colorMix(stops.start.nsColor, fraction: 0.065, over: windowBg, backgroundOpacity: 0.68)
                let c2 = DesignTokens.Colors.colorMix(stops.mid.nsColor, fraction: 0.06, over: windowBg, backgroundOpacity: 0.64)
                let c3 = DesignTokens.Colors.colorMix(stops.end.nsColor, fraction: 0.10, over: windowBg, backgroundOpacity: 0.64)
                return LinearGradient(colors: [Color(nsColor: c1), Color(nsColor: c2), Color(nsColor: c3)], startPoint: .top, endPoint: .bottom)
            }
        } else {
            let accent = NSColor(themeAccent.color)
            if isDark {
                let base1 = DesignTokens.Colors.colorMix(labelColor, fraction: 0.06, over: windowBg, backgroundOpacity: 0.62)
                let base2 = DesignTokens.Colors.colorMix(labelColor, fraction: 0.05, over: windowBg, backgroundOpacity: 0.58)
                let c1 = DesignTokens.Colors.colorMix(accent, fraction: 0.14, over: base1)
                let c2 = DesignTokens.Colors.colorMix(accent, fraction: 0.10, over: base2)
                return LinearGradient(colors: [Color(nsColor: c1), Color(nsColor: c2)], startPoint: .top, endPoint: .bottom)
            } else {
                let c1 = DesignTokens.Colors.colorMix(accent, fraction: 0.05, over: windowBg, backgroundOpacity: 0.70)
                let c2 = DesignTokens.Colors.colorMix(accent, fraction: 0.04, over: windowBg, backgroundOpacity: 0.66)
                return LinearGradient(colors: [Color(nsColor: c1), Color(nsColor: c2)], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    private var sidebarBorderColor: Color {
        let isDark = colorScheme == .dark
        let mid: NSColor = ThemePalettes.palette(for: themeAccent.paletteID)?
            .listGradientStops(isDark: isDark).mid.nsColor ?? NSColor(themeAccent.color)
        if isDark {
            let base = NSColor.white.withAlphaComponent(0.15)
            return Color(nsColor: DesignTokens.Colors.colorMix(mid, fraction: 0.20, over: base))
        } else {
            let label10 = NSColor.labelColor.withAlphaComponent(0.10)
            let base = DesignTokens.Colors.colorMix(.white, fraction: 0.45, over: label10)
            return Color(nsColor: DesignTokens.Colors.colorMix(mid, fraction: 0.14, over: base))
        }
    }

    // MARK: - Detail Column

    @ViewBuilder
    private func detailColumn(language: AppLanguage) -> some View {
        VStack(spacing: 0) {
            mainToolbar(language: language)

            ItemListView(
                model: model,
                maxTextLines: model.preferences.itemListMaxLines,
                onDismiss: onDismiss
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                listFeedbackStrip(language: language)
            }
        }
    }

    // MARK: - Main Toolbar

    @ViewBuilder
    private func mainToolbar(language: AppLanguage) -> some View {
        HStack(spacing: DesignTokens.Spacing.medium) {
            // Leading group: traffic lights space + reopen button when sidebar is collapsed,
            // followed by the two-line title block.
            HStack(spacing: DesignTokens.Spacing.medium) {
                if !isSidebarVisible {
                    Color.clear
                        .frame(width: 64, height: 1)
                    SidebarToggleButton(columnVisibility: $columnVisibility, language: language)
                }

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.hairline) {
                    Text(model.selectedTab?.name ?? "CopyQmac")
                        .font(DesignTokens.Typography.title3)
                        .foregroundStyle(DesignTokens.Colors.label)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(Localization.itemCount(model.entries.count, language: language))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .layoutPriority(1)
            }

            Spacer(minLength: DesignTokens.Spacing.medium)

            // Trailing actions: the filter capsule (which carries the search
            // scope control inside it, as the prototype does) and the
            // inspector toggle.
            HStack(spacing: DesignTokens.Spacing.small) {
                capsuleSearchField(language: language)

                Button {
                    toggleInspector(animated: NSApp?.currentEvent?.type != .keyDown)
                } label: {
                    Image(systemName: "sidebar.trailing")
                        .font(.system(size: 15))
                        .foregroundStyle(isInspectorVisible ? themeAccent.color : DesignTokens.Colors.label)
                        .frame(
                            width: DesignTokens.ControlMetrics.toolbarControlSize,
                            height: DesignTokens.ControlMetrics.toolbarControlSize
                        )
                        .background(
                            RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous)
                                .fill(isInspectorVisible ? DesignTokens.Colors.hover : Color.clear)
                        )
                }
                .buttonStyle(.hover)
                .keyboardShortcut("i", modifiers: [.command, .option])
                .help(Localization.string(.inspectorToggleHelp, language: language))
                .accessibilityLabel(Text(Localization.string(.inspectorToggleHelp, language: language)))
                .accessibilityIdentifier("InspectorToggleButton")
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.large)
        .frame(height: 48)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Divider().opacity(DesignTokens.Surface.dividerOpacity)
        }
    }

    @ViewBuilder
    private func capsuleSearchField(language: AppLanguage) -> some View {
        HStack(spacing: DesignTokens.Spacing.xSmall) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(
                Localization.string(.filterItemsPlaceholder, language: language),
                text: $model.searchText
            )
            .textFieldStyle(.plain)
            .font(DesignTokens.Typography.body)
            .focused($searchFocused)
            .frame(minWidth: 60)

            if !model.searchText.isEmpty {
                Button {
                    model.searchText = ""
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(DesignTokens.Colors.windowBackground)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(Color.secondary.opacity(0.6)))
                }
                .buttonStyle(.plain)
                .help(Localization.string(.searchClearHelp, language: language))
                .accessibilityLabel(Text(Localization.string(.searchClearHelp, language: language)))
            }

            searchScopeMenu(language: language)

        }
        .padding(.leading, DesignTokens.Spacing.card)
        .padding(.trailing, DesignTokens.Spacing.xSmall)
        .frame(
            minWidth: 176,
            idealWidth: 228,
            maxWidth: 240,
            minHeight: DesignTokens.ControlMetrics.toolbarControlSize,
            maxHeight: DesignTokens.ControlMetrics.toolbarControlSize
        )
        .background(
            Capsule()
                .fill(DesignTokens.Surface.cardBackground.opacity(0.78))
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    searchFocused ? themeAccent.color : DesignTokens.Surface.separator,
                    lineWidth: searchFocused ? 1.5 : DesignTokens.ControlMetrics.borderWidth
                )
        )
    }

    /// The search scope as a plain Button that pops an NSMenu. Using a Menu
    /// with `.menuStyle(.borderlessButton)` reorders the label's contents at
    /// runtime, so the chevron ends up on the left even though the source
    /// reads Text-then-Image. A plain Button keeps our HStack order intact.
    @ViewBuilder
    private func searchScopeMenu(language: AppLanguage) -> some View {
        let isAllTabs = model.preferences.searchAllTabs
        let scopeLabel = Localization.string(isAllTabs ? .scopeAllTabsShort : .scopeCurrentTabShort, language: language)
        let chevronColor = SearchScopeChevronColor.color(isAllTabs: isAllTabs, accent: themeAccent.color)
        let textColor = isAllTabs ? themeAccent.textColor : .secondary

        Button {
            presentSearchScopeMenu(language: language, isAllTabs: isAllTabs)
        } label: {
            SearchScopeLabel(text: scopeLabel, textColor: textColor, chevronColor: chevronColor)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(Localization.string(.scopePickerLabel, language: language))
        .accessibilityIdentifier("SearchScopeButton")
        .background(ScopeMenuAnchor().allowsHitTesting(false))
    }

    /// The view that places the scope menu under the button: an AppKit anchor,
    /// because a SwiftUI Button's action has no handle on its own NSView.
    private struct ScopeMenuAnchor: NSViewRepresentable {
        func makeNSView(context: Context) -> AnchorView { AnchorView() }
        func updateNSView(_ nsView: AnchorView, context: Context) {}

        final class AnchorView: NSView {}
    }

    private func presentSearchScopeMenu(language: AppLanguage, isAllTabs: Bool) {
        let menu = NSMenu()
        let target = searchScopeMenuTarget
        target.onCurrent = { model.setSearchAllTabs(false) }
        target.onAll = { model.setSearchAllTabs(true) }
        let current = NSMenuItem(
            title: Localization.string(.scopeCurrentTab, language: language),
            action: #selector(SearchScopeMenuTarget.chooseCurrent),
            keyEquivalent: ""
        )
        current.target = target
        if !isAllTabs { current.state = .on }
        menu.addItem(current)
        let all = NSMenuItem(
            title: Localization.string(.scopeAllTabs, language: language),
            action: #selector(SearchScopeMenuTarget.chooseAll),
            keyEquivalent: ""
        )
        all.target = target
        if isAllTabs { all.state = .on }
        menu.addItem(all)

        guard let anchor = findScopeMenuAnchorView() else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height), in: anchor)
    }

    private func findScopeMenuAnchorView() -> NSView? {
        func walk(_ view: NSView) -> NSView? {
            if view is ScopeMenuAnchor.AnchorView { return view }
            for sub in view.subviews {
                if let found = walk(sub) { return found }
            }
            return nil
        }
        for window in NSApp.windows {
            guard let content = window.contentView else { continue }
            if let found = walk(content) { return found }
        }
        return nil
    }

    private final class SearchScopeMenuTarget: NSObject {
        var onCurrent: () -> Void = {}
        var onAll: () -> Void = {}
        @objc func chooseCurrent() { onCurrent() }
        @objc func chooseAll() { onAll() }
    }

    /// One menu target for the view's lifetime: the NSMenu items hold it
    /// weakly enough that a fresh instance per click would not survive the
    /// popup's own event loop.
    private var searchScopeMenuTarget: SearchScopeMenuTarget {
        if let existing = scopeMenuTarget { return existing }
        let created = SearchScopeMenuTarget()
        scopeMenuTarget = created
        return created
    }

    // MARK: - List Feedback

    /// The list column's floating notice strip: the backup export's progress
    /// while it runs, or the last failure until the user dismisses it. A
    /// failure wins over an export, so a progress line can never hide why
    /// something failed.
    @ViewBuilder
    private func listFeedbackStrip(language: AppLanguage) -> some View {
        if model.showsFailureStatusItem, let failure = model.failureNotice {
            HStack(spacing: DesignTokens.Spacing.xSmall) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.destructive)

                Text(failure)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Button {
                    model.dismissFailureNotice()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(Localization.format(.statusBarDismissTooltip, language: language, failure))
                .accessibilityLabel(Text(Localization.string(.bannerDismiss, language: language)))
            }
            .padding(.horizontal, DesignTokens.Spacing.card)
            .padding(.vertical, DesignTokens.Spacing.xSmall)
            .background(feedbackStripBackground)
            .padding(DesignTokens.Spacing.medium)
        } else if let exportStatus = model.exportStatus {
            Text(exportStatus)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(exportStatus)
                .padding(.horizontal, DesignTokens.Spacing.card)
                .padding(.vertical, DesignTokens.Spacing.xSmall)
                .background(feedbackStripBackground)
                .padding(DesignTokens.Spacing.medium)
                .allowsHitTesting(false)
        }
    }

    private var feedbackStripBackground: some View {
        Capsule()
            .fill(.ultraThinMaterial)
            .overlay(
                Capsule()
                    .strokeBorder(DesignTokens.Surface.separator, lineWidth: DesignTokens.ControlMetrics.borderWidth)
            )
            .shadow(color: Color.black.opacity(0.12), radius: 8, x: 0, y: 4)
    }

    // MARK: - Toggles

    private func toggleSidebar(animated: Bool) {
        let nextVisibility: NavigationSplitViewVisibility = (columnVisibility == .detailOnly) ? .all : .detailOnly
        if animated {
            withAnimation(.easeOut(duration: DesignTokens.Motion.panelToggleDuration)) {
                columnVisibility = nextVisibility
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                columnVisibility = nextVisibility
            }
        }
    }

    private func toggleInspector(animated: Bool) {
        if isInspectorVisible, model.isEditingNote {
            model.endNoteEditing()
        }
        if animated {
            withAnimation(.easeOut(duration: DesignTokens.Motion.panelToggleDuration)) {
                isInspectorVisible.toggle()
            }
        } else {
            isInspectorVisible.toggle()
        }
    }

    // MARK: - Inspector

    @ViewBuilder
    private func inspectorContent(language: AppLanguage) -> some View {
        VStack(spacing: 0) {
            InspectorMetadataBlock(
                entry: selectedEntry,
                model: model,
                language: language
            )

            if selectedEntry != nil {
                Divider().opacity(DesignTokens.Surface.dividerStrongOpacity)
            }

            GeometryReader { geo in
                let totalHeight = max(0, geo.size.height - 7)
                let ratio = dragRatio ?? model.preferences.inspectorSplitRatio
                let heights = InspectorSplitLayout.paneHeights(
                    availableHeight: totalHeight,
                    ratio: ratio
                )

                VStack(spacing: 0) {
                    InspectorPreviewPane(model: model, selectedEntry: selectedEntry)
                        .frame(height: heights.preview)
                        .clipped()

                    InspectorDividerRepresentable(
                        availableHeight: totalHeight,
                        currentRatio: InspectorSplitLayout.displayedRatio(
                            availableHeight: totalHeight,
                            ratio: ratio
                        ),
                        helpText: Localization.string(.inspectorSplitDividerHelp, language: language),
                        onRatioChange: { dragRatio = $0 },
                        onRatioCommit: { newRatio in
                            model.updatePreferences { $0.inspectorSplitRatio = newRatio }
                            dragRatio = nil
                        },
                        onReset: {
                            model.updatePreferences { $0.inspectorSplitRatio = InspectorSplitLayout.defaultRatio }
                            dragRatio = nil
                        }
                    )
                    .frame(height: 7)

                    InspectorNotePane(
                        model: model,
                        selectedEntry: selectedEntry,
                        noteFocused: $noteFocused
                    )
                    .frame(height: heights.note)
                }
            }
        }
        .background(.ultraThinMaterial)
        .background(inspectorBackgroundGradient)
    }

    private var inspectorBackgroundGradient: LinearGradient {
        let isDark = colorScheme == .dark
        let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua) ?? NSAppearance()
        let windowBg = DesignTokens.Colors.resolvedWindowBackgroundNSColor(appearance: appearance)
        if let palette = ThemePalettes.palette(for: themeAccent.paletteID) {
            let stops = palette.listGradientStops(isDark: isDark)
            if isDark {
                let c1 = DesignTokens.Colors.colorMix(stops.start.nsColor, fraction: 0.32, over: windowBg, backgroundOpacity: 0.54)
                let c2 = DesignTokens.Colors.colorMix(stops.mid.nsColor, fraction: 0.15, over: windowBg, backgroundOpacity: 0.50)
                let c3 = DesignTokens.Colors.colorMix(stops.end.nsColor, fraction: 0.09, over: windowBg, backgroundOpacity: 0.50)
                return LinearGradient(
                    stops: [
                        .init(color: Color(nsColor: c1), location: 0.0),
                        .init(color: Color(nsColor: c2), location: 0.55),
                        .init(color: Color(nsColor: c3), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                let c1 = DesignTokens.Colors.colorMix(stops.start.nsColor, fraction: 0.05, over: windowBg, backgroundOpacity: 0.64)
                let c2 = DesignTokens.Colors.colorMix(stops.mid.nsColor, fraction: 0.055, over: windowBg, backgroundOpacity: 0.60)
                let c3 = DesignTokens.Colors.colorMix(stops.end.nsColor, fraction: 0.10, over: windowBg, backgroundOpacity: 0.60)
                return LinearGradient(
                    stops: [
                        .init(color: Color(nsColor: c1), location: 0.0),
                        .init(color: Color(nsColor: c2), location: 0.5),
                        .init(color: Color(nsColor: c3), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        } else {
            let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            let accent = DesignTokens.Colors.resolvedAccentNSColor(
                for: .system,
                appearance: appearance,
                increaseContrast: increaseContrast
            )
            let endAccent = DesignTokens.Colors.systemSelectionAccentStops(for: accent).end
            if isDark {
                let c1 = DesignTokens.Colors.colorMix(accent, fraction: 0.10, over: windowBg, backgroundOpacity: 0.56)
                let c2 = DesignTokens.Colors.colorMix(endAccent, fraction: 0.07, over: windowBg, backgroundOpacity: 0.52)
                return LinearGradient(colors: [Color(nsColor: c1), Color(nsColor: c2)], startPoint: .top, endPoint: .bottom)
            } else {
                let c1 = DesignTokens.Colors.colorMix(accent, fraction: 0.04, over: windowBg, backgroundOpacity: 0.66)
                let c2 = DesignTokens.Colors.colorMix(endAccent, fraction: 0.035, over: windowBg, backgroundOpacity: 0.62)
                return LinearGradient(colors: [Color(nsColor: c1), Color(nsColor: c2)], startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

// MARK: - Window chrome measurement

/// Publishes the titlebar strip that sits above the full-size content view.
/// The sidebar card keeps its own token inset below that strip, so the traffic
/// lights stay on the window rather than inside the card's header.
struct WindowTopStripReader: NSViewRepresentable {
    @Binding var topStrip: CGFloat

    func makeNSView(context: Context) -> ReaderView {
        ReaderView(topStrip: $topStrip)
    }

    func updateNSView(_ nsView: ReaderView, context: Context) {
        nsView.topStrip = $topStrip
        nsView.publishStrip()
    }

    final class ReaderView: NSView {
        var topStrip: Binding<CGFloat>

        init(topStrip: Binding<CGFloat>) {
            self.topStrip = topStrip
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init(coder: NSCoder) { fatalError("init(coder:) is not available") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            publishStrip()
        }

        override func layout() {
            super.layout()
            publishStrip()
        }

        func publishStrip() {
            guard let window, let contentView = window.contentView else { return }
            let strip = max(0, contentView.bounds.height - window.contentLayoutRect.maxY)
            // Publishing from layout would re-enter the SwiftUI update; defer
            // it and only write when the measured strip actually moved.
            DispatchQueue.main.async { [weak self] in
                guard let self, abs(self.topStrip.wrappedValue - strip) > 0.5 else { return }
                self.topStrip.wrappedValue = strip
            }
        }
    }
}

/// A clear, non-interactive marker that gives a layout test the card's real
/// frame. It draws nothing and cannot steal a click.
struct SidebarCardFrameMarker: NSViewRepresentable {
    static let identifier = NSUserInterfaceItemIdentifier("FloatingSidebarCard")

    func makeNSView(context: Context) -> NSView {
        let view = MarkerNSView()
        view.identifier = Self.identifier
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class MarkerNSView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
