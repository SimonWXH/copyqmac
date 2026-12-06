// Owns the main window and its key monitor.
//
// The window is a standard macOS window: a normal title bar with the traffic
// lights where they belong, an opaque content area that hides the desktop, and
// a frame the user can drag to resize. The glass is an accent inside the
// window, not the window itself.
//
// The sidebar is the exception: it reads as one continuous column from the
// window's top edge to its bottom edge, the way Mail and NetNewsWire show a
// sidebar, and the toolbar belongs to the detail column. `SidebarColumnChrome`
// below keeps that geometry while the split view resizes.

import AppKit
import SwiftUI

@MainActor
final class MainWindowController: NSObject, NSWindowDelegate, WindowControllerProtocol {
    private let window: NSWindow
    private let model: AppModel
    private let tracker: FrontmostAppTracker
    private let activationPolicy: ActivationPolicyController
    private let keyMonitor = WindowKeyMonitor()
    private let noteFocusMonitor = NoteFocusMonitor()
    private var splitResizeObserver: NSObjectProtocol?

    /// The name the window frame is remembered under between launches.
    private static let frameAutosaveName = "CopyQmacMainWindow"
    /// Smallest size that still fits the list, the preview pane, and the note
    /// editor without squeezing them into nothing. This is the window frame,
    /// so it also has to leave room for the title bar above the content.
    private static let minimumSize = NSSize(width: 640, height: 490)

    init(
        model: AppModel,
        tracker: FrontmostAppTracker,
        activationPolicy: ActivationPolicyController
    ) {
        self.model = model
        self.tracker = tracker
        self.activationPolicy = activationPolicy
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 620),
            // The full-size content view is what lets the sidebar column reach
            // the window's top edge: the split view then covers the title bar
            // area and the toolbar lays out per column instead of crossing the
            // whole width above the sidebar.
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()

        window.title = model.selectedTab?.name ?? "CopyQmac"
        // A standard window: an opaque body that hides the desktop and a
        // normal title bar, so the traffic lights sit where macOS puts them.
        window.isOpaque = true
        window.backgroundColor = .windowBackgroundColor
        window.titlebarAppearsTransparent = false
        window.isReleasedWhenClosed = false
        window.minSize = Self.minimumSize
        window.delegate = self
        // With several Spaces the window has to follow the user: ordering it
        // front moves it to the space that is active right now instead of
        // leaving it behind on the space where it was created.
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        window.setFrameAutosaveName(Self.frameAutosaveName)
        let hosting = NSHostingView(
            rootView: MainWindowView(model: model, onDismiss: { [weak self] in self?.hide() })
        )
        // Only the minimum size is taken from SwiftUI: it keeps the window
        // from being dragged smaller than the layout can take, while the
        // window's own size stays the user's. The other sizing options would
        // let SwiftUI's ideal sizes drive the window's maximum size, and a
        // view that briefly needs a lot of height would grow the window far
        // past the screen. The transient banner floats over the list and never
        // contributes height at all.
        hosting.sizingOptions = [.minSize]
        window.contentView = hosting
        AppearanceManager.shared.apply(theme: model.preferences.theme, to: window)
        restoreFrame()
        observeSplitResizes()
    }

    /// Rebuilds the sidebar column's chrome whenever SwiftUI resizes the split.
    ///
    /// The sidebar toggle animates the column away and back, and dragging its
    /// edge changes its width; both end in a split view resize, which is the
    /// moment the column can have been rebuilt.
    private func observeSplitResizes() {
        splitResizeObserver = NotificationCenter.default.addObserver(
            forName: NSSplitView.didResizeSubviewsNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            MainActor.assumeIsolated {
                guard let self,
                      let splitView = notification.object as? NSSplitView,
                      splitView.window === self.window
                else { return }
                SidebarColumnChrome.install(in: self.window)
            }
        }
    }

    /// Puts the window back where the user left it.
    ///
    /// A window that has never been placed is centered; a remembered frame is
    /// restored, unless it ended up on a screen that is no longer there.
    private func restoreFrame() {
        guard window.setFrameUsingName(Self.frameAutosaveName) else {
            window.center()
            return
        }
        let screen = NSScreen.screens.first { $0.frame.intersects(window.frame) } ?? NSScreen.main
        window.setFrame(window.constrainFrameRect(window.frame, to: screen), display: false)
    }

    var isVisible: Bool { window.isVisible }

    func show() {
        // Remember where the user was before our window takes focus, so
        // paste-back has a target.
        tracker.captureCurrent()
        if model.entries.isEmpty {
            model.reload()
        }
        model.refreshAccessibilityStatus()
        // The menu bar only belongs to a regular app, so become one before the
        // window turns key; an accessory app gets a key, coloured window but no
        // application menu at all.
        activationPolicy.windowWillShow(window)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        startKeyMonitor()
        startNoteFocusMonitor()
        model.windowDidShow()
    }

    func hide() {
        keyMonitor.stop()
        noteFocusMonitor.stop()
        window.orderOut(nil)
        // With no window left there is nothing to put a menu bar on, so go back
        // to being a menu-bar-only app and drop the Dock icon.
        activationPolicy.windowDidHide(window)
        model.windowDidHide()
    }

    func toggle() {
        // A window that sits on another Space is not in front of the user, so
        // the hotkey brings it to the active Space instead of hiding it.
        if window.isVisible && window.isOnActiveSpace {
            hide()
        } else {
            show()
        }
    }

    // MARK: - Key handling

    private func startKeyMonitor() {
        keyMonitor.start(
            window: window,
            searchActive: { [weak self] in
                guard let self else { return false }
                return !self.model.searchText.isEmpty
            },
            noteEditing: { [weak self] in
                self?.model.isEditingNote ?? false
            },
            focus: { [weak self] in
                self?.model.keyboardFocus ?? .none
            },
            typeToSearch: { [weak self] text in
                guard let self else { return false }
                self.model.beginTypeToSearch(with: text)
                return true
            },
            handler: { [weak self] key, flags in
                guard let self else { return false }
                return self.handle(key, extending: flags.contains(.shift))
            }
        )
    }

    private func handle(_ key: ListKey, extending: Bool) -> Bool {
        Self.handle(key: key, model: model, extending: extending, dismiss: { [weak self] in self?.hide() })
    }

    @discardableResult
    static func handle(
        key: ListKey,
        model: AppModel,
        extending: Bool = false,
        dismiss: (() -> Void)? = nil
    ) -> Bool {
        if model.handleSidebarNavigation(key) { return true }
        switch key {
        case .up: model.moveSelection(by: -1, extending: extending)
        case .down: model.moveSelection(by: 1, extending: extending)
        case .pageUp: model.moveSelection(by: -8)
        case .pageDown: model.moveSelection(by: 8)
        case .home: model.selectFirst()
        case .end: model.selectLast()
        case .enter: model.pasteSelected(dismiss: dismiss ?? {})
        case .escape:
            // Escape leaves the note editor first, then clears the filter,
            // then drops a multi-selection, then hides the window.
            if model.isEditingNote {
                model.endNoteEditing()
            } else if !model.searchText.isEmpty {
                model.searchText = ""
            } else if model.selectedEntryCount > 1 {
                model.clearSelection()
            } else {
                dismiss?()
            }
        case .delete: model.removeSelected()
        case .digit(let number):
            if model.selectEntry(number: number) {
                model.pasteSelected(dismiss: dismiss ?? {})
            }
        }
        return true
    }

    // MARK: - Mouse handling

    private func startNoteFocusMonitor() {
        noteFocusMonitor.start(
            window: window,
            noteEditing: { [weak self] in self?.model.isEditingNote ?? false },
            commitNote: { [weak self] in self?.model.endNoteEditing() }
        )
    }

    // MARK: - NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // Closing hides the window; the app keeps running in the menu bar.
        hide()
        return false
    }

    func windowDidUpdate(_ notification: Notification) {
        guard !SidebarColumnChrome.isInstalled(in: window) else { return }
        // SwiftUI builds the split view during the window's own update, so the
        // chrome is applied on the next turn rather than inside that update.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            SidebarColumnChrome.install(in: self.window)
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        // The permission may have been granted in System Settings while the
        // window was in the background, so the notice and the status-bar
        // button follow the real permission state whenever the window comes
        // back to the front.
        model.refreshAccessibilityStatus()
    }
}

// MARK: - Sidebar column chrome

/// Keeps the sidebar reading as one continuous column running the full height
/// of the window.
///
/// macOS 26 presents a sidebar column as a glass panel floating 8pt inside the
/// window, with its rounded top corner sitting below the toolbar, so the
/// column's material never reaches the window's edges and the panel's edge is
/// the only line marking the boundary. This app's sidebar is the continuous
/// kind: its material runs from the top edge to the bottom edge and a hairline
/// marks the boundary all the way down, in line with the toolbar's bottom edge.
///
/// AppKit puts the column's content inside an `NSGlassEffectView`, so the
/// content is lifted out of that panel and pinned to the split item's view,
/// which is already laid out edge to edge, and the hairline is drawn by
/// `SidebarBoundaryDivider` because the panel used to draw the only boundary
/// line. Both steps are idempotent and best effort: a future AppKit that stops
/// presenting the column inside a glass panel leaves the system presentation
/// untouched instead of breaking.
@MainActor
enum SidebarColumnChrome {
    /// Marks the column view once it has been lifted out of the glass panel.
    static let columnIdentifier = NSUserInterfaceItemIdentifier("CopyQmacSidebarColumn")
    /// Marks the hairline drawn down the boundary between the columns.
    static let dividerIdentifier = NSUserInterfaceItemIdentifier("CopyQmacSidebarBoundaryDivider")
    /// The hairline's width, matching the separators the system draws.
    static let dividerWidth: CGFloat = 1
    /// The leading inset the sidebar list keeps once the column is edge to
    /// edge; it is the margin the floating panel used to put in front of it.
    static let rowInset: CGFloat = 8

    /// The first split view in `view`, which is the one holding the sidebar.
    static func splitView(in view: NSView?) -> NSSplitView? {
        guard let view else { return nil }
        if let splitView = view as? NSSplitView { return splitView }
        for subview in view.subviews {
            if let found = splitView(in: subview) { return found }
        }
        return nil
    }

    /// The split item view that holds the sidebar column.
    static func sidebarPane(in window: NSWindow) -> NSView? {
        splitView(in: window.contentView)?.arrangedSubviews.first
    }

    /// Applies the full-height column and its boundary hairline, if the
    /// window's split view is laid out.
    ///
    /// Called as the window lays out and resizes, so it returns as soon as the
    /// chrome is in place; a column SwiftUI has rebuilt arrives inside a fresh,
    /// visible glass panel and is adopted again.
    static func install(in window: NSWindow) {
        guard let pane = sidebarPane(in: window), !isInstalled(in: pane) else { return }
        fillColumn(in: pane)
        installDivider(in: pane)
    }

    /// Whether the window's sidebar column already runs edge to edge.
    static func isInstalled(in window: NSWindow) -> Bool {
        guard let pane = sidebarPane(in: window) else { return false }
        return isInstalled(in: pane)
    }

    /// Whether the column already runs edge to edge with its boundary hairline.
    private static func isInstalled(in pane: NSView) -> Bool {
        let hasColumn = pane.subviews.contains { $0.identifier == columnIdentifier }
        let hasDivider = pane.subviews.contains { $0.identifier == dividerIdentifier }
        guard hasColumn, hasDivider else { return false }
        return glassPanels(in: pane).allSatisfy(\.isHidden)
    }

    /// Pins the sidebar column's content to the split item's full height.
    private static func fillColumn(in pane: NSView) {
        let panels = glassPanels(in: pane)
        for panel in panels {
            // A panel AppKit shows again without content leaves the column that
            // was already lifted out of it in place.
            guard let content = panel.contentView else { continue }
            // A column left behind by an earlier split structure would double
            // the sidebar, so drop it before adopting the current one.
            for subview in pane.subviews
            where subview.identifier == columnIdentifier && subview !== content {
                subview.removeFromSuperview()
            }
            if content.superview !== pane {
                panel.contentView = nil
                pane.addSubview(content, positioned: .above, relativeTo: nil)
            }
            content.identifier = columnIdentifier
            content.translatesAutoresizingMaskIntoConstraints = true
            content.autoresizingMask = [.width, .height]
        }
        for panel in panels { panel.isHidden = true }
        for subview in pane.subviews where subview.identifier == columnIdentifier {
            subview.frame = pane.bounds
        }
    }

    /// Draws the boundary hairline over the full height of the split item.
    private static func installDivider(in pane: NSView) {
        let divider: SidebarBoundaryDivider
        if let existing = pane.subviews.compactMap({ $0 as? SidebarBoundaryDivider }).first {
            divider = existing
        } else {
            divider = SidebarBoundaryDivider(frame: .zero)
            divider.identifier = dividerIdentifier
            divider.autoresizingMask = [.minXMargin, .height]
            pane.addSubview(divider)
        }
        divider.frame = NSRect(
            x: pane.bounds.maxX - dividerWidth,
            y: pane.bounds.minY,
            width: dividerWidth,
            height: pane.bounds.height
        )
        // Keep it above the column's content, which runs underneath it.
        if pane.subviews.last !== divider {
            pane.addSubview(divider, positioned: .above, relativeTo: nil)
        }
    }

    /// The glass panels AppKit wraps a sidebar column in, if they are there.
    ///
    /// They are always direct subviews of the split item's view, so looking one
    /// level deep keeps a glass surface inside the sidebar's own content from
    /// being mistaken for one.
    private static func glassPanels(in pane: NSView) -> [NSGlassEffectView] {
        pane.subviews.compactMap { $0 as? NSGlassEffectView }
    }
}

/// The hairline down the boundary between the sidebar and the detail column.
///
/// It lives inside the sidebar's split item so it can run the full height of
/// the window, including the bar the traffic lights sit in, and it never
/// intercepts pointer events that belong to the split view or the sidebar.
///
/// It draws through a layer on purpose: the split item also holds the glass
/// and backdrop views AppKit composites the window with, and a view that draws
/// itself into that stack stops the window's content from being rendered.
final class SidebarBoundaryDivider: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SidebarBoundaryDivider is created in code only")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        // `separatorColor` is the same hairline the system draws between split
        // panes and under a title bar, and it resolves against the appearance
        // current while the layer updates.
        layer?.backgroundColor = NSColor.separatorColor.cgColor
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
