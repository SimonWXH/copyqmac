import AppKit
import SwiftUI

// MARK: - Layout B (Sidebar + Inspector)

struct LayoutBView: View {
    @ObservedObject var model: AppModel
    @FocusState.Binding var searchFocused: Bool
    let onDismiss: () -> Void

    @State private var columnVisibility = NavigationSplitViewVisibility.all
    @State private var isInspectorVisible = true
    @State private var noteFocused = false
    @State private var dragRatio: Double?

    private var selectedEntry: ClipboardEntry? {
        guard let id = model.selection.selectedEntryID else { return nil }
        return model.entries.first { $0.id == id }
    }

    var body: some View {
        let lang = model.preferences.language
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarTabView(model: model)
                // The sidebar's material runs edge to edge, so the list keeps
                // the leading inset the floating panel used to give it: rows
                // start where they always have and the material fills the
                // column behind them.
                .padding(.leading, SidebarColumnChrome.rowInset)
                .navigationSplitViewColumnWidth(
                    min: CGFloat(SidebarLayout.minWidth),
                    ideal: CGFloat(model.preferences.sidebarWidth),
                    max: CGFloat(SidebarLayout.maxWidth)
                )
        } detail: {
            VStack(spacing: 0) {
                ItemListView(model: model, maxTextLines: EntryRowMetrics.expandedMaxTextLines, onDismiss: onDismiss)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider().opacity(DesignTokens.Surface.dividerOpacity)
                StatusBarView(model: model)
            }
            .inspector(isPresented: $isInspectorVisible) {
                inspectorContent(language: lang)
                    .inspectorColumnWidth(
                        min: CGFloat(InspectorColumnLayout.minWidth),
                        ideal: CGFloat(model.preferences.inspectorColumnWidth),
                        max: CGFloat(InspectorColumnLayout.maxWidth)
                    )
            }
        }
        .searchable(
            text: $model.searchText,
            placement: .toolbar,
            prompt: Localization.string(.filterItemsPlaceholder, language: lang)
        )
        .searchFocused($searchFocused)
        .toolbar {
            ToolbarItem(id: "NewTabButton", placement: .automatic) {
                Button {
                    model.addTab(named: "Tab \(model.tabs.count + 1)")
                } label: {
                    Label(
                        Localization.string(.menuTabsNewTab, language: lang),
                        systemImage: "plus"
                    )
                }
                .help(Localization.string(.tabBarNewTabHelp, language: lang))
            }

            ToolbarItem(id: "ScopePicker", placement: .automatic) {
                Picker(
                    Localization.string(.scopePickerLabel, language: lang),
                    selection: Binding(
                        get: { model.preferences.searchAllTabs ? 1 : 0 },
                        set: { model.setSearchAllTabs($0 == 1) }
                    )
                ) {
                    Text(Localization.string(.scopeCurrentTab, language: lang)).tag(0)
                    Text(Localization.string(.scopeAllTabs, language: lang)).tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            ToolbarItem(id: "InspectorToggleButton", placement: .primaryAction) {
                Button {
                    toggleInspector(animated: NSApp?.currentEvent?.type != .keyDown)
                } label: {
                    Label(
                        Localization.string(.inspectorToggleHelp, language: lang),
                        systemImage: "sidebar.trailing"
                    )
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .help(Localization.string(.inspectorToggleHelp, language: lang))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .copyQmacToggleSidebar)) { _ in
            toggleSidebar(animated: NSApp?.currentEvent?.type != .keyDown)
        }
        .onReceive(NotificationCenter.default.publisher(for: .copyQmacToggleInspector)) { _ in
            toggleInspector(animated: NSApp?.currentEvent?.type != .keyDown)
        }
        .onChange(of: model.focusNoteToken) { _, _ in noteFocused = true }
        .onChange(of: model.noteBlurToken) { _, _ in noteFocused = false }
    }

    private func toggleSidebar(animated: Bool) {
        let nextVisibility: NavigationSplitViewVisibility = (columnVisibility == .detailOnly) ? .all : .detailOnly
        if animated {
            columnVisibility = nextVisibility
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
