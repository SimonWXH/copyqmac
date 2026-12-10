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
    @State private var reduceTransparency = DesignTokens.Colors.shouldReduceTransparency

    var body: some View {
        let lang = model.preferences.language
        LayoutBView(
            model: model,
            searchFocused: $searchFocused,
            onDismiss: onDismiss
        )
        .background(WindowBackground(reduceTransparency: reduceTransparency))
        .background(WindowChromeConfigurator(title: model.selectedTab?.name ?? "CopyQmac"))
        .themeAccent(
            paletteID: model.preferences.themePalette,
            colorScheme: colorScheme,
            increaseContrast: colorSchemeContrast == .increased
        )
        // The two-line title in the detail column's toolbar is the only
        // visible title. A SwiftUI navigation title would make AppKit draw
        // the name again in the sidebar's header row; keep the string on the
        // window for accessibility and the window menu, but never render it.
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
        .onReceive(NotificationCenter.default.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)) { _ in
            reduceTransparency = DesignTokens.Colors.shouldReduceTransparency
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

/// The body of the window: frosted glass over the desktop.
///
/// An `NSVisualEffectView` behind the window supplies the blurred,
/// saturated backdrop the prototype gets from `backdrop-filter`; a tint of
/// the window background at 72% (light) / 66% (dark) over it fixes the
/// window surface colour (`resolvedGlassWindowBackgroundNSColor`). The
/// list canvas and the item cards paint their own translucent fills over
/// this surface, so the three layers keep brightening from the window
/// outward. With Reduce Transparency on, the effect view hides and the
/// tint is opaque: the desktop no longer shows through, in the same order.
struct WindowBackground: View {
    let reduceTransparency: Bool

    var body: some View {
        WindowGlassBackground(reduceTransparency: reduceTransparency)
    }
}

/// The glass surface as an AppKit view, because SwiftUI materials blur
/// what is inside the window and cannot sample the desktop behind it.
private struct WindowGlassBackground: NSViewRepresentable {
    let reduceTransparency: Bool

    func makeNSView(context: Context) -> GlassView {
        GlassView()
    }

    func updateNSView(_ nsView: GlassView, context: Context) {
        nsView.reduceTransparency = reduceTransparency
    }

    /// The glass surface itself, exposed to the layer test so it can verify
    /// that only the system's Reduce Transparency setting hides the
    /// desktop-blurred material.
    final class GlassView: NSView {
        private let effectView = NSVisualEffectView()
        private let tintView = TintView()

        /// Read by the layer test: the desktop-blurred material only hides
        /// when the system asks for Reduce Transparency.
        var isEffectHidden: Bool { effectView.isHidden }
        var tintColor: NSColor { tintView.color }

        var reduceTransparency = false {
            didSet { apply() }
        }

        init() {
            super.init(frame: .zero)
            effectView.material = .windowBackground
            effectView.blendingMode = .behindWindow
            effectView.state = .active
            // Emphasized raises the material's saturation toward the
            // prototype's saturate(1.55); the blur amount is the system's.
            effectView.isEmphasized = true
            // The tint view above the effect view is our own drawing, not
            // a vibrancy group, so it must inherit the window's appearance
            // rather than the material's. Keep the material on its default
            // appearance so it follows the window's appearance too (an
            // explicit `.aqua` here locked it to the light material in dark
            // appearance).
            addSubview(effectView)
            addSubview(tintView)
            apply()
        }

        @available(*, unavailable)
        required init(coder: NSCoder) { fatalError("init(coder:) is not available") }

        override func layout() {
            super.layout()
            effectView.frame = bounds
            tintView.frame = bounds
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            apply()
        }

        // The glass is the rearmost layer; it must never take a click from
        // the content above it, including where that content is empty.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private func apply() {
            effectView.isHidden = reduceTransparency
            tintView.color = DesignTokens.Colors.resolvedGlassWindowBackgroundNSColor(
                appearance: window?.effectiveAppearance ?? effectiveAppearance,
                reduceTransparency: reduceTransparency
            )
        }
    }

    final class TintView: NSView {
        var color: NSColor = .clear {
            didSet { needsDisplay = true }
        }

        override func draw(_ dirtyRect: NSRect) {
            color.setFill()
            bounds.fill()
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// Configures the hosting `NSWindow` for the full-height floating-sidebar
/// shell: transparent titlebar, hidden title text, and full-size content view
/// so the real traffic lights sit inside the custom sidebar header or toolbar.
private struct WindowChromeConfigurator: NSViewRepresentable {
    let title: String

    func makeNSView(context: Context) -> ChromeView {
        ChromeView(title: title)
    }

    func updateNSView(_ nsView: ChromeView, context: Context) {
        nsView.title = title
        nsView.configureIfNeeded()
    }

    final class ChromeView: NSView {
        var title: String

        init(title: String) {
            self.title = title
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init(coder: NSCoder) { fatalError("init(coder:) is not available") }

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
            if window.title != title {
                window.title = title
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
