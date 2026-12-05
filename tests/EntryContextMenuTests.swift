// The row context menu: New Item… and Edit Item… next to the row commands, with
// the same enablement the Item menu uses.

import AppKit
import Foundation

func registerEntryContextMenuTests() {
    func row(id: Int64) -> EntryRow {
        EntryRow(
            id: id,
            number: 1,
            kind: .text,
            primaryText: "hello",
            richText: nil,
            fileNames: [],
            fileCount: 0,
            relativeTime: "now",
            pinned: false,
            hasNote: false,
            icon: nil
        )
    }

    TestRunner.add("the row context menu composes New Item and Edit Item with the model's rules") {
        MainActor.assumeIsolated {
            var newItemCalls = 0
            var editedIDs: [Int64] = []
            var activatedIDs: [Int64] = []
            var canCreate = true
            var availability = EditItemAvailability(
                isEnabled: true,
                title: EditItemAvailability.defaultTitle()
            )

            let list = EntryListView(
                rows: [row(id: 42)],
                rowsRevision: 1,
                selection: SelectionState(),
                singleClickActivates: false,
                actions: .none,
                contextActions: EntryContextActions(
                    newItem: { newItemCalls += 1 },
                    editItem: { editedIDs.append($0) },
                    editItemAvailability: { _ in availability },
                    canCreateNewItem: { canCreate },
                    removeSelection: {}
                ),
                onSelectionChange: { _ in },
                onActivate: { activatedIDs.append($0) },
                onCopy: { _ in },
                onFocusChange: { _ in },
                onRowBecameVisible: { _ in },
                banner: nil,
                onBannerAction: {},
                onBannerDismiss: {}
            )
            let coordinator = list.makeCoordinator()

            guard let menu = coordinator.contextMenu(for: 0) else {
                TestRunner.fail("the row has no context menu")
                return
            }
            expectEqual(
                duplicateMenuShortcuts(in: menu),
                [],
                "no two row-menu items may resolve to the same shortcut"
            )
            expectEqual(
                menu.items.map(\.title),
                [
                    "New Item\u{2026}",
                    "Edit Item\u{2026}",
                    "",
                    "Activate",
                    "Copy to Clipboard",
                    "",
                    "Pin",
                    "Remove",
                ],
                "the new commands lead the row menu and the existing commands keep their order"
            )

            guard let newItem = menu.items.first(where: { $0.title == "New Item\u{2026}" }),
                  let editItem = menu.items.first(where: { $0.title == "Edit Item\u{2026}" }),
                  let activate = menu.items.first(where: { $0.title == "Activate" })
            else {
                TestRunner.fail("New Item, Edit Item, and Activate must be in the row context menu")
                return
            }

            expectEqual(activate.keyEquivalent, "\r", "Activate names Return as its key")
            _ = (activate.target as? NSObject)?.perform(activate.action, with: activate)
            expectEqual(activatedIDs, [42], "the context command activates the row it was opened on")

            expectEqual(newItem.keyEquivalent, "n")
            expectEqual(newItem.keyEquivalentModifierMask, [.command])
            expectEqual(editItem.keyEquivalent, "\u{F705}", "Edit Item uses the literal F2 key")
            expectEqual(editItem.keyEquivalentModifierMask, [])

            expectEqual(
                (editItem.representedObject as? NSNumber)?.int64Value,
                42,
                "Edit Item carries the row it was opened on"
            )
            expectEqual(coordinator.validateMenuItem(newItem), true, "New Item follows the model's create rule")
            expectEqual(coordinator.validateMenuItem(editItem), true, "Edit Item follows the model's edit rule")
            expectEqual(editItem.title, "Edit Item\u{2026}", "an editable row keeps the normal title")

            _ = (newItem.target as? NSObject)?.perform(newItem.action, with: newItem)
            _ = (editItem.target as? NSObject)?.perform(editItem.action, with: editItem)
            expectEqual(newItemCalls, 1, "the context command calls the same New Item entry point")
            expectEqual(editedIDs, [42], "the context command edits the row it was opened on")

            // An image or file entry is not editable, and an open editor or tab
            // rename blocks both commands. The context menu must not offer
            // either action in that state.
            availability = EditItemAvailability(
                isEnabled: false,
                title: EditItemAvailability.noteTitle()
            )
            canCreate = false
            expectEqual(coordinator.validateMenuItem(newItem), false, "New Item is disabled while an editor is open")
            expectEqual(coordinator.validateMenuItem(editItem), false, "Edit Item is disabled for a non-text entry")
            expectEqual(
                editItem.title,
                "Edit Item\u{2026} (Use Edit Note)",
                "the disabled item still points the user at Edit Note"
            )

            guard let emptyMenu = coordinator.emptyAreaContextMenu(),
                  let emptyNewItem = emptyMenu.items.first(where: { $0.title == "New Item\u{2026}" })
            else {
                TestRunner.fail("empty area context menu must include New Item")
                return
            }
            expectEqual(emptyNewItem.keyEquivalent, "n")
            expectEqual(emptyNewItem.keyEquivalentModifierMask, [.command])
            expectEqual(coordinator.validateMenuItem(emptyNewItem), false, "empty menu item shares create rule")
        }
    }

    TestRunner.add("edit item availability matches the Item menu for text, image, and file rows") {
        MainActor.assumeIsolated {
            do {
                let history = ClipboardHistory(store: try ClipboardStore(inMemory: true))
                let model = AppModel(history: history)
                model.bootstrap()

                guard case .inserted(let textEntry) = try history.record([Fixtures.text("caption")]) else {
                    TestRunner.fail("could not record the text entry")
                    return
                }
                model.reload(capturedEntryID: textEntry.id)
                model.select(textEntry.id)
                let textAvailability = model.editItemAvailability(for: textEntry.id)
                expectEqual(textAvailability.isEnabled, true, "a text entry can be edited")
                expectEqual(textAvailability.title, EditItemAvailability.defaultTitle())

                guard case .inserted(let imageEntry) = try history.record([
                    Flavour(itemIndex: 0, type: PasteboardTypes.png, data: Fixtures.pngData),
                ]) else {
                    TestRunner.fail("could not record the image entry")
                    return
                }
                model.reload(capturedEntryID: imageEntry.id)
                model.select(imageEntry.id)
                let imageAvailability = model.editItemAvailability(for: imageEntry.id)
                expectEqual(imageAvailability.isEnabled, false, "an image entry has no text to edit")
                expectEqual(imageAvailability.title, EditItemAvailability.noteTitle())

                guard case .inserted(let fileEntry) = try history.record([
                    Fixtures.fileURL("/tmp/report.pdf"),
                ]) else {
                    TestRunner.fail("could not record the file entry")
                    return
                }
                model.reload(capturedEntryID: fileEntry.id)
                model.select(fileEntry.id)
                let fileAvailability = model.editItemAvailability(for: fileEntry.id)
                expectEqual(fileAvailability.isEnabled, false, "a file entry has no text to edit")
                expectEqual(fileAvailability.title, EditItemAvailability.noteTitle())

                // The nil-id form is the menu bar's selected-entry form.
                expectEqual(
                    model.editItemAvailability().isEnabled,
                    false,
                    "the menu bar uses the same rule for the selected file entry"
                )

                // An open item editor or tab rename blocks the context commands
                // exactly as it blocks the menu-bar item.
                model.requestNewItem()
                expectEqual(model.canCreateNewItem, false, "the editor blocks creation")
                expectEqual(
                    model.editItemAvailability(for: textEntry.id).isEnabled,
                    false,
                    "the editor blocks Edit Item too"
                )
                model.cancelTextEdit()

                model.pendingRenameTabID = model.selectedTab?.id
                expectEqual(model.canCreateNewItem, false, "a tab rename blocks creation")
                expectEqual(model.editItemAvailability(for: textEntry.id).isEnabled, false)
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("status menu includes New Item and Edit Item with matching shortcuts") {
        MainActor.assumeIsolated {
            do {
                let history = ClipboardHistory(store: try ClipboardStore(inMemory: true))
                let model = AppModel(history: history)
                model.bootstrap()
                let actions = AppActions(model: model, windowController: nil, presentPreferences: {})
                let (statusMenu, _, _) = StatusMenuBuilder.build(actions: actions)
                expectEqual(
                    duplicateMenuShortcuts(in: statusMenu),
                    [],
                    "no two status-menu items may resolve to the same shortcut"
                )

                guard let newItem = statusMenu.items.first(where: { $0.title == "New Item\u{2026}" }),
                      let editItem = statusMenu.items.first(where: { $0.title.hasPrefix("Edit Item") })
                else {
                    TestRunner.fail("status menu must include New Item and Edit Item")
                    return
                }

                expectEqual(newItem.keyEquivalent, "n")
                expectEqual(newItem.keyEquivalentModifierMask, [.command])
                expectEqual(editItem.keyEquivalent, "\u{F705}", "Edit Item uses the literal F2 key")
                expectEqual(editItem.keyEquivalentModifierMask, [])

                expectEqual(actions.validateMenuItem(newItem), true, "New Item is available initially")
                expectEqual(actions.validateMenuItem(editItem), false, "Edit Item is disabled without selection")

                model.requestNewItem()
                expectEqual(actions.validateMenuItem(newItem), false, "New Item disabled while editing")
                model.cancelTextEdit()
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("row context menu and Item menu show Remove Item Style only for text entries with formatting") {
        MainActor.assumeIsolated {
            do {
                let history = ClipboardHistory(store: try ClipboardStore(inMemory: true))
                let model = AppModel(history: history)
                model.bootstrap()
                let actions = AppActions(model: model, windowController: nil, presentPreferences: {})
                let menuBar = MainMenuBuilder.build(actions: actions)
                guard let itemMenu = menuBar.items.first(where: { $0.title == "Item" })?.submenu,
                      let removeStyleMenuItem = itemMenu.items.first(where: { $0.title == "Remove Item Style" })
                else {
                    TestRunner.fail("Item menu must include Remove Item Style")
                    return
                }

                guard case .inserted(let richEntry) = try history.record([
                    Fixtures.text("styled hello"),
                    Flavour(itemIndex: 0, type: PasteboardTypes.html, data: Data("<b>styled hello</b>".utf8)),
                ]),
                case .inserted(let plainEntry) = try history.record([
                    Fixtures.text("plain hello"),
                ]),
                case .inserted(let htmlOnlyEntry) = try history.record([
                    Flavour(itemIndex: 0, type: PasteboardTypes.html, data: Data("<b>only html</b>".utf8)),
                ]),
                case .inserted(let imageEntry) = try history.record([
                    Flavour(itemIndex: 0, type: PasteboardTypes.png, data: Fixtures.pngData),
                ]) else {
                    TestRunner.fail("could not record test entries")
                    return
                }
                model.reload()

                // Plain text: hidden and disabled.
                model.select(plainEntry.id)
                expectEqual(actions.validateMenuItem(removeStyleMenuItem), false)
                expectEqual(removeStyleMenuItem.isHidden, true)

                // Formatting-only without text payload: hidden and disabled.
                model.select(htmlOnlyEntry.id)
                expectEqual(actions.validateMenuItem(removeStyleMenuItem), false)
                expectEqual(removeStyleMenuItem.isHidden, true)

                // Image-only: hidden and disabled.
                model.select(imageEntry.id)
                expectEqual(actions.validateMenuItem(removeStyleMenuItem), false)
                expectEqual(removeStyleMenuItem.isHidden, true)

                // Text + formatting: visible and enabled.
                model.select(richEntry.id)
                expectEqual(actions.validateMenuItem(removeStyleMenuItem), true)
                expectEqual(removeStyleMenuItem.isHidden, false)

                // Multi-selection with mixed entries: visible, skips non-qualifying entries.
                model.selection.set(ids: [richEntry.id, plainEntry.id, imageEntry.id], focus: richEntry.id)
                expectEqual(actions.validateMenuItem(removeStyleMenuItem), true)
                expectEqual(removeStyleMenuItem.isHidden, false)
                _ = (removeStyleMenuItem.target as? NSObject)?.perform(removeStyleMenuItem.action, with: removeStyleMenuItem)

                let updatedRich = try unwrap(try history.store.entry(id: richEntry.id))
                expectEqual(updatedRich.canRemoveStyle, false)
                expectEqual(updatedRich.flavours.map(\.type), [PasteboardTypes.utf8Text])
                let untouchedPlain = try unwrap(try history.store.entry(id: plainEntry.id))
                expectEqual(untouchedPlain.flavours.map(\.type), [PasteboardTypes.utf8Text])
                let untouchedImage = try unwrap(try history.store.entry(id: imageEntry.id))
                expectEqual(untouchedImage.flavours.map(\.type), [PasteboardTypes.png])

                // Row context menu shows Remove Item Style only when canRemoveStyle returns true.
                var removedIDs: [Int64] = []
                let list = EntryListView(
                    rows: [row(id: 10), row(id: 11)],
                    rowsRevision: 1,
                    selection: SelectionState(),
                    singleClickActivates: false,
                    actions: .none,
                    contextActions: EntryContextActions(
                        newItem: {},
                        editItem: { _ in },
                        editItemAvailability: { _ in
                            EditItemAvailability(isEnabled: true, title: EditItemAvailability.defaultTitle())
                        },
                        removeStyle: { removedIDs.append($0) },
                        canRemoveStyle: { $0 == 10 },
                        canCreateNewItem: { true },
                        removeSelection: {}
                    ),
                    onSelectionChange: { _ in },
                    onActivate: { _ in },
                    onCopy: { _ in },
                    onFocusChange: { _ in },
                    onRowBecameVisible: { _ in },
                    banner: nil,
                    onBannerAction: {},
                    onBannerDismiss: {}
                )
                let coordinator = list.makeCoordinator()
                let styledMenu = try unwrap(coordinator.contextMenu(for: 0))
                let plainMenu = try unwrap(coordinator.contextMenu(for: 1))
                expect(styledMenu.items.contains { $0.title == "Remove Item Style" })
                expect(!plainMenu.items.contains { $0.title == "Remove Item Style" })

                let contextItem = try unwrap(styledMenu.items.first { $0.title == "Remove Item Style" })
                expectEqual(coordinator.validateMenuItem(contextItem), true)
                _ = (contextItem.target as? NSObject)?.perform(contextItem.action, with: contextItem)
                expectEqual(removedIDs, [10])
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("Remove Item Style on a row never strips a different row in the selection") {
        MainActor.assumeIsolated {
            do {
                let history = ClipboardHistory(store: try ClipboardStore(inMemory: true))
                let model = AppModel(history: history)
                model.bootstrap()
                guard case .inserted(let styledEntry) = try history.record([
                    Fixtures.text("styled hello"),
                    Flavour(itemIndex: 0, type: PasteboardTypes.html, data: Data("<b>styled hello</b>".utf8)),
                ]),
                case .inserted(let plainEntry) = try history.record([
                    Fixtures.text("plain hello"),
                ]) else {
                    TestRunner.fail("could not record test entries")
                    return
                }
                model.reload()
                model.selection.set(ids: [styledEntry.id, plainEntry.id], focus: plainEntry.id)

                expectEqual(model.canRemoveStyle(for: plainEntry.id), false, "the plain clicked row is not offered the command")
                expectEqual(model.canRemoveStyleFromSelection, true, "the Item menu still offers it for the selection")

                model.removeStyleFromRow(plainEntry.id)
                let stillStyled = try unwrap(try history.store.entry(id: styledEntry.id))
                expectEqual(stillStyled.canRemoveStyle, true, "a plain row never strips another row's formatting")

                model.removeStyleFromRow(styledEntry.id)
                let stripped = try unwrap(try history.store.entry(id: styledEntry.id))
                expectEqual(stripped.canRemoveStyle, false, "the styled clicked row removes its own style")
                expectEqual(stripped.flavours.map(\.type), [PasteboardTypes.utf8Text])
                let untouchedPlain = try unwrap(try history.store.entry(id: plainEntry.id))
                expectEqual(untouchedPlain.flavours.map(\.type), [PasteboardTypes.utf8Text])
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }
}
