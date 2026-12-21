import AppKit
import Foundation

func registerEntryDragTests() {
    TestRunner.currentSuite = "EntryDrag"

    @MainActor
    func makeRow(id: Int64, text: String? = nil, kind: ClipboardContentKind = .text) -> EntryRow {
        EntryRow(
            id: id,
            number: Int(id),
            kind: kind,
            primaryText: text,
            richText: nil,
            fileNames: [],
            fileCount: 0,
            relativeTime: "just now",
            pinned: false,
            hasNote: false,
            icon: nil
        )
    }

    TestRunner.add("dragging row writes standard utf8 text to pasteboard item for external apps") {
        MainActor.assumeIsolated {
            let entryID: Int64 = 42
            let text = "Hello from CopyQmac drag"
            let entry = ClipboardEntry(
                id: entryID,
                createdAt: Date(),
                tabID: 1,
                flavours: [
                    Flavour(itemIndex: 0, type: PasteboardTypes.mimeText, data: Data(text.utf8))
                ]
            )
            let row = makeRow(id: entryID, text: text)
            let list = EntryListView(
                rows: [row],
                rowsRevision: 1,
                selection: SelectionState(),
                singleClickActivates: false,
                actions: EntryRowActions(entry: { id in id == entryID ? entry : nil }),
                contextActions: .none,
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
            let table = EntryListView.makeTableView(coordinator: coordinator)
            coordinator.attach(to: table)

            guard let writer = coordinator.tableView(table, pasteboardWriterForRow: 0) as? NSPasteboardItem else {
                TestRunner.fail("pasteboardWriterForRow must return an NSPasteboardItem")
                return
            }

            expectEqual(
                writer.string(forType: EntryDrag.pasteboardType),
                "42",
                "internal id type must be preserved for internal drag"
            )
            expectEqual(
                writer.string(forType: NSPasteboard.PasteboardType(PasteboardTypes.utf8Text)),
                text,
                "standard utf8 plain text must be attached for external drag"
            )
        }
    }

    TestRunner.add("dragging image row attaches public.png to pasteboard item") {
        MainActor.assumeIsolated {
            let entryID: Int64 = 43
            let fakePngData = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
            let entry = ClipboardEntry(
                id: entryID,
                createdAt: Date(),
                tabID: 1,
                flavours: [
                    Flavour(itemIndex: 0, type: "image/png", data: fakePngData)
                ]
            )
            let row = makeRow(id: entryID, kind: .image)
            let list = EntryListView(
                rows: [row],
                rowsRevision: 1,
                selection: SelectionState(),
                singleClickActivates: false,
                actions: EntryRowActions(entry: { id in id == entryID ? entry : nil }),
                contextActions: .none,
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
            let table = EntryListView.makeTableView(coordinator: coordinator)
            coordinator.attach(to: table)

            guard let writer = coordinator.tableView(table, pasteboardWriterForRow: 0) as? NSPasteboardItem else {
                TestRunner.fail("pasteboardWriterForRow must return an NSPasteboardItem")
                return
            }

            expectEqual(
                writer.string(forType: EntryDrag.pasteboardType),
                "43",
                "internal id type must be preserved"
            )
            expectEqual(
                writer.data(forType: NSPasteboard.PasteboardType(PasteboardTypes.png)),
                fakePngData,
                "standard public.png must be attached for external drag"
            )
        }
    }

    TestRunner.add("dragging file row attaches public.file-url to pasteboard item") {
        MainActor.assumeIsolated {
            let entryID: Int64 = 44
            let fileURI = "file:///tmp/sample.txt\r\n"
            let entry = ClipboardEntry(
                id: entryID,
                createdAt: Date(),
                tabID: 1,
                flavours: [
                    Flavour(itemIndex: 0, type: PasteboardTypes.mimeUriList, data: Data(fileURI.utf8))
                ]
            )
            let row = makeRow(id: entryID, text: "sample.txt", kind: .files)
            let list = EntryListView(
                rows: [row],
                rowsRevision: 1,
                selection: SelectionState(),
                singleClickActivates: false,
                actions: EntryRowActions(entry: { id in id == entryID ? entry : nil }),
                contextActions: .none,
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
            let table = EntryListView.makeTableView(coordinator: coordinator)
            coordinator.attach(to: table)

            guard let writer = coordinator.tableView(table, pasteboardWriterForRow: 0) as? NSPasteboardItem else {
                TestRunner.fail("pasteboardWriterForRow must return an NSPasteboardItem")
                return
            }

            expectEqual(
                writer.string(forType: EntryDrag.pasteboardType),
                "44",
                "internal id type must be preserved"
            )
            guard let fileURLData = writer.data(forType: NSPasteboard.PasteboardType(PasteboardTypes.fileURL)),
                  let urlString = String(data: fileURLData, encoding: .utf8)
            else {
                TestRunner.fail("public.file-url must be present and valid UTF-8")
                return
            }
            expectEqual(urlString, "file:///tmp/sample.txt")
        }
    }

    TestRunner.add("multi-selection drag attaches standard types to each dragged item") {
        MainActor.assumeIsolated {
            let entry1 = ClipboardEntry(
                id: 101,
                createdAt: Date(),
                tabID: 1,
                flavours: [
                    Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("First item text".utf8))
                ]
            )
            let entry2 = ClipboardEntry(
                id: 102,
                createdAt: Date(),
                tabID: 1,
                flavours: [
                    Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("Second item text".utf8))
                ]
            )
            let rows = [
                makeRow(id: 101, text: "First item text"),
                makeRow(id: 102, text: "Second item text"),
            ]
            let entries: [Int64: ClipboardEntry] = [101: entry1, 102: entry2]
            let selection = SelectionState()
            selection.set(ids: [101, 102], focus: 101)
            let list = EntryListView(
                rows: rows,
                rowsRevision: 1,
                selection: selection,
                singleClickActivates: false,
                actions: EntryRowActions(entry: { entries[$0] }),
                contextActions: .none,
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
            let table = EntryListView.makeTableView(coordinator: coordinator)
            coordinator.attach(to: table)
            table.selectRowIndexes(IndexSet([0, 1]), byExtendingSelection: false)

            guard let writer0 = coordinator.tableView(table, pasteboardWriterForRow: 0) as? NSPasteboardItem else {
                TestRunner.fail("writer0 must be NSPasteboardItem")
                return
            }
            expectEqual(writer0.string(forType: EntryDrag.pasteboardType), "101")
            expectEqual(
                writer0.string(forType: NSPasteboard.PasteboardType(PasteboardTypes.utf8Text)),
                "First item text",
                "row 0 gets its own standard types"
            )

            guard let writer1 = coordinator.tableView(table, pasteboardWriterForRow: 1) as? NSPasteboardItem else {
                TestRunner.fail("writer1 must be NSPasteboardItem")
                return
            }
            expectEqual(writer1.string(forType: EntryDrag.pasteboardType), "102")
            expectEqual(
                writer1.string(forType: NSPasteboard.PasteboardType(PasteboardTypes.utf8Text)),
                "Second item text",
                "row 1 gets its own standard types"
            )
        }
    }

    TestRunner.add("dragging row outside selection attaches its own standard types") {
        MainActor.assumeIsolated {
            let entry1 = ClipboardEntry(
                id: 101,
                createdAt: Date(),
                tabID: 1,
                flavours: [Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("Item 1".utf8))]
            )
            let entry2 = ClipboardEntry(
                id: 102,
                createdAt: Date(),
                tabID: 1,
                flavours: [Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("Item 2".utf8))]
            )
            let rows = [makeRow(id: 101, text: "Item 1"), makeRow(id: 102, text: "Item 2")]
            let entries: [Int64: ClipboardEntry] = [101: entry1, 102: entry2]
            let list = EntryListView(
                rows: rows,
                rowsRevision: 1,
                selection: SelectionState(),
                singleClickActivates: false,
                actions: EntryRowActions(entry: { entries[$0] }),
                contextActions: .none,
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
            let table = EntryListView.makeTableView(coordinator: coordinator)
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            coordinator.attach(to: table)

            guard let writer1 = coordinator.tableView(table, pasteboardWriterForRow: 1) as? NSPasteboardItem else {
                TestRunner.fail("writer1 must be NSPasteboardItem")
                return
            }
            expectEqual(writer1.string(forType: EntryDrag.pasteboardType), "102")
            expectEqual(
                writer1.string(forType: NSPasteboard.PasteboardType(PasteboardTypes.utf8Text)),
                "Item 2",
                "dragging unselected row attaches its own standard types"
            )
        }
    }

    TestRunner.add("dragging row when entry is unavailable still writes internal drag type") {
        MainActor.assumeIsolated {
            let row = makeRow(id: 999, text: "ghost")
            let list = EntryListView(
                rows: [row],
                rowsRevision: 1,
                selection: SelectionState(),
                singleClickActivates: false,
                actions: .none,
                contextActions: .none,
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
            let table = EntryListView.makeTableView(coordinator: coordinator)
            coordinator.attach(to: table)

            guard let writer = coordinator.tableView(table, pasteboardWriterForRow: 0) as? NSPasteboardItem else {
                TestRunner.fail("writer must be NSPasteboardItem")
                return
            }
            expectEqual(writer.string(forType: EntryDrag.pasteboardType), "999")
            expectNil(writer.data(forType: NSPasteboard.PasteboardType(PasteboardTypes.utf8Text)))
        }
    }

    TestRunner.add("pasteboardWriterForRow returns nil for out of bounds row") {
        MainActor.assumeIsolated {
            let list = EntryListView(
                rows: [],
                rowsRevision: 1,
                selection: SelectionState(),
                singleClickActivates: false,
                actions: .none,
                contextActions: .none,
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
            let table = EntryListView.makeTableView(coordinator: coordinator)
            coordinator.attach(to: table)

            expectNil(coordinator.tableView(table, pasteboardWriterForRow: 0))
            expectNil(coordinator.tableView(table, pasteboardWriterForRow: -1))
        }
    }

    TestRunner.add("the drag session delegate publishes standard types and the internal id") {
        MainActor.assumeIsolated {
            let entryID: Int64 = 45
            let text = "Delegate drag payload"
            let entry = ClipboardEntry(
                id: entryID,
                createdAt: Date(),
                tabID: 1,
                flavours: [
                    Flavour(itemIndex: 0, type: PasteboardTypes.mimeText, data: Data(text.utf8))
                ]
            )
            let list = EntryListView(
                rows: [makeRow(id: entryID, text: text)],
                rowsRevision: 1,
                selection: SelectionState(),
                singleClickActivates: false,
                actions: EntryRowActions(entry: { id in id == entryID ? entry : nil }),
                contextActions: .none,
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
            let table = EntryListView.makeTableView(coordinator: coordinator)
            coordinator.attach(to: table)
            expect(
                coordinator.responds(
                    to: NSSelectorFromString("tableView:draggingSession:willBeginAtPoint:forRowIndexes:")
                ),
                "the table delegate must expose the drag-begin callback AppKit invokes"
            )

            let pasteboard = NSPasteboard(name: .init("copyqmac-delegate-drag-\(UUID().uuidString)"))
            guard let writer = coordinator.tableView(table, pasteboardWriterForRow: 0) as? NSPasteboardItem else {
                TestRunner.fail("pasteboardWriterForRow must return an NSPasteboardItem")
                return
            }
            pasteboard.clearContents()
            pasteboard.writeObjects([writer])

            let session = TestDraggingSession(pasteboard: pasteboard)
            coordinator.tableView(
                table,
                draggingSession: session,
                willBeginAt: .zero,
                forRowIndexes: IndexSet(integer: 0)
            )

            expectEqual(pasteboard.string(forType: .init(PasteboardTypes.utf8Text)), text)
            expectEqual(pasteboard.string(forType: EntryDrag.pasteboardType), String(entryID))
            // The entry's own item plus the file promise that lets Finder write
            // a real file; the promise must not duplicate or replace the item.
            expectEqual(pasteboard.pasteboardItems?.count, 2)
            expectEqual(
                pasteboard.pasteboardItems?.filter {
                    $0.types.map(\.rawValue).contains("com.apple.NSFilePromiseItemMetaData")
                }.count,
                1
            )
        }
    }

    /// A laid-out table with the drag delegate attached, so a suite can drive
    /// the drag callbacks AppKit would send without a live drag session.
    @MainActor
    func makeDragList(
        rowCount: Int,
        onChange: @escaping (ListSelectionChange) -> Void
    ) -> (coordinator: EntryListView.Coordinator, table: EntryTableView, rows: [EntryRow]) {
        // The selection delegate reads `NSApp.currentEvent` for modifier flags,
        // so the drag harness has to initialize the application even when this
        // suite runs on its own instead of after another AppKit test.
        NSApplication.shared.setActivationPolicy(.prohibited)
        let rows = (1...rowCount).map { makeRow(id: Int64($0), text: "entry \($0)") }
        let list = EntryListView(
            rows: rows,
            rowsRevision: 1,
            selection: SelectionState(),
            singleClickActivates: false,
            actions: .none,
            contextActions: .none,
            onSelectionChange: onChange,
            onActivate: { _ in },
            onCopy: { _ in },
            onFocusChange: { _ in },
            onRowBecameVisible: { _ in },
            banner: nil,
            onBannerAction: {},
            onBannerDismiss: {}
        )
        let coordinator = list.makeCoordinator()
        let table = EntryTableView()
        table.headerView = nil
        table.addTableColumn(NSTableColumn(identifier: EntryListView.Coordinator.columnIdentifier))
        table.frame = NSRect(x: 0, y: 0, width: 240, height: 40 * CGFloat(rowCount))
        table.rowHeight = 40
        table.intercellSpacing = .zero
        table.dataSource = coordinator
        table.reloadData()
        coordinator.attach(to: table)
        table.delegate = coordinator
        return (coordinator, table, rows)
    }

    @MainActor
    func pressRow(_ row: Int, in table: EntryTableView) {
        table.beginMouseDown(at: NSPoint(x: 10, y: table.rect(ofRow: row).midY))
    }

    TestRunner.add("starting a drag reports the rows it carries as the selection") {
        MainActor.assumeIsolated {
            var changes: [ListSelectionChange] = []
            let harness = makeDragList(rowCount: 5) { changes.append($0) }
            let table = harness.table
            table.selectRowIndexes(IndexSet([0, 2]), byExtendingSelection: false)
            // The press that starts the drag is on row 2, inside the selection.
            pressRow(2, in: table)

            harness.coordinator.tableView(
                table,
                draggingSession: TestDraggingSession(
                    pasteboard: NSPasteboard(name: .init("copyqmac-drag-select-\(UUID().uuidString)"))
                ),
                willBeginAt: .zero,
                forRowIndexes: IndexSet([0, 2])
            )

            guard let change = changes.last else {
                TestRunner.fail("the drag must report the rows it carries")
                return
            }
            expectNil(change.clickedID, "a drag reports the rows it carries, not a click")
            expectEqual(
                change.ids,
                Set([harness.rows[0].id, harness.rows[2].id]),
                "dragging one row of a multi-selection keeps the whole selection"
            )
            expectEqual(change.focus, harness.rows[2].id, "the row under the pointer leads the drag")
        }
    }

    TestRunner.add("a drag started on a row outside the selection reports only that row") {
        MainActor.assumeIsolated {
            var changes: [ListSelectionChange] = []
            let harness = makeDragList(rowCount: 5) { changes.append($0) }
            let table = harness.table
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            pressRow(3, in: table)

            harness.coordinator.tableView(
                table,
                draggingSession: TestDraggingSession(
                    pasteboard: NSPasteboard(name: .init("copyqmac-drag-select-\(UUID().uuidString)"))
                ),
                willBeginAt: .zero,
                forRowIndexes: IndexSet(integer: 3)
            )

            guard let change = changes.last else {
                TestRunner.fail("the drag must report the row it carries")
                return
            }
            expectEqual(
                change.ids,
                Set([harness.rows[3].id]),
                "the dragged row replaces the selection it was not part of"
            )
            expectEqual(change.focus, harness.rows[3].id, "the dragged row becomes the focus")
        }
    }

    TestRunner.add("a finished drag session clears the row recorded at mouse-down") {
        MainActor.assumeIsolated {
            let harness = makeDragList(rowCount: 5) { _ in }
            let table = harness.table
            pressRow(3, in: table)
            expectEqual(table.clickedRowForSelection, 3, "the press records the row under the pointer")
            expect(
                harness.coordinator.responds(
                    to: NSSelectorFromString("tableView:draggingSession:endedAtPoint:operation:")
                ),
                "the table delegate must expose the drag-end callback AppKit invokes"
            )

            harness.coordinator.tableView(
                table,
                draggingSession: TestDraggingSession(
                    pasteboard: NSPasteboard(name: .init("copyqmac-drag-end-\(UUID().uuidString)"))
                ),
                endedAt: .zero,
                operation: .copy
            )

            expectEqual(
                table.clickedRowForSelection,
                -1,
                "the mouse-down row does not outlive the drag that consumed its mouse-up"
            )
        }
    }

    TestRunner.add("paste-back restores non-standard stored flavour bytes without derived legacy types") {
        let pdfData = Data([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x37])
        let webArchiveData = Data(repeating: 0x5A, count: 32)
        let htmlData = Data("<b>label</b>".utf8)
        let rtfData = Data(#"{\rtf1 label}"#.utf8)
        let fileURLData = Data("file:///tmp/label.txt".utf8)
        let flavours = [
            Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("label".utf8)),
            Flavour(itemIndex: 0, type: "com.adobe.pdf", data: pdfData),
            Flavour(itemIndex: 0, type: "com.apple.webarchive", data: webArchiveData),
            Flavour(itemIndex: 0, type: PasteboardTypes.html, data: htmlData),
            Flavour(itemIndex: 0, type: PasteboardTypes.rtf, data: rtfData),
            Flavour(itemIndex: 0, type: PasteboardTypes.fileURL, data: fileURLData),
        ]
        let pboard = NSPasteboard(name: .init("copyqmac-pasteback-all-flavours-\(UUID().uuidString)"))
        PasteboardBridge.write(flavours, to: pboard)
        expectEqual(pboard.data(forType: .init("com.adobe.pdf")), pdfData)
        expectEqual(pboard.data(forType: .init("com.apple.webarchive")), webArchiveData)
        expectEqual(pboard.string(forType: .init(PasteboardTypes.utf8Text)), "label")
        expectEqual(pboard.data(forType: .init(PasteboardTypes.html)), htmlData)
        expectEqual(pboard.data(forType: .init(PasteboardTypes.rtf)), rtfData)
        expectEqual(pboard.data(forType: .init(PasteboardTypes.fileURL)), fileURLData)
        let types = Set(pboard.types?.map(\.rawValue) ?? [])
        expect(
            types.isSuperset(of: [
                PasteboardTypes.utf8Text, "com.adobe.pdf", "com.apple.webarchive",
                PasteboardTypes.html, PasteboardTypes.rtf, PasteboardTypes.fileURL,
            ]),
            "paste-back must preserve every stored flavour"
        )
        expectNil(pboard.data(forType: .init(PasteboardTypes.legacyHTML)))
        expectNil(pboard.data(forType: .init(PasteboardTypes.legacyRTF)))
    }

    TestRunner.add("write preserves non-allowlisted flavours during paste-back") {
        let pdfData = Data([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x37])
        let webArchiveData = Data(repeating: 0x5A, count: 32)
        let rtfdData = Data("rtfd-archive-bytes".utf8)
        let webpData = Data([0x52, 0x49, 0x46, 0x46, 0x00, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50])
        let flavours = [
            Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("plain".utf8)),
            Flavour(itemIndex: 0, type: "com.adobe.pdf", data: pdfData),
            Flavour(itemIndex: 0, type: "public.webarchive", data: webArchiveData),
            Flavour(itemIndex: 0, type: "public.rtfd", data: rtfdData),
            Flavour(itemIndex: 0, type: "public.webp", data: webpData),
        ]
        let pboard = NSPasteboard(name: .init("copyqmac-pasteback-non-allowlist-\(UUID().uuidString)"))
        PasteboardBridge.write(flavours, to: pboard)
        expectEqual(pboard.data(forType: .init("com.adobe.pdf")), pdfData)
        expectEqual(pboard.data(forType: .init("public.webarchive")), webArchiveData)
        expectEqual(pboard.data(forType: .init("public.rtfd")), rtfdData)
        expectEqual(pboard.data(forType: .init("public.webp")), webpData)
        expectEqual(pboard.string(forType: .init(PasteboardTypes.utf8Text)), "plain")
    }

    TestRunner.add("PasteboardBridge.pasteboardItems converts MIME flavours and strips bookkeeping") {
        let flavours = [
            Flavour(itemIndex: 0, type: PasteboardTypes.mimeText, data: Data("plain text".utf8)),
            Flavour(itemIndex: 0, type: PasteboardTypes.mimeHtml, data: Data("<b>bold</b>".utf8)),
            Flavour(itemIndex: 0, type: PasteboardTypes.mimeRtf, data: Data("{\\rtf1 test}".utf8)),
            Flavour(itemIndex: 0, type: "image/png", data: Data([0x89, 0x50, 0x4E, 0x47])),
            Flavour(itemIndex: 0, type: Fingerprint.syncBaseNameFlavour, data: Data("sync_123".utf8)),
        ]
        let items = PasteboardBridge.pasteboardItems(from: flavours)
        expectEqual(items.count, 1)
        let item = items[0]
        let types = Set(item.types.map(\.rawValue))
        expect(types.contains(PasteboardTypes.utf8Text), "utf8Text synthesised")
        expect(types.contains(PasteboardTypes.html), "html synthesised")
        expect(types.contains(PasteboardTypes.rtf), "rtf synthesised")
        expect(types.contains(PasteboardTypes.png), "png synthesised")
        expect(!types.contains(Fingerprint.syncBaseNameFlavour), "bookkeeping flavour excluded")
    }

    TestRunner.add("pasteboardItems preserves every legacy and MIME file URL") {
        let legacyPaths = ["/tmp/a.txt", "/tmp/b.txt"]
        let legacy = try! PropertyListSerialization.data(
            fromPropertyList: legacyPaths,
            format: .xml,
            options: 0
        )
        let flavours = [
            Flavour(itemIndex: 0, type: PasteboardTypes.legacyFilenames, data: legacy),
            Flavour(itemIndex: 1, type: PasteboardTypes.mimeUriList, data: Data("file:///tmp/c.txt\r\nfile:///tmp/d.txt\r\n".utf8)),
            Flavour(itemIndex: 2, type: PasteboardTypes.fileURL, data: Data("file:///tmp/e.txt".utf8)),
            Flavour(itemIndex: 3, type: PasteboardTypes.fileURL, data: Data("file:///tmp/f.txt".utf8)),
        ]
        let pboard = NSPasteboard(name: .init("copyqmac-file-items-\(UUID().uuidString)"))
        PasteboardBridge.write(flavours, to: pboard)
        let snapshot = PasteboardBridge.snapshot(of: pboard)
        let urls = FlavourDecoder.fileURLs(from: snapshot) ?? []
        expectEqual(urls.map(\.path), legacyPaths + ["/tmp/c.txt", "/tmp/d.txt", "/tmp/e.txt", "/tmp/f.txt"])
    }

    TestRunner.add("derived file URLs do not duplicate native URLs across items") {
        let shared = ["/tmp/shared-a.txt", "/tmp/shared-b.txt"]
        let legacy = try! PropertyListSerialization.data(
            fromPropertyList: shared,
            format: .xml,
            options: 0
        )
        let flavours = [
            Flavour(itemIndex: 0, type: PasteboardTypes.legacyFilenames, data: legacy),
            Flavour(itemIndex: 0, type: PasteboardTypes.fileURL, data: Data("file:///tmp/shared-a.txt".utf8)),
            Flavour(itemIndex: 1, type: PasteboardTypes.fileURL, data: Data("file:///tmp/shared-b.txt\r\n".utf8)),
        ]

        let pboard = NSPasteboard(name: .init("copyqmac-file-dedupe-\(UUID().uuidString)"))
        PasteboardBridge.write(flavours, to: pboard)
        let snapshot = PasteboardBridge.snapshot(of: pboard)
        expectEqual((FlavourDecoder.fileURLs(from: snapshot) ?? []).map(\.path), shared)
        expectEqual(snapshot.filter { $0.type == PasteboardTypes.fileURL }.count, 2)

        let dragPboard = NSPasteboard(name: .init("copyqmac-file-drag-dedupe-\(UUID().uuidString)"))
        PasteboardBridge.writeDragData(
            for: [ClipboardEntry(id: 77, createdAt: Date(), flavours: flavours)],
            to: dragPboard
        )
        let dragSnapshot = PasteboardBridge.snapshot(of: dragPboard)
        expectEqual((FlavourDecoder.fileURLs(from: dragSnapshot) ?? []).map(\.path), shared)
        expectEqual(dragSnapshot.filter { $0.type == PasteboardTypes.fileURL }.count, 2)

        let nativeData = Data("file:///tmp/native.txt\r\n".utf8)
        let legacyURLs = Data("file:///tmp/native.txt\r\nfile:///tmp/other.txt\r\n".utf8)
        let item = NSPasteboardItem()
        PasteboardBridge.attachDragTypes(from: [
            Flavour(itemIndex: 0, type: PasteboardTypes.mimeUriList, data: legacyURLs),
            Flavour(itemIndex: 1, type: PasteboardTypes.fileURL, data: nativeData),
        ], to: item)
        expectEqual(item.data(forType: .init(PasteboardTypes.fileURL)), nativeData)
        expectNil(item.data(forType: .init(PasteboardTypes.utf8Text)))
    }

    TestRunner.add("a multi-file drag produces separate file items and legacy filenames on the drag pasteboard") {
        MainActor.assumeIsolated {
            let legacyPaths = ["/tmp/a.txt", "/tmp/b.txt"]
            let legacy = try! PropertyListSerialization.data(
                fromPropertyList: legacyPaths,
                format: .xml,
                options: 0
            )
            let entries: [Int64: ClipboardEntry] = [
                1: ClipboardEntry(
                    id: 1,
                    createdAt: Date(),
                    flavours: [Flavour(itemIndex: 0, type: PasteboardTypes.legacyFilenames, data: legacy)]
                ),
                2: ClipboardEntry(
                    id: 2,
                    createdAt: Date(),
                    flavours: [
                        Flavour(itemIndex: 0, type: PasteboardTypes.mimeUriList, data: Data("file:///tmp/c.txt\r\nfile:///tmp/d.txt\r\n".utf8))
                    ]
                ),
            ]
            let list = EntryListView(
                rows: [makeRow(id: 1), makeRow(id: 2)],
                rowsRevision: 1,
                selection: SelectionState(),
                singleClickActivates: false,
                actions: EntryRowActions(entry: { entries[$0] }),
                contextActions: .none,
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
            let table = EntryListView.makeTableView(coordinator: coordinator)
            coordinator.attach(to: table)

            let pboard = NSPasteboard(name: .init("copyqmac-drag-test-\(UUID().uuidString)"))
            coordinator.tableView(
                table,
                draggingSession: TestDraggingSession(pasteboard: pboard),
                willBeginAt: .zero,
                forRowIndexes: IndexSet([0, 1])
            )

            let snapshot = PasteboardBridge.snapshot(of: pboard)
            let urls = FlavourDecoder.fileURLs(from: snapshot) ?? []
            expectEqual(urls.map(\.path), ["/tmp/a.txt", "/tmp/b.txt", "/tmp/c.txt", "/tmp/d.txt"])

            let filenames = pboard.propertyList(forType: .init(PasteboardTypes.legacyFilenames)) as? [String]
            expectEqual(filenames, ["/tmp/a.txt", "/tmp/b.txt", "/tmp/c.txt", "/tmp/d.txt"])

            guard let items = pboard.pasteboardItems, items.count == 4 else {
                TestRunner.fail("drag pasteboard must have 4 separate items for the 4 files")
                return
            }
            expectEqual(items[0].string(forType: EntryDrag.pasteboardType), "1")
            expectEqual(items[2].string(forType: EntryDrag.pasteboardType), "2")
        }
    }

    TestRunner.add("drag derivation supports legacy HTML and RTF representations") {
        let htmlContent = "<b>legacy html</b>"
        let rtfContent = "{\\rtf1 legacy rtf}"
        let flavours = [
            Flavour(itemIndex: 0, type: PasteboardTypes.legacyHTML, data: Data(htmlContent.utf8)),
            Flavour(itemIndex: 0, type: PasteboardTypes.legacyRTF, data: Data(rtfContent.utf8)),
        ]
        let item = NSPasteboardItem()
        PasteboardBridge.attachDragTypes(from: flavours, to: item)
        expectEqual(item.string(forType: .html), htmlContent)
        expectEqual(item.string(forType: .rtf), rtfContent)

        let pboard = NSPasteboard(name: .init("copyqmac-legacy-rich-\(UUID().uuidString)"))
        let entry = ClipboardEntry(id: 42, createdAt: Date(), flavours: flavours)
        PasteboardBridge.writeDragData(for: [entry], to: pboard)
        expectEqual(pboard.string(forType: .html), htmlContent)
        expectEqual(pboard.string(forType: .rtf), rtfContent)
        expectEqual(pboard.data(forType: .init(PasteboardTypes.legacyHTML)), Data(htmlContent.utf8))
        expectEqual(pboard.data(forType: .rtf), Data(rtfContent.utf8))
    }

    TestRunner.add("drag legacy rich text comes from the first item only") {
        let laterHTML = "<i>later html</i>"
        let otherRTF = "{\\rtf1 other rtf}"
        let entries = [
            ClipboardEntry(
                id: 1,
                createdAt: Date(),
                flavours: [
                    Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("first".utf8)),
                    Flavour(itemIndex: 1, type: PasteboardTypes.html, data: Data(laterHTML.utf8)),
                ]
            ),
            ClipboardEntry(
                id: 2,
                createdAt: Date(),
                flavours: [
                    Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("second".utf8)),
                    Flavour(itemIndex: 0, type: PasteboardTypes.rtf, data: Data(otherRTF.utf8)),
                ]
            ),
        ]
        let pboard = NSPasteboard(name: .init("copyqmac-drag-rich-items-\(UUID().uuidString)"))
        PasteboardBridge.writeDragData(for: entries, to: pboard)
        let items = pboard.pasteboardItems ?? []
        expectEqual(items.count, 3)
        expectEqual(items[0].string(forType: .string), "first")
        expectNil(
            pboard.data(forType: .init(PasteboardTypes.legacyHTML)),
            "the first item must not inherit a later item's HTML"
        )
        expectNil(
            pboard.data(forType: .init(PasteboardTypes.legacyRTF)),
            "the first item must not inherit another entry's RTF"
        )
        expectEqual(items[1].data(forType: .init(PasteboardTypes.html)), Data(laterHTML.utf8))
        expectEqual(items[2].data(forType: .init(PasteboardTypes.rtf)), Data(otherRTF.utf8))
    }

    TestRunner.add("drag derivation preserves non-PNG image formats (JPEG, TIFF, GIF, HEIC)") {
        let formats: [(String, String, Data)] = [
            ("image/jpeg", PasteboardTypes.jpeg, Data([0xFF, 0xD8, 0xFF, 0xE0])),
            ("image/tiff", PasteboardTypes.tiff, Data([0x49, 0x49, 0x2A, 0x00])),
            ("image/gif", "com.compuserve.gif", Data([0x47, 0x49, 0x46, 0x38])),
            ("image/heic", PasteboardTypes.heic, Data([0x00, 0x00, 0x00, 0x18])),
        ]
        for (mime, expectedType, sampleBytes) in formats {
            let flavours = [Flavour(itemIndex: 0, type: mime, data: sampleBytes)]
            let item = NSPasteboardItem()
            PasteboardBridge.attachDragTypes(from: flavours, to: item)
            expectEqual(
                item.data(forType: .init(expectedType)),
                sampleBytes,
                "\(mime) must map to native type \(expectedType)"
            )
        }
    }

    TestRunner.add("drag derivation ignores non-standard stored payloads") {
        let data = Data(repeating: 0x41, count: 1_000_000)
        guard let raw = QtCompression.compress(data) else {
            TestRunner.fail("could not compress payload")
            return
        }
        let customType = "com.example.custom-payload"
        let flavours = [
            Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("visible".utf8)),
            Flavour(itemIndex: 0, type: customType, rawData: raw, isCompressed: true),
        ]
        let item = NSPasteboardItem()
        PasteboardBridge.attachDragTypes(from: flavours, to: item)
        expectEqual(item.string(forType: .string), "visible")
        expectNil(
            item.data(forType: NSPasteboard.PasteboardType(customType)),
            "non-standard payloads must not be materialised for a drag"
        )

        let pboard = NSPasteboard(name: .init("copyqmac-drag-containment-\(UUID().uuidString)"))
        let entry = ClipboardEntry(id: 1, createdAt: Date(), flavours: flavours)
        PasteboardBridge.writeDragData(for: [entry], to: pboard)
        expectEqual(pboard.string(forType: .string), "visible")
        expectNil(
            pboard.data(forType: NSPasteboard.PasteboardType(customType)),
            "non-standard payloads must not reach the drag pasteboard"
        )
    }

    TestRunner.add("draggedEntryIDs reads single and multiple entry IDs from pasteboard") {
        let pboard = NSPasteboard(name: .init("copyqmac-drag-ids-\(UUID().uuidString)"))
        let first = NSPasteboardItem()
        first.setString("101", forType: EntryDrag.pasteboardType)
        let second = NSPasteboardItem()
        second.setString("202", forType: EntryDrag.pasteboardType)
        let invalid = NSPasteboardItem()
        invalid.setString("not-an-id", forType: EntryDrag.pasteboardType)
        pboard.writeObjects([first, second, invalid])

        let ids = MainActor.assumeIsolated {
            EntryListView.Coordinator.draggedEntryIDs(from: pboard)
        }
        expectEqual(ids, Set([101, 202]))
    }

    TestRunner.add("ItemReorderPolicy drag reorder moves single and multiple unpinned items without affecting pinned items") {
        let order: [Int64] = [1, 2, 10, 20, 30, 40]
        let pinned: [Int64: Bool] = [1: true, 2: true, 10: false, 20: false, 30: false, 40: false]

        // Single unpinned item dragged down before row 4 (item 30).
        expectEqual(
            ItemReorderPolicy.moveByDrag(order: order, pinned: pinned, draggedIDs: [10], toRow: 4),
            [1, 2, 20, 10, 30, 40],
            "dragging row 2 before row 4 places 10 after 20"
        )

        // Single unpinned item dragged up to the first unpinned slot (right after pinned block).
        expectEqual(
            ItemReorderPolicy.moveByDrag(order: order, pinned: pinned, draggedIDs: [40], toRow: 2),
            [1, 2, 40, 10, 20, 30],
            "dragging to pinnedCount places item at top of unpinned section"
        )

        // Single unpinned item dragged to bottom.
        expectEqual(
            ItemReorderPolicy.moveByDrag(order: order, pinned: pinned, draggedIDs: [10], toRow: 6),
            [1, 2, 20, 30, 40, 10],
            "dragging to order.count places item at bottom"
        )

        // Multiple unpinned items dragged down preserve relative order.
        expectEqual(
            ItemReorderPolicy.moveByDrag(order: order, pinned: pinned, draggedIDs: [10, 30], toRow: 5),
            [1, 2, 20, 10, 30, 40],
            "multi drag down preserves relative order"
        )

        // Multiple unpinned items dragged up to top of unpinned section preserve relative order.
        expectEqual(
            ItemReorderPolicy.moveByDrag(order: order, pinned: pinned, draggedIDs: [20, 40], toRow: 2),
            [1, 2, 20, 40, 10, 30],
            "multi drag up preserves relative order"
        )

        // Dropping inside or above pinned block is forbidden and leaves order intact.
        expect(!ItemReorderPolicy.canDropByDrag(order: order, pinned: pinned, draggedIDs: [10], toRow: 0))
        expect(!ItemReorderPolicy.canDropByDrag(order: order, pinned: pinned, draggedIDs: [10], toRow: 1))
        expectEqual(
            ItemReorderPolicy.moveByDrag(order: order, pinned: pinned, draggedIDs: [10], toRow: 1),
            order
        )

        // Dragging a pinned item alone or mixed with unpinned is forbidden.
        expect(!ItemReorderPolicy.canDropByDrag(order: order, pinned: pinned, draggedIDs: [1], toRow: 4))
        expect(!ItemReorderPolicy.canDropByDrag(order: order, pinned: pinned, draggedIDs: [1, 10], toRow: 4))
        expectEqual(
            ItemReorderPolicy.moveByDrag(order: order, pinned: pinned, draggedIDs: [1, 10], toRow: 4),
            order
        )
    }

    TestRunner.add("AppModel drag reorder updates item numbers while protecting pinned entries and respecting filter") {
        let store = try ClipboardStore(inMemory: true)
        let history = ClipboardHistory(store: store)
        let tab = try unwrap(try store.defaultTab(), "default tab must exist")
        let e1 = try store.insert(ClipboardEntry(
            createdAt: Date(timeIntervalSince1970: 1),
            pinned: true,
            tabID: tab.id,
            flavours: [Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("pinned".utf8))]
        ))
        let e2 = try store.insert(ClipboardEntry(
            createdAt: Date(timeIntervalSince1970: 2),
            tabID: tab.id,
            flavours: [Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("u1".utf8))]
        ))
        let e3 = try store.insert(ClipboardEntry(
            createdAt: Date(timeIntervalSince1970: 3),
            tabID: tab.id,
            flavours: [Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("u2".utf8))]
        ))
        let e4 = try store.insert(ClipboardEntry(
            createdAt: Date(timeIntervalSince1970: 4),
            tabID: tab.id,
            flavours: [Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("u3".utf8))]
        ))

        MainActor.assumeIsolated {
            let model = AppModel(history: history)
            model.reload()
            // Display order: [e1 (pinned, #1), e4 (#2), e3 (#3), e2 (#4)].
            expectEqual(model.entries.map(\.id), [e1.id, e4.id, e3.id, e2.id])
            expectEqual(model.rows.map(\.number), [1, 2, 3, 4])

            // Cannot drop above pinned row.
            expect(!model.reorderEntriesByDrag([e2.id], toRow: 0))
            expectEqual(model.entries.map(\.id), [e1.id, e4.id, e3.id, e2.id])

            // Cannot drag pinned row.
            expect(!model.reorderEntriesByDrag([e1.id], toRow: 3))
            expectEqual(model.entries.map(\.id), [e1.id, e4.id, e3.id, e2.id])

            // Multi-drag [e3, e2] to row 1 (right below pinned entry e1).
            expect(model.reorderEntriesByDrag([e3.id, e2.id], toRow: 1))
            expectEqual(model.entries.map(\.id), [e1.id, e3.id, e2.id, e4.id])
            expectEqual(model.rows.map(\.number), [1, 2, 3, 4])
            expectEqual(model.rows.first?.pinned, true, "pinned entry stays at #1")

            // Disabled while filtering.
            model.searchText = "u"
            expect(!model.canReorderEntriesByDrag)
            expect(!model.reorderEntriesByDrag([e4.id], toRow: 1))
            model.searchText = ""
            expectEqual(model.entries.map(\.id), [e1.id, e3.id, e2.id, e4.id])
        }
    }

    TestRunner.add("AppModel defers cross-tab move confirmation until active drag session ends") {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("copyqmac-drag-defer-\(UUID().uuidString)")
        let sourceDir = dir.appendingPathComponent("source-sync")
        let destDir = dir.appendingPathComponent("dest-sync")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)

        let store = try ClipboardStore(inMemory: true)
        var preferences = try store.preferences()
        preferences.syncPaused = false
        try store.setPreferences(preferences)
        let history = ClipboardHistory(store: store)
        let sourceTab = try store.insertTab(ClipboardTab(name: "SyncSource", syncFolder: sourceDir.path))
        let destTab = try store.insertTab(ClipboardTab(name: "SyncDest", syncFolder: destDir.path))
        let stem = "copyq_20261221010000123"
        try Data("drag-me".utf8).write(to: sourceDir.appendingPathComponent("\(stem).txt"))
        let entry = try store.insert(ClipboardEntry(
            createdAt: Date(timeIntervalSince1970: 10),
            tabID: sourceTab.id,
            flavours: [
                Flavour(itemIndex: 0, type: PasteboardTypes.utf8Text, data: Data("drag-me".utf8)),
                Flavour(itemIndex: 0, type: Fingerprint.syncBaseNameFlavour, data: Data(stem.utf8)),
            ]
        ))

        MainActor.assumeIsolated {
            let model = AppModel(history: history)
            model.selectTab(sourceTab.id)
            model.select(entry.id)
            var confirmCalls = 0
            model.confirmSyncMoveAsync = { _, _, _, completion in
                confirmCalls += 1
                completion(false)
            }

            model.beginEntryDrag(session: nil)
            model.scheduleMoveSelectionAfterDrag(toTabID: destTab.id)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            expectEqual(confirmCalls, 0, "confirmation must not open while drag session is active")

            model.endEntryDrag()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            expectEqual(confirmCalls, 1, "confirmation opens after drag session ends")
            expectEqual(
                model.entries.map(\.id),
                [entry.id],
                "cancelling confirmation leaves the entry in the source tab"
            )
        }
    }
}
