import AppKit
import SwiftUI

// MARK: - Item list

struct ItemListView: View {
    @ObservedObject var model: AppModel
    var maxTextLines: Int = EntryRowMetrics.defaultMaxTextLines
    let onDismiss: () -> Void
    /// The active palette's accent. The list's rows and its banner are drawn by
    /// AppKit, so the value is handed to them rather than inherited, and a
    /// palette change repaints both without waiting for a selection.
    @Environment(\.themeAccent) private var themeAccent

    var body: some View {
        let lang = model.preferences.language
        Group {
            if model.entries.isEmpty {
                VStack(spacing: 0) {
                    // The empty list has no scroll view for the banner to float
                    // over, so it sits above the empty-state content instead.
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
                                Localization.string(.emptyStateNoItems, language: lang),
                                systemImage: "clipboard"
                            )
                        } actions: {
                            Button(Localization.string(.emptyStateCreateItem, language: lang)) {
                                model.requestNewItem()
                            }
                            .buttonStyle(.link)
                            .font(DesignTokens.Typography.callout)
                            .disabled(!model.canCreateNewItem)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ContentUnavailableView(
                            Localization.string(.emptyStateNoMatches, language: lang),
                            systemImage: "magnifyingglass"
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contextMenu {
                    if model.searchText.isEmpty && model.canCreateNewItem {
                        Button(Localization.string(.menuItemNewItem, language: lang)) {
                            model.requestNewItem()
                        }
                    }
                }
            } else {
                // The list is native AppKit on purpose; see EntryListView for
                // why a SwiftUI List could not keep selection instant.
                EntryListView(
                    rows: model.rows,
                    rowsRevision: model.rowsRevision,
                    selection: model.selection,
                    font: model.preferences.itemListFont.nsFont,
                    singleClickActivates: model.preferences.activation.singleClickActivates,
                    language: lang,
                    maxTextLines: maxTextLines,
                    paletteID: model.preferences.themePalette,
                    accent: themeAccent,
                    actions: EntryRowActions(
                        togglePin: { id in
                            guard let entry = model.entry(id: id) else { return }
                            model.togglePin(entry)
                        },
                        remove: { id in
                            guard let entry = model.entry(id: id) else { return }
                            model.remove(entry)
                        },
                        thumbnail: { id in model.rowThumbnail(for: id) },
                        entry: { id in model.entry(id: id) }
                    ),
                    contextActions: EntryContextActions(
                        newItem: { model.requestNewItem() },
                        editItem: { id in
                            guard model.entry(id: id) != nil else { return }
                            model.focusEntry(id)
                            model.requestEditSelectedEntry()
                        },
                        editItemAvailability: { id in model.editItemAvailability(for: id) },
                        removeStyle: { id in model.removeStyleFromRow(id) },
                        canRemoveStyle: { id in model.canRemoveStyle(for: id) },
                        canCreateNewItem: { model.canCreateNewItem },
                        removeSelection: { model.removeSelected() }
                    ),
                    onSelectionChange: { change in
                        model.applyListSelection(change)
                    },
                    onActivate: { id in
                        guard model.entry(id: id) != nil else { return }
                        model.select(id)
                        model.activate(id, dismiss: onDismiss)
                    },
                    onCopy: { id in model.copyEntry(id) },
                    onFocusChange: { model.setListFocused($0) },
                    onRowBecameVisible: { model.ensureRowContent(for: $0) },
                    banner: banner,
                    onBannerAction: { model.grantAccessibility() },
                    onBannerDismiss: { model.dismissNotice() }
                )
            }
        }
        .frame(minHeight: 160, maxHeight: .infinity)
    }

    /// The transient message the window is showing, if any. The list draws it
    /// itself so it can float over the top rows without taking pointer input
    /// away from them.
    private var banner: NoticeBannerContent? {
        let parts = model.noticeParts
        guard !parts.isEmpty else { return nil }
        return NoticeBannerContent(parts: parts, language: model.preferences.language)
    }
}

/// Custom table row view that draws the themed selection fill (14% light / 20% dark)
/// when a palette is active, and falls back to native macOS selection otherwise.
final class ThemeSelectionTableRowView: NSTableRowView {
    var paletteID: ThemePaletteID = .system {
        didSet {
            if oldValue != paletteID {
                needsDisplay = true
            }
        }
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard paletteID != .system else {
            super.drawSelection(in: dirtyRect)
            return
        }
        guard selectionHighlightStyle != .none else { return }
        let fill = DesignTokens.Colors.selectionFillNSColor(
            for: paletteID,
            appearance: effectiveAppearance,
            increaseContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast,
            isEmphasized: isEmphasized
        )
        fill.setFill()
        bounds.fill()
    }
}
