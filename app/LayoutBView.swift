import AppKit
import SwiftUI

// MARK: - Layout B (Floating Sidebar + Main Toolbar + List + Inspector)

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
    @State private var sidebarDebouncer = ColumnWidthDebouncer<SidebarLayout>()
    @State private var inspectorWidth: CGFloat?
    @State private var inspectorDragBase: CGFloat?
    @State private var inspectorDebouncer = ColumnWidthDebouncer<InspectorColumnLayout>()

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

    private var banner: NoticeBannerContent? {
        let parts = model.noticeParts
        guard !parts.isEmpty else { return nil }
        return NoticeBannerContent(parts: parts, language: model.preferences.language)
    }

    var body: some View {
        let lang = model.preferences.language
        HStack(spacing: 0) {
            if isSidebarVisible {
                floatingSidebar(language: lang)
                    .frame(width: resolvedSidebarWidth)
                    .padding(.top, DesignTokens.Spacing.medium)
                    .padding(.leading, DesignTokens.Spacing.medium)
                    .padding(.bottom, DesignTokens.Spacing.medium)

                SidebarResizeHandle(
                    width: $sidebarWidth,
                    dragBase: $sidebarDragBase,
                    storedWidth: model.preferences.sidebarWidth,
                    isVisible: isSidebarVisible,
                    debouncer: sidebarDebouncer
                ) { committed in
                    model.updatePreferences { $0.sidebarWidth = committed }
                }
            }

            detailColumn(language: lang)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onReceive(NotificationCenter.default.publisher(for: .copyQmacToggleSidebar)) { _ in
            toggleSidebar(animated: NSApp?.currentEvent?.type != .keyDown)
        }
        .onReceive(NotificationCenter.default.publisher(for: .copyQmacToggleInspector)) { _ in
            toggleInspector(animated: NSApp?.currentEvent?.type != .keyDown)
        }
        .onChange(of: model.focusNoteToken) { _, _ in noteFocused = true }
        .onChange(of: model.noteBlurToken) { _, _ in noteFocused = false }
    }

    // MARK: - Floating Sidebar Card

    @ViewBuilder
    private func floatingSidebar(language: AppLanguage) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
        VStack(spacing: 0) {
            // Top row: traffic lights (system-hosted in window) at left,
            // 28x28 new-tab and sidebar-collapse buttons at right.
            HStack(spacing: DesignTokens.Spacing.xSmall) {
                Spacer(minLength: 62)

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

                SidebarToggleButton(columnVisibility: $columnVisibility, language: language)
            }
            .padding(.leading, DesignTokens.Spacing.large)
            .padding(.trailing, DesignTokens.Spacing.card)
            .frame(height: 40)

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
    }

    @ViewBuilder
    private func sidebarFooter(language: AppLanguage) -> some View {
        let granted = model.accessibilityGranted
        let dotColor = granted ? Color.green : DesignTokens.Colors.notice
        let tooltipKey: CatalogKey = granted ? .accessibilityIndicatorGranted : .accessibilityIndicatorNotGranted
        let tooltip = Localization.string(tooltipKey, language: language)

        HStack(spacing: DesignTokens.Spacing.medium) {
            Text(model.preferences.hotKeyDisplayLabel)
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

            GeometryReader { geo in
                let containerWidth = geo.size.width
                let clampedInspector = CGFloat(
                    InspectorColumnLayout.clampWidth(
                        Double(inspectorWidth ?? CGFloat(model.preferences.inspectorColumnWidth)),
                        containerWidth: containerWidth
                    )
                )

                HStack(spacing: 0) {
                    listOrEmptyState(language: language)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if isInspectorVisible {
                        InspectorResizeHandle(
                            width: $inspectorWidth,
                            dragBase: $inspectorDragBase,
                            renderedWidth: clampedInspector,
                            storedWidth: model.preferences.inspectorColumnWidth,
                            isVisible: isInspectorVisible,
                            containerWidth: containerWidth,
                            debouncer: inspectorDebouncer
                        ) { committed in
                            model.updatePreferences { $0.inspectorColumnWidth = committed }
                        }

                        inspectorContent(language: language)
                            .frame(width: clampedInspector)
                            .frame(maxHeight: .infinity)
                    }
                }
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

            // Trailing actions: capsule search field (with embedded scope selector + clear)
            // and separate inspector toggle button.
            HStack(spacing: DesignTokens.Spacing.medium) {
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
        let isAllTabs = model.preferences.searchAllTabs
        let scopeLabel = Localization.string(isAllTabs ? .scopeAllTabsShort : .scopeCurrentTabShort, language: language)

        HStack(spacing: DesignTokens.Spacing.xSmall) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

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

            Menu {
                Button {
                    model.setSearchAllTabs(false)
                } label: {
                    if !isAllTabs {
                        Label(Localization.string(.scopeCurrentTab, language: language), systemImage: "checkmark")
                    } else {
                        Text(Localization.string(.scopeCurrentTab, language: language))
                    }
                }
                Button {
                    model.setSearchAllTabs(true)
                } label: {
                    if isAllTabs {
                        Label(Localization.string(.scopeAllTabs, language: language), systemImage: "checkmark")
                    } else {
                        Text(Localization.string(.scopeAllTabs, language: language))
                    }
                }
            } label: {
                HStack(spacing: DesignTokens.Spacing.xxSmall) {
                    Text(scopeLabel)
                        .font(.system(size: 11, weight: .medium))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                }
                .foregroundStyle(isAllTabs ? themeAccent.textColor : .secondary)
                .padding(.horizontal, DesignTokens.Spacing.medium)
                .frame(height: DesignTokens.ControlMetrics.minHitTarget)
                .background(
                    Capsule()
                        .fill(isAllTabs ? themeAccent.color.opacity(0.14) : DesignTokens.Surface.badgeBackground)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            isAllTabs ? themeAccent.color.opacity(0.35) : Color.clear,
                            lineWidth: DesignTokens.ControlMetrics.borderWidth
                        )
                )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Localization.string(.scopePickerLabel, language: language))
            .accessibilityIdentifier("SearchScopeButton")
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
                .fill(DesignTokens.Surface.cardBackground.opacity(0.56))
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    searchFocused ? themeAccent.color : DesignTokens.Surface.separator,
                    lineWidth: searchFocused ? 1.5 : DesignTokens.ControlMetrics.borderWidth
                )
        )
    }

    // MARK: - List or Empty State

    @ViewBuilder
    private func listOrEmptyState(language: AppLanguage) -> some View {
        if model.entries.isEmpty {
            VStack(spacing: 0) {
                if let banner = banner {
                    NoticeBannerHost(
                        content: banner,
                        accent: themeAccent,
                        onAction: { model.grantAccessibility() },
                        onDismiss: { model.dismissNotice() }
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, DesignTokens.Spacing.large)
                    .padding(.top, DesignTokens.Spacing.medium)
                }

                if model.searchText.isEmpty {
                    ContentUnavailableView {
                        Label(
                            Localization.string(.emptyStateNoItems, language: language),
                            systemImage: "clipboard"
                        )
                    } description: {
                        Text(Localization.string(.emptyStateCreateItem, language: language))
                    } actions: {
                        EmptyStatePushButton(
                            title: Localization.string(.emptyStateCreateButton, language: language),
                            action: { model.requestNewItem() }
                        )
                        .disabled(!model.canCreateNewItem)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView {
                        Label(
                            Localization.string(.emptyStateNoMatches, language: language),
                            systemImage: "magnifyingglass"
                        )
                    } description: {
                        Text(Localization.string(.emptyStateNoMatchesSubtitle, language: language))
                    } actions: {
                        EmptyStatePushButton(
                            title: Localization.string(.emptyStateClearFilterButton, language: language),
                            action: { model.searchText = "" }
                        )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DesignTokens.Surface.contentBackground)
            .contextMenu {
                if model.searchText.isEmpty && model.canCreateNewItem {
                    Button(Localization.string(.menuItemNewItem, language: language)) {
                        model.requestNewItem()
                    }
                }
            }
        } else {
            ItemListView(
                model: model,
                maxTextLines: model.preferences.itemListMaxLines,
                onDismiss: onDismiss
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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
                Divider().opacity(DesignTokens.Surface.dividerOpacity)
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
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
    }
}

// MARK: - Empty State Push Button (6 pt radius)

private struct EmptyStatePushButton: View {
    let title: String
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DesignTokens.Colors.label)
                .padding(.horizontal, DesignTokens.Spacing.large)
                .frame(height: DesignTokens.ControlMetrics.toolbarControlSize)
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.media, style: .continuous)
                        .fill(isHovering && isEnabled ? DesignTokens.Colors.hover : DesignTokens.Colors.windowBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.media, style: .continuous)
                        .strokeBorder(DesignTokens.Surface.separator, lineWidth: DesignTokens.ControlMetrics.borderWidth)
                )
                .shadow(color: Color.black.opacity(0.06), radius: 1, x: 0, y: 1)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: DesignTokens.Motion.hoverDuration), value: isHovering)
    }
}
