// The clipboard list, backed by an `NSTableView`.
//
// Why AppKit instead of `List`: on macOS a SwiftUI `List` is data-driven. Any
// change that invalidates the view that owns it - including a selection change
// - makes SwiftUI rebuild the `ForEach` row values and run the list diff over
// every entry before the native table applies the selection. At a thousand
// entries that is milliseconds of main-thread work per click and per arrow key,
// which is exactly the stutter this list had. A view-based `NSTableView` only
// asks its data source for the rows that are on screen, reuses cell views
// through `makeView(withIdentifier:owner:)`, and moves selection with
// `selectRowIndexes(_:byExtendingSelection:)`, which touches no data at all.
//
// The bridge keeps it that way:
// * `rows` is precomputed by `AppModel` and rebuilt only when the entries
//   change, never when the selection changes.
// * Selection is a separate `SelectionState` object; this view subscribes to it
//   directly, so no SwiftUI view body re-evaluates for a selection change.
// * Each realized row hosts a small SwiftUI view for the identical visual
//   design. Only the ~20 on-screen cells exist, and only the cell whose data
//   changed is reconfigured.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The pasteboard type a row drag publishes alongside its standard payload.
/// The sidebar accepts it and asks the model to move the current selection;
/// the payload itself only has to prove the drag came from this list.
enum EntryDrag {
    static let identifier = "com.copyqmac.entry-ids"
    static let pasteboardType = NSPasteboard.PasteboardType(identifier)
    static let contentType = UTType(exportedAs: identifier)
}

/// One selection the native table made with the mouse.
struct ListSelectionChange {
    /// The row under the pointer, which is what the modifier commands act on.
    let clickedID: Int64?
    /// What the table reports it selected, used only when there is no clicked
    /// row (for example a deselection while the pointer is elsewhere).
    let ids: Set<Int64>
    let focus: Int64?
    /// Shift was held, so the range has to be extended from the anchor.
    let extending: Bool
    /// Command was held, so one row has to be toggled.
    let command: Bool
}

// MARK: - Row model

/// Everything a row draws, already decoded and formatted.
///
/// Building one is a cache lookup, never decoding or a store read, and the
/// array is stable across selection changes.
struct EntryRow: Identifiable, Equatable {
    let id: Int64
    let number: Int
    /// Nil until the background presentation for this entry is ready.
    let kind: ClipboardContentKind?
    let primaryText: String?
    /// Styled content for an HTML or RTF entry, already parsed and cached.
    /// Nil for text-only entries, which keep the plain `primaryText` path.
    let richText: AttributedString?
    let fileNames: [String]
    let fileCount: Int
    let relativeTime: String
    let pinned: Bool
    let hasNote: Bool
    let icon: NSImage?

    static let placeholder = EntryRow(
        id: -1,
        number: 0,
        kind: nil,
        primaryText: nil,
        richText: nil,
        fileNames: [],
        fileCount: 0,
        relativeTime: "",
        pinned: false,
        hasNote: false,
        icon: nil
    )
}

/// Which rows lost the height AppKit remembered for them.
///
/// AppKit only drops a row's cached height when the whole table is reloaded or
/// when the row is named here, so every row whose model changed has to be named,
/// whether or not it is on screen when the change arrives. A row that was
/// measured while it still showed a placeholder would otherwise keep that height
/// when its two-line preview arrives off screen, and draw clipped when scrolled
/// back in.
enum RowHeightInvalidation {
    static func changedRows(from previous: [EntryRow], to current: [EntryRow]) -> IndexSet {
        guard previous.count == current.count else {
            return IndexSet(integersIn: 0..<current.count)
        }
        var changed = IndexSet()
        for index in current.indices where previous[index] != current[index] {
            changed.insert(index)
        }
        return changed
    }
}

/// The row actions a row can invoke. Kept as closures so the row view does not
/// observe (and therefore re-evaluate with) the whole app model.
struct EntryRowActions {
    var togglePin: (Int64) -> Void
    var remove: (Int64) -> Void
    var thumbnail: (Int64) -> NSImage?
    var entry: (Int64) -> ClipboardEntry?

    init(
        togglePin: @escaping (Int64) -> Void = { _ in },
        remove: @escaping (Int64) -> Void = { _ in },
        thumbnail: @escaping (Int64) -> NSImage? = { _ in nil },
        entry: @escaping (Int64) -> ClipboardEntry? = { _ in nil }
    ) {
        self.togglePin = togglePin
        self.remove = remove
        self.thumbnail = thumbnail
        self.entry = entry
    }

    static let none = EntryRowActions()
}

/// Commands the row context menu offers beyond the row-specific ones.
///
/// New Item and Edit Item call the same model entry points as the Item menu,
/// and the availability closure is the rule that menu validates against, so a
/// right click cannot offer an action the menu bar would disable.
struct EntryContextActions {
    var newItem: () -> Void
    var editItem: (Int64) -> Void
    var editItemAvailability: (Int64) -> EditItemAvailability
    var removeStyle: (Int64) -> Void = { _ in }
    var canRemoveStyle: (Int64) -> Bool = { _ in false }
    var canCreateNewItem: () -> Bool
    /// Removes the whole selection. The row context menu uses this so a right
    /// click inside a multi-selection deletes what is highlighted, not just the
    /// row under the pointer.
    var removeSelection: () -> Void

    static let none = EntryContextActions(
        newItem: {},
        editItem: { _ in },
        editItemAvailability: { _ in
            EditItemAvailability(isEnabled: false, title: EditItemAvailability.defaultTitle())
        },
        canCreateNewItem: { false },
        removeSelection: {}
    )
}

// MARK: - Row metrics

/// The marker that shows an entry is pinned, wherever it is drawn: the item
/// row's corner block beside the number and the inspector's metadata block.
enum PinMarker {
    /// SF Symbol `pin.fill`.
    static let symbolName = "pin.fill"
    /// The marker draws at 11 pt, semibold.
    static let pointSize: CGFloat = 11
    /// The marker's weight.
    static let weight = Font.Weight.semibold
    /// The marker's resolved font.
    static let font = Font.system(size: pointSize, weight: weight)
}

/// Metrics governing row presentation and line limits in entry lists.
enum EntryRowMetrics {
    /// Default line limit for compact single-column views.
    static let defaultMaxTextLines = 2
    /// Expanded line limit for the item list column.
    static let expandedMaxTextLines = 6
    /// Width of the slot that holds the pin on every row, pinned or not, in the
    /// card's top-right corner left of the number, so the number beside it
    /// never moves when a row becomes pinned.
    static let pinSlotWidth: CGFloat = 16
    /// The pin's clickable region, which is the compact icon-button target.
    /// The slot keeps its 16 pt so the number never moves; the hit region is
    /// larger than the slot so a click that misses the small glyph still
    /// toggles the pin instead of pasting the row.
    static let pinHitSize: CGFloat = DesignTokens.ControlMetrics.compactHitTarget
    /// Width of the monospaced number slot in the card's top-right corner.
    /// Verbatim: grouped digits ("1,000") need the room.
    static let numberSlotWidth: CGFloat = 28
    /// The width the pin and the number occupy together in the card's top-right
    /// corner, which is the space the text column leaves free for them.
    static let cornerBlockWidth: CGFloat = pinSlotWidth + DesignTokens.Spacing.xSmall + numberSlotWidth

    /// The canvas margin between a card plate and the column's side edges. Half
    /// of the 4 pt gap between two cards is `cardMarginY` at each card's top
    /// and bottom.
    static let cardMarginX: CGFloat = DesignTokens.Spacing.card
    /// The gap the drawing leaves above and below each card plate, which adds
    /// up to the 4 pt space between two cards.
    static let cardMarginY: CGFloat = DesignTokens.Spacing.xxSmall
    /// The card plate's corner radius (`Radius.card`).
    static let cardCornerRadius: CGFloat = DesignTokens.Radius.card
    /// The card plate's interior padding, which keeps the row's content off the
    /// plate's edge.
    static let cardPadding: CGFloat = DesignTokens.Spacing.card
    /// The row content's vertical padding: the row's own content spacing plus
    /// the canvas margin the plate draws inside the row, so the text sits inside
    /// the plate and - because the row height is measured from this content -
    /// `preferredHeight` still equals `rect(ofRow:).height`.
    static let cardVerticalPadding: CGFloat = DesignTokens.Spacing.xSmall + cardMarginY
    /// The row content's inset from each side edge of the column: the canvas
    /// margin plus the plate's interior padding. The pin's clearance and the
    /// scroller gutter are measured from its trailing side.
    static let trailingPadding: CGFloat = cardMarginX + cardPadding

    /// The distance from the pin's trailing edge to the trailing edge of the
    /// scroll view's viewport, where the overlay scroller floats: the pin sits
    /// left of the number slot in the card's top-right corner, so its clearance
    /// is the row's trailing padding, the number slot, the gap between them,
    /// and the scroller gutter the list reserves.
    static func pinClearance(scrollerStyle: NSScroller.Style) -> CGFloat {
        trailingPadding
            + numberSlotWidth
            + DesignTokens.Spacing.xSmall
            + EntryListScrollView.overlayScrollerInset(for: scrollerStyle)
    }
}

// MARK: - Row content

/// One row's content, hosted by a cell. Internal rather than file-private so
/// the row-geometry suite can render it and measure where the pin lands.
struct EntryRowContent: View {
    let row: EntryRow
    let actions: EntryRowActions
    let language: AppLanguage
    /// The width the row is drawn in.
    ///
    /// SwiftUI measures an `NSHostingView`'s ideal size at the content's own
    /// ideal width, where a long text fits on one line, so a row that wraps was
    /// measured as a one-line row and the cell clipped the second line - and,
    /// because the row centers its content, the first line's top with it. Baking
    /// the row's real width into the content makes the measured height the height
    /// the text actually needs, which is also what lets the table keep the row
    /// height in step with the content.
    let width: CGFloat
    /// The font the item text draws in, from the General ▸ Fonts preference.
    /// Nil keeps the row's default body font.
    let font: NSFont?
    /// Maximum lines for primary text wrapping before truncating with an ellipsis.
    var maxTextLines: Int = EntryRowMetrics.defaultMaxTextLines
    /// Whether this row is currently selected.
    var isSelected: Bool = false

    var body: some View {
        // The card layout: the type thumbnail leading left, the text in the
        // centre, and the pin with the item's number in the top-right corner.
        // Everything is top aligned so the corner markers stay on the card's
        // first line however many lines the preview takes.
        //
        // The corner block is an overlay rather than the `HStack`'s last
        // sibling: the text column is what has to shrink in a narrow list, and
        // as a sibling it lost that argument to the markers' own minimum width
        // and wrapped one word per line. Reserving the block's width with
        // padding lets the text column take every point that is left.
        HStack(alignment: .top, spacing: DesignTokens.Spacing.card) {
            leadingPreview

            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxSmall) {
                primaryText.font(font.map(Font.init))

                HStack(spacing: DesignTokens.Spacing.small) {
                    Text(row.relativeTime)
                        .font(DesignTokens.Typography.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(kindLabel)
                        .font(DesignTokens.Typography.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                    if row.hasNote {
                        Label(
                            Localization.string(.rowNoteBadge, language: language),
                            systemImage: "note.text"
                        )
                            .font(DesignTokens.Typography.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, EntryRowMetrics.cornerBlockWidth)
        }
        .overlay(alignment: .topTrailing) {
            cornerBlock
        }
        // The card plate is drawn by the row view inside the row's bounds, so
        // the content keeps clear of it horizontally and adds the plate's
        // vertical margin to the row's own content spacing.
        .padding(.vertical, EntryRowMetrics.cardVerticalPadding)
        .padding(.horizontal, EntryRowMetrics.trailingPadding)
        .frame(width: width > 0 ? width : nil, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// The pin and the item's number, together in the card's top-right corner.
    private var cornerBlock: some View {
        HStack(spacing: DesignTokens.Spacing.xSmall) {
            EntryRowPinSlot(
                pinned: row.pinned,
                language: language,
                onToggle: { actions.togglePin(row.id) }
            )
            // Verbatim: grouped digits ("1,000") wrap in the slot.
            Text(verbatim: "\(row.number)")
                .font(DesignTokens.Typography.monospaced.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .lineLimit(1)
                .frame(width: EntryRowMetrics.numberSlotWidth, alignment: .trailing)
        }
        // A fixed width, pinned or not: the number is what sits at the block's
        // trailing edge, so pinning must not move it by even a fraction of a
        // point as the pin's own control changes its alignment rect.
        .frame(width: EntryRowMetrics.cornerBlockWidth, alignment: .trailing)
    }

    private var kindLabel: String {
        guard let kind = row.kind else { return "" }
        return Localization.contentKindLabel(kind, language: language)
    }

    @ViewBuilder
    private var leadingPreview: some View {
        switch row.kind {
        case .image:
            if let thumbnail = actions.thumbnail(row.id) {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous)
                            .strokeBorder(.quaternary, lineWidth: 1)
                    )
            } else {
                fallbackIcon("photo")
            }
        case .files:
            if let icon = row.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 28, height: 28)
            } else {
                fallbackIcon("doc")
            }
        case .html, .rtf:
            fallbackIcon("doc.richtext")
        case .text, .other:
            fallbackIcon("doc.text")
        case nil:
            fallbackIcon("doc.text")
        }
    }

    private func fallbackIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(Font.title3)
            .foregroundStyle(.secondary)
            .frame(width: 28, height: 28)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous).fill(.quaternary)
            )
    }

    @ViewBuilder
    private var primaryText: some View {
        if let kind = row.kind {
            if kind == .files {
                fileNames
            } else if kind == .html || kind == .rtf, let richText = row.richText {
                // The stored HTML/RTF, drawn with its fonts and colours. The
                // compact rendition keeps headings inside the fixed row height,
                // and the line limit clips anything longer than maxTextLines.
                Text(richText)
                    .lineLimit(maxTextLines)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let text = row.primaryText, !text.isEmpty {
                Text(text)
                    .lineLimit(maxTextLines)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(Localization.string(.rowNoPreview, language: language))
                    .foregroundStyle(.secondary)
            }
        } else {
            // The presentation is being built off the main thread; show a
            // redacted placeholder until the row's content arrives.
            Text(verbatim: "Placeholder clipboard item")
                .lineLimit(1)
                .redacted(reason: .placeholder)
        }
    }

    /// The names of the copied files, at most two of them.
    @ViewBuilder
    private var fileNames: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.hairline) {
            ForEach(Array(row.fileNames.prefix(2).enumerated()), id: \.offset) { _, name in
                Text(name).lineLimit(1).truncationMode(.middle)
            }
            if row.fileCount > 2 {
                Text(Localization.format(.rowMoreFiles, language: language, row.fileCount - 2))
                    .font(DesignTokens.Typography.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Pin slot

/// The pin's fixed slot in the card's top-right corner, left of the number.
///
/// Every row reserves it, pinned or not, so a row that becomes pinned does not
/// shift the number beside it. The symbol is `pin.fill` at 11 pt semibold in
/// the theme accent: a pin is a state marker, not a warning.
///
/// On a pinned row the marker is a real button: it toggles the pin through
/// `EntryRowActions.togglePin`, and because SwiftUI's `Button` consumes the
/// click, the table never treats clicking the pin as a click on the row (which
/// would also paste the entry when single-click activation is on).
struct EntryRowPinSlot: View {
    let pinned: Bool
    let language: AppLanguage
    /// Toggles this row's pin.
    let onToggle: () -> Void
    @Environment(\.themeAccent) private var themeAccent

    var body: some View {
        ZStack {
            if pinned {
                Button(action: onToggle) {
                    pinGlyph
                        .frame(
                            width: EntryRowMetrics.pinSlotWidth,
                            height: EntryRowMetrics.pinSlotWidth
                        )
                        .frame(
                            width: EntryRowMetrics.pinHitSize,
                            height: EntryRowMetrics.pinHitSize
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding((EntryRowMetrics.pinSlotWidth - EntryRowMetrics.pinHitSize) / 2)
                .help(Localization.string(.menuItemUnpin, language: language))
                .accessibilityLabel(Localization.string(.menuItemUnpin, language: language))
            }
        }
        // The same box pinned or not: the pin's control and the empty slot have
        // to occupy identical space, or the number beside them shifts when the
        // row is pinned.
        .frame(
            width: EntryRowMetrics.pinSlotWidth,
            height: EntryRowMetrics.pinSlotWidth
        )
    }

    private var pinGlyph: some View {
        Image(systemName: PinMarker.symbolName)
            .font(PinMarker.font)
            .foregroundStyle(themeAccent.color)
    }
}

// MARK: - Native list

/// A view-based table view that renders one SwiftUI row per realized cell and
/// moves selection in AppKit, without rebuilding the data.
struct EntryListView: NSViewRepresentable {
    let rows: [EntryRow]
    let rowsRevision: Int
    let selection: SelectionState
    /// The item list display font from the preferences, or nil for the body
    /// font the list drew with before the preference existed.
    var font: NSFont? = nil
    /// Whether a single click activates the clicked row instead of only
    /// selecting it. Comes from the General ▸ Activation preference.
    let singleClickActivates: Bool
    /// The interface language, used by the row help and the context menu.
    var language: AppLanguage = .english
    /// Maximum lines for primary text wrapping.
    var maxTextLines: Int = EntryRowMetrics.defaultMaxTextLines
    /// Active theme palette for row selection fill.
    var paletteID: ThemePaletteID = .system
    /// The accent the rows' own content draws (the pin marker). The cells are
    /// hosted by AppKit, so they receive the value instead of inheriting the
    /// window's environment.
    var accent: ThemeAccent = .system
    let actions: EntryRowActions
    let contextActions: EntryContextActions
    /// Reports the complete selection the user made with the mouse. The focus
    /// is the last clicked row, or the previously focused one when AppKit did
    /// not report a click (a keyboard-driven change).
    let onSelectionChange: (ListSelectionChange) -> Void
    let onActivate: (Int64) -> Void
    let onCopy: (Int64) -> Void
    let onFocusChange: (Bool) -> Void
    let onRowBecameVisible: (Int64) -> Void
    /// Whether dragging rows inside the list is allowed to reorder the tab.
    var canReorderByDrag: Bool = false
    /// Reorders the dragged unpinned entries so they land before the target row.
    var onReorderDrag: (Set<Int64>, Int) -> Bool = { _, _ in false }
    /// Lifecycle hooks so the model knows when a drag session is active.
    var onDragSessionBegin: (NSDraggingSession) -> Void = { _ in }
    var onDragSessionEnd: () -> Void = {}
    /// The transient message to show over the top of the list, or nil.
    let banner: NoticeBannerContent?
    let onBannerAction: () -> Void
    let onBannerDismiss: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    static func makeTableView(coordinator: Coordinator) -> EntryTableView {
        let tableView = EntryTableView()
        tableView.dataSource = coordinator
        tableView.delegate = coordinator
        tableView.headerView = nil
        tableView.addTableColumn(NSTableColumn(identifier: Coordinator.columnIdentifier))
        tableView.style = .plain
        tableView.usesAutomaticRowHeights = true
        tableView.rowHeight = 44
        // No zebra stripes, no grid lines, and a transparent background: what
        // shows between the cards is the list's canvas, and each row draws its
        // own card plate inside its bounds.
        tableView.intercellSpacing = .zero
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.backgroundColor = .clear
        tableView.gridStyleMask = []
        tableView.selectionHighlightStyle = .regular
        tableView.allowsEmptySelection = true
        tableView.allowsMultipleSelection = true
        tableView.focusRingType = .default
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        // Rows reorder within the list, drag onto the sidebar to move tabs, and
        // copy out to external apps.
        tableView.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        tableView.setDraggingSourceOperationMask(.copy, forLocal: false)
        tableView.registerForDraggedTypes([EntryDrag.pasteboardType])
        tableView.target = coordinator
        tableView.action = #selector(Coordinator.handleSingleClick(_:))
        tableView.doubleAction = #selector(Coordinator.handleDoubleClick(_:))
        tableView.contextMenuProvider = { [weak coordinator] row in
            coordinator?.contextMenu(for: row)
        }
        tableView.emptyAreaMenuProvider = { [weak coordinator] in
            coordinator?.emptyAreaContextMenu()
        }
        tableView.focusChangeHandler = { [weak coordinator] focused in
            coordinator?.parent.onFocusChange(focused)
        }
        tableView.widthChangeHandler = { [weak coordinator] in
            coordinator?.listWidthChanged()
        }
        return tableView
    }

    func makeNSView(context: Context) -> EntryListScrollView {
        let tableView = Self.makeTableView(coordinator: context.coordinator)
        let scrollView = EntryListScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.keepBannerOnTop()
        scrollView.updateScrollerGutter()
        scrollView.configureCanvas(paletteID: paletteID)
        scrollView.configureBanner(banner, accent: accent, onAction: onBannerAction, onDismiss: onBannerDismiss)

        context.coordinator.attach(to: tableView)
        return scrollView
    }

    func updateNSView(_ scrollView: EntryListScrollView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.applyRows()
        context.coordinator.applyPalette()
        scrollView.configureCanvas(paletteID: paletteID)
        scrollView.configureBanner(banner, accent: accent, onAction: onBannerAction, onDismiss: onBannerDismiss)
    }

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuItemValidation {
        static let columnIdentifier = NSUserInterfaceItemIdentifier("CopyQmacEntryColumn")
        static let cellIdentifier = NSUserInterfaceItemIdentifier("CopyQmacEntryCell")

        var parent: EntryListView
        private weak var tableView: EntryTableView?
        private var rowIDs: [Int64] = []
        private var lastRows: [EntryRow] = []
        private var appliedRowsRevision = -1
        private var appliedLanguage: AppLanguage?
        /// The font the realized cells were configured with, so a preference
        /// change reaches rows that are already on screen.
        private var appliedFont: NSFont?
        private var appliedMaxTextLines: Int?
        private var appliedPaletteID: ThemePaletteID?
        /// The accent the visible cells were configured with.
        private var appliedAccent: ThemeAccent?
        private var cancellables: [Any] = []
        /// Set while a deferred re-measure of the visible rows is pending.
        private var isRemeasureScheduled = false
        /// Set while a deferred redraw at a new width is pending.
        private var isWidthRefreshScheduled = false
        /// Set while the list itself is being updated, so AppKit's selection
        /// notification is not mistaken for a user selection.
        private var isApplyingSelection = false
        private var clickActivationPolicy = ClickActivationPolicy()

        init(parent: EntryListView) {
            self.parent = parent
        }

        deinit {
            for observer in cancellables.compactMap({ $0 as? NSObjectProtocol }) {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        func applyPalette() {
            guard appliedPaletteID != parent.paletteID || appliedAccent != parent.accent else { return }
            appliedPaletteID = parent.paletteID
            appliedAccent = parent.accent
            guard let tableView else { return }
            tableView.enumerateAvailableRowViews { rowView, _ in
                (rowView as? ThemeSelectionTableRowView)?.paletteID = parent.paletteID
            }
            // The row view draws the selection fill from the palette, and the
            // cell's own content draws the pin in the accent, so a palette
            // change has to reach both without waiting for the next data change.
            refreshVisibleRows(in: tableView)
        }

        func attach(to tableView: EntryTableView) {
            self.tableView = tableView
            cancellables = [
                parent.selection.$snapshot.sink { [weak self] snapshot in
                    guard let self, let tableView = self.tableView else { return }
                    self.applySelection(snapshot, in: tableView)
                },
                parent.selection.$revealRequest.sink { [weak self] _ in
                    guard let self, let tableView = self.tableView,
                          let focus = parent.selection.focusedEntryID,
                          let row = parent.rows.firstIndex(where: { $0.id == focus })
                    else { return }
                    tableView.scrollRowToVisible(row)
                    self.notifyVisibleRows()
                },
            ]
            if let clipView = tableView.enclosingScrollView?.contentView {
                clipView.postsBoundsChangedNotifications = true
                cancellables.append(
                    NotificationCenter.default.addObserver(
                        forName: NSView.boundsDidChangeNotification,
                        object: clipView,
                        queue: .main
                    ) { [weak self] _ in
                        MainActor.assumeIsolated { self?.notifyVisibleRows() }
                    }
                )
            }
        }

        /// Asks the model to prepare the rows the user can see. Off-screen rows
        /// keep their placeholder and cost nothing until they scroll in.
        private func notifyVisibleRows() {
            guard let tableView else { return }
            let visible = tableView.rows(in: tableView.visibleRect)
            guard visible.length > 0 else { return }
            for row in visible.lowerBound..<visible.upperBound {
                guard parent.rows.indices.contains(row) else { continue }
                parent.onRowBecameVisible(parent.rows[row].id)
            }
        }

        /// Reconfigures the table after the row models changed.
        ///
        /// Rebuilding the rows is a data event (capture, delete, filter); a
        /// selection change never gets here.
        func applyRows() {
            guard let tableView else { return }
            let newIDs = parent.rows.map(\.id)
            let languageChanged = parent.language != appliedLanguage
            appliedLanguage = parent.language
            let fontChanged = appliedFont != parent.font
            appliedFont = parent.font
            let maxTextLinesChanged = appliedMaxTextLines != parent.maxTextLines
            appliedMaxTextLines = parent.maxTextLines
            if newIDs == rowIDs {
                var needsRefresh = false
                if parent.rowsRevision != appliedRowsRevision {
                    appliedRowsRevision = parent.rowsRevision
                    let changed = RowHeightInvalidation.changedRows(from: lastRows, to: parent.rows)
                    lastRows = parent.rows
                    invalidateRowHeights(changed, in: tableView)
                    needsRefresh = true
                }
                if fontChanged || maxTextLinesChanged {
                    invalidateRowHeights(IndexSet(integersIn: 0..<tableView.numberOfRows), in: tableView)
                    needsRefresh = true
                }
                if needsRefresh {
                    refreshVisibleRows(in: tableView)
                    notifyVisibleRows()
                } else if languageChanged {
                    refreshVisibleRows(in: tableView)
                }
                return
            }
            rowIDs = newIDs
            lastRows = parent.rows
            appliedRowsRevision = parent.rowsRevision
            if tableView.bounds.width > 0 && abs(tableView.rect(ofColumn: 0).width - tableView.bounds.width) >= 0.5 {
                tableView.sizeLastColumnToFit()
            }
            isApplyingSelection = true
            tableView.reloadData()
            isApplyingSelection = false
            applySelection(parent.selection.snapshot, in: tableView)
            notifyVisibleRows()
        }

        /// Reconfigures the visible cells after the row models changed.
        ///
        /// Configuring a cell replaces the SwiftUI row inside it, which can
        /// change how tall the row needs to be: a row that was still drawing the
        /// placeholder when AppKit measured it now draws two lines, or an image
        /// row's thumbnail arrived. AppKit keeps the height it measured for a
        /// row, so without asking it to measure the row again the cell would clip
        /// the taller content - and the row centers its content vertically, which
        /// clips the first line's top. `RowHeightPolicy` owns the decision.
        private func refreshVisibleRows(in tableView: NSTableView) {
            configureVisibleRows(in: tableView)
            scheduleRemeasure(ofVisibleRowsIn: tableView)
        }

        /// Hands the visible cells their current row model at the current width.
        private func configureVisibleRows(in tableView: NSTableView) {
            let visible = tableView.rows(in: tableView.visibleRect)
            guard visible.length > 0 else { return }
            let width = Self.contentWidth(in: tableView)
            for row in visible.lowerBound..<visible.upperBound {
                guard parent.rows.indices.contains(row),
                      let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? EntryCellView
                else { continue }
                cell.configure(
                    row: parent.rows[row],
                    actions: parent.actions,
                    language: parent.language,
                    width: width,
                    font: parent.font,
                    maxTextLines: parent.maxTextLines,
                    accent: parent.accent,
                    isSelected: tableView.selectedRowIndexes.contains(row)
                )
            }
        }

        /// Asks AppKit to measure the visible rows again, once the reconfigured
        /// cells have taken effect.
        ///
        /// Setting a hosting view's root view takes effect on SwiftUI's next
        /// update pass, so a cell fitted in the same turn still reports the old
        /// content's height. Measuring after the turn gives the height the row
        /// actually needs, which is what AppKit then stores for it.
        private func scheduleRemeasure(ofVisibleRowsIn tableView: NSTableView) {
            guard !isRemeasureScheduled else { return }
            isRemeasureScheduled = true
            DispatchQueue.main.async { [weak self, weak tableView] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isRemeasureScheduled = false
                    guard let tableView else { return }
                    self.remeasureVisibleRows(in: tableView)
                }
            }
        }

        private func remeasureVisibleRows(in tableView: NSTableView) {
            let visible = tableView.rows(in: tableView.visibleRect)
            guard visible.length > 0 else { return }
            var rowsNeedingMeasurement = IndexSet()
            for row in visible.lowerBound..<visible.upperBound {
                guard let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? EntryCellView
                else { continue }
                if RowHeightPolicy.needsRemeasure(
                    contentHeight: cell.preferredHeight,
                    rowHeight: tableView.rect(ofRow: row).height
                ) {
                    rowsNeedingMeasurement.insert(row)
                }
            }
            if !rowsNeedingMeasurement.isEmpty {
                tableView.noteHeightOfRows(withIndexesChanged: rowsNeedingMeasurement)
            }
        }

        /// The width a row's content is drawn in: the column the table draws.
        private static func contentWidth(in tableView: NSTableView) -> CGFloat {
            let columnWidth = tableView.rect(ofColumn: 0).width
            return columnWidth > 0 ? columnWidth : tableView.bounds.width
        }

        /// The list changed width, so every row draws at a new width and may
        /// wrap differently. Reconfiguring changes the SwiftUI hierarchy, so it
        /// waits for the next turn instead of running inside the table's own
        /// layout pass, and a drag's many frame changes collapse into one pass.
        func listWidthChanged() {
            guard !isWidthRefreshScheduled else { return }
            isWidthRefreshScheduled = true
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isWidthRefreshScheduled = false
                    guard let tableView = self.tableView else { return }
                    tableView.sizeLastColumnToFit()
                    self.configureVisibleRows(in: tableView)
                    self.invalidateRowHeights(
                        IndexSet(integersIn: 0..<tableView.numberOfRows),
                        in: tableView
                    )
                    tableView.needsLayout = true
                    tableView.needsDisplay = true
                    self.scheduleRemeasure(ofVisibleRowsIn: tableView)
                }
            }
        }

        private func invalidateRowHeights(_ rows: IndexSet, in tableView: NSTableView) {
            guard !rows.isEmpty else { return }
            tableView.noteHeightOfRows(withIndexesChanged: rows)
        }

        /// Moves the table's selection to the model's snapshot without
        /// reporting it back as a user selection. Scrolls only when the focused
        /// row is not fully inside the viewport, so clicking a visible row and
        /// arrowing inside the viewport never cause a scroll or a relayout.
        private func applySelection(_ snapshot: SelectionState.Snapshot, in tableView: NSTableView) {
            guard let table = tableView as? EntryTableView else { return }
            isApplyingSelection = true

            let selectedRows: IndexSet
            if snapshot.ids.isEmpty {
                selectedRows = IndexSet()
            } else {
                var indexByID: [Int64: Int] = [:]
                indexByID.reserveCapacity(parent.rows.count)
                for (index, row) in parent.rows.enumerated() {
                    indexByID[row.id] = index
                }
                selectedRows = IndexSet(snapshot.ids.compactMap { indexByID[$0] })
            }
            if tableView.selectedRowIndexes != selectedRows {
                tableView.selectRowIndexes(selectedRows, byExtendingSelection: false)
            }

            if let focus = snapshot.focus,
               let focusRow = parent.rows.firstIndex(where: { $0.id == focus })
            {
                let visibleRange = fullyVisibleRows(in: tableView)
                if SelectionRevealPolicy.rowToReveal(selectedRow: focusRow, visibleRows: visibleRange) != nil {
                    table.scrollRowToVisible(focusRow)
                }
            }
            isApplyingSelection = false
        }

        private func fullyVisibleRows(in tableView: NSTableView) -> Range<Int> {
            let visibleRect = tableView.visibleRect
            let rows = tableView.rows(in: visibleRect)
            guard rows.length > 0 else { return 0..<0 }
            var first = max(rows.location, 0)
            var last = min(rows.location + rows.length, tableView.numberOfRows)
            while first < last, tableView.rect(ofRow: first).minY < visibleRect.minY {
                first += 1
            }
            while last > first, tableView.rect(ofRow: last - 1).maxY > visibleRect.maxY {
                last -= 1
            }
            return first..<last
        }

        // MARK: Data source

        func numberOfRows(in tableView: NSTableView) -> Int {
            parent.rows.count
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard parent.rows.indices.contains(row) else { return nil }
            let cell = tableView.makeView(withIdentifier: Self.cellIdentifier, owner: self) as? EntryCellView
                ?? EntryCellView(identifier: Self.cellIdentifier)
            cell.configure(
                row: parent.rows[row],
                actions: parent.actions,
                language: parent.language,
                width: Self.contentWidth(in: tableView),
                font: parent.font,
                maxTextLines: parent.maxTextLines,
                accent: parent.accent,
                isSelected: tableView.selectedRowIndexes.contains(row)
            )
            return cell
        }

        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            let rowView = ThemeSelectionTableRowView()
            rowView.paletteID = parent.paletteID
            return rowView
        }

        func tableView(_ tableView: NSTableView, didAdd rowView: NSTableRowView, forRow row: Int) {
            guard parent.rows.indices.contains(row) else { return }
            parent.onRowBecameVisible(parent.rows[row].id)
        }

        // MARK: Selection

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !isApplyingSelection, let tableView else { return }
            let ids = Set(tableView.selectedRowIndexes.compactMap { row -> Int64? in
                guard parent.rows.indices.contains(row) else { return nil }
                return parent.rows[row].id
            })
            // AppKit has already reset `clickedRow` by the time it posts this
            // notification for a modifier click, so use the row captured before
            // the table handled the mouse-down.
            let clickedRow = tableView.clickedRowForSelection
            let clickedID = parent.rows.indices.contains(clickedRow)
                ? parent.rows[clickedRow].id
                : nil
            let focus: Int64?
            if ids.isEmpty {
                focus = nil
            } else if let clickedID, ids.contains(clickedID) {
                focus = clickedID
            } else if let current = parent.selection.focusedEntryID, ids.contains(current) {
                focus = current
            } else {
                focus = tableView.selectedRowIndexes.first.flatMap { row in
                    parent.rows.indices.contains(row) ? parent.rows[row].id : nil
                }
            }
            parent.onSelectionChange(
                ListSelectionChange(
                    clickedID: clickedID,
                    ids: ids,
                    focus: focus,
                    extending: (NSApp.currentEvent?.modifierFlags ?? []).contains(.shift),
                    command: (NSApp.currentEvent?.modifierFlags ?? []).contains(.command)
                )
            )
        }

        // MARK: Dragging rows onto a tab or external apps

        func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
            guard parent.rows.indices.contains(row) else { return nil }
            let entryID = parent.rows[row].id
            let item = NSPasteboardItem()
            item.setString(String(entryID), forType: EntryDrag.pasteboardType)

            if let entry = parent.actions.entry(entryID) {
                PasteboardBridge.attachDragTypes(from: entry.flavours, to: item)
            }
            return item
        }

        func tableView(
            _ tableView: NSTableView,
            draggingSession session: NSDraggingSession,
            willBeginAt screenPoint: NSPoint,
            forRowIndexes rowIndexes: IndexSet
        ) {
            // A drop onto a tab moves the selection, and the rows a drag
            // carries are the rows the table has selected. Report them here so
            // the model is holding the dragged set before any drop acts on it,
            // whether or not the mouse-down selection change already reached
            // it.
            parent.onDragSessionBegin(session)
            reportDraggedRows(rowIndexes, in: tableView as? EntryTableView)
            let pasteboard = session.draggingPasteboard
            let entries = rowIndexes.compactMap { row -> ClipboardEntry? in
                guard parent.rows.indices.contains(row) else { return nil }
                return parent.actions.entry(parent.rows[row].id)
            }
            PasteboardBridge.writeDragData(for: entries, to: pasteboard)
            attachFilePromises(for: entries, to: pasteboard)
        }

        /// Reports the rows a drag is carrying as the selection the drop acts
        /// on.
        ///
        /// The dragged set is the table's selection, so a drag that starts on
        /// one row of a multi-selection keeps the whole selection, while a drag
        /// on a row outside it replaces the selection with that row. The row
        /// under the pointer becomes the focus, and no click is reported
        /// because the rows are reported as they are.
        private func reportDraggedRows(_ rowIndexes: IndexSet, in tableView: EntryTableView?) {
            let ids = Set(rowIndexes.compactMap { row -> Int64? in
                parent.rows.indices.contains(row) ? parent.rows[row].id : nil
            })
            guard !ids.isEmpty else { return }
            let clickedRow = tableView?.clickedRowForSelection ?? -1
            let clickedID = parent.rows.indices.contains(clickedRow)
                ? parent.rows[clickedRow].id
                : nil
            let focus = clickedID.flatMap { ids.contains($0) ? $0 : nil }
                ?? rowIndexes.first.flatMap { row -> Int64? in
                    parent.rows.indices.contains(row) ? parent.rows[row].id : nil
                }
            parent.onSelectionChange(
                ListSelectionChange(
                    clickedID: nil,
                    ids: ids,
                    focus: focus,
                    extending: false,
                    command: false
                )
            )
        }

        func tableView(
            _ tableView: NSTableView,
            draggingSession session: NSDraggingSession,
            endedAt screenPoint: NSPoint,
            operation: NSDragOperation
        ) {
            // The drag consumes the mouse-up that ends it, so this is the only
            // place that can drop the row recorded at mouse-down.
            (tableView as? EntryTableView)?.clearMouseDownRow()
            parent.onDragSessionEnd()
        }

        static func draggedEntryIDs(from pasteboard: NSPasteboard) -> Set<Int64> {
            guard let items = pasteboard.pasteboardItems else { return [] }
            return Set(items.compactMap { item in
                item.string(forType: EntryDrag.pasteboardType).flatMap(Int64.init)
            })
        }

        func tableView(
            _ tableView: NSTableView,
            validateDrop info: NSDraggingInfo,
            proposedRow row: Int,
            proposedDropOperation dropOperation: NSTableView.DropOperation
        ) -> NSDragOperation {
            guard info.draggingSource as? NSTableView === tableView else { return [] }
            guard parent.canReorderByDrag else { return [] }
            let draggedIDs = Self.draggedEntryIDs(from: info.draggingPasteboard)
            guard !draggedIDs.isEmpty else { return [] }

            var targetRow = row
            if dropOperation == .on, parent.rows.indices.contains(row) {
                let point = tableView.convert(info.draggingLocation, from: nil)
                let rowRect = tableView.rect(ofRow: row)
                targetRow = point.y > rowRect.midY ? row + 1 : row
            }

            let order = parent.rows.map(\.id)
            let pinned = Dictionary(uniqueKeysWithValues: parent.rows.map { ($0.id, $0.pinned) })
            guard ItemReorderPolicy.canDropByDrag(
                order: order,
                pinned: pinned,
                draggedIDs: draggedIDs,
                toRow: targetRow
            ) else { return [] }

            if dropOperation != .above || targetRow != row {
                tableView.setDropRow(targetRow, dropOperation: .above)
            }
            return .move
        }

        func tableView(
            _ tableView: NSTableView,
            acceptDrop info: NSDraggingInfo,
            row: Int,
            dropOperation: NSTableView.DropOperation
        ) -> Bool {
            guard info.draggingSource as? NSTableView === tableView else { return false }
            guard parent.canReorderByDrag else { return false }
            let draggedIDs = Self.draggedEntryIDs(from: info.draggingPasteboard)
            guard !draggedIDs.isEmpty else { return false }
            return parent.onReorderDrag(draggedIDs, row)
        }

        /// Adds one file promise per dragged entry so a drop on Finder writes
        /// the entry's own bytes as a real file. The promise types are appended
        /// beside the standard representations already on the pasteboard:
        /// internal tab drops keep reading their own type, and other apps keep
        /// their text, rich-text, and image data.
        private func attachFilePromises(for entries: [ClipboardEntry], to pasteboard: NSPasteboard) {
            let providers = EntryFilePromises.providers(for: entries)
            guard !providers.isEmpty else { return }
            pasteboard.writeObjects(providers)
        }

        // A single click activates immediately when configured. Click-sequence
        // suppression ensures that a rapid double click on the same row performs
        // only one activation in total.
        @objc func handleSingleClick(_ sender: Any?) {
            guard parent.singleClickActivates else { return }
            // Command and Shift are selection gestures, not activation. With
            // the single-click preference on, toggling or extending must not
            // also paste the clicked row.
            let modifiers = (NSApp.currentEvent?.modifierFlags ?? [])
                .intersection(.deviceIndependentFlagsMask)
            guard !modifiers.contains(.command), !modifiers.contains(.shift) else { return }
            guard let tableView, parent.rows.indices.contains(tableView.clickedRow) else { return }
            let row = tableView.clickedRow
            let event = NSApp.currentEvent
            let clickCount = event?.clickCount ?? 1
            let timestamp = event?.timestamp ?? ProcessInfo.processInfo.systemUptime
            clickActivationPolicy.doubleClickInterval = NSEvent.doubleClickInterval
            guard clickActivationPolicy.shouldActivate(
                row: row,
                clickCount: clickCount,
                at: timestamp,
                singleClickActivates: parent.singleClickActivates
            ) else { return }
            parent.onActivate(parent.rows[row].id)
        }

        // Double-clicking always activates unless this click sequence already
        // activated the row on its initial single click.
        @objc func handleDoubleClick(_ sender: Any?) {
            guard let tableView, parent.rows.indices.contains(tableView.clickedRow) else { return }
            let row = tableView.clickedRow
            let event = NSApp.currentEvent
            let clickCount = max(2, event?.clickCount ?? 2)
            let timestamp = event?.timestamp ?? ProcessInfo.processInfo.systemUptime
            clickActivationPolicy.doubleClickInterval = NSEvent.doubleClickInterval
            guard clickActivationPolicy.shouldActivate(
                row: row,
                clickCount: clickCount,
                at: timestamp,
                singleClickActivates: parent.singleClickActivates
            ) else { return }
            parent.onActivate(parent.rows[row].id)
        }

        // MARK: Context menu

        func contextMenu(for row: Int) -> NSMenu? {
            guard parent.rows.indices.contains(row) else { return nil }
            let entry = parent.rows[row]
            let language = parent.language
            let menu = NSMenu()
            menu.addItem(item(
                Localization.string(.menuItemNewItem, language: language),
                action: #selector(contextNewItem(_:)),
                entryID: entry.id,
                keyEquivalent: "n"
            ))
            menu.addItem(item(
                Localization.string(.menuItemEditItem, language: language),
                action: #selector(contextEditItem(_:)),
                entryID: entry.id,
                keyEquivalent: String(UnicodeScalar(NSF2FunctionKey)!),
                modifierMask: []
            ))
            if parent.contextActions.canRemoveStyle(entry.id) {
                menu.addItem(item(
                    Localization.string(.menuItemRemoveStyle, language: language),
                    action: #selector(contextRemoveStyle(_:)),
                    entryID: entry.id
                ))
            }
            menu.addItem(.separator())
            menu.addItem(item(
                Localization.string(.menuItemActivate, language: language),
                action: #selector(contextActivate(_:)),
                entryID: entry.id,
                keyEquivalent: "\r",
                modifierMask: []
            ))
            menu.addItem(item(
                Localization.string(.contextCopyToClipboard, language: language),
                action: #selector(contextCopy(_:)),
                entryID: entry.id,
                keyEquivalent: "c"
            ))
            menu.addItem(.separator())
            menu.addItem(item(
                Localization.string(entry.pinned ? .menuItemUnpin : .menuItemPin, language: language),
                action: #selector(contextTogglePin(_:)),
                entryID: entry.id,
                keyEquivalent: "p"
            ))
            let removeTitle = parent.selection.selectedEntryIDs.count > 1
                ? Localization.format(
                    .dialogRemoveItemsTitlePlural,
                    language: language,
                    parent.selection.selectedEntryIDs.count
                )
                : Localization.string(.menuItemRemove, language: language)
            menu.addItem(item(
                removeTitle,
                action: #selector(contextRemoveSelection(_:)),
                entryID: entry.id,
                keyEquivalent: "\u{8}"
            ))
            return menu
        }

        func emptyAreaContextMenu() -> NSMenu? {
            let menu = NSMenu()
            menu.addItem(item(
                Localization.string(.menuItemNewItem, language: parent.language),
                action: #selector(contextNewItem(_:)),
                entryID: -1,
                keyEquivalent: "n"
            ))
            return menu
        }

        private func item(
            _ title: String,
            action: Selector,
            entryID: Int64,
            keyEquivalent: String = "",
            modifierMask: NSEvent.ModifierFlags = [.command]
        ) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
            if !keyEquivalent.isEmpty {
                item.keyEquivalentModifierMask = modifierMask
            }
            item.target = self
            item.representedObject = NSNumber(value: entryID)
            return item
        }

        private func entryID(for sender: NSMenuItem) -> Int64? {
            (sender.representedObject as? NSNumber)?.int64Value
        }

        @objc private func contextNewItem(_ sender: NSMenuItem) {
            parent.contextActions.newItem()
        }

        @objc private func contextEditItem(_ sender: NSMenuItem) {
            guard let id = entryID(for: sender) else { return }
            parent.contextActions.editItem(id)
        }

        @objc private func contextRemoveStyle(_ sender: NSMenuItem) {
            guard let id = entryID(for: sender) else { return }
            parent.contextActions.removeStyle(id)
        }

        @objc private func contextActivate(_ sender: NSMenuItem) {
            guard let id = entryID(for: sender) else { return }
            parent.onActivate(id)
        }

        @objc private func contextCopy(_ sender: NSMenuItem) {
            guard let id = entryID(for: sender) else { return }
            parent.onCopy(id)
        }

        @objc private func contextTogglePin(_ sender: NSMenuItem) {
            guard let id = entryID(for: sender) else { return }
            parent.actions.togglePin(id)
        }

        @objc private func contextRemoveSelection(_ sender: NSMenuItem) {
            parent.contextActions.removeSelection()
        }

        func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
            switch menuItem.action {
            case #selector(contextNewItem(_:)):
                return parent.contextActions.canCreateNewItem()
            case #selector(contextEditItem(_:)):
                guard let id = entryID(for: menuItem) else { return false }
                let availability = parent.contextActions.editItemAvailability(id)
                menuItem.title = availability.title
                return availability.isEnabled
            case #selector(contextRemoveStyle(_:)):
                guard let id = entryID(for: menuItem) else { return false }
                return parent.contextActions.canRemoveStyle(id)
            default:
                return true
            }
        }
    }
}

// MARK: - Cell

/// One row's SwiftUI content with the accent its subtree draws.
///
/// The cell's hosting view is created by AppKit, so it does not inherit the
/// window's SwiftUI environment; publishing the accent explicitly is what makes
/// a palette change reach a row that is already on screen.
private struct EntryRowHostedContent: View {
    let content: EntryRowContent
    let accent: ThemeAccent

    var body: some View {
        content.environment(\.themeAccent, accent)
    }
}

/// A reused cell that hosts one SwiftUI row.
private final class EntryCellView: NSTableCellView, SelectionDisplayUpdating {
    private let hosting: NSHostingView<EntryRowHostedContent>
    private var currentRow: EntryRow = .placeholder
    private var currentActions: EntryRowActions = .none
    private var currentLanguage: AppLanguage = .english
    private var currentWidth: CGFloat = 0
    private var currentFont: NSFont?
    private var currentMaxTextLines: Int = EntryRowMetrics.defaultMaxTextLines
    private var currentAccent: ThemeAccent = .system
    private var currentIsSelected = false

    init(identifier: NSUserInterfaceItemIdentifier) {
        hosting = NSHostingView(
            rootView: EntryRowHostedContent(
                content: EntryRowContent(
                    row: .placeholder,
                    actions: .none,
                    language: .english,
                    width: 0,
                    font: nil
                ),
                accent: .system
            )
        )
        super.init(frame: .zero)
        self.identifier = identifier
        hosting.translatesAutoresizingMaskIntoConstraints = false
        hosting.setContentHuggingPriority(.defaultLow, for: .horizontal)
        addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: trailingAnchor),
            hosting.topAnchor.constraint(equalTo: topAnchor),
            hosting.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(
        row: EntryRow,
        actions: EntryRowActions,
        language: AppLanguage,
        width: CGFloat,
        font: NSFont?,
        maxTextLines: Int = EntryRowMetrics.defaultMaxTextLines,
        accent: ThemeAccent = .system,
        isSelected: Bool = false
    ) {
        currentRow = row
        currentActions = actions
        currentLanguage = language
        currentWidth = width
        currentFont = font
        currentMaxTextLines = maxTextLines
        currentAccent = accent
        currentIsSelected = isSelected
        updateHostedContent()
    }

    func updateSelectionDisplay(_ isSelected: Bool) {
        guard currentIsSelected != isSelected else { return }
        currentIsSelected = isSelected
        updateHostedContent()
    }

    private func updateHostedContent() {
        hosting.rootView = EntryRowHostedContent(
            content: EntryRowContent(
                row: currentRow,
                actions: currentActions,
                language: currentLanguage,
                width: currentWidth,
                font: currentFont,
                maxTextLines: currentMaxTextLines,
                isSelected: currentIsSelected
            ),
            accent: currentAccent
        )
    }

    /// The height this row's content needs at the width it was configured with.
    ///
    /// The hosting view fills the cell, so the cell's fitting height is the
    /// height of the SwiftUI row exactly; the table asks for this after a
    /// reconfigure to keep the row's remembered height in step with its content.
    var preferredHeight: CGFloat { fittingSize.height }

    /// The drag image carries the card plate, not just the text and icon the
    /// cell hosts.
    ///
    /// `NSTableView` snapshots each cell view to build the drag image, so the
    /// cell - not the row view that draws the card - is the view whose snapshot
    /// can include the plate. Rendering the row view's card rect keeps the card
    /// drawing in `ThemeSelectionTableRowView` (one place that decides what a
    /// card looks like) and costs one snapshot per drag, not a redrawn plate in
    /// the SwiftUI content on every frame.
    override var draggingImageComponents: [NSDraggingImageComponent] {
        guard let rowView = superview as? ThemeSelectionTableRowView else {
            return super.draggingImageComponents
        }
        let cardRect = rowView.cardRect
        guard cardRect.width > 1, cardRect.height > 1,
              let rep = rowView.bitmapImageRepForCachingDisplay(in: cardRect)
        else {
            return super.draggingImageComponents
        }
        rowView.cacheDisplay(in: cardRect, to: rep)
        let image = NSImage(size: cardRect.size)
        image.addRepresentation(rep)
        let component = NSDraggingImageComponent(key: .icon)
        component.contents = image
        component.frame = convert(cardRect, from: rowView)
        return [component]
    }
}

// MARK: - Scroll view

/// The list's scroll view, with the window's transient banner floating over the
/// top rows.
///
/// The banner is an ordinary AppKit subview of this scroll view, not a SwiftUI
/// overlay: that is what makes it genuinely click-through. A point the banner
/// does not claim (everything except its own buttons, see
/// `NoticeBannerView.hitTest(_:)`) falls through the AppKit hit-test chain to the
/// clip view and the row under the pointer, so the list keeps responding while a
/// message is on screen.
final class EntryListScrollView: NSScrollView {
    let banner = NoticeBannerView()

    /// Gap between the banner and the edges of the list.
    private static let inset: CGFloat = 12

    /// The palette whose accent tints the canvas the cards sit on.
    private var canvasPaletteID: ThemePaletteID = .system {
        didSet {
            if oldValue != canvasPaletteID { needsDisplay = true }
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // The list owns its insets: the rows reserve the overlay scroller's
        // gutter themselves, and the window this list sits in has no title bar
        // or safe area overlapping it for AppKit to compensate.
        automaticallyAdjustsContentInsets = false
        clipsToBounds = true
        // The list is a canvas of cards, not a panel: the table is transparent,
        // and this tint is what shows through the margins and the 4 pt gaps.
        drawsBackground = false
        addSubview(banner)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(preferredScrollerStyleDidChange),
            name: NSScroller.preferredScrollerStyleDidChangeNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override var scrollerStyle: NSScroller.Style {
        didSet {
            guard oldValue != scrollerStyle else { return }
            updateScrollerGutter()
            needsLayout = true
        }
    }

    /// The right content inset that keeps the rows clear of the overlay
    /// scroller: exactly the scroller's width, 17 pt on macOS 26. The legacy
    /// style already reserves a column of its own, so it gets no inset - adding
    /// both would double the gap.
    static func overlayScrollerInset(for style: NSScroller.Style) -> CGFloat {
        guard style == .overlay else { return 0 }
        return NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)
    }

    /// Cancels `contentInsets.right` for the vertical scroller itself: AppKit's
    /// `tile()` shifts the overlay scroller left by `contentInsets.right` too,
    /// which would leave an empty strip right of the scrollbar and pull the
    /// knob back over the cards.
    static func overlayScrollerRightInset(for style: NSScroller.Style) -> CGFloat {
        let gutter = overlayScrollerInset(for: style)
        return gutter == 0 ? 0 : -gutter
    }

    /// Applies the gutter the current scroller style needs.
    func updateScrollerGutter() {
        let gutter = Self.overlayScrollerInset(for: scrollerStyle)
        let scrollerRight = Self.overlayScrollerRightInset(for: scrollerStyle)
        guard abs(contentInsets.right - gutter) >= 0.5
            || abs(scrollerInsets.right - scrollerRight) >= 0.5
        else { return }
        var insets = contentInsets
        insets.right = gutter
        contentInsets = insets
        var trailingScrollerInsets = scrollerInsets
        trailingScrollerInsets.right = scrollerRight
        scrollerInsets = trailingScrollerInsets
    }

    @objc private func preferredScrollerStyleDidChange() {
        updateScrollerGutter()
        needsLayout = true
    }

    /// Paints the canvas the cards sit on.
    ///
    /// A borderless translucent plate needs a tinted surface under it to read as
    /// a plate: on the bare window the cards vanished into the background in
    /// light mode. The canvas uses the prototype's 180-degree translucent
    /// gradient over the window surface so the window's glass still shows
    /// through, and it is the same for every row - the gaps and the margins
    /// are the only places it is visible.
    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let windowBg = DesignTokens.Colors.resolvedWindowBackgroundNSColor(appearance: effectiveAppearance)
        let gradient: NSGradient?
        if let palette = ThemePalettes.palette(for: canvasPaletteID) {
            let stops = palette.listGradientStops(isDark: dark)
            let c0 = DesignTokens.Colors.colorMix(
                stops.start.nsColor,
                fraction: dark ? 0.40 : 0.07,
                over: windowBg,
                backgroundOpacity: dark ? 0.46 : 0.54
            )
            let c1 = DesignTokens.Colors.colorMix(
                stops.mid.nsColor,
                fraction: dark ? 0.18 : 0.075,
                over: windowBg,
                backgroundOpacity: dark ? 0.44 : 0.50
            )
            let c2 = DesignTokens.Colors.colorMix(
                stops.end.nsColor,
                fraction: dark ? 0.11 : 0.13,
                over: windowBg,
                backgroundOpacity: dark ? 0.44 : 0.50
            )
            let locations: [CGFloat] = [0.0, dark ? 0.55 : 0.50, 1.0]
            gradient = NSGradient(colors: [c0, c1, c2], atLocations: locations, colorSpace: .sRGB)
        } else {
            let accent = DesignTokens.Colors.resolvedAccentNSColor(
                for: canvasPaletteID,
                appearance: effectiveAppearance,
                increaseContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            )
            let startColor = DesignTokens.Colors.colorMix(
                accent,
                fraction: dark ? 0.12 : 0.05,
                over: windowBg,
                backgroundOpacity: dark ? 0.48 : 0.52
            )
            let endColor = DesignTokens.Colors.colorMix(
                accent,
                fraction: dark ? 0.09 : 0.04,
                over: windowBg,
                backgroundOpacity: dark ? 0.44 : 0.48
            )
            gradient = NSGradient(starting: startColor, ending: endColor)
        }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath.clip(dirtyRect.intersection(bounds))
        if let gradient {
            let startPoint = NSPoint(x: bounds.minX, y: isFlipped ? bounds.minY : bounds.maxY)
            let endPoint = NSPoint(x: bounds.minX, y: isFlipped ? bounds.maxY : bounds.minY)
            gradient.draw(from: startPoint, to: endPoint, options: [])
        }
    }

    override func mouseDown(with event: NSEvent) {
        if let tableView = documentView as? EntryTableView {
            let pointInScrollView = convert(event.locationInWindow, from: nil)
            let pointInTable = tableView.convert(event.locationInWindow, from: nil)
            let hitScroller = verticalScroller.map { !$0.isHidden && $0.hitTest(pointInScrollView) != nil } ?? false
            if !hitScroller && !tableView.bounds.contains(pointInTable) {
                tableView.handleCanvasClick()
                return
            }
        }
        super.mouseDown(with: event)
    }

    /// Keeps the canvas in step with the active palette.
    func configureCanvas(paletteID: ThemePaletteID) {
        canvasPaletteID = paletteID
    }

    /// Keeps the banner above the clip view. Setting `documentView` installs the
    /// clip view as a subview, and a subview added later draws on top of the
    /// banner, so the list re-raises it after that.
    func keepBannerOnTop() {
        addSubview(banner, positioned: .above, relativeTo: nil)
    }

    func configureBanner(
        _ content: NoticeBannerContent?,
        accent: ThemeAccent = .system,
        onAction: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        banner.configure(content, accent: accent, onAction: onAction, onDismiss: onDismiss)
        positionBanner()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        updateScrollerGutter()
        super.layout()
        positionBanner()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        positionBanner()
    }

    /// Puts the banner over the top rows, inside the list's own bounds.
    private func positionBanner() {
        let width = max(0, bounds.width - Self.inset * 2)
        guard !banner.isHidden, width > 0 else {
            banner.frame = .zero
            return
        }
        let height = banner.height(forWidth: width)
        let y = isFlipped ? bounds.minY + Self.inset : bounds.maxY - Self.inset - height
        banner.frame = NSRect(
            x: Self.inset,
            y: y,
            width: width,
            height: height
        )
        banner.layout(in: width)
    }
}

// MARK: - Table view

/// Table view that routes right clicks to the row under the pointer and lets
/// the coordinator know whether it holds keyboard focus.
final class EntryTableView: NSTableView {
    var contextMenuProvider: ((Int) -> NSMenu?)?
    var emptyAreaMenuProvider: (() -> NSMenu?)?
    var focusChangeHandler: ((Bool) -> Void)?
    /// Called when the table's width changed, so the rows can be drawn and
    /// measured at the new width.
    var widthChangeHandler: (() -> Void)?

    /// The row under the pointer at mouse-down. AppKit only keeps `clickedRow`
    /// valid for part of the click, so the selection notification reads this
    /// instead. It is cleared once the click sequence ends (or a key starts a
    /// keyboard selection) so keyboard changes are not mistaken for clicks.
    private var mouseDownRow = -1

    /// Set while a canvas click is clearing the selection.
    ///
    /// AppKit's own `clickedRow` still names the row of an earlier click until
    /// the table handles a new mouse-down, and a canvas click never reaches it,
    /// so the selection notification must not read that stale row as the row
    /// the user clicked: doing so would select the row the pointer was beside.
    private var isClearingCanvasSelection = false

    /// The row the user is clicking, falling back to AppKit's own value when
    /// the table changed its selection outside a mouse-down.
    var clickedRowForSelection: Int {
        guard !isClearingCanvasSelection else { return -1 }
        return mouseDownRow >= 0 ? mouseDownRow : clickedRow
    }

    /// Drops the row recorded at mouse-down once the gesture that set it is
    /// over. A drag session consumes the mouse-up that would clear it, so the
    /// drag's own end calls this; otherwise a later keyboard or refresh change
    /// would be read as a click on the row the drag started from.
    func clearMouseDownRow() {
        mouseDownRow = -1
        isClearingCanvasSelection = false
    }

    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = abs(newSize.width - frame.width) >= 0.5
        super.setFrameSize(newSize)
        if widthChanged { widthChangeHandler?() }
    }

    override func drawBackground(inClipRect clipRect: NSRect) {
        guard numberOfRows > 0 else { return }
        let lastRowMaxY = rect(ofRow: numberOfRows - 1).maxY
        let occupiedRect = NSRect(x: bounds.minX, y: 0, width: bounds.width, height: max(0, lastRowMaxY))
        let clipped = clipRect.intersection(occupiedRect)
        guard !clipped.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath.clip(clipped)
        super.drawBackground(inClipRect: clipped)
        NSGraphicsContext.restoreGraphicsState()
    }

    #if COPYQMAC_TESTING
    var invalidatedRowHeights = IndexSet()
    /// Counts the mouse-downs this table handed to AppKit's own click handling,
    /// so a suite can prove a click on a card takes the row-click path and a
    /// click on the canvas never does.
    var rowClickPassthroughs = 0

    override func noteHeightOfRows(withIndexesChanged indexSet: IndexSet) {
        invalidatedRowHeights.formUnion(indexSet)
        super.noteHeightOfRows(withIndexesChanged: indexSet)
    }
    #endif

    func beginMouseDown(at point: NSPoint) {
        mouseDownRow = row(at: point)
        // A new mouse-down ends any canvas gesture the stale `clickedRow` was
        // being hidden from.
        isClearingCanvasSelection = false
    }

    // MARK: - Card-only hit testing

    /// The row whose card plate contains `point`, or nil when the point is on
    /// the canvas: in the margin around the cards, in the gap between two of
    /// them, below the last row, or outside a card's rounded corner.
    ///
    /// AppKit's `row(at:)` answers with the row whose full width contains the
    /// point, which includes every one of those places, so both mouse gestures
    /// ask this instead.
    func cardRow(at point: NSPoint) -> Int? {
        let row = self.row(at: point)
        guard row >= 0,
              let rowView = rowView(atRow: row, makeIfNecessary: false) as? ThemeSelectionTableRowView
        else { return nil }
        return rowView.cardContains(rowView.convert(point, from: self)) ? row : nil
    }

    /// Handles a click on the canvas the way an empty click below the rows is
    /// handled: the selection clears and the list takes the window's focus, but
    /// no row is selected.
    func handleCanvasClick() {
        mouseDownRow = -1
        isClearingCanvasSelection = true
        if !selectedRowIndexes.isEmpty {
            selectRowIndexes(IndexSet(), byExtendingSelection: false)
        }
        // The click still belongs to the list, so the list keeps keyboard focus
        // even though nothing ended up selected.
        if let window, window.firstResponder !== self {
            window.makeFirstResponder(self)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let row = self.row(at: point)
        if row >= 0, cardRow(at: point) == nil {
            // The pointer is beside a row but not on its card. This is a click
            // on the canvas, not on the row: it must not select the row, and a
            // drag begun here must not start a drag session, so the table never
            // handles the mouse-down at all.
            handleCanvasClick()
            return
        }
        beginMouseDown(at: point)
        #if COPYQMAC_TESTING
        rowClickPassthroughs += 1
        #endif
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        // AppKit can post the selection notification while it finishes the
        // click, so let the current event drain before dropping the row.
        DispatchQueue.main.async { [weak self] in
            self?.mouseDownRow = -1
            self?.isClearingCanvasSelection = false
        }
    }

    override func keyDown(with event: NSEvent) {
        clearMouseDownRow()
        super.keyDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let row = self.row(at: point)
        guard row >= 0 else {
            mouseDownRow = -1
            return emptyAreaMenuProvider?()
        }
        guard cardRow(at: point) != nil else {
            // A right click beside a card is a right click on the canvas: it
            // never selects the row it is next to, and it offers the same menu
            // the empty area below the rows does, without touching the
            // selection the menu's commands act on.
            mouseDownRow = -1
            return emptyAreaMenuProvider?()
        }
        // A right click can select the row it opened on. Record that row so
        // the selection notification focuses it too.
        mouseDownRow = row
        // Right clicking inside a multi-selection keeps it, so the menu can act
        // on every highlighted row; right clicking elsewhere selects that row.
        if !selectedRowIndexes.contains(row) {
            selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        return contextMenuProvider?(row)
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { focusChangeHandler?(true) }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted { focusChangeHandler?(false) }
        return accepted
    }
}
