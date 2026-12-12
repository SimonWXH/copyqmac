import AppKit
import QuartzCore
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
    @State private var sidebarDragBase: CGFloat?
    @State private var inspectorWidth: CGFloat?
    @State private var inspectorDragBase: CGFloat?
    @State private var sidebarDebouncer = ColumnWidthDebouncer<SidebarLayout>()
    @State private var inspectorDebouncer = ColumnWidthDebouncer<InspectorColumnLayout>()
    @State private var scopeMenuTarget: SearchScopeMenuTarget?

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
                        .padding(.top, Self.sidebarCardInset)
                        .padding(.bottom, Self.sidebarCardInset)

                    // The 8 pt strip sits between the card and the detail
                    // column, so the card's trailing edge no longer touches
                    // the list column and the whole strip is the handle.
                    SidebarResizeHandle(
                        width: $sidebarWidth,
                        dragBase: $sidebarDragBase,
                        storedWidth: model.preferences.sidebarWidth,
                        isVisible: isSidebarVisible,
                        language: lang,
                        debouncer: sidebarDebouncer
                    ) { committed in
                        // Clearing the live width hands rendering back to
                        // the committed preference, so a later reset or
                        // repair cannot be shadowed by a stale drag.
                        model.updatePreferences { $0.sidebarWidth = committed }
                        sidebarWidth = nil
                    }
                    .frame(
                        width: SidebarResizeHandleMetrics.hitWidth,
                        height: max(0, geo.size.height - 2 * SidebarResizeHandleMetrics.verticalMargin)
                    )
                }

                VStack(spacing: 0) {
                    mainToolbar(language: lang)

                    HStack(spacing: 0) {
                        ItemListView(
                            model: model,
                            maxTextLines: model.preferences.itemListMaxLines,
                            onDismiss: onDismiss
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .bottom) {
                            listFeedbackStrip(language: lang)
                        }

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
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TrafficLightPositioner(showsSidebar: isSidebarVisible))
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

    /// The width the sidebar card, its leading inset and the resize strip
    /// take out of the window, so the inspector's clamp measures the container
    /// it shares with the item list rather than the whole window. The strip is
    /// the handle's own 8 pt hot zone, and the detail column begins after it.
    private var sidebarOccupiedWidth: CGFloat {
        guard isSidebarVisible else { return 0 }
        return resolvedSidebarWidth + Self.sidebarCardInset + SidebarResizeHandleMetrics.hitWidth
    }

    /// The card's margin from the window edge (top, leading and bottom). The
    /// 8pt top margin is what makes the 40pt header row's centre line fall
    /// 28pt below the window top, where `TrafficLightPositioner` puts the
    /// real traffic lights. There is no trailing margin of its own: the 8 pt
    /// resize strip follows the card before the detail column starts.
    private static let sidebarCardInset = DesignTokens.ControlMetrics.sidebarCardInset

    // MARK: - Floating Sidebar Card

    @ViewBuilder
    private func floatingSidebar(language: AppLanguage) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
        VStack(spacing: 0) {
            // Top row: only the two 28x28 controls. The traffic lights are
            // the window's own buttons, moved onto this row's centre line by
            // `TrafficLightPositioner`.
            HStack(spacing: DesignTokens.Spacing.xSmall) {
                SidebarNewTabButton(model: model, language: language)

                SidebarToggleButton(columnVisibility: $columnVisibility, language: language)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, DesignTokens.Spacing.large)
            .padding(.trailing, DesignTokens.Spacing.card)
            .frame(height: DesignTokens.ControlMetrics.sidebarHeaderHeight)

            // Flat tab list with no group header.
            SidebarTabView(model: model)
                .scrollContentBackground(.hidden)
                // Keeps the hosted table off the source-list style whose
                // built-in 10 pt top inset the design does not have; see
                // `SidebarListPlainStyle`.
                .overlay(alignment: .topLeading) {
                    SidebarListPlainStyle()
                        .frame(width: 0, height: 0)
                }
                .background(SidebarListPlainStyle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Bottom area: no divider above it. Summon shortcut at left,
            // accessibility-permission indicator at right.
            sidebarFooter(language: language)
        }
        .background(.ultraThinMaterial)
        .clipShape(cardShape)
        .background(
            SidebarCardSurface(
                paletteID: themeAccent.paletteID,
                accent: themeAccent.color,
                isDark: colorScheme == .dark
            )
        )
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
        .overlay(SidebarCardFrameMarker())
    }

    @ViewBuilder
    private func sidebarFooter(language: AppLanguage) -> some View {
        let granted = model.accessibilityGranted
        let dotColor = granted ? Color.green : DesignTokens.Colors.notice
        let tooltipKey: CatalogKey = granted ? .accessibilityIndicatorGranted : .accessibilityIndicatorNotGranted
        let tooltip = Localization.string(tooltipKey, language: language)

        HStack(spacing: DesignTokens.Spacing.medium) {
            SidebarFooterShortcutLabel(
                text: Localization.hotKeyLabel(model.preferences.hotKeyDisplayLabel, language: language),
                help: Localization.string(.sidebarGlobalHotKeyTooltip, language: language)
            )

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

    // MARK: - Main Toolbar

    @ViewBuilder
    private func mainToolbar(language: AppLanguage) -> some View {
        HStack(spacing: DesignTokens.Spacing.medium) {
            // Leading group: traffic lights space + reopen button when sidebar is collapsed,
            // followed by the two-line title block.
            // Both the real traffic lights and the Show Sidebar button sit on
            // one centre line: shared by the leading group in collapsed mode,
            // the collapsed lift raises the line 2 pt above the expanded
            // card's. The button carries the lift itself; the lights' half of
            // the lift is done by the positioner, which reads the same token.
            HStack(spacing: DesignTokens.Spacing.medium) {
                if !isSidebarVisible {
                    Color.clear
                        .frame(width: 64, height: 1)
                    SidebarToggleButton(columnVisibility: $columnVisibility, language: language)
                        .padding(.top, DesignTokens.ControlMetrics.collapsedHeaderLift * 3)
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
            .offset(y: isSidebarVisible ? 0 : -DesignTokens.ControlMetrics.collapsedHeaderLift)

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
        .frame(height: DesignTokens.ControlMetrics.toolbarHeight)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Divider().opacity(DesignTokens.Surface.dividerOpacity)
        }
        .overlay(LayoutFrameMarker(identifier: LayoutFrameMarker.mainToolbarIdentifier))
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
    ///
    /// The popup is positioned relative to the scope button's own frame: the
    /// menu's top edge lands 4 pt below the button's bottom edge and its
    /// trailing edge aligns with the button's trailing edge, the design's
    /// "right-aligned under the scope button". The anchor's frame is read
    /// at click time, so the popup lands under the search field rather than
    /// in the window's coordinate space.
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

    /// Where the scope menu lands, in the button's own coordinates: 4 pt below
    /// the button's bottom edge.
    private static let scopeMenuGap: CGFloat = 4

    /// The scope popup's origin relative to its anchor view: the menu's top
    /// edge sits `scopeMenuGap` below the anchor's bottom edge. In an
    /// unflipped view the menu pops up from the point at
    /// `(trailingEdge, bottomEdge - gap)` in the flipped hosting coordinates;
    /// the anchor converts it so the popup lands right under the scope
    /// button, trailing-aligned beneath the search field.
    static func scopeMenuOrigin(anchorBounds: CGRect, isFlipped: Bool) -> NSPoint {
        let top: CGFloat = isFlipped ? anchorBounds.maxY + scopeMenuGap : anchorBounds.minY - scopeMenuGap
        return NSPoint(x: anchorBounds.maxX, y: top)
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
        // The menu's top edge sits `scopeMenuGap` below the scope button's
        // bottom edge, trailing-aligned: `popUp(positioning:at:in:)` places
        // the menu's top-left corner at this point in the anchor's
        // coordinates. Computing it from the anchor's own frame keeps the
        // popup underneath the search field rather than at the window's
        // top-right, where it landed before this passed through flipped
        // coordinates.
        let point = LayoutBView.scopeMenuPopupPoint(
            anchorBounds: anchor.bounds,
            isFlipped: anchor.isFlipped
        )
        menu.popUp(positioning: nil, at: point, in: anchor)
    }

    /// Where the scope popup lands relative to its anchor view, in the
    /// anchor's own (possibly flipped) coordinates: the menu's top edge sits
    /// `scopeMenuGap` below the anchor's bottom edge, trailing-aligned.
    /// `NSMenu.popUp(positioning:at:in:)` positions the menu's top-left
    /// corner from this point.
    static func scopeMenuPopupPoint(anchorBounds: CGRect, isFlipped: Bool) -> NSPoint {
        scopeMenuOrigin(anchorBounds: anchorBounds, isFlipped: isFlipped)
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
            withAnimation(DesignTokens.Motion.panelToggle(reduceMotion: DesignTokens.Motion.reduceMotionRequested)) {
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
            withAnimation(DesignTokens.Motion.panelToggle(reduceMotion: DesignTokens.Motion.reduceMotionRequested)) {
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
        .overlay(LayoutFrameMarker(identifier: LayoutFrameMarker.inspectorContentIdentifier))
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

// MARK: - Sidebar footer

/// The footer's global shortcut label: the design states it at 10 pt, weight
/// 500, tabular digits and 0.02 em of tracking, in the secondary label colour
/// (docs/design.md, Main window ▸ Sidebar ▸ Footer). The tracking is what keeps
/// the symbols from reading as one crowded mark.
struct SidebarFooterShortcutLabel: View {
    let text: String
    let help: String

    var body: some View {
        Text(text)
            .font(
                .system(size: DesignTokens.Typography.sidebarFooterSize, weight: .medium)
                    .monospacedDigit()
            )
            .kerning(DesignTokens.Typography.sidebarFooterTracking)
            .foregroundStyle(DesignTokens.Colors.secondaryLabel)
            .help(help)
    }
}

// MARK: - Sidebar card surface

/// The sidebar card's own fill plus its shadow stack. The border, the top
/// specular and the glass material stay with the card in `LayoutBView`, which
/// draws them over the content; this view is only what sits behind the
/// content, so an offscreen render can read the fill and the shadows without
/// the material's vibrancy in the way.
struct SidebarCardSurface: View {
    let paletteID: ThemePaletteID
    let accent: Color
    let isDark: Bool
    /// The stack to draw. Nil is the design's stack for the appearance; a test
    /// narrows it to prove the tight layer on its own reaches the pixels.
    var shadowLayers: [DesignTokens.Shadow.Layer]?

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
    }

    var body: some View {
        let stops = DesignTokens.Colors.sidebarCardGradientStops(
            for: paletteID,
            accent: NSColor(accent),
            isDark: isDark
        )
        LinearGradient(
            stops: stops.map { Gradient.Stop(color: Color(nsColor: $0.color), location: $0.location) },
            startPoint: .top,
            endPoint: .bottom
        )
        .clipShape(cardShape)
        .modifier(
            SidebarCardShadowStack(
                layers: shadowLayers ?? DesignTokens.Shadow.sidebarCardLayers(isDark: isDark)
            )
        )
    }
}

/// Applies a stack of shadow layers in order, broadest first. Each SwiftUI
/// shadow derives from what is already drawn, so the tighter layer also
/// darkens the broad halo under it; at these alphas that is what the design's
/// two stacked shadows look like.
private struct SidebarCardShadowStack: ViewModifier {
    let layers: [DesignTokens.Shadow.Layer]

    func body(content: Content) -> some View {
        layers.reduce(AnyView(content)) { view, layer in
            AnyView(
                view.shadow(
                    color: Color(nsColor: layer.color),
                    radius: layer.radius,
                    x: layer.offset.width,
                    y: layer.offset.height
                )
            )
        }
    }
}

// MARK: - Sidebar card frame marker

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

// MARK: - Layout frame marker

/// A clear, non-interactive marker that gives a layout test a view's real
/// frame, for the toolbar band and the inspector column.
struct LayoutFrameMarker: NSViewRepresentable {
    static let mainToolbarIdentifier = NSUserInterfaceItemIdentifier("MainToolbar")
    static let inspectorContentIdentifier = NSUserInterfaceItemIdentifier("InspectorContent")

    let identifier: NSUserInterfaceItemIdentifier

    func makeNSView(context: Context) -> NSView {
        let view = MarkerNSView()
        view.identifier = identifier
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class MarkerNSView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

// MARK: - Traffic lights

/// Moves the window's real traffic lights onto the sidebar header's centre
/// line, and inside the card's leading edge while the card is shown. AppKit
/// puts them about 16pt below the window's top edge and left of where the
/// card starts; the design draws its own dots in the card header, whose centre
/// is 28pt below the top once the card keeps its 8pt inset and the header is
/// 40pt, and whose first dot starts 13pt inside the card's leading edge. The
/// window keeps ownership of its buttons - this only moves them - and
/// re-applies after a resize, a full-screen transition or a title change,
/// because AppKit restores its own titlebar layout on each of them: a resize and
/// a full-screen transition re-run the titlebar layout, and the shipped window
/// rewrites its title on every tab switch. With the card collapsed the
/// toolbar owns the leading edge and the buttons return to AppKit's own place
/// and spacing.
struct TrafficLightPositioner: NSViewRepresentable {
    let showsSidebar: Bool
    /// Seam for the no-flash path: the title observer's synchronous repair
    /// reports through this closure. The production view ignores it; a test
    /// reads the sequence it produces.
    var onReapply: (() -> Void)? = nil
    /// Records button frames around a title relayout. Production ignores it;
    /// a test uses it to prove no frame is left at the restored position.
    var traceButtonFrames: ((String) -> Void)? = nil
    func makeNSView(context: Context) -> PositionerView {
        let view = PositionerView()
        view.showsSidebar = showsSidebar
        view.onReapply = onReapply
        view.traceButtonFrames = traceButtonFrames
        return view
    }

    func updateNSView(_ nsView: PositionerView, context: Context) {
        nsView.onReapply = onReapply
        nsView.traceButtonFrames = traceButtonFrames
        nsView.showsSidebar = showsSidebar
    }

    final class PositionerView: NSView {
        var onReapply: (() -> Void)?
        var traceButtonFrames: ((String) -> Void)?
        private var isApplying = false
        /// The title the buttons were last placed under. A changed title is what
        /// asks AppKit to re-run its titlebar layout, so this is the event the
        /// placement has to follow.
        private var titleObservation: NSKeyValueObservation?
        /// AppKit's own leading position for each button, taken before this
        /// view first moves them. The group keeps AppKit's spacing between
        /// buttons and can return to where AppKit put it.
        private var nativeLeading: [NSWindow.ButtonType: CGFloat] = [:]
        var showsSidebar = false {
            didSet { apply() }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            titleObservation = nil
            guard let window else { return }
            for name in [
                NSWindow.didResizeNotification,
                NSWindow.didEnterFullScreenNotification,
                NSWindow.didExitFullScreenNotification
            ] {
                NotificationCenter.default.addObserver(
                    self,
                    selector: #selector(windowGeometryChanged),
                    name: name,
                    object: window
                )
            }
            // The window's title carries the selected tab's name, so every tab
            // switch asks AppKit to lay its titlebar out again and the buttons
            // go back to AppKit's own place. No window notification reports
            // that: a window posts `didUpdateNotification` only while it updates
            // its own display, and a title change does not make it do so (a tab
            // switch on the shipped window posted none), so the title itself is
            // what this observes.
            //
            // AppKit restores its own titlebar layout synchronously inside the
            // title assignment, and re-placing the buttons afterwards is what
            // makes it stick, since a placement made before that pass is undone
            // by it. The repair therefore runs in the same turn the title lands,
            // inside a transaction with implicit actions disabled, and never
            // through the next-main-loop hop the ship used before: that hop left
            // the restored frames on screen until the following display pass,
            // which is the visible flash on every tab switch. A belt-and-braces
            // next-turn pass runs afterwards only; the synchronous commit is
            // what makes no displayed frame ever hold the restored position.
            titleObservation = window.observe(\.title, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window else { return }
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    NSAnimationContext.beginGrouping()
                    NSAnimationContext.current.allowsImplicitAnimation = false
                    window.layoutIfNeeded()
                    self.traceButtonFrames?("after-relayout")
                    self.apply()
                    self.traceButtonFrames?("after-replace")
                    self.onReapply?()
                    NSAnimationContext.endGrouping()
                    CATransaction.commit()
                    // Belt-and-braces only: re-assert on the next main-loop turn
                    // in case the window's own update re-runs its titlebar layout
                    // late. The same-turn transaction above is what makes the
                    // first displayed frame right.
                    DispatchQueue.main.async { [weak self] in
                        MainActor.assumeIsolated {
                            guard let self, let window = self.window else { return }
                            window.layoutIfNeeded()
                            self.apply()
                        }
                    }
                }
            }
            apply()
        }

        override func layout() {
            super.layout()
            apply()
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        @objc private func windowGeometryChanged() {
            apply()
        }

        /// Places each button's centre on the header row's centre, and its
        /// leading edge 13pt inside the card's while the card is shown. The
        /// targets are built in window coordinates and converted into the
        /// button's own superview, so a flipped titlebar and an unflipped one
        /// both land on the same line.
        func apply() {
            guard !isApplying, let window else { return }
            isApplying = true
            defer { isApplying = false }
            // The collapsed line rides `collapsedHeaderLift` above the card
            // header's line, in both states (the captain's folded-toolbar
            // measure). The toolbar's own leading group carries the lift
            // visually; the lights are placed by the same token so both share
            // one centre line.
            let centerFromTop: CGFloat = showsSidebar
                ? DesignTokens.ControlMetrics.sidebarHeaderCenterFromTop
                : DesignTokens.ControlMetrics.collapsedHeaderCenterFromTop
            let cardLeading = DesignTokens.ControlMetrics.sidebarCardInset
                + DesignTokens.ControlMetrics.sidebarTrafficLightLeadingGap
            for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                guard let button = window.standardWindowButton(type),
                      let superview = button.superview
                else { continue }
                if nativeLeading[type] == nil, button.frame.width > 0 {
                    nativeLeading[type] = superview.convert(button.frame.origin, to: nil).x
                }
                guard let nativeX = nativeLeading[type] else { continue }
                let centerInWindow = NSPoint(x: 0, y: window.frame.height - centerFromTop)
                let centerInSuperview = superview.convert(centerInWindow, from: nil)
                var frame = button.frame
                let originY = centerInSuperview.y - frame.height / 2
                // The three buttons shift as one group, each keeping the
                // distance AppKit gave it from the close button.
                let shift = showsSidebar ? cardLeading - (nativeLeading[.closeButton] ?? nativeX) : 0
                let originX = superview.convert(NSPoint(x: nativeX + shift, y: 0), from: nil).x
                guard abs(frame.origin.y - originY) > 0.01 || abs(frame.origin.x - originX) > 0.01 else { continue }
                frame.origin.y = originY
                frame.origin.x = originX
                button.frame = frame
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
