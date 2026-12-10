// Owns the preferences window.
//
// The window and its SwiftUI content are created on first use, not at launch.
// A hidden hosting view would otherwise observe `AppModel` and re-evaluate its
// body - including the stored-item count - on every model publish, which put
// unrelated work on the main thread while the user was only selecting rows.

import AppKit
import SwiftUI

@MainActor
final class PreferencesWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate {
    private static let toolbarIdentifier = NSToolbar.Identifier("CopyQmacPreferencesToolbar")

    private let model: AppModel
    private let activationPolicy: ActivationPolicyController
    private let fontFamilies = FontFamilyCatalog()
    private let navigation = PreferencesNavigationState(userDefaults: .standard)
    private var window: NSWindow?
    private var transparencyObserver: NSObjectProtocol?

    init(model: AppModel, activationPolicy: ActivationPolicyController) {
        self.model = model
        self.activationPolicy = activationPolicy
        super.init()
    }

    func show() {
        fontFamilies.load()
        let window = self.window ?? makeWindow()
        self.window = window
        let lang = model.preferences.language
        window.toolbar?.selectedItemIdentifier = navigation.selectedPane.toolbarItemIdentifier
        window.title = navigation.selectedPane.title(language: lang)
        // The preferences window is an app window too: while it is open the
        // app has to be regular so macOS draws the application menu bar for it.
        activationPolicy.windowWillShow(window)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func updateTitle(for language: AppLanguage) {
        window?.title = navigation.selectedPane.title(language: language)
        for item in window?.toolbar?.items ?? [] {
            if let pane = PreferencesPane(toolbarItemIdentifier: item.itemIdentifier) {
                item.label = pane.title(language: language)
            }
        }
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 520),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentMinSize = NSSize(width: 560, height: 420)
        let toolbar = NSToolbar(identifier: Self.toolbarIdentifier)
        toolbar.delegate = self
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        toolbar.displayMode = .iconAndLabel
        toolbar.selectedItemIdentifier = navigation.selectedPane.toolbarItemIdentifier
        window.toolbar = toolbar
        window.toolbarStyle = .preference
        window.title = navigation.selectedPane.title(language: model.preferences.language)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(
            rootView: PreferencesView(model: model, fontFamilies: fontFamilies, navigation: navigation)
        )
        AppearanceManager.shared.apply(
            theme: model.preferences.theme,
            palette: model.preferences.themePalette,
            to: window
        )
        // The content draws its own frosted-glass surface; the window itself
        // stays non-opaque so the effect view can blend with the desktop, and
        // opaque again when Reduce Transparency is on.
        applyReduceTransparency(to: window)
        transparencyObserver = NotificationCenter.default.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.applyReduceTransparency()
            }
        }
        window.setFrameAutosaveName("CopyQmacPreferencesWindow")
        window.center()
        return window
    }

    deinit {
        if let transparencyObserver {
            NotificationCenter.default.removeObserver(transparencyObserver)
        }
    }

    /// Keeps the window's opacity in step with the system Reduce Transparency
    /// setting; the content's glass surface reads the same setting, so the
    /// window and its body switch together.
    private func applyReduceTransparency() {
        applyReduceTransparency(to: window)
    }

    private func applyReduceTransparency(to window: NSWindow?) {
        let reduceTransparency = DesignTokens.Colors.shouldReduceTransparency
        window?.isOpaque = reduceTransparency
        window?.backgroundColor = reduceTransparency ? .windowBackgroundColor : .clear
    }

    @objc private func selectToolbarPane(_ sender: NSToolbarItem) {
        guard let pane = PreferencesPane(toolbarItemIdentifier: sender.itemIdentifier) else { return }
        navigation.selectedPane = pane
        window?.toolbar?.selectedItemIdentifier = pane.toolbarItemIdentifier
        window?.title = pane.title(language: model.preferences.language)
    }

    // MARK: - NSToolbarDelegate

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        PreferencesPane.allCases.map(\.toolbarItemIdentifier)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        PreferencesPane.allCases.map(\.toolbarItemIdentifier)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        PreferencesPane.allCases.map(\.toolbarItemIdentifier)
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let pane = PreferencesPane(toolbarItemIdentifier: itemIdentifier) else { return nil }
        let title = pane.title(language: model.preferences.language)
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = title
        item.image = NSImage(systemSymbolName: pane.symbolName, accessibilityDescription: title)
        item.target = self
        item.action = #selector(selectToolbarPane(_:))
        return item
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        activationPolicy.windowDidHide(window)
    }
}
