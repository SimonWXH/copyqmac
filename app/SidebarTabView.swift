import AppKit
import SwiftUI

/// The list row inset the plain table style gives every row on its own.
///
/// SwiftUI's `.sidebar` list style reserves 16 pt; the plain style reserves
/// 19 pt, which is what makes the pill's painted edge land `cardInset` from
/// the card once the negative `rowInsets` pull it back by the difference.
/// Measured in the layout harness at `.controlSize(.regular)`. At file scope
/// so the static `rowInsets` initializer can read it.
let plainListRowInset: CGFloat = 19

// MARK: - Sidebar

struct SidebarTabView: View {
    /// The design's 4 pt of air above the first row, stated as a top content
    /// margin on the list; see `SidebarListPlainStyle` for why the margin
    /// alone cannot carry it.
    static let listTopInset: CGFloat = DesignTokens.Spacing.xSmall

    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @FocusState private var listFocused: Bool

    var body: some View {
        List(selection: Binding(
            get: { model.selectedTabID },
            set: {
                if let id = $0 {
                    applySelection(id)
                }
            }
        )) {
            ForEach(model.tabs) { tab in
                SidebarTabRow(model: model, tab: tab)
                    .listRowInsets(Self.rowInsets)
                    // A completed drag reorder can restore the moved row at
                    // the drag preview's content width, and the model update
                    // that follows is then a no-op for the List, so nothing
                    // lays the row out at the column width again. Keying the
                    // row by its position makes every reorder replace the
                    // row views whose position changed, which re-proposes
                    // the column width and discards any stale size the drop
                    // left behind.
                    .id(rowPosition(of: tab))
                    .tag(tab.id)
            }
            .onMove { indices, destination in
                reorderTabs(from: indices, to: destination)
            }
        }
        .listStyle(.sidebar)
        // The design puts the first row 4 pt under the card header. The
        // source-list style's own 10 pt row-stack inset is removed by
        // `SidebarListPlainStyle`; this margin then carries the figure.
        .contentMargins(.top, Self.listTopInset, for: .scrollContent)
        .themeAccent(
            paletteID: model.preferences.themePalette,
            colorScheme: colorScheme,
            increaseContrast: colorSchemeContrast == .increased
        )
        // The row fixes its own height, and `rowInsets` is what turns it into
        // the band the design asks for. `.controlSize(.regular)` is load-bearing:
        // `plainListRowInset` is the 19 pt row inset the plain table style
        // gives at this size, and the row's negative insets are measured from it.
        .controlSize(.regular)
        .focused($listFocused)
        .onChange(of: listFocused) { _, focused in
            // SwiftUI can hand focus back to the sidebar while the search
            // field is being focused from type-to-search. Explicit sidebar
            // interaction claims the model focus through the row tap and the
            // selection binding, so a late focus-state change must not steal
            // the keyboard from the filter.
            guard focused else {
                model.setSidebarFocused(false)
                return
            }
            guard model.keyboardFocus != .filter else { return }
            model.setSidebarFocused(true)
        }
    }

    /// The space the list leaves around one row's pill.
    ///
    /// The row content is the 32 pt pill itself, so the vertical insets are the
    /// 2 pt gap between two neighbouring pills split above and below, and the
    /// band the list lays out measures `SidebarTabRowMetrics.rowBandHeight`.
    ///
    /// The horizontal figure is negative on purpose. The plain table style
    /// insets every row's leading edge by `plainListRowInset` on its own,
    /// and the design puts the pill `cardInset` from the card's edge:
    /// pulling the leading edge back by the difference is what reaches that
    /// edge. The plain cell's trailing edge sits 2 pt inside the row's
    /// trailing edge (measured at the painted pill), so the trailing inset
    /// states the design's figure minus that overhang. The row paints into
    /// the list's own inset, so the pill's rounded ends sit in the band the
    /// list reserved.
    static let rowInsets = EdgeInsets(
        top: SidebarTabRowMetrics.rowGap / 2,
        leading: SidebarTabRowMetrics.cardInset - plainListRowInset,
        bottom: SidebarTabRowMetrics.rowGap / 2,
        trailing: SidebarTabRowMetrics.cardInset - 2
    )

    /// Applies the tab a sidebar selection reports.
    ///
    /// The List reports the selection from inside SwiftUI's own update of this
    /// view, and selecting a tab publishes the new tab's entries. Publishing
    /// observable state during a view update is undefined behaviour - SwiftUI
    /// logs it as "Publishing changes from within view updates" and the update
    /// it interrupts may render stale or twice - so the model is changed on the
    /// next main-loop turn instead, from a normal model publication. The List
    /// keeps drawing the row it just selected until then, and the model is what
    /// moves the entry list.
    func applySelection(_ id: Int64) {
        DispatchQueue.main.async { [model] in
            MainActor.assumeIsolated {
                // The selection writes the model a turn late, so its claim can
                // land after another holder arrived. It fills an empty one and
                // never takes the keyboard from the filter or the item list: a
                // click claims focus in the row's tap, and the list claims it
                // when it gains focus.
                if model.keyboardFocus == .none {
                    model.setSidebarFocused(true)
                }
                model.selectTab(id)
            }
        }
    }

    /// The tab's current position in the sidebar, used as the row's view
    /// identity so a reorder recreates the rows whose position changed.
    private func rowPosition(of tab: ClipboardTab) -> Int {
        model.tabs.firstIndex { $0.id == tab.id } ?? -1
    }

    /// Runs the reorder the List's `.onMove` gesture reports. Internal so the
    /// layout tests can drive the shipped handler headlessly.
    func reorderTabs(from source: IndexSet, to destination: Int) {
        for index in source {
            let delta = destination > index ? destination - index - 1 : destination - index
            guard delta != 0 else { continue }
            let step = delta > 0 ? 1 : -1
            let tab = model.tabs[index]
            for _ in 0..<abs(delta) {
                model.moveTab(tab, delta: step)
            }
        }
    }
}

// MARK: - List geometry

/// Keeps the sidebar table on the plain style and states the design's
/// first-row inset on its scroll view.
///
/// The design puts the first row 4 pt under the card header, and the
/// source-list style insets the whole row stack 10 pt from the table's top
/// edge. `.contentMargins` cannot reach that because it applies to the
/// scroll view's content, not the table's own row layout, and the
/// horizontal half of the same inset is already compensated by the
/// negative `rowInsets`. The source list's selection and row metrics all
/// come from `SidebarTabView`'s own definitions, so the table's style only
/// ever contributed that inset; dropping it removes the inset and the
/// geometry is re-stated below, where the rows take it from. The 4 pt then
/// lands as the scroll view's top content inset: plain rows start at the
/// clip view's top, so the inset is the distance to the first row.
struct SidebarListPlainStyle: NSViewRepresentable {
    final class UntouchableView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> NSView {
        let view = UntouchableView(frame: .zero)
        DispatchQueue.main.async { Self.applyRetry(from: view) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        Self.apply(from: nsView)
    }

    static func applyRetry(from view: NSView, attempts: Int = 40) {
        apply(from: view)
        guard attempts > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) { [weak view] in
            guard let view else { return }
            applyRetry(from: view, attempts: attempts - 1)
        }
    }

    static func apply(from view: NSView) {
        guard let table = SidebarSelectionHighlightSuppressor.enclosingTable(from: view) else { return }
        if table.style != .plain { table.style = .plain }
        // The plain style drops the source-list row metrics, so re-state the
        // geometry the design fixes on the table itself, where the rows take
        // it from.
        table.intercellSpacing = NSSize(width: 3, height: 0)
        table.rowHeight = SidebarTabRowMetrics.rowBandHeight
        if let scrollView = table.enclosingScrollView {
            // The scroll view's automatic content insets are the window's to
            // manage, not the design's; turn them off so the stated inset is
            // the one the rows measure.
            scrollView.automaticallyAdjustsContentInsets = false
            var insets = scrollView.contentInsets
            insets.top = SidebarTabView.listTopInset
            if abs(insets.top - scrollView.contentInsets.top) > 0.5 {
                scrollView.contentInsets = insets
            }
        }
    }
}

// MARK: - Selection highlight

/// Turns off the native selection fill behind a sidebar tab row.
///
/// `List(selection:)` always paints its own selection band under the row's
/// content, and `.listRowBackground(Color.clear)` only clears the row's
/// background, not that band. The selected row draws its own accent pill, so
/// the band has to be turned off on the table that hosts the list. The style is
/// a table-level property, and the representable walks up from inside a row to
/// that table, so it can never reach another list's table in the window.
struct SidebarSelectionHighlightSuppressor: NSViewRepresentable {
    /// A view that exists only to reach the table: it must never take a click
    /// away from the row's own SwiftUI gestures and context menu.
    final class UntouchableView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> NSView {
        let view = UntouchableView(frame: .zero)
        DispatchQueue.main.async { Self.apply(from: view) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        Self.apply(from: nsView)
    }

    static func apply(from view: NSView) {
        guard let table = enclosingTable(from: view), table.selectionHighlightStyle != .none else { return }
        table.selectionHighlightStyle = .none
    }

    static func enclosingTable(from view: NSView) -> NSTableView? {
        var current: NSView? = view
        while let candidate = current {
            if let table = firstTable(in: candidate) { return table }
            current = candidate.superview
        }
        return nil
    }

    private static func firstTable(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView { return table }
        for subview in view.subviews {
            if let found = firstTable(in: subview) { return found }
        }
        return nil
    }
}
