// The application main menu installed at launch: the eight menus the window
// shows. This is also the guard that the menu bar the activation-policy switch
// makes visible actually has something in it.

import AppKit
import Foundation

@MainActor
private final class MainMenuWindowControllerStub: NSObject, WindowControllerProtocol {
    var isVisible = false
    func show() {}
    func hide() {}
}

func registerMainMenuTests() {
    TestRunner.add("the built main menu contains the application, File, Edit, Item, Tabs, and Help menus") {
        MainActor.assumeIsolated {
            NSApplication.shared.setActivationPolicy(.prohibited)
            let history: ClipboardHistory
            do {
                history = ClipboardHistory(store: try ClipboardStore(inMemory: true))
            } catch {
                TestRunner.fail("could not open the in-memory store: \(error)")
                return
            }
            let actions = AppActions(
                model: AppModel(history: history, isAccessibilityTrusted: { true }),
                windowController: MainMenuWindowControllerStub(),
                presentPreferences: {}
            )

            let menu = MainMenuBuilder.build(actions: actions)

            expectEqual(
                duplicateMenuShortcuts(in: menu),
                [],
                "no two main-menu items may resolve to the same shortcut"
            )

            expectEqual(
                menu.items.map(\.title),
                ["CopyQmac", "File", "Edit", "View", "Item", "Tabs", "Window", "Help"],
                "the full application menu is installed, in order"
            )
            expect(
                menu.items.allSatisfy { $0.submenu != nil },
                "every top-level menu title opens a submenu"
            )

            // About, Hide, and Quit live in the application menu; Quit is what
            // makes it recognisable as that menu.
            let appMenu = menu.items.first?.submenu
            expectEqual(appMenu?.items.first?.title, "About CopyQmac", "About is the first item in the application menu")
            expectEqual(
                appMenu?.items.first?.action,
                #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                "About opens the standard about panel"
            )
            expectEqual(appMenu?.items.last?.title, "Quit CopyQmac", "Quit closes the application menu")
            expectEqual(appMenu?.items.last?.keyEquivalent, "q", "Quit keeps Command-Q")

            // Deletion recovery is reachable from File without a window-level redesign.
            let fileMenu = menu.items.first { $0.title == "File" }?.submenu
            expect(
                fileMenu?.items.contains { $0.title == "Reconcile Sync Folders\u{2026}" } == true,
                "File offers the one-shot sync reconciliation"
            )
            expect(
                fileMenu?.items.contains { $0.title == "Empty Sync Trash\u{2026}" } == true,
                "File offers emptying the local sync trash"
            )

            expectEqual(
                fileMenu?.items.filter { $0.title == "Pause Sync" }.count,
                1,
                "File keeps the single global pause control"
            )

            // View exposes the sidebar toggle with its shortcut, and Window is
            // registered with AppKit.
            let viewMenu = menu.items.first { $0.title == "View" }?.submenu
            let toggleSidebar = viewMenu?.items.first {
                $0.action == #selector(NSSplitViewController.toggleSidebar(_:))
            }
            expectEqual(toggleSidebar?.keyEquivalent, "s", "View > Toggle Sidebar uses S")
            expectEqual(
                toggleSidebar?.keyEquivalentModifierMask,
                [.control, .command],
                "View > Toggle Sidebar uses Control-Command-S"
            )
            let toggleInspector = viewMenu?.items.first {
                $0.action == #selector(AppActions.toggleInspector(_:))
            }
            expect(toggleInspector != nil, "View menu includes Toggle Inspector")
            expectEqual(toggleInspector?.keyEquivalent, "i", "View > Toggle Inspector uses I")
            expectEqual(
                toggleInspector?.keyEquivalentModifierMask,
                [.command, .option],
                "View > Toggle Inspector uses Option-Command-I"
            )
            let windowMenu = menu.items.first { $0.title == "Window" }?.submenu
            expect(
                windowMenu?.items.contains { $0.action == #selector(NSWindow.performMiniaturize(_:)) && $0.keyEquivalent == "m" } == true,
                "Window offers Minimize with Command-M"
            )
            expect(
                windowMenu?.items.contains { $0.action == #selector(NSWindow.performZoom(_:)) } == true,
                "Window offers Zoom"
            )
            expect(
                windowMenu?.items.contains { $0.action == #selector(NSApplication.arrangeInFront(_:)) } == true,
                "Window offers Bring All to Front"
            )

            // Help is registered with AppKit, which adds its search field.
            expect(
                menu.items.last?.submenu === NSApplication.shared.helpMenu,
                "the Help menu is the one AppKit knows about"
            )
        }
    }

    TestRunner.add("the Tabs menu names each move by the window layout") {
        MainActor.assumeIsolated {
            NSApplication.shared.setActivationPolicy(.prohibited)
            let history: ClipboardHistory
            do {
                history = ClipboardHistory(store: try ClipboardStore(inMemory: true))
            } catch {
                TestRunner.fail("could not open the in-memory store: \(error)")
                return
            }
            let actions = AppActions(
                model: AppModel(history: history, isAccessibilityTrusted: { true }),
                windowController: MainMenuWindowControllerStub(),
                presentPreferences: {}
            )

            @MainActor func moveItems(
                _ layout: WindowLayout,
                language: AppLanguage
            ) -> [(title: String, backward: Bool, key: String, mask: NSEvent.ModifierFlags)] {
                actions.model.updatePreferences { $0.windowLayout = layout }
                let menu = MainMenuBuilder.build(actions: actions, language: language)
                let tabs = menu.items.first {
                    $0.title == Localization.string(.menuTabs, language: language)
                }?.submenu
                let moving = tabs?.items.filter {
                    $0.action == #selector(AppActions.moveTabLeft(_:))
                        || $0.action == #selector(AppActions.moveTabRight(_:))
                } ?? []
                return moving.map { item in
                    (
                        item.title,
                        item.action == #selector(AppActions.moveTabLeft(_:)),
                        item.keyEquivalent,
                        item.keyEquivalentModifierMask
                    )
                }
            }

            let leftArrow = String(UnicodeScalar(NSLeftArrowFunctionKey)!)
            let rightArrow = String(UnicodeScalar(NSRightArrowFunctionKey)!)
            let cases: [(WindowLayout, AppLanguage, [String])] = [
                (.layoutA, .english, ["Move Tab Left", "Move Tab Right"]),
                (.layoutA, .simplifiedChinese, ["向左移动标签页", "向右移动标签页"]),
                (.layoutB, .english, ["Move Tab Up", "Move Tab Down"]),
                (.layoutB, .simplifiedChinese, ["上移标签页", "下移标签页"]),
            ]
            for (layout, language, titles) in cases {
                let items = moveItems(layout, language: language)
                expectEqual(
                    items.map(\.title),
                    titles,
                    "\(layout) in \(language) names each move for its axis"
                )
                expectEqual(
                    items.map(\.backward),
                    [true, false],
                    "the first move goes backward and the second forward"
                )
                expectEqual(
                    items.map(\.key),
                    [leftArrow, rightArrow],
                    "each move keeps its arrow shortcut"
                )
                expect(
                    items.allSatisfy { $0.mask == [.command, .option] },
                    "each move keeps Command-Option"
                )
            }
        }
    }

    TestRunner.add("the shortcut guard agrees with AppKit's key-equivalent dispatch") {
        MainActor.assumeIsolated {
            NSApplication.shared.setActivationPolicy(.prohibited)
            let target = ShortcutGuardTarget()

            func menu(_ specs: [(String, NSEvent.ModifierFlags)]) -> NSMenu {
                let menu = NSMenu(title: "shortcut guard")
                for (index, spec) in specs.enumerated() {
                    let item = NSMenuItem(
                        title: "item \(index)",
                        action: #selector(ShortcutGuardTarget.fire(_:)),
                        keyEquivalent: spec.0
                    )
                    item.keyEquivalentModifierMask = spec.1
                    item.target = target
                    item.tag = index
                    menu.addItem(item)
                }
                return menu
            }

            func dispatchedCollisions(_ specs: [(String, NSEvent.ModifierFlags)]) -> Int {
                let menu = menu(specs)
                var collisions = 0
                for (index, spec) in specs.enumerated() {
                    guard let event = NSEvent.keyEvent(
                        with: .keyDown,
                        location: .zero,
                        modifierFlags: spec.1,
                        timestamp: 0,
                        windowNumber: 0,
                        context: nil,
                        characters: spec.0,
                        charactersIgnoringModifiers: spec.0,
                        isARepeat: false,
                        keyCode: 0
                    ) else {
                        TestRunner.fail("could not build a key event for the \(spec.0) item")
                        return collisions
                    }
                    target.fired = -1
                    let handled = menu.performKeyEquivalent(with: event)
                    if !handled || target.fired != index {
                        collisions += 1
                    }
                }
                return collisions
            }

            let cases: [(String, [(String, NSEvent.ModifierFlags)], Int)] = [
                (
                    "a key whose mask carries Shift next to the same key with Command only",
                    [("e", [.command]), ("e", [.command, .shift])],
                    1
                ),
                (
                    "a shifted lowercase key next to its uppercase form",
                    [("e", [.command, .shift]), ("E", [.command, .shift])],
                    0
                ),
                (
                    "an uppercase key next to the same lowercase key with Shift in the mask",
                    [("V", [.command]), ("v", [.command, .shift])],
                    0
                ),
            ]
            for (label, specs, expected) in cases {
                expectEqual(
                    duplicateMenuShortcuts(in: menu(specs)).count,
                    expected,
                    "\(label) must be reported with \(expected) duplicate(s)"
                )
                expectEqual(
                    dispatchedCollisions(specs),
                    expected,
                    "\(label) must dispatch the way the guard reports it"
                )
            }
        }
    }
}

private final class ShortcutGuardTarget: NSObject {
    var fired = -1

    @objc func fire(_ sender: NSMenuItem) {
        fired = sender.tag
    }
}
