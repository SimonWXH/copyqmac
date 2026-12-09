// The main CopyQmac window: a collapsible tab sidebar, a unified toolbar with
// the filter field, the numbered item list, and a trailing inspector holding
// the preview pane and note editor.
//
// The window is the primary surface (the menu-bar item only shows and hides
// it). Styling follows macOS 26: system font, Liquid Glass surfaces, and the
// native blue selection highlight in the list.

import AppKit
import SwiftUI

struct MainWindowView: View {
    @ObservedObject var model: AppModel
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @FocusState private var searchFocused: Bool
    @State private var renameText = ""

    var body: some View {
        let lang = model.preferences.language
        LayoutBView(
            model: model,
            searchFocused: $searchFocused,
            onDismiss: onDismiss
        )
        .background(WindowBackground())
        .background(WindowChromeConfigurator())
        .themeAccent(
            paletteID: model.preferences.themePalette,
            colorScheme: colorScheme,
            increaseContrast: colorSchemeContrast == .increased
        )
        .navigationTitle(model.selectedTab?.name ?? "CopyQmac")
        // The smallest size the layout can take. The window uses it as its
        // minimum size, so it cannot be dragged into a shape the list, the
        // preview pane, and the note editor do not fit in.
        .frame(minWidth: 640, minHeight: 460)
        .onAppear {
            model.applyRichTextAppearance(RichTextAppearance(colorScheme: colorScheme))
        }
        .onChange(of: colorScheme) { _, scheme in
            model.applyRichTextAppearance(RichTextAppearance(colorScheme: scheme))
        }
        .onChange(of: model.focusSearchToken) { _, _ in searchFocused = true }
        .onChange(of: searchFocused) { _, focused in model.setFilterFocused(focused) }
        .onChange(of: model.pendingRenameTabID) { _, newValue in
            guard let newValue,
                  let tab = model.tabs.first(where: { $0.id == newValue }) else { return }
            renameText = tab.name
        }
        .alert(Localization.string(.alertRenameTabTitle, language: lang), isPresented: renameBinding) {
            TextField(Localization.string(.alertRenameTabPlaceholder, language: lang), text: $renameText)
            Button(Localization.string(.alertRenameTabConfirm, language: lang)) {
                if let id = model.pendingRenameTabID,
                   let tab = model.tabs.first(where: { $0.id == id }) {
                    model.renameTab(tab, to: renameText)
                }
                model.pendingRenameTabID = nil
            }
            Button(Localization.string(.alertRenameTabCancel, language: lang), role: .cancel) { model.pendingRenameTabID = nil }
        } message: {
            Text(Localization.string(.alertRenameTabMessage, language: lang))
        }
        .sheet(item: $model.pendingTextEdit) { request in
            TextEditSheet(
                request: request,
                language: model.preferences.language,
                font: model.preferences.editorFont,
                onSave: { submission in model.commitTextEdit(submission) },
                onCancel: { model.cancelTextEdit() }
            )
        }
    }

    private var renameBinding: Binding<Bool> {
        Binding(
            get: { model.pendingRenameTabID != nil },
            set: { if !$0 { model.pendingRenameTabID = nil } }
        )
    }
}

// MARK: - Window background

/// The body of the window.
///
/// It is opaque on purpose: the list, the preview pane, and the notice strip
/// must not show the desktop wallpaper through them. The glass surfaces are
/// accents inside the window, not the window itself.
private struct WindowBackground: View {
    var body: some View {
        DesignTokens.Colors.windowBackground
    }
}

/// Configures the hosting `NSWindow` for the full-height floating-sidebar
/// shell: transparent titlebar, hidden title text, and full-size content view
/// so the real traffic lights sit inside the custom sidebar header or toolbar.
private struct WindowChromeConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> ChromeView {
        ChromeView()
    }

    func updateNSView(_ nsView: ChromeView, context: Context) {
        nsView.configureIfNeeded()
    }

    final class ChromeView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            configureIfNeeded()
        }

        func configureIfNeeded() {
            guard let window else { return }
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
                // The system resizes an already-installed content view when
                // this style is set at window creation, but not reliably when
                // it is inserted afterwards. Without an explicit resize the
                // hosting view stays a titlebar short and the sidebar header
                // sits below the traffic lights instead of on their line.
                window.contentView?.frame = NSRect(origin: .zero, size: window.frame.size)
            }
            if !window.titlebarAppearsTransparent {
                window.titlebarAppearsTransparent = true
            }
            if window.titleVisibility != .hidden {
                window.titleVisibility = .hidden
            }
        }
    }
}
