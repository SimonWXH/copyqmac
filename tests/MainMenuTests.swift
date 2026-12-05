// The application main menu installed at launch: the eight menus the window
// shows. This is also the guard that the menu bar the activation-policy switch
// makes visible actually has something in it.

import AppKit
import Carbon.HIToolbox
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
                $0.action == #selector(AppActions.toggleSidebar(_:))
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

    TestRunner.add("the Tabs menu names each tab move for the sidebar arrangement") {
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
                language: AppLanguage
            ) -> [(title: String, backward: Bool, key: String, mask: NSEvent.ModifierFlags)] {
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
            let cases: [(AppLanguage, [String])] = [
                (.english, ["Move Tab Up", "Move Tab Down"]),
                (.simplifiedChinese, ["上移标签页", "下移标签页"]),
            ]
            for (language, titles) in cases {
                let items = moveItems(language: language)
                expectEqual(
                    items.map(\.title),
                    titles,
                    "\(language) names each move for its axis"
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

    TestRunner.add("the Tabs menu carries the next-tab cycle on Control-Tab only") {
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

            let cases: [(AppLanguage, String)] = [
                (.english, "Next Tab"),
                (.simplifiedChinese, "下一个标签页"),
            ]
            for (language, title) in cases {
                let menu = MainMenuBuilder.build(actions: actions, language: language)
                let tabs = menu.items.first {
                    $0.title == Localization.string(.menuTabs, language: language)
                }?.submenu
                let cyclingItems = tabs?.items.filter {
                    $0.action == #selector(AppActions.nextTab(_:))
                } ?? []
                let cycling = cyclingItems.first

                expectNotNil(cycling, "\(language) offers the next-tab cycle in the Tabs menu")
                expectEqual(cycling?.title, title, "\(language) names the item for what it does")
                expectEqual(cycling?.keyEquivalent, "\u{9}", "the cycle is carried by the Tab key")
                expectEqual(
                    cycling?.keyEquivalentModifierMask,
                    [.control],
                    "\(language) cycles on Control-Tab, with no other modifier"
                )

                // One direction, and only one: wherever the Tab key is bound, it
                // has to be this single forward cycle on Control alone, so a
                // reverse variant in any spelling is rejected.
                expectEqual(cyclingItems.count, 1, "\(language) has exactly one tab cycle item")
                var tabKeyed: [NSMenuItem] = []
                func collectTabKeyed(_ menu: NSMenu) {
                    for item in menu.items {
                        if item.keyEquivalent == "\u{9}" { tabKeyed.append(item) }
                        if let submenu = item.submenu { collectTabKeyed(submenu) }
                    }
                }
                collectTabKeyed(menu)
                expectEqual(tabKeyed.count, 1, "\(language) binds the Tab key exactly once")
                expectEqual(
                    tabKeyed.first?.action,
                    #selector(AppActions.nextTab(_:)),
                    "\(language) gives the Tab key to the forward cycle and nothing else"
                )
                expectEqual(
                    tabKeyed.first?.keyEquivalentModifierMask,
                    [.control],
                    "\(language) cycles forward on Control alone, with no reverse variant"
                )
            }
        }
    }

    TestRunner.add("AppKit dispatches Control-Tab to the next tab, wraps, and leaves Shift-Control-Tab alone") {
        MainActor.assumeIsolated {
            do {
                NSApplication.shared.setActivationPolicy(.prohibited)
                let history = ClipboardHistory(store: try ClipboardStore(inMemory: true))
                let model = AppModel(history: history, isAccessibilityTrusted: { true })
                model.bootstrap()
                let firstTabID = model.selectedTabID
                guard let second = model.addTab(named: "Second"),
                      let third = model.addTab(named: "Third")
                else {
                    TestRunner.fail("the cycle needed three tabs")
                    return
                }
                model.selectTab(firstTabID)
                let actions = AppActions(
                    model: model,
                    windowController: MainMenuWindowControllerStub(),
                    presentPreferences: {}
                )
                let menu = MainMenuBuilder.build(actions: actions)

                // The real dispatch path: the menu the app installs resolves the
                // key equivalent and runs the action, so the tab change proves
                // the shortcut is wired rather than only present in the menu.
                func press(_ mask: NSEvent.ModifierFlags, characters: String = "\u{9}") -> Bool? {
                    guard let event = NSEvent.keyEvent(
                        with: .keyDown,
                        location: .zero,
                        modifierFlags: mask,
                        timestamp: 0,
                        windowNumber: 0,
                        context: nil,
                        characters: characters,
                        charactersIgnoringModifiers: characters,
                        isARepeat: false,
                        keyCode: UInt16(kVK_Tab)
                    ) else {
                        TestRunner.fail("could not build the \(mask) Tab event")
                        return nil
                    }
                    return menu.performKeyEquivalent(with: event)
                }

                expectEqual(press([.control]), true, "Control-Tab reaches the menu")
                expectEqual(model.selectedTabID, second.id, "the dispatch cycles to the next tab")
                expectEqual(press([.control]), true, "Control-Tab reaches the menu again")
                expectEqual(model.selectedTabID, third.id, "the dispatch keeps walking forward")
                expectEqual(press([.control]), true, "Control-Tab reaches the menu at the last tab")
                expectEqual(model.selectedTabID, firstTabID, "the dispatch wraps back to the first tab")

                // Shift-Tab arrives as the BackTab character, which this menu
                // never binds.
                expectEqual(
                    press([.control, .shift], characters: "\u{19}"),
                    false,
                    "Shift-Control-Tab has no menu equivalent, so nothing claims it"
                )
                expectEqual(model.selectedTabID, firstTabID, "there is no reverse cycle to take")
            } catch {
                TestRunner.fail("threw \(error)")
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
