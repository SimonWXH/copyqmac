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
                        } description: {
                            Text(Localization.string(.emptyStateNoItemsSubtitle, language: lang))
                        } actions: {
                            Button(Localization.string(.emptyStateCreateItem, language: lang)) {
                                model.requestNewItem()
                            }
                            .buttonStyle(.push)
                            .disabled(!model.canCreateNewItem)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ContentUnavailableView {
                            Label(
                                Localization.string(.emptyStateNoMatches, language: lang),
                                systemImage: "magnifyingglass"
                            )
                        } description: {
                            if model.searchText.isEmpty {
                                Text(Localization.string(.emptyStateNoMatchesSubtitle, language: lang))
                            } else {
                                Text(Localization.format(.emptyStateNoMatchesQuerySubtitle, language: lang, model.searchText))
                            }
                        } actions: {
                            Button(Localization.string(.emptyStateClearFilter, language: lang)) {
                                model.searchText = ""
                            }
                            .buttonStyle(.push)
                        }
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
                    canReorderByDrag: model.canReorderEntriesByDrag,
                    onReorderDrag: { ids, row in model.reorderEntriesByDrag(ids, toRow: row) },
                    onDragSessionBegin: { session in model.beginEntryDrag(session: session) },
                    onDragSessionEnd: { model.endEntryDrag() },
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

/// Updates a hosted cell's selection display when its row's selection state
/// changes.
@MainActor
protocol SelectionDisplayUpdating: AnyObject {
    func updateSelectionDisplay(_ isSelected: Bool)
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

    override var isSelected: Bool {
        didSet {
            if oldValue != isSelected {
                needsDisplay = true
                for subview in subviews {
                    (subview as? SelectionDisplayUpdating)?.updateSelectionDisplay(isSelected)
                }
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

    /// Tracks the card, not the row: the margin around the plate is canvas, and
    /// a pointer there must not light the card up. Rebuilds only when the card
    /// rect actually changed.
    private func rebuildTrackingArea() {
        let rect = cardRect
        if let cardTrackingArea, cardTrackingArea.rect == rect {
            return
        }
        if let cardTrackingArea {
            removeTrackingArea(cardTrackingArea)
            self.cardTrackingArea = nil
        }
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
        if isSelected && selectionHighlightStyle != .none {
            // Draw the clamped drop shadow outside the card clip so it lands in
            // the 2 pt bottom margin without being clipped by `path`.
            NSGraphicsContext.saveGraphicsState()
            selectedShadow.set()
            cardFillColor.setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        path.addClip()
        if !(isSelected && selectionHighlightStyle != .none) {
            cardFillColor.setFill()
            plate.fill()
        }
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
        // Keep the 1 pt top specular line uncovered by the selection fill.
        let fillClip = NSRect(
            x: plate.minX,
            y: plate.minY + 1,
            width: plate.width,
            height: max(0, plate.height - 1)
        )
        NSBezierPath.clip(fillClip)
        let (startColor, endColor) = selectionGradientColors
        if let gradient = NSGradient(starting: startColor, ending: endColor) {
            gradient.draw(
                from: NSPoint(x: plate.minX, y: plate.minY),
                to: NSPoint(x: plate.maxX, y: plate.maxY),
                options: []
            )
        } else {
            startColor.setFill()
            plate.fill()
        }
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

        // Re-assert the 1 pt top specular line 1 pt inside the top ring (matching
        // CSS `inset 0 1px 0` inside a 1 px border) so neither the selection
        // fill nor the ring paints over it.
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        specularColor.setFill()
        NSRect(x: plate.minX + 1, y: plate.minY + 1, width: max(0, plate.width - 2), height: 1).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: - Palette colours

    private var isDarkAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private var increaseContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    private var windowBackgroundColor: NSColor {
        DesignTokens.Colors.resolvedWindowBackgroundNSColor(appearance: effectiveAppearance)
    }

    private var accentColor: NSColor {
        DesignTokens.Colors.resolvedAccentNSColor(
            for: paletteID,
            appearance: effectiveAppearance,
            increaseContrast: increaseContrast
        )
    }

    /// The plate's fill: the window surface at 66% (`.system`) or 64% (named
    /// palettes) in light mode, and CanvasText at 6% in dark mode.
    ///
    /// Both fills are translucent veils that only lighten the list canvas, so
    /// the plate stays the brightest of the window, canvas and card layers over
    /// the frosted glass. The dark plate used to premix CanvasText 6% over the
    /// window surface at 38%; that premix is a fixed grey (luminance 0.0246),
    /// while the canvas is a tint over the glass and follows whatever is behind
    /// the window (the layer test measured 0.0297), so the plate could sit
    /// below the canvas it is supposed to be a plate on.
    private var cardFillColor: NSColor {
        if isDarkAppearance {
            return DesignTokens.Colors.resolvedLabelNSColor(appearance: effectiveAppearance)
                .withAlphaComponent(0.06)
        }
        let opacity: CGFloat = paletteID == .system ? 0.66 : 0.64
        return windowBackgroundColor.withAlphaComponent(opacity)
    }

    private var hoverTintColor: NSColor {
        if let palette = ThemePalettes.palette(for: paletteID) {
            let stops = palette.listGradientStops(isDark: isDarkAppearance)
            let stopColor = (isDarkAppearance ? stops.end : stops.mid).nsColor
            return stopColor.withAlphaComponent(0.13)
        }
        return accentColor.withAlphaComponent(isDarkAppearance ? 0.15 : 0.10)
    }

    var selectionGradientColors: (NSColor, NSColor) {
        let emphasisScale: CGFloat = isEmphasized ? 1.0 : 0.5
        if let palette = ThemePalettes.palette(for: paletteID) {
            let stops = palette.listGradientStops(isDark: isDarkAppearance)
            let startStop = stops.start.nsColor
            let endStop = stops.end.nsColor
            if isDarkAppearance {
                return (
                    DesignTokens.Colors.colorMix(
                        startStop,
                        fraction: 0.52 * emphasisScale,
                        over: windowBackgroundColor,
                        backgroundOpacity: 0.62
                    ),
                    DesignTokens.Colors.colorMix(
                        endStop,
                        fraction: 0.30 * emphasisScale,
                        over: windowBackgroundColor,
                        backgroundOpacity: 0.58
                    )
                )
            }
            return (
                DesignTokens.Colors.colorMix(
                    startStop,
                    fraction: 0.26 * emphasisScale,
                    over: windowBackgroundColor,
                    backgroundOpacity: 0.80
                ),
                DesignTokens.Colors.colorMix(
                    endStop,
                    fraction: 0.36 * emphasisScale,
                    over: windowBackgroundColor,
                    backgroundOpacity: 0.78
                )
            )
        }
        let (startAccent, endAccent) = DesignTokens.Colors.systemSelectionAccentStops(for: accentColor)
        return (
            DesignTokens.Colors.colorMix(
                startAccent,
                fraction: 0.22 * emphasisScale,
                over: windowBackgroundColor,
                backgroundOpacity: 0.86
            ),
            DesignTokens.Colors.colorMix(
                endAccent,
                fraction: 0.20 * emphasisScale,
                over: windowBackgroundColor,
                backgroundOpacity: 0.84
            )
        )
    }

    var selectionRingColor: NSColor {
        let alpha: CGFloat
        if !isEmphasized {
            alpha = 0.38
        } else if paletteID == .system {
            alpha = 0.62
        } else {
            alpha = isDarkAppearance ? 0.68 : 0.58
        }
        return accentColor.withAlphaComponent(alpha)
    }

    /// Drop shadow clamped to offset 1 pt downward and blur 1 pt so it fits
    /// within the 2 pt bottom margin inside the row view bounds.
    var selectedShadow: NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = isDarkAppearance
            ? NSColor.black.withAlphaComponent(0.32)
            : accentColor.withAlphaComponent(0.16)
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 1.0
        return shadow
    }

    private var specularColor: NSColor {
        if paletteID == .system && isSelected && !isDarkAppearance {
            return NSColor.white.withAlphaComponent(0.55)
        }
        return NSColor.white.withAlphaComponent(isDarkAppearance ? 0.10 : 0.42)
    }
}
