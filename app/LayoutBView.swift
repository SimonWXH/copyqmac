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
    /// The live close button's centre in SwiftUI's top-down layout space.
    /// Defaults to the header's own centre so the first frame is neutral.
    @State private var trafficLightCentreY: CGFloat = DesignTokens.ControlMetrics.sidebarHeaderHeight / 2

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
                        .ignoresSafeArea(edges: .top)
                        .offset(y: trafficLightCentreY - DesignTokens.ControlMetrics.sidebarHeaderHeight / 2)
                        .frame(width: resolvedSidebarWidth)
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
        .background(TrafficLightLineReader(centreY: $trafficLightCentreY))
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
        return resolvedSidebarWidth + DesignTokens.Spacing.medium * 2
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
                .accessibilityLabel(Text(Localization.string(.tabBarNewTabHelp, language: language)))

                SidebarToggleButton(columnVisibility: $columnVisibility, language: language)
            }
            .padding(.leading, DesignTokens.Spacing.large)
            .padding(.trailing, DesignTokens.Spacing.card)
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
        let isAllTabs = model.preferences.searchAllTabs
        let scopeLabel = Localization.string(isAllTabs ? .scopeAllTabsShort : .scopeCurrentTabShort, language: language)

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

// MARK: - Traffic light line

/// Reads the live close button's centre into SwiftUI's top-down layout space.
/// A desktop session and a headless runner can give the hosting window a
/// different content-view origin, so the sidebar header is aligned to the
/// button AppKit actually drew rather than to an assumed titlebar inset.
struct TrafficLightLineReader: NSViewRepresentable {
    @Binding var centreY: CGFloat

    func makeNSView(context: Context) -> ReaderView {
        ReaderView(centreY: $centreY)
    }

    func updateNSView(_ nsView: ReaderView, context: Context) {
        nsView.centreY = $centreY
        nsView.publishCentre()
    }

    final class ReaderView: NSView {
        var centreY: Binding<CGFloat>

        init(centreY: Binding<CGFloat>) {
            self.centreY = centreY
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init(coder: NSCoder) { fatalError("init(coder:) is not available") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            publishCentre()
        }

        override func layout() {
            super.layout()
            publishCentre()
        }

        /// Converts the button's bounds through AppKit's coordinate spaces
        /// into the content view's top-down space used by SwiftUI layout.
        func publishCentre() {
            guard let window,
                  let contentView = window.contentView,
                  let closeButton = window.standardWindowButton(.closeButton)
            else { return }
            // NSHostingView is flipped: its bounds y already runs top-down,
            // which is the same space SwiftUI lays out the sidebar in.
            let rect = closeButton.convert(closeButton.bounds, to: contentView)
            let centre = rect.midY
            // Publishing from layout would re-enter the SwiftUI update; defer
            // it and only write when the measured line actually moved.
            DispatchQueue.main.async { [weak self] in
                guard let self, abs(self.centreY.wrappedValue - centre) > 0.5 else { return }
                self.centreY.wrappedValue = centre
            }
        }
    }
}
