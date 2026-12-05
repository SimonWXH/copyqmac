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
        .tint(
            DesignTokens.Colors.accentColor(
                for: model.preferences.themePalette,
                colorScheme: colorScheme,
                increaseContrast: colorSchemeContrast == .increased
            )
        )
        // The row has no fixed height: the row content is the icon slot plus its
        // own padding, and the list decides the band it draws that content in.
        .controlSize(.regular)
        .focused($listFocused)
        .onChange(of: listFocused) { _, focused in
            model.setSidebarFocused(focused)
        }
    }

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
