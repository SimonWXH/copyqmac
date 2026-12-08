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

/// The table row view, drawn as one card in the list's canvas.
///
/// The row view is still the full row AppKit lays out - the card is what it
/// draws inside it: `cardRect` insets the plate by the canvas margin on every
/// side, which is where the 10 pt edge margin and the 4 pt gap between cards
/// come from. AppKit measured that `intercellSpacing` cannot do this job (it
/// puts the space inside the row view around the cell, which makes the row
/// height disagree with the content height the table measures), so the gap is
/// part of the row's own drawing and `EntryRowContent` adds the same 2 pt to
/// its vertical padding.
///
/// The plate's fill is translucent, so the tinted canvas behind the list shows
/// through it, and the row keeps the normal label colours when selected: the
/// selection is a translucent accent fill with a crisp 1 pt inner accent ring,
/// not the solid highlight white text would need.
final class ThemeSelectionTableRowView: NSTableRowView {
    var paletteID: ThemePaletteID = .system {
        didSet {
            if oldValue != paletteID {
                needsDisplay = true
            }
        }
    }

    /// The card plate this row draws, in the row view's coordinates.
    var cardRect: NSRect {
        bounds.insetBy(dx: EntryRowMetrics.cardMarginX, dy: EntryRowMetrics.cardMarginY)
    }

    /// The card plate's outline. The rounded corners are part of the hit test:
    /// a click that lands just outside a corner is a click on the canvas, not
    /// on the card.
    var cardPath: NSBezierPath {
        NSBezierPath(
            roundedRect: cardRect,
            xRadius: EntryRowMetrics.cardCornerRadius,
            yRadius: EntryRowMetrics.cardCornerRadius
        )
    }

    /// Whether a point in this row's coordinates lands on the card plate.
    func cardContains(_ point: NSPoint) -> Bool {
        cardPath.contains(point)
    }

    /// The card keeps the normal label colours, selected or not.
    ///
    /// AppKit asks for this to tint the cell's text. A solid native selection
    /// wants white text; this translucent accent fill sits on a light card in
    /// light mode, so the text stays `labelColor` and readable, exactly as the
    /// prototype's selected card does.
    override var interiorBackgroundStyle: NSView.BackgroundStyle {
        .normal
    }

    // MARK: - Hover

    private var isHovered = false {
        didSet {
            if oldValue != isHovered { needsDisplay = true }
        }
    }

    private var cardTrackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        rebuildTrackingArea()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        rebuildTrackingArea()
    }

    /// Tracks the card, not the row: the margin around the plate is canvas, and
    /// a pointer there must not light the card up.
    private func rebuildTrackingArea() {
        if let cardTrackingArea {
            removeTrackingArea(cardTrackingArea)
            self.cardTrackingArea = nil
        }
        let rect = cardRect
        guard rect.width > 0, rect.height > 0 else { return }
        let area = NSTrackingArea(
            rect: rect,
            options: [.mouseEnteredAndExited, .activeInKeyWindow],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        cardTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        super.mouseEntered(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        super.mouseExited(with: event)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        // AppKit recycles row views while scrolling; a recycled row must not
        // keep the hover the row it used to show was under.
        isHovered = false
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { isHovered = false }
    }

    // MARK: - Drawing

    override func drawBackground(in dirtyRect: NSRect) {
        let path = cardPath
        let plate = path.bounds
        guard plate.width > 0, plate.height > 0, plate.intersects(dirtyRect) else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        path.addClip()
        cardFillColor.setFill()
        plate.fill()
        if isHovered && !isSelected {
            hoverTintColor.setFill()
            plate.fill()
        }
        // The 1 pt specular line along the plate's top edge, which is what makes
        // a translucent card read as a raised plate rather than a flat wash.
        specularColor.setFill()
        NSRect(x: plate.minX, y: plate.minY, width: plate.width, height: 1).fill()
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none, isSelected else { return }
        let path = cardPath
        let plate = path.bounds
        guard plate.width > 0, plate.height > 0, plate.intersects(dirtyRect) else { return }

        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        selectionFillColor.setFill()
        plate.fill()
        NSGraphicsContext.restoreGraphicsState()

        // The inner accent ring: 1 pt inside the plate, so it reads as an
        // edge highlight instead of a border that grows the card.
        let radius = max(0, EntryRowMetrics.cardCornerRadius - 0.5)
        let ring = NSBezierPath(
            roundedRect: plate.insetBy(dx: 0.5, dy: 0.5),
            xRadius: radius,
            yRadius: radius
        )
        ring.lineWidth = 1
        selectionRingColor.setStroke()
        ring.stroke()
    }

    // MARK: - Palette colours

    private var isDarkAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private var increaseContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    private var accentColor: NSColor {
        DesignTokens.Colors.resolvedAccentNSColor(
            for: paletteID,
            appearance: effectiveAppearance,
            increaseContrast: increaseContrast
        )
    }

    /// The plate's fill: a lighter wash over the canvas, so the card reads as a
    /// raised surface in both appearances. In light mode that is the window
    /// surface at 66%; in dark mode a 6% label wash lifts the card off the
    /// tinted canvas instead of painting a darker block over it.
    private var cardFillColor: NSColor {
        if isDarkAppearance {
            return NSColor.labelColor.withAlphaComponent(0.06)
        }
        return NSColor.windowBackgroundColor.withAlphaComponent(0.66)
    }

    private var hoverTintColor: NSColor {
        accentColor.withAlphaComponent(isDarkAppearance ? 0.15 : 0.10)
    }

    private var selectionFillColor: NSColor {
        DesignTokens.Colors.selectionFillNSColor(
            for: paletteID,
            appearance: effectiveAppearance,
            increaseContrast: increaseContrast,
            isEmphasized: isEmphasized
        )
    }

    private var selectionRingColor: NSColor {
        accentColor.withAlphaComponent(isEmphasized ? 0.62 : 0.38)
    }

    private var specularColor: NSColor {
        NSColor.white.withAlphaComponent(isDarkAppearance ? 0.10 : 0.42)
    }
}
