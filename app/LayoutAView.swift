import AppKit
import SwiftUI

// MARK: - Layout A (Classic)

struct LayoutAView: View {
    @ObservedObject var model: AppModel
    @FocusState.Binding var searchFocused: Bool
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TabBarView(model: model)
            Divider().opacity(DesignTokens.Surface.dividerOpacity)
            FilterBarView(model: model, searchFocused: $searchFocused)
            Divider().opacity(DesignTokens.Surface.dividerOpacity)
            ItemListView(model: model, onDismiss: onDismiss)
            Divider().opacity(DesignTokens.Surface.dividerOpacity)
            PreviewPaneView(model: model, selection: model.selection)
            Divider().opacity(DesignTokens.Surface.dividerOpacity)
            StatusBarView(model: model)
        }
    }
}
