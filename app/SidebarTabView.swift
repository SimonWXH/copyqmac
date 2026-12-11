import AppKit
import SwiftUI

// MARK: - Sidebar

struct SidebarTabView: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @FocusState private var listFocused: Bool

    var body: some View {
        List(selection: Binding(
            get: { model.selectedTabID },
            set: {
                if let id = $0 {
                    model.setSidebarFocused(true)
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
        .themeAccent(
            paletteID: model.preferences.themePalette,
            colorScheme: colorScheme,
            increaseContrast: colorSchemeContrast == .increased
        )
        // The row fixes its own height, and `rowInsets` is what turns it into
        // the band the design asks for. `.controlSize(.regular)` is load-bearing:
        // `listRowInset` is the 16 pt row inset the `.sidebar` style gives at
        // this size, and the row's negative insets are measured from it.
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
    /// The horizontal figure is negative on purpose. `.listStyle(.sidebar)`
    /// insets every row by `listRowInset` on its own, and the design puts the
    /// pill `cardInset` from the card's edge: pulling the row back by the
    /// difference is what reaches that edge. The row paints into the list's own
    /// inset, so the pill's rounded ends sit in the band the list reserved.
    static let rowInsets = EdgeInsets(
        top: SidebarTabRowMetrics.rowGap / 2,
        leading: SidebarTabRowMetrics.cardInset - listRowInset,
        bottom: SidebarTabRowMetrics.rowGap / 2,
        trailing: SidebarTabRowMetrics.cardInset - listRowInset
    )

    /// The inset the `.sidebar` list style gives every row on its own, measured
    /// in the layout harness at `.controlSize(.regular)`.
    static let listRowInset: CGFloat = 16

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
