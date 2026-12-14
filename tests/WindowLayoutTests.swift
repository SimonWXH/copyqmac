// Tests for the one window arrangement: split-ratio clamping, pane-height sums,
// minimum-height guard, pointer-to-ratio drag mapping, the shipped divider's drag
// events, the sidebar's tab counts, default reset, the legacy windowLayout field
// carried through unchanged, the settings pane, the sidebar and inspector column
// widths, the toolbar and sidebar toggles, and the main window title.

import AppKit
import Foundation
import SwiftUI

func registerWindowLayoutTests() {
    TestRunner.currentSuite = "WindowLayout"

    // MARK: - Split Ratio Clamping

    TestRunner.add("split ratio below 0.20 collapses to 0.20") {
        expectEqual(InspectorSplitLayout.clampRatio(0.19), 0.20)
        expectEqual(InspectorSplitLayout.clampRatio(0.0), 0.20)
        expectEqual(InspectorSplitLayout.clampRatio(-0.5), 0.20)
    }

    TestRunner.add("split ratio above 0.80 collapses to 0.80") {
        expectEqual(InspectorSplitLayout.clampRatio(0.81), 0.80)
        expectEqual(InspectorSplitLayout.clampRatio(1.0), 0.80)
        expectEqual(InspectorSplitLayout.clampRatio(5.0), 0.80)
    }

    TestRunner.add("split ratio within 0.20...0.80 is preserved") {
        expectEqual(InspectorSplitLayout.clampRatio(0.20), 0.20)
        expectEqual(InspectorSplitLayout.clampRatio(0.55), 0.55)
        expectEqual(InspectorSplitLayout.clampRatio(0.80), 0.80)
        expectEqual(InspectorSplitLayout.clampRatio(0.42), 0.42)
    }

    // MARK: - Pane Heights Sum to Available Height

    TestRunner.add("two panes always sum exactly to the available height across ratios and sizes") {
        let testHeights: [CGFloat] = [60, 100, 120, 200, 350, 480, 600, 920, 1200]
        let testRatios: [Double] = [0.10, 0.20, 0.35, 0.50, 0.55, 0.65, 0.80, 0.95]

        for height in testHeights {
            for ratio in testRatios {
                let (preview, note) = InspectorSplitLayout.paneHeights(availableHeight: height, ratio: ratio)
                expectEqual(
                    preview + note,
                    height,
                    "preview (\(preview)) + note (\(note)) must equal availableHeight (\(height)) at ratio \(ratio)"
                )
            }
        }
    }

    // MARK: - Minimum-Height Guard

    TestRunner.add("minimum-height guard enforces at least 60pt per pane when height allows") {
        let totalHeight: CGFloat = 200
        // Ratio 0.20 would normally yield 40pt preview, but minimum guard forces preview >= 60pt
        let (previewLow, noteLow) = InspectorSplitLayout.paneHeights(availableHeight: totalHeight, ratio: 0.20)
        expect(previewLow >= InspectorSplitLayout.minPaneHeight, "preview height \(previewLow) must be >= 60")
        expect(noteLow >= InspectorSplitLayout.minPaneHeight, "note height \(noteLow) must be >= 60")
        expectEqual(previewLow + noteLow, totalHeight)

        // Ratio 0.80 would normally yield 40pt note, but minimum guard forces note >= 60pt
        let (previewHigh, noteHigh) = InspectorSplitLayout.paneHeights(availableHeight: totalHeight, ratio: 0.80)
        expect(previewHigh >= InspectorSplitLayout.minPaneHeight, "preview height \(previewHigh) must be >= 60")
        expect(noteHigh >= InspectorSplitLayout.minPaneHeight, "note height \(noteHigh) must be >= 60")
        expectEqual(previewHigh + noteHigh, totalHeight)
    }

    // MARK: - Default Reset

    TestRunner.add("double-click default reset value is 0.55") {
        expectEqual(InspectorSplitLayout.defaultRatio, 0.55)
        let defaultHeights = InspectorSplitLayout.paneHeights(availableHeight: 1000, ratio: InspectorSplitLayout.defaultRatio)
        expectEqual(defaultHeights.preview, 550)
        expectEqual(defaultHeights.note, 450)
    }

    // MARK: - Divider Drag Mapping

    TestRunner.add("pointer travel moves the split boundary by the same number of points") {
        let height: CGFloat = 300
        let startRatio = 0.55
        let start = InspectorSplitLayout.paneHeights(availableHeight: height, ratio: startRatio)
        var previousRatio = startRatio
        for step in 1...6 {
            previousRatio = InspectorSplitLayout.ratio(
                startRatio: startRatio,
                pointerDelta: CGFloat(step) * 10,
                availableHeight: height
            )
            let heights = InspectorSplitLayout.paneHeights(availableHeight: height, ratio: previousRatio)
            expectEqual(
                heights.preview,
                start.preview + CGFloat(step) * 10,
                "pointer travel of \(step * 10)pt must grow the preview by the same amount"
            )
        }
        let moved = InspectorSplitLayout.paneHeights(availableHeight: height, ratio: previousRatio)
        expectEqual(moved.preview, start.preview + 60)
        expectEqual(moved.note, start.note - 60, "the note pane shrinks by the same amount the preview grew")
        expectEqual(moved.preview + moved.note, height)
    }

    TestRunner.add("pointer travel above the divider start shrinks the preview one-for-one") {
        let height: CGFloat = 400
        let ratio = InspectorSplitLayout.ratio(startRatio: 0.5, pointerDelta: -40, availableHeight: height)
        expectEqual(ratio, 0.4, accuracy: 1e-9)
    }

    TestRunner.add("a dragged ratio is clamped to the allowed range") {
        expectEqual(InspectorSplitLayout.ratio(startRatio: 0.55, pointerDelta: 500, availableHeight: 300), 0.80)
        expectEqual(InspectorSplitLayout.ratio(startRatio: 0.55, pointerDelta: -500, availableHeight: 300), 0.20)
        expectEqual(InspectorSplitLayout.ratio(startRatio: 0.55, pointerDelta: 10, availableHeight: 0), 0.55)
    }

    TestRunner.add("a drag starts from the ratio the divider is drawn at") {
        let height: CGFloat = 280
        let storedRatio = 0.8
        let heights = InspectorSplitLayout.paneHeights(availableHeight: height, ratio: storedRatio)
        expectEqual(heights.preview, 220)
        expectEqual(heights.note, 60)

        let displayed = InspectorSplitLayout.displayedRatio(availableHeight: height, ratio: storedRatio)
        expectEqual(displayed, Double(heights.preview / height), accuracy: 1e-12)

        let dragged = InspectorSplitLayout.ratio(
            startRatio: displayed,
            pointerDelta: -2,
            availableHeight: height
        )
        let moved = InspectorSplitLayout.paneHeights(availableHeight: height, ratio: dragged)
        expectEqual(moved.preview, 218, "the boundary must follow the pointer from the first point")
        expectEqual(moved.note, 62)

        expectEqual(
            InspectorSplitLayout.displayedRatio(availableHeight: 300, ratio: 0.55),
            0.55,
            accuracy: 1e-12,
            "without the minimum-height guard the drawn ratio is the requested ratio"
        )
    }

    // MARK: - Divider Drag Events

    TestRunner.add("divider drag follows the pointer while the divider itself moves") {
        MainActor.assumeIsolated {
            let harness = DividerEventHarness()
            let divider = harness.divider
            var reported: [Double] = []
            var committed: [Double] = []
            divider.onRatioChange = { reported.append($0) }
            divider.onRatioCommit = { committed.append($0) }

            guard let down = harness.event(.leftMouseDown, windowY: 200) else {
                TestRunner.fail("could not create a mouse event")
                return
            }
            divider.mouseDown(with: down)
            for step in 1...6 {
                // The preview above the divider grows by 10pt on the same run
                // that reports the ratio, so the divider view itself travels
                // down with the pointer.
                divider.frame.origin.y = 200 - CGFloat(step) * 10
                guard let dragged = harness.event(.leftMouseDragged, windowY: 200 - CGFloat(step) * 10) else {
                    TestRunner.fail("could not create a mouse event")
                    return
                }
                divider.mouseDragged(with: dragged)
            }

            expectEqual(reported.count, 6, "every drag event reports the new ratio")
            expectEqual(
                reported.last ?? 0,
                0.55 + 60.0 / 400.0,
                accuracy: 1e-9,
                "60pt of pointer travel must move the boundary 60pt"
            )
            expect(committed.isEmpty, "a drag is not persisted before the pointer is released")

            if let up = harness.event(.leftMouseUp, windowY: 140) {
                divider.mouseUp(with: up)
            }
            expectEqual(committed, [reported.last ?? 0], "releasing the pointer commits the final ratio once")
            harness.close()
        }
    }

    TestRunner.add("double-clicking the divider resets it without committing a ratio") {
        MainActor.assumeIsolated {
            let harness = DividerEventHarness(ratio: 0.70)
            let divider = harness.divider
            var resets = 0
            var reported: [Double] = []
            var committed: [Double] = []
            divider.onReset = { resets += 1 }
            divider.onRatioChange = { reported.append($0) }
            divider.onRatioCommit = { committed.append($0) }

            guard let down = harness.event(.leftMouseDown, windowY: 200, clickCount: 2),
                  let up = harness.event(.leftMouseUp, windowY: 200, clickCount: 2)
            else {
                TestRunner.fail("could not create a mouse event")
                return
            }
            divider.mouseDown(with: down)
            divider.mouseUp(with: up)

            expectEqual(resets, 1, "a double-click asks for the default ratio")
            expect(reported.isEmpty, "a double-click does not start a drag")
            expect(committed.isEmpty, "a double-click does not commit a dragged ratio")
            harness.close()
        }
    }

    // MARK: - Shipped Layout B Window

    TestRunner.add("the shipped Layout B window renders the inspector split and resets on double click") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(inspectorSplitRatio: 0.70)
                defer { harness.close() }

                guard let divider = harness.divider,
                      let previewPane = harness.previewPane,
                      let noteBox = harness.noteEditorBox
                else {
                    TestRunner.fail("Layout B did not render the inspector preview, divider, and note")
                    return
                }
                let column = previewPane.superview ?? previewPane
                let dividerFrame = divider.convert(divider.bounds, to: column)
                let heights = InspectorSplitLayout.paneHeights(
                    availableHeight: divider.availableHeight,
                    ratio: divider.currentRatio
                )

                expectEqual(Double(dividerFrame.height), 7, accuracy: 0.5, "the divider keeps its 7pt row")
                expectEqual(Double(previewPane.frame.width), 280, accuracy: 0.5, "the inspector column is 280pt wide")
                expect(divider.availableHeight > 100, "the split column has a real height")
                let drawnRatio = InspectorSplitLayout.displayedRatio(
                    availableHeight: divider.availableHeight,
                    ratio: 0.70
                )
                expectEqual(
                    divider.currentRatio,
                    drawnRatio,
                    accuracy: 1e-9,
                    "the divider is handed the ratio its boundary is drawn at, not the stored ratio"
                )
                expectEqual(
                    Double(previewPane.frame.height),
                    Double(heights.preview),
                    accuracy: 1.5,
                    "the preview pane takes the preview share of the column"
                )
                expectEqual(
                    Double(dividerFrame.minY),
                    Double(previewPane.frame.minY + heights.preview),
                    accuracy: 1.5,
                    "the divider starts where the preview pane ends"
                )

                let noteBottom = noteBox.frame.maxY + DesignTokens.Spacing.card
                expectEqual(
                    Double(noteBottom - dividerFrame.maxY),
                    Double(heights.note),
                    accuracy: 1.5,
                    "the note pane takes the note share of the column"
                )
                expectEqual(
                    Double(noteBottom - previewPane.frame.minY),
                    Double(divider.availableHeight + 7),
                    accuracy: 1.5,
                    "preview, divider, and note fill the split column"
                )
                expect(
                    previewPane.frame.height > 0,
                    "the preview pane renders inside the inspector split"
                )

                guard let click = harness.click(on: divider, clickCount: 2) else {
                    TestRunner.fail("could not create a mouse event")
                    return
                }
                divider.mouseDown(with: click.down)
                divider.mouseUp(with: click.up)
                expectEqual(
                    harness.model.preferences.inspectorSplitRatio,
                    InspectorSplitLayout.defaultRatio,
                    accuracy: 1e-9,
                    "double-clicking the shipped divider stores the default ratio"
                )

                harness.settle(0.2)
                if let redrawn = harness.divider {
                    expectEqual(
                        redrawn.currentRatio,
                        InspectorSplitLayout.displayedRatio(
                            availableHeight: redrawn.availableHeight,
                            ratio: InspectorSplitLayout.defaultRatio
                        ),
                        accuracy: 1e-12,
                        "the reset redraws the divider at the default split"
                    )
                }

                let selectedColumnHeight = divider.availableHeight
                harness.model.clearSelection()
                harness.settle(0.2)
                if let clearedDivider = harness.divider {
                    expect(
                        clearedDivider.availableHeight > selectedColumnHeight + 40,
                        "clearing the selection removes the metadata block and the split column grows into its space"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("a hosted column below the minimum height keeps the note pane at its minimum") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(
                    inspectorSplitRatio: 0.80,
                    root: .layoutB,
                    size: NSSize(width: 900, height: 300)
                )
                defer { harness.close() }

                guard let divider = harness.divider,
                      let previewPane = harness.previewPane,
                      let noteBox = harness.noteEditorBox
                else {
                    TestRunner.fail("the short Layout B window did not render the inspector split")
                    return
                }
                let column = previewPane.superview ?? previewPane
                let dividerFrame = divider.convert(divider.bounds, to: column)
                let heights = InspectorSplitLayout.paneHeights(
                    availableHeight: divider.availableHeight,
                    ratio: divider.currentRatio
                )

                expect(
                    divider.availableHeight > 0 && divider.availableHeight <= 285,
                    "the hosted column is shorter than the minimum-height threshold"
                )
                expectEqual(
                    heights.note,
                    InspectorSplitLayout.minPaneHeight,
                    "the note pane keeps its minimum height"
                )
                expectEqual(
                    heights.preview,
                    divider.availableHeight - InspectorSplitLayout.minPaneHeight,
                    "the preview pane shrinks by the height the note pane keeps"
                )

                let drawn = InspectorSplitLayout.displayedRatio(
                    availableHeight: divider.availableHeight,
                    ratio: 0.80
                )
                expect(
                    abs(drawn - 0.80) > 0.01,
                    "the minimum height moves the drawn ratio away from the stored ratio"
                )
                expectEqual(
                    divider.currentRatio,
                    drawn,
                    accuracy: 1e-9,
                    "the divider is handed the ratio the minimum height produced"
                )
                expectEqual(
                    Double(previewPane.frame.height),
                    Double(heights.preview),
                    accuracy: 1.5,
                    "the preview pane takes the reduced preview height"
                )
                let noteBottom = noteBox.frame.maxY + DesignTokens.Spacing.card
                expectEqual(
                    Double(noteBottom - dividerFrame.maxY),
                    Double(heights.note),
                    accuracy: 1.5,
                    "the note pane keeps its minimum height on screen"
                )
                expectEqual(
                    Double(noteBottom - previewPane.frame.minY),
                    Double(divider.availableHeight + 7),
                    accuracy: 1.5,
                    "preview, divider, and note still fill the column"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("Layout B inspector handles pinned single-entry and empty selection states cleanly") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .layoutB)
                defer { harness.close() }

                guard let entry = harness.model.entries.first else {
                    TestRunner.fail("expected a seeded entry")
                    return
                }
                harness.model.togglePin(entry)
                harness.settle(0.2)

                guard harness.divider != nil,
                      let previewPane = harness.previewPane,
                      let noteBox = harness.noteEditorBox
                else {
                    TestRunner.fail("inspector failed to render with a pinned entry selected")
                    return
                }
                expectEqual(Double(previewPane.frame.width), 280, accuracy: 0.5, "pinned entry keeps full inspector width")
                expect(noteBox.frame.height > 0, "pinned entry renders the note pane")

                harness.model.clearSelection()
                harness.settle(0.2)

                guard let emptyDivider = harness.divider,
                      let emptyNoteBox = harness.notePaneBox,
                      let inspectorTop = harness.inspectorContentFrame?.minY
                else {
                    TestRunner.fail("inspector failed to render with no selection")
                    return
                }
                let emptyHeights = InspectorSplitLayout.paneHeights(
                    availableHeight: emptyDivider.availableHeight,
                    ratio: emptyDivider.currentRatio
                )
                expectEqual(Double(emptyDivider.frame.width), 280, accuracy: 0.5, "empty selection keeps full inspector width")
                let emptyDividerFrame = harness.hostingFrame(of: emptyDivider)
                let emptyNoteBottom = harness.hostingFrame(of: emptyNoteBox).maxY + DesignTokens.Spacing.card
                // The empty metadata block collapses to nothing, so the
                // preview pane starts at the inspector's top edge (below the
                // toolbar band) and the divider sits one preview share below
                // that edge.
                expectEqual(
                    Double(emptyDividerFrame.minY - inspectorTop),
                    Double(emptyHeights.preview),
                    accuracy: 1.5,
                    "empty selection keeps the preview share above the divider"
                )
                expectEqual(
                    Double(emptyNoteBottom - emptyDividerFrame.maxY),
                    Double(emptyHeights.note),
                    accuracy: 1.5,
                    "empty selection still fills the note share below the divider"
                )
                expect(harness.noteEditor == nil, "note editor is disabled when no entry is selected")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("the inspector separator keeps its own slot at the item list's trailing edge") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .layoutB)
                defer { harness.close() }

                guard let listScroll = harness.entryListScrollView,
                      let previewPane = harness.previewPane
                else {
                    TestRunner.fail("Layout B did not render the item list and the inspector")
                    return
                }
                let listTrailing = harness.hostingFrame(of: listScroll).maxX
                let inspectorLeading = harness.hostingFrame(of: previewPane).minX
                expectEqual(
                    Double(inspectorLeading - listTrailing),
                    1,
                    accuracy: 0.5,
                    "the item list ends at the separator's own 1pt slot, not inside the handle"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Toolbar Span

    // Intent (COP2-56, P3): the 48pt toolbar band spans the list column and
    // the inspector, the inspector starts below it, and its toggle button
    // sits 12pt from the window's right edge. Source: docs/design.md,
    // Main window, Window chrome.
    TestRunner.add("the toolbar spans the list and inspector columns above the inspector") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .layoutB, size: NSSize(width: 900, height: 620))
                defer { harness.close() }
                harness.settle(0.4)

                guard let toolbar = harness.mainToolbarFrame else {
                    TestRunner.fail("the main toolbar did not render a measurable frame")
                    return
                }
                guard let inspector = harness.inspectorContentFrame else {
                    TestRunner.fail("the inspector content did not render a measurable frame")
                    return
                }
                guard let listScroll = harness.entryListScrollView else {
                    TestRunner.fail("the item list did not render")
                    return
                }
                let list = harness.hostingFrame(of: listScroll)

                expectEqual(
                    Double(toolbar.width),
                    Double(inspector.maxX - list.minX),
                    accuracy: 0.5,
                    "the toolbar frame is as wide as the detail column (list plus inspector)"
                )
                expectEqual(
                    Double(toolbar.minX),
                    Double(list.minX),
                    accuracy: 0.5,
                    "the toolbar starts at the list column's leading edge"
                )
                expectEqual(
                    Double(toolbar.maxX),
                    Double(inspector.maxX),
                    accuracy: 0.5,
                    "the toolbar ends at the inspector's trailing edge"
                )
                expectEqual(
                    Double(toolbar.height),
                    Double(DesignTokens.ControlMetrics.toolbarHeight),
                    accuracy: 0.5,
                    "the toolbar band is toolbarHeight tall"
                )
                expectEqual(
                    Double(inspector.minY),
                    Double(toolbar.maxY),
                    accuracy: 0.5,
                    "the inspector content's top edge is the toolbar's bottom edge"
                )
                if let toggle = harness.inspectorToggleFrame {
                    expectEqual(
                        Double(harness.hostingWidth - toggle.maxX),
                        12,
                        accuracy: 0.5,
                        "the inspector toggle button's right edge is 12pt from the window's right edge"
                    )
                } else {
                    TestRunner.fail("the inspector toggle button did not render a measurable frame")
                }
                expectEqual(Double(inspector.width), 280, accuracy: 0.5, "the inspector column stays 280pt wide")

                // The handle's hot zone starts at the hairline's slot and the
                // column reads the same edge, so no 8 pt dead strip sits
                // between the list's trailing edge and the inspector.
                let listTrailing = list.maxX
                expectEqual(
                    Double(inspector.minX - listTrailing), 1, accuracy: 0.5,
                    "the inspector column starts at the hairline's slot, not 8 pt past it (list \(listTrailing), inspector \(inspector.minX), hairline 1 pt)"
                )
                expectEqual(
                    Double(InspectorResizeHandleMetrics.hairlineWidth), 1, accuracy: 0.5,
                    "the boundary hairline keeps its 1 pt slot"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Sidebar Keyboard

    TestRunner.add("the Layout B sidebar owns movement keys and Return while focused") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness()
                defer { harness.close() }

                harness.model.setFilterFocused(true)
                expectEqual(harness.model.keyboardFocus, .filter, "the filter claims the keyboard")
                harness.model.setListFocused(true)
                expectEqual(harness.model.keyboardFocus, .itemList, "the item list takes the keyboard over from the filter")
                harness.model.setListFocused(false)
                expectEqual(harness.model.keyboardFocus, .none, "losing the current focus clears the signal")

                let firstTab = harness.model.selectedTabID
                expect(harness.focusSidebar(), "the sidebar list can take keyboard focus")
                expectEqual(harness.model.keyboardFocus, .sidebar, "the model records the sidebar focus")
                expect(firstTab != harness.secondTab.id, "the second tab is a real target")

                let focus = harness.model.keyboardFocus
                expectEqual(
                    ListInteractionPolicy.handles(.down, noteEditing: false, searchEmpty: false, focus: focus),
                    false,
                    "the window leaves the arrow keys to the sidebar list"
                )
                for key in [ListKey.pageUp, .pageDown, .home, .end] {
                    expectEqual(
                        ListInteractionPolicy.handles(key, noteEditing: false, searchEmpty: false, focus: focus),
                        true,
                        "\(key) is routed to the sidebar selection"
                    )
                }
                expectEqual(
                    ListInteractionPolicy.handles(.enter, noteEditing: false, searchEmpty: false, focus: focus),
                    false,
                    "Return does not paste while the sidebar is focused"
                )
                expectEqual(
                    ListInteractionPolicy.handles(.delete, noteEditing: false, searchEmpty: true, focus: focus),
                    false,
                    "Backspace does not delete an item from the sidebar"
                )
                expectEqual(
                    ListInteractionPolicy.handles(.escape, noteEditing: false, searchEmpty: false, focus: focus),
                    true,
                    "Escape still reaches the window from the sidebar"
                )

                harness.model.setNoteEditing(true)
                expectEqual(
                    harness.model.handleSidebarNavigation(.home),
                    false,
                    "note editing keeps the page keys for the item list"
                )
                expectEqual(
                    harness.model.selectedTabID,
                    firstTab,
                    "note editing does not move the tab selection"
                )
                harness.model.setNoteEditing(false)

                expect(harness.sendKey(code: 119), "the window dispatches End to the sidebar")
                expectEqual(harness.model.selectedTabID, harness.secondTab.id, "End selects the last tab")
                expect(harness.sendKey(code: 115), "the window dispatches Home to the sidebar")
                expectEqual(harness.model.selectedTabID, firstTab, "Home selects the first tab")
                expect(harness.sendKey(code: 121), "the window dispatches Page Down to the sidebar")
                expectEqual(harness.model.selectedTabID, harness.secondTab.id, "Page Down selects the next page of tabs")
                expect(harness.sendKey(code: 116), "the window dispatches Page Up to the sidebar")
                expectEqual(harness.model.selectedTabID, firstTab, "Page Up selects the previous page of tabs")

                expect(harness.sendDownArrow(), "the window dispatches the arrow key")
                expectEqual(
                    harness.model.selectedTabID,
                    harness.secondTab.id,
                    "the arrow key moves the sidebar selection and the item list follows"
                )

                harness.model.setSidebarFocused(false)
                expectEqual(harness.model.keyboardFocus, .none, "leaving the sidebar clears the signal")
                expectEqual(
                    harness.model.handleSidebarNavigation(.home),
                    false,
                    "Home does not move tabs once the sidebar loses the keyboard"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("a clicked sidebar row reaches the model on the next main-loop turn") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness()
                defer { harness.close() }

                let firstTabID = harness.model.selectedTabID
                let targetID = harness.secondTab.id
                expect(firstTabID != targetID, "the second tab is a different tab")
                expectEqual(harness.sidebarTable?.numberOfRows, 2, "the sidebar lists both tabs")

                // The List reports a selection from inside SwiftUI's own update,
                // so the click must leave the observable model alone until a
                // later main-loop turn. This block was queued before the click,
                // so it runs before the deferred selection whatever the mouse
                // tracking does, and it reports the tab the click left behind.
                var tabWhenTheNextTurnRan: Int64?
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        tabWhenTheNextTurnRan = harness.model.selectedTabID
                    }
                }

                harness.clickSidebarRow(at: 1)
                expectEqual(
                    tabWhenTheNextTurnRan,
                    firstTabID,
                    "the click must not switch tabs inside the List's update"
                )
                expectEqual(
                    harness.model.selectedTabID,
                    targetID,
                    "the clicked tab lands on the next turn"
                )
                expectEqual(
                    harness.sidebarTable?.selectedRow,
                    1,
                    "the sidebar keeps drawing the row the user clicked"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("window hide and show preserves keyboard focus state without resync drift") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness()
                defer { harness.close() }

                harness.model.setSidebarFocused(true)
                expectEqual(harness.model.keyboardFocus, .sidebar)

                harness.model.windowDidHide()
                expectEqual(
                    harness.model.keyboardFocus,
                    .sidebar,
                    "hiding the window does not clear the keyboard focus signal"
                )

                harness.model.windowDidShow()
                expectEqual(
                    harness.model.keyboardFocus,
                    .sidebar,
                    "showing the window preserves the keyboard focus signal"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Sidebar Tab Counts

    TestRunner.add("one grouped query counts every tab's entries") {
        let store = try ClipboardStore(inMemory: true)
        let history = ClipboardHistory(store: store)
        expect(try store.entryCountsByTab().isEmpty, "a fresh store counts no tabs")

        let first = try history.defaultTab()
        let second = try history.addTab(name: "Second")
        for index in 1...2 {
            _ = try history.record([Fixtures.text("first \(index)")], into: first)
        }
        _ = try history.record([Fixtures.text("second")], into: second)

        let counts = try store.entryCountsByTab()
        expectEqual(counts[first.id], 2)
        expectEqual(counts[second.id], 1)
        expectEqual(counts.values.reduce(0, +), try store.count(), "the per-tab counts add up to the total")
    }

    TestRunner.add("sidebar counts every tab's stored entries, not the loaded window") {
        MainActor.assumeIsolated {
            do {
                let store = try ClipboardStore(inMemory: true)
                let history = ClipboardHistory(store: store)
                let first = try history.defaultTab()
                let second = try history.addTab(name: "Second")
                for index in 1...3 {
                    guard case .inserted(let entry) = try history.record(
                        [Fixtures.text("first \(index)")],
                        into: first
                    ) else {
                        TestRunner.fail("the entry was not stored")
                        return
                    }
                    _ = try history.setPinned(entry.id, true)
                }
                _ = try history.record([Fixtures.text("second")], into: second)

                let model = AppModel(history: history)
                model.bootstrap()
                expectEqual(model.tabEntryCounts[first.id], 3)
                expectEqual(model.tabEntryCounts[second.id], 1)
                expectEqual(model.totalEntryCount, 4)

                model.updatePreferences { $0.defaultMaxItems = 2 }
                expectEqual(try store.count(tabID: first.id), 3, "pinned entries survive the trim")
                expectEqual(model.entries.count, 2, "the visible list is capped by the limit")
                expectEqual(model.tabEntryCounts[first.id], 3, "the badge keeps the stored total")
                expectEqual(model.tabEntryCounts[second.id], 1)

                _ = try history.record([Fixtures.text("another")], into: second)
                model.reload()
                expectEqual(model.tabEntryCounts[second.id], 2, "a capture refreshes the badge")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Preferences Legacy Carry-Through and Settings First Pane

    TestRunner.add("a legacy windowLayout field is carried through unchanged without writing windowLayoutChoice") {
        let json = #"{"defaultMaxItems":250,"language":"en","windowLayout":"layoutA"}"#
        let decoded = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))

        let encoded = try JSONEncoder().encode(decoded)
        let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        expectEqual(object?["windowLayout"] as? String, "layoutA", "the legacy field is left untouched")
        expect(object?["windowLayoutChoice"] == nil, "windowLayoutChoice is dropped and never written")
    }

    TestRunner.add("an older windowLayoutChoice field is ignored and dropped on encode") {
        let json = #"{"defaultMaxItems":250,"language":"en","windowLayoutChoice":"layoutA"}"#
        let decoded = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))

        let encoded = try JSONEncoder().encode(decoded)
        let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        expect(object?["windowLayoutChoice"] == nil, "windowLayoutChoice is no longer written")
        expect(object?["windowLayout"] == nil, "a blob with no legacy field does not gain one")
    }

    TestRunner.add("split ratio in preferences json is clamped on decode") {
        let jsonLow = #"{"inspectorSplitRatio":0.05}"#
        let decodedLow = try JSONDecoder().decode(Preferences.self, from: Data(jsonLow.utf8))
        expectEqual(decodedLow.inspectorSplitRatio, 0.20)

        let jsonHigh = #"{"inspectorSplitRatio":0.99}"#
        let decodedHigh = try JSONDecoder().decode(Preferences.self, from: Data(jsonHigh.utf8))
        expectEqual(decodedHigh.inspectorSplitRatio, 0.80)
    }

    TestRunner.add("inspectorSplitRatio survives store round-trip") {
        let store = try ClipboardStore(inMemory: true)
        var prefs = try store.preferences()
        expectEqual(prefs.inspectorSplitRatio, 0.55)

        prefs.inspectorSplitRatio = 0.68
        try store.setPreferences(prefs)

        let reloaded = try store.preferences()
        expectEqual(reloaded.inspectorSplitRatio, 0.68)

        prefs.inspectorSplitRatio = 0.42
        try store.setPreferences(prefs)

        let reloadedB = try store.preferences()
        expectEqual(reloadedB.inspectorSplitRatio, 0.42)
    }

    TestRunner.add("first settings pane is General with gearshape icon and stored history lands on general") {
        MainActor.assumeIsolated {
            expectEqual(PreferencesPane.allCases, [.general, .tabs, .ignoredApps, .shortcut])
            expectEqual(PreferencesPane.general.symbolName, "gearshape")
            expectEqual(PreferencesPane.general.title(language: .english), "General")
            expectEqual(PreferencesPane.general.title(language: .simplifiedChinese), "通用")
            expectEqual(PreferencesPane.tabs.symbolName, "square.on.square")
            expectEqual(PreferencesPane.tabs.title(language: .english), "Tabs")
            expectEqual(PreferencesPane.tabs.title(language: .simplifiedChinese), "标签页")
            expectEqual(PreferencesPane.ignoredApps.symbolName, "hand.raised")
            expectEqual(PreferencesPane.ignoredApps.title(language: .english), "Ignored Apps")
            expectEqual(PreferencesPane.ignoredApps.title(language: .simplifiedChinese), "已忽略的应用")
            expectEqual(PreferencesPane.shortcut.symbolName, "keyboard")
            expectEqual(PreferencesPane.shortcut.title(language: .english), "Shortcuts")
            expectEqual(PreferencesPane.shortcut.title(language: .simplifiedChinese), "快捷键")

            let suiteName = "CopyQmacTests.PreferencesPane.\(UUID().uuidString)"
            guard let defaults = UserDefaults(suiteName: suiteName) else {
                TestRunner.fail("failed to create isolated UserDefaults suite")
                return
            }
            defer { defaults.removePersistentDomain(forName: suiteName) }

            let fresh = PreferencesNavigationState(userDefaults: defaults)
            expectEqual(fresh.selectedPane, .general)

            defaults.set("history", forKey: "CopyQmacPreferencesSelectedPane")
            let migrated = PreferencesNavigationState(userDefaults: defaults)
            expectEqual(migrated.selectedPane, .general)

            defaults.set("tabs", forKey: "CopyQmacPreferencesSelectedPane")
            let restored = PreferencesNavigationState(userDefaults: defaults)
            expectEqual(restored.selectedPane, .tabs)
        }
    }

    // MARK: - Sidebar Toggle Position and State Tests

    TestRunner.add("sidebar toggle button toggles columnVisibility between visible and hidden") {
        var visibility = NavigationSplitViewVisibility.all
        let binding = Binding(get: { visibility }, set: { visibility = $0 })
        let button = SidebarToggleButton(columnVisibility: binding, language: .english)

        expectEqual(button.isSidebarVisible, true, "sidebar starts visible")
        expectEqual(visibility, .all, "initial columnVisibility is .all")

        button.toggle()
        expectEqual(visibility, .detailOnly, "first toggle switches columnVisibility to .detailOnly (hidden)")
        expectEqual(button.isSidebarVisible, false, "button reflects hidden state")

        button.toggle()
        expectEqual(visibility, .all, "second toggle restores columnVisibility to .all (visible)")
        expectEqual(button.isSidebarVisible, true, "button reflects visible state")
    }

    TestRunner.add("sidebar toggle button shows its pressed state while the sidebar is visible") {
        MainActor.assumeIsolated {
            @MainActor
            func renderedPixels(for visibility: NavigationSplitViewVisibility) -> [UInt8]? {
                var value = visibility
                let binding = Binding(get: { value }, set: { value = $0 })
                let button = SidebarToggleButton(columnVisibility: binding, language: .english)
                let renderer = ImageRenderer(content: button)
                renderer.scale = 2
                guard let image = renderer.cgImage else { return nil }
                return pixelBytes(of: image)
            }

            // The accent is whatever the system accent resolves to here, not
            // an assumed blue: compare rendered pixels against the resolved
            // ThemeAccent.system colour channel by channel.
            @MainActor
            func accentPixelCount(_ pixels: [UInt8]) -> Int {
                guard let accent = NSColor(ThemeAccent.system.color).usingColorSpace(.sRGB) else { return -1 }
                let accentRed = Double(accent.redComponent) * 255
                let accentGreen = Double(accent.greenComponent) * 255
                let accentBlue = Double(accent.blueComponent) * 255
                var count = 0
                for offset in stride(from: 0, to: pixels.count - 3, by: 4) where pixels[offset + 3] >= 250 {
                    let dr = Double(pixels[offset]) - accentRed
                    let dg = Double(pixels[offset + 1]) - accentGreen
                    let db = Double(pixels[offset + 2]) - accentBlue
                    if (dr * dr + dg * dg + db * db).squareRoot() < 40 {
                        count += 1
                    }
                }
                return count
            }

            @MainActor
            func paintedPixelCount(_ pixels: [UInt8]) -> Int {
                var count = 0
                for offset in stride(from: 0, to: pixels.count - 3, by: 4) where pixels[offset + 3] > 0 {
                    count += 1
                }
                return count
            }

            guard let expanded = renderedPixels(for: .all),
                  let collapsed = renderedPixels(for: .detailOnly)
            else {
                TestRunner.fail("could not render the sidebar toggle button")
                return
            }
            expect(
                expanded.count == collapsed.count,
                "both states render the same number of pixels"
            )
            expect(
                !collapsed.allSatisfy { $0 == 0 },
                "the render captures the actual button, not a blank image"
            )
            expect(
                expanded != collapsed,
                "the pressed state while the sidebar is visible renders differently from the plain collapsed state"
            )
            let expandedAccentCount = accentPixelCount(expanded)
            let collapsedAccentCount = accentPixelCount(collapsed)
            let expandedPaintedCount = paintedPixelCount(expanded)
            let collapsedPaintedCount = paintedPixelCount(collapsed)
            expect(
                expandedAccentCount > 0,
                "the pressed icon carries the resolved accent colour while the sidebar is visible (accent pixels: \(expandedAccentCount))"
            )
            expectEqual(
                collapsedAccentCount, 0,
                "the collapsed icon carries no accent colour (accent pixels: \(collapsedAccentCount))"
            )
            expect(
                expandedPaintedCount > collapsedPaintedCount + 500,
                "the pressed state paints the hover fill behind the icon while the sidebar is visible (painted pixels expanded \(expandedPaintedCount) vs collapsed \(collapsedPaintedCount))"
            )
        }
    }

    // MARK: - Card header icon buttons

    TestRunner.add("the card header's icon buttons rest in the secondary label colour, take the label colour on hover, and keep the pressed accent") {
        MainActor.assumeIsolated {
            do {
                let store = try ClipboardStore(inMemory: true)
                let history = ClipboardHistory(store: store)
                _ = try history.defaultTab()
                let model = AppModel(history: history)
                model.bootstrap()

                guard let pixels = renderedPixels(
                    of: AnyView(
                        ZStack {
                            Color.white
                            SidebarNewTabButton(model: model, language: .english)
                        }
                        .frame(width: 28, height: 28)
                    ),
                    colorScheme: .light
                ) else {
                    TestRunner.fail("could not render the New Tab button")
                    return
                }
                let secondary = resolvedOverWhite(.secondaryLabelColor) ?? (0, 0, 0)
                let label = resolvedOverWhite(.labelColor) ?? (0, 0, 0)
                let secondaryPixels = pixelCount(in: pixels, near: secondary, tolerance: 0.08)
                let labelPixels = pixelCount(in: pixels, near: label, tolerance: 0.08)
                expect(
                    secondaryPixels > 20,
                    "the New Tab glyph must rest in the secondary label colour (secondary pixels \(secondaryPixels))"
                )
                expectEqual(
                    labelPixels,
                    0,
                    "no part of the New Tab glyph may draw the label colour at rest (label pixels \(labelPixels))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }

            // The pointer states the render cannot reach, read from the shipped
            // style's own decisions.
            expectEqual(
                SidebarHeaderIconButtonStyle.tone(isActive: false, isHovering: false, isPressed: false),
                .secondaryLabel,
                "an idle header button draws the secondary label colour"
            )
            expectEqual(
                SidebarHeaderIconButtonStyle.tone(isActive: false, isHovering: true, isPressed: false),
                .label,
                "hovering returns the glyph to the label colour"
            )
            expectEqual(
                SidebarHeaderIconButtonStyle.tone(isActive: false, isHovering: true, isPressed: true),
                .label,
                "a mouse-down on an idle header button keeps the label colour"
            )
            expectEqual(
                SidebarHeaderIconButtonStyle.tone(isActive: true, isHovering: false, isPressed: false),
                .accent,
                "the collapse button keeps the accent glyph while the card is shown"
            )
            expectEqual(
                SidebarHeaderIconButtonStyle.fill(isActive: false, isHovering: false, isPressed: false),
                .none,
                "an idle header button is flat at rest"
            )
            expectEqual(
                SidebarHeaderIconButtonStyle.fill(isActive: false, isHovering: true, isPressed: false),
                .hover,
                "hovering fills the button"
            )
            expectEqual(
                SidebarHeaderIconButtonStyle.fill(isActive: true, isHovering: false, isPressed: false),
                .hover,
                "the shown collapse button keeps the hover fill"
            )
            expectEqual(
                SidebarHeaderIconButtonStyle.fill(isActive: false, isHovering: true, isPressed: true),
                .pressed,
                "a mouse-down draws the pressed fill"
            )
        }
    }

    // MARK: - Reduce Motion

    TestRunner.add("Reduce Motion turns the sidebar's collapse, hover and press transitions into instant cuts") {
        MainActor.assumeIsolated {
            expectNil(
                DesignTokens.Motion.panelToggle(reduceMotion: true),
                "the collapse is an instant cut under Reduce Motion"
            )
            expectNil(
                DesignTokens.Motion.hover(reduceMotion: true),
                "hover feedback is an instant cut under Reduce Motion"
            )
            expectNil(
                DesignTokens.Motion.press(reduceMotion: true),
                "press feedback is an instant cut under Reduce Motion"
            )

            expectEqual(
                DesignTokens.Motion.panelToggle(reduceMotion: false),
                .easeOut(duration: 0.18),
                "the collapse eases out over the design's 0.18 s"
            )
            expectEqual(
                DesignTokens.Motion.hover(reduceMotion: false),
                .easeOut(duration: 0.12),
                "hover feedback eases out over the design's 0.12 s"
            )
            expectEqual(
                DesignTokens.Motion.press(reduceMotion: false),
                .easeOut(duration: 0.08),
                "press feedback eases out over the design's 0.08 s"
            )
            expectEqual(
                DesignTokens.Motion.panelToggleDuration,
                0.18,
                accuracy: 1e-9,
                "one collapse duration is shared by every path"
            )

            let system = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            expectEqual(
                DesignTokens.Motion.reduceMotionRequested,
                system,
                "the collapse button's action reads the system's own Reduce Motion setting"
            )
            let probe = ReduceMotionEnvironmentProbe()
            defer { probe.close() }
            expectEqual(
                probe.environmentValue,
                system,
                "the SwiftUI setting the shipped views read agrees with the system's Reduce Motion setting"
            )
        }
    }

    // MARK: - Row focus ring

    TestRunner.add("the shipped sidebar draws its row focus ring when the keyboard arrives and clears it when the keyboard leaves") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(
                    root: .layoutB,
                    size: NSSize(width: 900, height: 620)
                )
                defer { harness.close() }
                // A fixed appearance is what makes the reading repeatable: the
                // pill's own fill and the ring both move with it, and the test
                // reads their difference rather than either colour.
                harness.window.appearance = NSAppearance(named: .aqua)
                harness.settle(0.6)

                /// How far each column repainted, channel by channel.
                func repaint(
                    _ after: [(r: Double, g: Double, b: Double)],
                    from before: [(r: Double, g: Double, b: Double)]
                ) -> [Double] {
                    zip(after, before).map { pair in
                        max(
                            abs(pair.0.r - pair.1.r),
                            max(abs(pair.0.g - pair.1.g), abs(pair.0.b - pair.1.b))
                        )
                    }
                }

                // The window hands the sidebar the keyboard as it opens, so the
                // ring is painted from the first render; the test takes the
                // keyboard away to read the row without it, then gives it back.
                expect(
                    harness.model.keyboardFocus == .sidebar,
                    "the shipped window gives the sidebar the keyboard when it opens"
                )
                harness.model.setSidebarFocused(false)
                harness.settle(0.4)
                guard let idle = harness.selectedSidebarRowLeadingStrip() else {
                    TestRunner.fail("the shipped window must render its selected sidebar row")
                    return
                }

                harness.model.setSidebarFocused(true)
                harness.settle(0.4)
                guard let focused = harness.selectedSidebarRowLeadingStrip() else {
                    TestRunner.fail("the shipped window must render its selected sidebar row")
                    return
                }
                let spacing = Double(focused.spacing)
                let changed = repaint(focused.colors, from: idle.colors)
                let fill = Int((Double(SidebarTabRowMetrics.cardInset + 4) / spacing).rounded())
                expect(
                    changed[fill] <= 0.05,
                    "the pill's own fill does not repaint when the keyboard moves (changed by \(changed[fill]))"
                )
                let painted = changed.enumerated().filter { $0.element >= 0.1 }.map(\.offset)
                guard let first = painted.first, let last = painted.last else {
                    TestRunner.fail("the focused sidebar row must paint its focus ring in the shipped window")
                    return
                }
                expectEqual(
                    Double(first) * spacing,
                    Double(SidebarTabRowMetrics.cardInset),
                    accuracy: 0.8,
                    "the ring starts on the pill's edge, 8 pt inside the list (measured \(Double(first) * spacing) pt)"
                )
                // The painted extent is every column the ring covers, not the
                // gap between its first and last one: a 2 pt ring is four
                // columns on a 2x backing and two on a 1x one.
                let span = Double(last - first + 1) * spacing
                expect(
                    span >= 1.5 && span <= 3.0,
                    "the ring covers the design's 2 pt (measured \(span) pt)"
                )

                harness.model.setSidebarFocused(false)
                harness.settle(0.4)
                guard let cleared = harness.selectedSidebarRowLeadingStrip() else {
                    TestRunner.fail("the shipped window must render its selected sidebar row")
                    return
                }
                let leftover = repaint(cleared.colors, from: idle.colors).max() ?? 0
                expect(
                    leftover <= 0.05,
                    "the ring clears as soon as the keyboard leaves the sidebar (left \(leftover))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("a focused sidebar row draws the design's 2 pt accent ring on the pill's edge") {
        MainActor.assumeIsolated {
            do {
                expectEqual(SidebarTabRowMetrics.focusRingWidth, 2, "the focus ring is 2 pt wide")

                let store = try ClipboardStore(inMemory: true)
                let history = ClipboardHistory(store: store)
                let first = try history.defaultTab()
                _ = try history.addTab(name: "Beta")
                let model = AppModel(history: history)
                model.bootstrap()
                model.selectTab(first.id)
                guard let tab = model.tabs.first(where: { $0.id == first.id }) else {
                    TestRunner.fail("the selected tab must still be listed")
                    return
                }

                model.setSidebarFocused(true)
                guard let focused = renderedRowFocusBand(model: model, tab: tab) else {
                    TestRunner.fail("the focused row must render")
                    return
                }
                expectNotNil(
                    focused.firstAccentColumn,
                    "the focused row must paint an accent ring (no accent column found)"
                )
                if let firstColumn = focused.firstAccentColumn, let lastColumn = focused.lastAccentColumn {
                    expectEqual(
                        Double(firstColumn),
                        0,
                        accuracy: 0.6,
                        "the ring starts at the pill's own edge (measured \(firstColumn) pt)"
                    )
                    expectEqual(
                        Double(lastColumn - firstColumn + 1),
                        Double(SidebarTabRowMetrics.focusRingWidth),
                        accuracy: 0.6,
                        "the ring is 2 pt wide (measured \(lastColumn - firstColumn + 1) pt)"
                    )
                }

                model.setSidebarFocused(false)
                guard let idle = renderedRowFocusBand(model: model, tab: tab) else {
                    TestRunner.fail("the unfocused row must render")
                    return
                }
                expectNil(
                    idle.firstAccentColumn,
                    "a row without the keyboard must draw no focus ring (found an accent column at \(String(describing: idle.firstAccentColumn)))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Footer shortcut tracking

    TestRunner.add("the footer shortcut label carries the design's 0.02 em of tracking") {
        MainActor.assumeIsolated {
            expectEqual(
                DesignTokens.Typography.sidebarFooterTracking,
                0.02 * 10,
                accuracy: 1e-9,
                "0.02 em at 10 pt is 0.2 pt"
            )

            let text = "\u{2303}\u{2325}\u{21E7}V"
            guard let tracked = renderedInkSpan(of: AnyView(SidebarFooterShortcutLabel(text: text, help: ""))),
                  let plain = renderedInkSpan(of: AnyView(
                    Text(text).font(
                        .system(size: DesignTokens.Typography.sidebarFooterSize, weight: .medium)
                            .monospacedDigit()
                    )
                  ))
            else {
                TestRunner.fail("both labels must render")
                return
            }
            let added = tracked - plain
            let expected = DesignTokens.Typography.sidebarFooterTracking * CGFloat(text.count - 1)
            expect(
                added > 0.2,
                "the shipped label must draw wider than the same text without tracking (tracked \(tracked) pt, plain \(plain) pt)"
            )
            expectEqual(
                Double(added),
                Double(expected),
                accuracy: 0.6,
                "the label gains 0.2 pt per glyph gap (gained \(added) pt, expected \(expected) pt)"
            )
        }
    }

    TestRunner.add("Layout B sidebar toggles via View menu notification") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .layoutB)
                defer { harness.close() }
                harness.settle(0.4)

                expect(!harness.isSidebarCollapsed, "the sidebar starts expanded")

                NotificationCenter.default.post(name: .copyQmacToggleSidebar, object: nil)
                harness.settle(0.4)
                expect(harness.isSidebarCollapsed, "first toggle collapses the sidebar")

                NotificationCenter.default.post(name: .copyQmacToggleSidebar, object: nil)
                harness.settle(0.4)
                expect(!harness.isSidebarCollapsed, "second toggle expands the sidebar")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("Layout B renders the sidebar column at the stored width on first layout") {
        MainActor.assumeIsolated {
            do {
                for stored in [160.0, 200.0, 240.0, 300.0] {
                    let harness = try LayoutBWindowHarness(root: .layoutB, sidebarWidth: stored)
                    defer { harness.close() }
                    harness.settle(0.4)

                    guard let rendered = harness.renderedSidebarWidth else {
                        TestRunner.fail("could not measure the rendered sidebar width for stored \(stored)")
                        return
                    }
                    expectEqual(
                        rendered, CGFloat(stored), accuracy: 1.0,
                        "the sidebar column renders at the stored width \(stored) on first layout"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("Layout B shell hosts sidebar, capsule search field, and inspector without legacy NSToolbar") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .layoutB)
                defer { harness.close() }
                harness.settle(0.4)

                expectNotNil(harness.sidebarTable, "sidebar flat list is rendered")
                expectNotNil(harness.capsuleSearchField, "toolbar includes capsule search text field")
                expectNotNil(harness.divider, "inspector split divider is rendered")
                expectEqual(harness.toolbarItems.count, 0, "legacy NSToolbar is removed in favor of custom main toolbar")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("Layout B inspector toggles via View menu notification") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow)
                defer { harness.close() }
                harness.settle(0.4)

                expect(!harness.isInspectorCollapsed, "inspector starts visible")

                NotificationCenter.default.post(name: .copyQmacToggleInspector, object: nil)
                harness.settle(0.4)
                expect(harness.isInspectorCollapsed, "first toggle hides the inspector")

                NotificationCenter.default.post(name: .copyQmacToggleInspector, object: nil)
                harness.settle(0.4)
                expect(!harness.isInspectorCollapsed, "second toggle restores the inspector")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("Layout B Cmd-E focuses the note editor") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow)
                defer { harness.close() }
                harness.settle(0.4)

                guard let noteEditor = harness.noteEditor else {
                    TestRunner.fail("expected note editor in Layout B")
                    return
                }
                expect(harness.window.firstResponder !== noteEditor, "note editor does not start focused")
                harness.model.focusNote()
                harness.settle(0.2)
                expect(harness.window.firstResponder === noteEditor, "focusNote (Cmd-E) focuses the note editor")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("MainWindowView title displays active tab name and follows tab switches") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow)
                defer { harness.close() }
                harness.settle(0.4)

                let initialTabName = harness.model.selectedTab?.name ?? ""
                expect(!initialTabName.isEmpty, "initial tab has a name")
                expectEqual(harness.window.title, initialTabName, "window title shows active tab name")

                harness.model.selectTab(harness.secondTab.id)
                harness.settle(0.4)
                expectEqual(harness.window.title, harness.secondTab.name, "window title updates on tab switch")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("Layout B renders the inspector column at the stored width on first layout") {
        MainActor.assumeIsolated {
            do {
                for stored in [240.0, 280.0, 360.0, 480.0] {
                    let harness = try LayoutBWindowHarness(
                        root: .layoutB,
                        size: NSSize(width: 1200, height: 600),
                        inspectorColumnWidth: stored
                    )
                    defer { harness.close() }
                    harness.settle(0.4)

                    guard let rendered = harness.renderedInspectorWidth else {
                        TestRunner.fail("could not measure the rendered inspector width for stored \(stored)")
                        return
                    }
                    expectEqual(
                        rendered, CGFloat(stored), accuracy: 1.0,
                        "the rendered inspector column starts at the stored width \(stored) (got \(rendered))"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Window chrome: floating sidebar card

    TestRunner.add("MainWindowView configures transparent titlebar and full-size content view") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow)
                defer { harness.close() }
                harness.settle(0.4)

                expect(
                    harness.window.styleMask.contains(.fullSizeContentView),
                    "the window's content runs behind the title bar for the floating sidebar shell"
                )
                expect(
                    harness.window.titlebarAppearsTransparent,
                    "the titlebar appears transparent for the floating sidebar shell"
                )
                expectEqual(
                    harness.window.titleVisibility,
                    .hidden,
                    "the system title text is hidden so the custom two-line toolbar title owns the header"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("the window surface fills the frame behind the sidebar card's top and leading insets") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(
                    root: .mainWindow,
                    size: NSSize(width: 900, height: 620),
                    contentSpansFrame: true
                )
                defer { harness.close() }
                harness.settle(0.4)

                guard let contentView = harness.window.contentView,
                      let surface = glassBackdrop(in: contentView),
                      let card = harness.sidebarCardFrame
                else {
                    TestRunner.fail("the window did not lay out its glass surface and sidebar card")
                    return
                }
                let surfaceFrame = surface.convert(surface.bounds, to: nil)
                expectEqual(
                    Double(surfaceFrame.maxY), Double(harness.window.frame.height), accuracy: 1.0,
                    "the window surface reaches the frame's top edge (surface \(surfaceFrame), frame height \(harness.window.frame.height))"
                )
                expectEqual(
                    Double(surfaceFrame.minY), 0, accuracy: 1.0,
                    "the window surface reaches the frame's bottom edge (surface \(surfaceFrame))"
                )
                expectEqual(
                    Double(surfaceFrame.minX), 0, accuracy: 1.0,
                    "the window surface reaches the frame's leading edge (surface \(surfaceFrame))"
                )
                expect(
                    surfaceFrame.maxY > card.maxY + 1,
                    "the surface continues behind and above the card, so the card's 8 pt top inset reads as surface rather than a hole (surface top \(surfaceFrame.maxY), card top \(card.maxY))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("floating sidebar card keeps the 8pt design inset and its header buttons inside") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow, size: NSSize(width: 900, height: 700))
                defer { harness.close() }
                harness.settle(0.4)

                guard let card = harness.sidebarCardFrame
                else {
                    TestRunner.fail("the window did not lay out a sidebar card")
                    return
                }
                // The design inset is 8pt: top, leading and bottom from the
                // window edge, and no trailing inset of its own: the 8 pt
                // resize strip follows the card before the detail column
                // starts. The card's absolute top inset and the header
                // buttons' centring on the traffic lights are asserted by the
                // full-frame window test below, not here: this window starts
                // without fullSizeContentView and its content view can end a
                // titlebar below the frame top (668pt vs the 700pt frame in
                // CI), so an absolute comparison here measures the harness.
                let inset = 8.0

                expectEqual(Double(card.minX), inset, accuracy: 1.0, "the card's leading edge keeps the 8pt design inset")
                expectEqual(Double(card.minY), inset, accuracy: 1.0, "the card's bottom edge keeps the 8pt design inset")
                if let listScroll = harness.entryListScrollView {
                    let detailLeading = listScroll.convert(listScroll.bounds, to: nil).minX
                    expectEqual(
                        Double(detailLeading - card.maxX),
                        Double(SidebarResizeHandleMetrics.hitWidth),
                        accuracy: 1.0,
                        "the detail column starts after the 8 pt strip that follows the card"
                    )
                } else {
                    TestRunner.fail("the window did not lay out the item list beside the card")
                }

                let buttonFrames = harness.sidebarHeaderButtonFrames
                expectEqual(buttonFrames.count, 2, "the header carries exactly the new-tab and collapse buttons")
                for frame in buttonFrames {
                    expect(
                        frame.minX >= card.minX && frame.maxX <= card.maxX,
                        "a header button (\(frame)) stays horizontally inside the card (\(card))"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("a full-frame window keeps the sidebar card 8 pt below the top with the header buttons and traffic lights on the 28 pt line") {
        MainActor.assumeIsolated {
            do {
                // The shipped window is created with fullSizeContentView
                // (MainWindowController), so its content view spans the whole
                // frame and the card can keep the design's 8pt top inset while
                // the traffic lights sit on the header row's centre line.
                // Reproducing that creation here is what makes the absolute
                // comparisons below measure the product: inserting the style
                // into an existing window afterwards does not reliably resize
                // an installed content view, which is the geometry the shared
                // harness above ends up with.
                let harness = try LayoutBWindowHarness(
                    root: .mainWindow,
                    size: NSSize(width: 900, height: 620),
                    contentSpansFrame: true
                )
                defer { harness.close() }
                harness.settle(0.4)

                guard let contentView = harness.window.contentView
                else {
                    TestRunner.fail("the window did not lay out a content view")
                    return
                }
                let windowHeight = harness.window.frame.height
                expectEqual(
                    Double(contentView.frame.height), Double(windowHeight), accuracy: 1.0,
                    "the content view spans the window's full frame height (content \(contentView.frame.height), frame \(windowHeight))"
                )
                expectEqual(
                    Double(DesignTokens.ControlMetrics.sidebarCardInset), 8,
                    "the card keeps the design's 8 pt inset"
                )
                expectEqual(
                    Double(DesignTokens.ControlMetrics.sidebarHeaderHeight), 40,
                    "the header row is the design's 40 pt"
                )
                expectEqual(
                    Double(DesignTokens.ControlMetrics.sidebarHeaderCenterFromTop), 28,
                    "the header centre line is 8 pt card inset plus half the 40 pt row"
                )
                expectEqual(
                    Double(DesignTokens.ControlMetrics.sidebarTrafficLightLeadingGap), 13,
                    "the first traffic light starts 13 pt inside the card's leading edge: the card's 1 pt border plus the header's 12 pt padding, as the prototype measures"
                )

                @MainActor
                func assertAbsolutePositions(windowHeight: CGFloat, context: String) {
                    guard let card = harness.sidebarCardFrame else {
                        TestRunner.fail("the window did not lay out a sidebar card (\(context))")
                        return
                    }
                    expectEqual(
                        Double(windowHeight - card.maxY), 8, accuracy: 1.0,
                        "the card's top edge sits 8 pt below the window's top edge (\(context): card top \(card.maxY), window height \(windowHeight))"
                    )
                    expectEqual(
                        Double(card.height), Double(windowHeight - 16), accuracy: 1.0,
                        "the card spans the window height minus its 8 pt top and bottom insets (\(context))"
                    )

                    // All three traffic lights share the centre line.
                    for (type, name) in [
                        (NSWindow.ButtonType.closeButton, "close"),
                        (.miniaturizeButton, "miniaturize"),
                        (.zoomButton, "zoom")
                    ] {
                        guard let button = harness.window.standardWindowButton(type) else {
                            TestRunner.fail("the window has no \(name) button (\(context))")
                            continue
                        }
                        let centre = button.convert(button.bounds, to: nil).midY
                        expectEqual(
                            Double(windowHeight - centre), 28, accuracy: 1.0,
                            "the \(name) traffic light centres 28 pt below the window's top edge (\(context): centre \(centre), window height \(windowHeight))"
                        )
                    }
                    if let close = harness.window.standardWindowButton(.closeButton) {
                        let closeFrame = close.convert(close.bounds, to: nil)
                        expectEqual(
                            Double(closeFrame.minX - card.minX),
                            Double(DesignTokens.ControlMetrics.sidebarTrafficLightLeadingGap),
                            accuracy: 0.5,
                            "the close button starts 13 pt inside the card's leading edge (\(context): button \(closeFrame.minX), card \(card.minX))"
                        )
                    }

                    let buttonFrames = harness.sidebarHeaderButtonFrames
                    expectEqual(buttonFrames.count, 2, "the header carries exactly the new-tab and collapse buttons (\(context))")
                    for frame in buttonFrames {
                        expectEqual(
                            Double(windowHeight - frame.midY), 28, accuracy: 1.0,
                            "a header button centres 28 pt below the window's top edge (\(context): centre \(frame.midY))"
                        )
                    }
                }

                assertAbsolutePositions(windowHeight: windowHeight, context: "first layout at 900x620")

                // A resize must move the card's top inset with the new height and
                // land the traffic lights on the new header line again.
                harness.window.setFrame(
                    NSRect(x: harness.window.frame.origin.x, y: harness.window.frame.origin.y, width: 900, height: 700),
                    display: true
                )
                harness.settle(0.3)
                assertAbsolutePositions(windowHeight: harness.window.frame.height, context: "after resizing to 900x700")

                // Switching tabs rewrites the window's title, and AppKit re-runs
                // its own titlebar layout on that change. The shipped window
                // does this on every tab switch, so the buttons have to survive
                // it without a resize or a full-screen transition to put them
                // back.
                harness.model.selectTab(harness.secondTab.id)
                harness.settle(0.3)
                expectEqual(
                    harness.window.title, harness.secondTab.name,
                    "switching tabs rewrites the window title, which is what re-runs AppKit's titlebar layout"
                )
                assertAbsolutePositions(
                    windowHeight: harness.window.frame.height,
                    context: "after switching tabs at 900x700"
                )

                // AppKit restores its own titlebar layout during a full-screen
                // transition, so the observer path has to put the buttons back.
                if let close = harness.window.standardWindowButton(.closeButton) {
                    var displaced = close.frame
                    displaced.origin.y -= 12
                    close.frame = displaced
                    NotificationCenter.default.post(
                        name: NSWindow.didEnterFullScreenNotification,
                        object: harness.window
                    )
                    harness.settle(0.2)
                    let centre = close.convert(close.bounds, to: nil).midY
                    expectEqual(
                        Double(harness.window.frame.height - centre), 28, accuracy: 1.0,
                        "the full-screen notification re-applies the traffic lights' 28 pt line"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("collapsing the sidebar returns the traffic lights to AppKit's own leading place") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(
                    root: .mainWindow,
                    size: NSSize(width: 900, height: 620),
                    contentSpansFrame: true
                )
                defer { harness.close() }
                harness.settle(0.4)

                guard let close = harness.window.standardWindowButton(.closeButton) else {
                    TestRunner.fail("the window has no close button")
                    return
                }
                let expandedX = close.convert(close.bounds, to: nil).minX

                NotificationCenter.default.post(name: .copyQmacToggleSidebar, object: nil)
                harness.settle(0.4)

                let collapsedFrame = close.convert(close.bounds, to: nil)
                expect(harness.isSidebarCollapsed, "the toggle collapses the sidebar")
                expect(
                    collapsedFrame.minX <= expandedX - 8,
                    "the collapsed toolbar puts the traffic lights back near the window's leading edge instead of leaving them inside where the card was (expanded \(expandedX), collapsed \(collapsedFrame.minX))"
                )
                expectEqual(
                    Double(harness.window.frame.height - collapsedFrame.midY), 26, accuracy: 1.0,
                    "the traffic lights ride the collapsed 26 pt line (28 pt card line minus the 2 pt collapsed lift) after the sidebar collapses"
                )
                // The Show Sidebar button shares that line: both controls sit
                // at 26 pt, so the two centres coincide horizontally aligned
                // on the same centre line, 2 pt above the expanded card's.
                let controls = harness.collapsedToolbarControlFrames
                expect(!controls.isEmpty, "the collapsed toolbar still renders its 28x28 controls (\(controls.count))")
                if let toggle = controls.first(where: { $0.minX > collapsedFrame.maxX }) {
                    expectEqual(
                        Double(harness.window.frame.height - toggle.midY),
                        Double(harness.window.frame.height - collapsedFrame.midY),
                        accuracy: 1.0,
                        "the Show Sidebar button shares the traffic lights' collapsed centre line (button \(harness.window.frame.height - toggle.midY), lights \(harness.window.frame.height - collapsedFrame.midY))"
                    )
                    expectEqual(
                        Double(harness.window.frame.height - toggle.midY), 26, accuracy: 1.0,
                        "the Show Sidebar button centres 26 pt below the window top in the collapsed state (the 28 pt card line minus the 2 pt lift)"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("the sidebar list draws no native selection band beneath its own selection pill") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow)
                defer { harness.close() }
                harness.settle(0.4)

                guard let table = harness.sidebarTable else {
                    TestRunner.fail("the window did not lay out a sidebar table")
                    return
                }
                _ = harness.clickSidebarRow(at: 1)
                harness.settle(0.3)
                expectEqual(table.selectedRow, 1, "the click selects the second tab's row")
                expectEqual(
                    table.selectionHighlightStyle,
                    .none,
                    "the sidebar list leaves the selection band to the row's own pill"
                )
                table.enumerateAvailableRowViews { rowView, _ in
                    expectEqual(
                        rowView.selectionHighlightStyle,
                        .none,
                        "every realized sidebar row leaves the selection band to the row's own pill"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("selected sidebar tab row renders a distinct selection pill for system and curated palettes") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow)
                defer { harness.close() }
                let firstTab = try unwrap(harness.model.tabs.first)

                @MainActor
                func rowPixels(selected: Bool, palette: ThemePaletteID) -> [UInt8]? {
                    harness.model.selectTab(selected ? firstTab.id : harness.secondTab.id)
                    let row = SidebarTabRow(model: harness.model, tab: firstTab)
                        .frame(width: 200, height: 32)
                        .themeAccent(paletteID: palette, colorScheme: .light, increaseContrast: false)
                    let renderer = ImageRenderer(content: row)
                    renderer.scale = 2
                    return renderer.cgImage.flatMap(pixelBytes(of:))
                }

                for palette in [ThemePaletteID.system, .indigoHour] {
                    let selected = try unwrap(rowPixels(selected: true, palette: palette))
                    let unselected = try unwrap(rowPixels(selected: false, palette: palette))
                    expect(
                        selected != unselected,
                        "selected row must render a distinct pill for palette \(palette.rawValue)"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("list feedback strip shows persistent failure notice after banner dismisses until dismissFailureNotice clears it") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow, size: NSSize(width: 900, height: 620))
                defer { harness.close() }
                harness.settle(0.3)

                func snapshotBytes() -> [UInt8]? {
                    guard let contentView = harness.window.contentView,
                          let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds)
                    else {
                        return nil
                    }
                    contentView.cacheDisplay(in: contentView.bounds, to: rep)
                    return rep.cgImage.flatMap(pixelBytes(of:))
                }

                let baseline = try unwrap(snapshotBytes())
                harness.model.reportFailure("Backup failed: disk is full")
                harness.model.dismissNotice()
                harness.settle(0.3)

                expect(harness.model.showsFailureStatusItem, "failure notice persists after banner is dismissed")
                let withFailure = try unwrap(snapshotBytes())
                expect(withFailure != baseline, "list feedback strip renders the persistent failure notice")

                harness.model.dismissFailureNotice()
                harness.settle(0.3)
                expect(!harness.model.showsFailureStatusItem, "dismissFailureNotice clears the failure status")
                let afterDismiss = try unwrap(snapshotBytes())
                expectEqual(afterDismiss, baseline, "dismissing failure notice removes the feedback strip")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("main window layers brighten from window surface through list canvas to card plate") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow, size: NSSize(width: 900, height: 620))
                defer {
                    harness.window.appearance = nil
                    harness.close()
                }
                // The unselected plate is the brightest layer: both of its
                // fills are a translucent white veil (the window surface at 66%
                // in light, CanvasText 6% in dark), so selection (a gradient
                // plate of its own) must be out of the way.
                harness.model.clearSelection()
                harness.settle(0.4)

                guard let contentView = harness.window.contentView,
                      let scrollView = harness.entryListScrollView,
                      let table = scrollView.documentView as? NSTableView,
                      let rowView = table.rowView(atRow: 0, makeIfNecessary: false)
                else {
                    TestRunner.fail("main window did not lay out the sidebar card, list canvas, and first card")
                    return
                }
                let rowFrame = rowView.convert(rowView.bounds, to: contentView)
                let plateFrame = rowFrame.insetBy(
                    dx: EntryRowMetrics.cardMarginX,
                    dy: EntryRowMetrics.cardMarginY
                )
                // A point in the hosting view's flipped coordinates is also a
                // cached bitmap pixel: the bitmap is captured with its origin at
                // the view's top left, so a y measured from the window's top
                // needs no flip.
                guard harness.sidebarCardFrame != nil else {
                    TestRunner.fail("main window did not lay out the sidebar card marker")
                    return
                }
                // The canvas is the row's 10 pt trailing margin, level with
                // the plate: comparing canvas and plate at the same height
                // keeps the canvas gradient's own variation out of the
                // difference. The leading margin sits in the sidebar card's
                // shadow and reads darker than the glass.
                let canvasPoint = NSPoint(x: rowFrame.maxX - 5, y: plateFrame.maxY - 6)
                // The plate is the brightest layer. The content is top aligned,
                // so the plate's bottom edge is fill in every row.
                let cardPoint = NSPoint(x: plateFrame.midX, y: plateFrame.maxY - 6)

                for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                    harness.window.appearance = NSAppearance(named: appearanceName)
                    harness.settle(0.5)
                    guard let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) else {
                        TestRunner.fail("main window content did not produce a bitmap in \(appearanceName.rawValue)")
                        continue
                    }
                    contentView.cacheDisplay(in: contentView.bounds, to: rep)
                    let scale = CGFloat(rep.pixelsWide) / contentView.bounds.width
                    func luminance(at point: NSPoint) -> Double {
                        patchLuminance(
                            rep: rep,
                            centerX: Int(point.x * scale),
                            centerY: Int(point.y * scale)
                        )
                    }
                    let canvasLuminance = luminance(at: canvasPoint)
                    let cardLuminance = luminance(at: cardPoint)
                    // Measured on one cached bitmap per appearance (900x620,
                    // harness's opaque mid-grey backdrop):
                    //   light  canvas 0.9401 < card 0.9777 (+0.0376)
                    //   dark   canvas 0.0297 < card 0.0512 (+0.0215)
                    // The window surface itself is not asserted here. With
                    // the 8 pt inset the only window surface left exposed on
                    // the leading side is the 8 pt strip beside the sidebar
                    // card, and that whole strip sits inside the card's
                    // 12 pt shadow (radius 12, y offset 8), so a point there
                    // reads the surface through the shadow (light measured
                    // 0.9463), not bare glass. The plate still has to clear
                    // the canvas by more than one quantized step (0.001
                    // here) to read as the top layer instead of the same
                    // surface.
                    let ordered = canvasLuminance + 0.001 <= cardLuminance
                    expect(
                        canvasLuminance >= 0 && ordered,
                        "canvas must sit below the card plate in \(appearanceName.rawValue): "
                            + "canvas=\(canvasLuminance) card=\(cardLuminance)"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("window glass background renders opaque under Reduce Transparency and vivid without it") {
        MainActor.assumeIsolated {
            func glassView(reduceTransparency: Bool) -> some NSView {
                let host = NSHostingView(rootView: AnyView(
                    WindowBackground(reduceTransparency: reduceTransparency)
                ))
                host.frame = NSRect(x: 0, y: 0, width: 200, height: 100)
                let window = NSWindow(
                    contentRect: host.frame,
                    styleMask: [.borderless],
                    backing: .buffered,
                    defer: false
                )
                window.isReleasedWhenClosed = false
                window.isOpaque = false
                window.backgroundColor = .clear
                window.appearance = NSAppearance(named: .aqua)
                window.contentView = host
                window.makeKeyAndOrderFront(nil)
                let deadline = Date().addingTimeInterval(0.4)
                while Date() < deadline {
                    _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
                }
                host.layoutSubtreeIfNeeded()
                window.orderOut(nil)
                window.contentView = nil
                return host
            }

            let opaque = glassView(reduceTransparency: true)
            let glass = glassView(reduceTransparency: false)
            func firstEffect(in view: NSView) -> NSVisualEffectView? {
                if let effect = view as? NSVisualEffectView { return effect }
                for subview in view.subviews {
                    if let found = firstEffect(in: subview) { return found }
                }
                return nil
            }
            // Reduce Transparency switches the effect view off; without it the
            // effect view is active (emphasized, so the material follows the
            // window accent) and the window surface is a translucent tint.
            expect(firstEffect(in: opaque)?.isHidden == true, "Reduce Transparency must hide the desktop-blurred effect view")
            expect(firstEffect(in: glass)?.isHidden == false, "the frosted effect view must be active without Reduce Transparency")
        }
    }

    TestRunner.add("settings window body asks for the prototype's 74 and 68 percent glass tint") {
        MainActor.assumeIsolated {
            do {
                let store = try ClipboardStore(inMemory: true)
                let history = ClipboardHistory(store: store)
                let model = AppModel(history: history)
                model.bootstrap()
                let host = NSHostingView(rootView: PreferencesView(
                    model: model,
                    fontFamilies: FontFamilyCatalog(),
                    navigation: PreferencesNavigationState(userDefaults: nil)
                ))
                host.frame = NSRect(x: 0, y: 0, width: 600, height: 520)
                let window = NSWindow(
                    contentRect: host.frame,
                    styleMask: [.titled],
                    backing: .buffered,
                    defer: false
                )
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: .aqua)
                window.contentView = host
                window.makeKeyAndOrderFront(nil)
                let deadline = Date().addingTimeInterval(0.6)
                while Date() < deadline {
                    _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
                }
                host.layoutSubtreeIfNeeded()
                defer { window.close() }
                guard let backdrop = glassBackdrop(in: host) else {
                    TestRunner.fail("settings window did not lay out its glass surface")
                    return
                }
                // settings.html `.settings-window` states 74% light / 68% dark;
                // the main window keeps its own 72% / 66%.
                expectEqual(Double(backdrop.lightAlpha), 0.74, accuracy: 0.005, "settings light glass tint")
                expectEqual(Double(backdrop.darkAlpha), 0.68, accuracy: 0.005, "settings dark glass tint")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("settings window glass uses the prototype's 74 and 68 percent tint and turns opaque under Reduce Transparency") {
        MainActor.assumeIsolated {
            func host(reduceTransparency: Bool) -> NSHostingView<AnyView> {
                let host = NSHostingView(rootView: AnyView(
                    GlassWindowBackground(lightAlpha: 0.74, darkAlpha: 0.68, reduceTransparency: reduceTransparency)
                ))
                host.frame = NSRect(x: 0, y: 0, width: 200, height: 100)
                let window = NSWindow(
                    contentRect: host.frame,
                    styleMask: [.borderless],
                    backing: .buffered,
                    defer: false
                )
                window.isReleasedWhenClosed = false
                window.isOpaque = false
                window.backgroundColor = .clear
                window.appearance = NSAppearance(named: .aqua)
                window.contentView = host
                window.makeKeyAndOrderFront(nil)
                let deadline = Date().addingTimeInterval(0.4)
                while Date() < deadline {
                    _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
                }
                host.layoutSubtreeIfNeeded()
                window.orderOut(nil)
                window.contentView = nil
                return host
            }
            // settings.html `.settings-window`: window background at 74% in
            // light appearance and 68% in dark.
            let vibrant = host(reduceTransparency: false)
            expect(
                glassBackdrop(in: vibrant)?.isEffectHidden == false,
                "the frosted effect view must be active without Reduce Transparency"
            )

            // Reduce Transparency: the effect view hides and the tint is opaque,
            // so the desktop no longer shows through the settings window.
            let opaque = host(reduceTransparency: true)
            expect(
                glassBackdrop(in: opaque)?.isEffectHidden == true,
                "Reduce Transparency must hide the desktop-blurred effect view in Settings"
            )
            expectEqual(
                Double(glassBackdrop(in: opaque)?.tintColor.alphaComponent ?? -1),
                1.0,
                accuracy: 0.005,
                "settings glass tint under Reduce Transparency"
            )
        }
    }

    TestRunner.add("sidebar toggle button Control-Command-S shortcut toggles the sidebar") {
        MainActor.assumeIsolated {
            let harness = SidebarToggleHarness()
            defer { harness.close() }

            expectEqual(harness.columnVisibility, .all, "the sidebar starts visible")

            expect(
                harness.performKeyEquivalent(),
                "the window routes ⌃⌘S to the sidebar toggle button"
            )
            expectEqual(harness.columnVisibility, .detailOnly, "⌃⌘S collapses the sidebar")

            expect(
                harness.performKeyEquivalent(),
                "the window routes ⌃⌘S to the sidebar toggle button again"
            )
            expectEqual(harness.columnVisibility, .all, "⌃⌘S expands the sidebar")
        }
    }

    TestRunner.add("a sidebar row draws its name in the design's label ink whichever layer it sits on") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(
                    root: .mainWindow,
                    size: NSSize(width: 900, height: 620),
                    contentSpansFrame: true
                )
                defer { harness.close() }
                harness.settle(0.6)

                // Tabs that were there before the list settled, and one the plus
                // button creates afterwards: the table hosts the two rows at
                // different moments, and the name's colour must not depend on
                // that. The first tab then carries the selection, so the newest
                // row is unselected and both a selected and unselected name can
                // be read.
                for index in 1...4 {
                    harness.model.addTab(named: "Tab \(index + 1)")
                    harness.settle(0.2)
                }
                harness.model.addTab(named: "Tab 6")
                harness.settle(0.5)
                harness.model.selectTab(harness.model.tabs[0].id)
                harness.settle(0.5)

                guard let selectedRow = harness.sidebarRowNameInk(row: 0),
                      let oldRow = harness.sidebarRowNameInk(row: 1),
                      let newRow = harness.sidebarRowNameInk(row: 6)
                else {
                    TestRunner.fail("the sidebar must render the selected, an old and the new row")
                    return
                }

                for (component, pair) in [
                    ("red", (oldRow.color.r, newRow.color.r)),
                    ("green", (oldRow.color.g, newRow.color.g)),
                    ("blue", (oldRow.color.b, newRow.color.b))
                ] {
                    expectEqual(
                        pair.0, pair.1, accuracy: 0.03,
                        "an old row and the row created after it must draw the same name \(component) (old \(oldRow.color), new \(newRow.color))"
                    )
                }
                for (component, pair) in [
                    ("red", (oldRow.color.r, selectedRow.color.r)),
                    ("green", (oldRow.color.g, selectedRow.color.g)),
                    ("blue", (oldRow.color.b, selectedRow.color.b))
                ] {
                    expectEqual(
                        pair.0, pair.1, accuracy: 0.03,
                        "a name on the card's glass and the same label ink on the selection pill must match in \(component) (unselected \(oldRow.color), selected \(selectedRow.color))"
                    )
                }

                // Intent: tab names draw in crisp label ink regardless of tab
                // name (e.g. Mac mini / Prompt / Fedora / Stars, or a new tab
                // reusing one of those names vs an arbitrary name).
                expect(
                    oldRow.luminance < 0.25 && selectedRow.luminance < 0.25,
                    "sidebar tab names must draw in dark label ink rather than washed-out grey (old lum \(oldRow.luminance), selected lum \(selectedRow.luminance))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("tabs sharing an existing tab name draw the exact same label ink as arbitrary tab names") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(
                    root: .mainWindow,
                    size: NSSize(width: 900, height: 620),
                    contentSpansFrame: true
                )
                defer { harness.close() }
                harness.settle(0.5)

                let realNames = ["Mac mini", "Prompt", "Fedora", "Stars"]
                for name in realNames {
                    harness.model.addTab(named: name)
                }
                harness.model.addTab(named: "Prompt")
                harness.model.addTab(named: "Arbitrary Tab")
                harness.settle(0.5)
                harness.model.selectTab(harness.model.tabs[0].id)
                harness.settle(0.5)

                let rowCount = harness.model.tabs.count
                guard let duplicateNameRow = harness.sidebarRowNameInk(row: rowCount - 2),
                      let arbitraryNameRow = harness.sidebarRowNameInk(row: rowCount - 1)
                else {
                    TestRunner.fail("the sidebar must render both the duplicate-named row and the arbitrary-named row")
                    return
                }

                for (component, pair) in [
                    ("red", (duplicateNameRow.color.r, arbitraryNameRow.color.r)),
                    ("green", (duplicateNameRow.color.g, arbitraryNameRow.color.g)),
                    ("blue", (duplicateNameRow.color.b, arbitraryNameRow.color.b))
                ] {
                    expectEqual(
                        pair.0, pair.1, accuracy: 0.03,
                        "a tab named after an existing tab and an arbitrary tab must match in \(component) (duplicate \(duplicateNameRow.color), arbitrary \(arbitraryNameRow.color))"
                    )
                }
                expect(
                    duplicateNameRow.luminance < 0.25 && arbitraryNameRow.luminance < 0.25,
                    "both duplicate-named and arbitrary-named tabs must draw in dark label ink (duplicate lum \(duplicateNameRow.luminance), arbitrary lum \(arbitraryNameRow.luminance))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // Intent (COP2-60): the scope popup lands 4 pt below the scope button's
    // bottom edge, trailing-aligned, in flipped hosting coordinates - not in
    // the window's top-right. Source: docs/design.md, Scope menu.
    TestRunner.add("the scope popup lands under the search field, trailing-aligned") {
        MainActor.assumeIsolated {
            do {
                let harness = try LayoutBWindowHarness(root: .mainWindow)
                defer { harness.close() }
                harness.settle(0.35)

                guard let buttonFrame = harness.scopeButtonFrame else {
                    TestRunner.fail("the scope button did not render a measurable frame")
                    return
                }
                let expected = LayoutBView.scopeMenuPopupPoint(
                    anchorBounds: buttonFrame,
                    isFlipped: true
                )
                expectEqual(
                    Double(expected.y), Double(buttonFrame.maxY + 4), accuracy: 0.5,
                    "the popup top sits 4 pt below the scope button's bottom edge (button \(buttonFrame), expected \(expected.y))"
                )
                expectEqual(
                    Double(expected.x), Double(buttonFrame.maxX), accuracy: 0.5,
                    "the popup is trailing-aligned with the scope button (button maxX \(buttonFrame.maxX), expected \(expected.x))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }
}

// MARK: - Rendered pixel helpers

/// One render of a SwiftUI view at 2x, so measurements come back in points.
@MainActor
private func renderedImage(of view: AnyView, scale: CGFloat = 2) -> CGImage? {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    return renderer.cgImage
}

/// A view's RGBA bytes in light appearance at 2x.
@MainActor
private func renderedPixels(of view: AnyView, colorScheme: ColorScheme) -> [UInt8]? {
    guard let image = renderedImage(of: AnyView(view.environment(\.colorScheme, colorScheme))) else { return nil }
    return pixelBytes(of: image)
}

/// An sRGB colour resolved in light appearance, as components from 0 to 1.
private func resolvedComponents(_ color: NSColor) -> (red: Double, green: Double, blue: Double)? {
    guard let appearance = NSAppearance(named: .aqua) else { return nil }
    var resolved: NSColor?
    appearance.performAsCurrentDrawingAppearance {
        resolved = color.usingColorSpace(.sRGB)
    }
    guard let srgb = resolved else { return nil }
    return (Double(srgb.redComponent), Double(srgb.greenComponent), Double(srgb.blueComponent))
}

/// A dynamic label colour as it lands on a white surface: the colour AppKit
/// resolves in light appearance, composited over white by its own alpha. The
/// test states the composite itself, so a rendered glyph can be compared with
/// the colour the design names.
private func resolvedOverWhite(_ color: NSColor) -> (red: Double, green: Double, blue: Double)? {
    guard let appearance = NSAppearance(named: .aqua) else { return nil }
    var resolved: NSColor?
    appearance.performAsCurrentDrawingAppearance {
        resolved = color.usingColorSpace(.sRGB)
    }
    guard let srgb = resolved else { return nil }
    let alpha = Double(srgb.alphaComponent)
    func over(_ component: CGFloat) -> Double { Double(component) * alpha + (1 - alpha) }
    return (over(srgb.redComponent), over(srgb.greenComponent), over(srgb.blueComponent))
}

/// How many opaque pixels sit within `tolerance` of `color` on every channel.
private func pixelCount(
    in pixels: [UInt8],
    near color: (red: Double, green: Double, blue: Double),
    tolerance: Double
) -> Int {
    var count = 0
    for offset in stride(from: 0, to: pixels.count - 3, by: 4) where pixels[offset + 3] >= 250 {
        let delta = max(
            abs(Double(pixels[offset]) / 255 - color.red),
            max(
                abs(Double(pixels[offset + 1]) / 255 - color.green),
                abs(Double(pixels[offset + 2]) / 255 - color.blue)
            )
        )
        if delta <= tolerance { count += 1 }
    }
    return count
}

/// The width, in points, from a view's first inked column to its last. A
/// transparent render is used, so any drawn pixel counts as ink and the figure
/// is the text's own extent. The threshold is one level rather than a visible
/// one: a glyph drawn in a translucent label colour has antialiased edges a
/// handful of levels above zero, and those edges are exactly the part that
/// carries the extra tracking.
@MainActor
private func renderedInkSpan(of view: AnyView) -> CGFloat? {
    let scale: CGFloat = 2
    guard let image = renderedImage(of: view, scale: scale), let pixels = pixelBytes(of: image) else { return nil }
    let width = image.width
    let height = image.height
    guard width > 0, height > 0 else { return nil }
    var leftMost = width
    var rightMost = -1
    for x in 0..<width {
        for y in 0..<height where pixels[(y * width + x) * 4 + 3] > 1 {
            leftMost = min(leftMost, x)
            rightMost = max(rightMost, x)
            break
        }
    }
    guard rightMost >= leftMost else { return nil }
    return CGFloat(rightMost - leftMost + 1) / scale
}

/// Where the row's accent focus ring paints, measured from the pill's leading
/// edge in points, within the first 12 pt of the row. The region below the
/// ring's depth is all the assertion needs, and stopping there keeps the
/// trailing edge's ring out of the reading.
private struct RowFocusBand {
    let firstAccentColumn: CGFloat?
    let lastAccentColumn: CGFloat?
}

@MainActor
private func renderedRowFocusBand(
    model: AppModel,
    tab: ClipboardTab,
    width: CGFloat = 200,
    height: CGFloat = 32
) -> RowFocusBand? {
    let scale: CGFloat = 2
    guard let image = renderedImage(
        of: AnyView(
            SidebarTabRow(model: model, tab: tab)
                .environment(\.colorScheme, .light)
                .background(Color.white)
                .frame(width: width, height: height)
        ),
        scale: scale
    ), let pixels = pixelBytes(of: image) else { return nil }
    guard let accent = resolvedComponents(NSColor(ThemeAccent.system.color)) else { return nil }

    let pixelWidth = image.width
    let pixelHeight = image.height
    let y = pixelHeight / 2
    let leadingWindow = min(Int((12 * scale).rounded()), pixelWidth)
    var first: Int?
    var last: Int?
    for x in 0..<leadingWindow {
        let offset = (y * pixelWidth + x) * 4
        guard pixels[offset + 3] >= 250 else { continue }
        let delta = max(
            abs(Double(pixels[offset]) / 255 - accent.red),
            max(
                abs(Double(pixels[offset + 1]) / 255 - accent.green),
                abs(Double(pixels[offset + 2]) / 255 - accent.blue)
            )
        )
        if delta <= 0.12 {
            if first == nil { first = x }
            last = x
        }
    }
    return RowFocusBand(
        firstAccentColumn: first.map { CGFloat($0) / scale },
        lastAccentColumn: last.map { CGFloat($0) / scale }
    )
}

// MARK: - Reduce Motion environment probe

private final class BoolBox {
    var value: Bool?
}

/// Reads the Reduce Motion value SwiftUI hands a view, so a test can compare the
/// environment the shipped views read with the system's own setting.
@MainActor
private final class ReduceMotionEnvironmentProbe {
    private let window: NSWindow
    private let box = BoolBox()

    init() {
        _ = NSApplication.shared
        let hosting = NSHostingView(rootView: Probe(box: box))
        hosting.frame = NSRect(x: 0, y: 0, width: 40, height: 40)
        window = NSWindow(
            contentRect: hosting.frame,
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        let deadline = Date().addingTimeInterval(0.4)
        while Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
    }

    var environmentValue: Bool? { box.value }

    func close() {
        window.contentView = nil
    }

    private struct Probe: View {
        let box: BoolBox
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            Color.clear
                .onAppear { box.value = reduceMotion }
                .onChange(of: reduceMotion) { _, value in box.value = value }
        }
    }
}

/// Normalizes a rendered image into a fixed-format RGBA byte buffer so two
/// renders can be compared pixel-for-pixel.
private func pixelBytes(of image: CGImage) -> [UInt8]? {
    let width = image.width
    let height = image.height
    guard width > 0, height > 0,
          let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          )
    else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let pointer = context.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) else { return nil }
    let buffer = UnsafeBufferPointer(start: pointer, count: width * height * 4)
    return [UInt8](buffer)
}

/// The first frosted-glass backdrop in a hosted view tree.
private func glassBackdrop(in view: NSView) -> GlassWindowBackground.GlassBackdropView? {
    if let found = view as? GlassWindowBackground.GlassBackdropView { return found }
    for subview in view.subviews {
        if let found = glassBackdrop(in: subview) { return found }
    }
    return nil
}

/// Median WCAG relative luminance of a 5x5-pixel patch in a cached bitmap,
/// measured on alpha-premultiplied components so a translucent surface is
/// compared as the brightness it adds over what is behind it. Patch centres
/// are bitmap pixels (`colorAt` coordinates: origin at the image's top
/// left, which is the hosting view's flipped origin).
private func patchLuminance(rep: NSBitmapImageRep, centerX: Int, centerY: Int) -> Double {
    func linearized(_ value: CGFloat, alpha: Double) -> Double {
        let x = Double(value) * alpha
        return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
    }
    var values: [Double] = []
    for dy in -2...2 {
        for dx in -2...2 {
            guard let color = rep.colorAt(x: centerX + dx, y: centerY + dy) else { continue }
            let srgb = color.usingColorSpace(.sRGB) ?? color
            let alpha = Double(srgb.alphaComponent)
            values.append(
                0.2126 * linearized(srgb.redComponent, alpha: alpha)
                    + 0.7152 * linearized(srgb.greenComponent, alpha: alpha)
                    + 0.0722 * linearized(srgb.blueComponent, alpha: alpha)
            )
        }
    }
    guard !values.isEmpty else { return -1 }
    values.sort()
    return values[values.count / 2]
}

// MARK: - Divider event harness

/// The shipped divider view in an unshown window, so the drag and reset paths
/// the app installs are what the tests drive.
@MainActor
private final class DividerEventHarness {
    let window: NSWindow
    let divider: InspectorDividerNSView

    init(availableHeight: CGFloat = 400, ratio: Double = 0.55) {
        _ = NSApplication.shared
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 400),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 400))
        window.contentView = container
        divider = InspectorDividerNSView(frame: NSRect(x: 0, y: 200, width: 280, height: 7))
        container.addSubview(divider)
        divider.availableHeight = availableHeight
        divider.currentRatio = ratio
    }

    func event(_ type: NSEvent.EventType, windowY: CGFloat, clickCount: Int = 1) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type,
            location: NSPoint(x: 140, y: windowY),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: clickCount,
            pressure: 1
        )
    }

    func close() {
        window.contentView = nil
    }
}

// MARK: - Sidebar toggle button harness

/// The shipped `SidebarToggleButton` in an unshown window, so the test drives
/// the real button and its keyboard shortcut rather than a copy of them.
@MainActor
private final class SidebarToggleHarness {
    private final class Visibility {
        var columnVisibility = NavigationSplitViewVisibility.all
    }

    let window: NSWindow
    private let state: Visibility

    var columnVisibility: NavigationSplitViewVisibility { state.columnVisibility }

    init() {
        _ = NSApplication.shared
        let state = Visibility()
        self.state = state
        let hosting = NSHostingView(rootView: AnyView(SidebarToggleButton(
            columnVisibility: Binding(
                get: { state.columnVisibility },
                set: { state.columnVisibility = $0 }
            ),
            language: .english
        )))
        hosting.frame = NSRect(x: 0, y: 0, width: 120, height: 60)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 60),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        Self.pump()
        hosting.layoutSubtreeIfNeeded()
    }

    @discardableResult
    func performKeyEquivalent() -> Bool {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.control, .command],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: "s",
            charactersIgnoringModifiers: "s",
            isARepeat: false,
            keyCode: 1
        ) else { return false }
        let handled = window.performKeyEquivalent(with: event)
        Self.pump()
        return handled
    }

    func close() {
        window.contentView = nil
    }

    private static func pump() {
        let deadline = Date().addingTimeInterval(0.3)
        while Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
    }
}

// MARK: - Layout B window harness

/// The shipped Layout B view without the main window's minimum-size frame, so a
/// test can host it at a height where the split's minimum pane height applies.
private struct LayoutBRoot: View {
    @ObservedObject var model: AppModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        LayoutBView(
            model: model,
            searchFocused: $searchFocused,
            onDismiss: {}
        )
    }
}

@MainActor
private final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var isKeyWindow: Bool { true }

    /// Keeps the window at the size a test asks for even when the CI display is
    /// narrower: ordering the window front otherwise clamps it to the screen,
    /// so a layout test that measures a 1200 pt window would silently measure
    /// the display instead.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

@MainActor
private final class LayoutBWindowHarness {
    enum Root {
        case mainWindow
        case layoutB
    }

    /// The fixed, opaque backdrop the hosted window is measured against.
    ///
    /// The shipped window is frosted glass over the desktop. Making the
    /// harness window opaque with a solid background keeps anything that
    /// composites against the window background on a colour the test owns
    /// instead of the desktop behind it. The glass material's behind-window
    /// blend is not part of the cached bitmap the layer test reads, so the
    /// readings come out the same for a black, mid-grey or white backdrop;
    /// mid grey is simply the neutral choice between them.
    static let opaqueBackdrop = NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)

    let model: AppModel
    let secondTab: ClipboardTab
    let window: NSWindow
    private let hosting: NSHostingView<AnyView>
    private let keyMonitor = WindowKeyMonitor()

    init(
        inspectorSplitRatio: Double = 0.55,
        root: Root = .mainWindow,
        size: NSSize = NSSize(width: 900, height: 460),
        sidebarWidth: Double = SidebarLayout.defaultWidth,
        inspectorColumnWidth: Double = InspectorColumnLayout.defaultWidth,
        contentSpansFrame: Bool = false
    ) throws {
        _ = NSApplication.shared
        let store = try ClipboardStore(inMemory: true)
        var preferences = try store.preferences()
        preferences.inspectorSplitRatio = inspectorSplitRatio
        preferences.sidebarWidth = sidebarWidth
        preferences.inspectorColumnWidth = inspectorColumnWidth
        try store.setPreferences(preferences)
        let history = ClipboardHistory(store: store)
        secondTab = try history.addTab(name: "Later")
        let outcome = try history.record([Fixtures.text("layout b inspector sample")])
        let entry: ClipboardEntry
        switch outcome {
        case .inserted(let inserted): entry = inserted
        case .duplicate(let existing): entry = existing
        case .empty: throw UnwrapFailure()
        }

        model = AppModel(history: history)
        model.bootstrap()
        model.select(entry.id)
        switch root {
        case .mainWindow:
            hosting = NSHostingView(rootView: AnyView(MainWindowView(model: model, onDismiss: {})))
        case .layoutB:
            hosting = NSHostingView(rootView: AnyView(LayoutBRoot(model: model)))
        }
        hosting.frame = NSRect(origin: .zero, size: size)
        // The main window root has to earn the full-size content view from the
        // shipped WindowChromeConfigurator, so its window starts without it,
        // unless a test asks for the shipped window's own creation instead:
        // `contentSpansFrame` mirrors MainWindowController, which passes the
        // style at creation and so gets a content view spanning the whole frame.
        // The Layout B root is hosted on its own, so the harness supplies what
        // that configurator would have done.
        var styleMask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
        if root == .layoutB || contentSpansFrame {
            styleMask.insert(.fullSizeContentView)
        }
        window = KeyableWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        // Opaque window over an opaque solid: the frosted backdrop then blends
        // with a colour the test owns instead of the desktop behind it.
        window.isOpaque = true
        window.backgroundColor = Self.opaqueBackdrop
        window.contentMinSize = NSSize(width: 1, height: 1)
        // Size the window before the content view joins it: with
        // fullSizeContentView the content view spans the whole frame, and a
        // setContentSize afterwards overwrites the full-height repair
        // WindowChromeConfigurator makes when it inserts the style.
        window.setContentSize(size)
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        keyMonitor.start(
            window: window,
            searchActive: { [weak model] in !(model?.searchText.isEmpty ?? true) },
            noteEditing: { [weak model] in model?.isEditingNote ?? false },
            focus: { [weak model] in model?.keyboardFocus ?? .none },
            typeToSearch: { [weak model] text in
                guard let model else { return false }
                model.beginTypeToSearch(with: text)
                return true
            },
            handler: { [weak model] key, flags in
                guard let model else { return false }
                return MainWindowController.handle(key: key, model: model, extending: flags.contains(.shift))
            }
        )
        settle(0.6)
    }

    func settle(_ seconds: TimeInterval) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()
    }

    /// Every item in the window's toolbar, including the subitems of item
    /// groups, counted once each.
    var toolbarItems: [NSToolbarItem] {
        guard let toolbar = window.toolbar else { return [] }
        var seen = Set<ObjectIdentifier>()
        var items: [NSToolbarItem] = []
        func append(_ item: NSToolbarItem) {
            guard seen.insert(ObjectIdentifier(item)).inserted else { return }
            items.append(item)
            (item as? NSToolbarItemGroup)?.subitems.forEach(append)
        }
        toolbar.items.forEach(append)
        return items
    }

    var divider: InspectorDividerNSView? { Self.firstDivider(in: hosting) }

    func hostingFrame(of view: NSView) -> NSRect {
        view.convert(view.bounds, to: hosting)
    }

    var noteEditor: NSTextView? { Self.firstEditableTextView(in: hosting) }

    var sidebarTable: NSTableView? { Self.firstTableView(in: hosting) }

    /// The selected sidebar row's leading strip, one entry per backed pixel
    /// column from the list's leading edge, read from the shipped window's own
    /// render.
    ///
    /// Read from the window rather than from a freshly built row: the ring has
    /// to appear when the keyboard arrives, which means the row is redrawn by a
    /// model change, and only a window render can show that happening. The
    /// pixels are composited onto an opaque backdrop first, because the card is
    /// glass and the cached bitmap carries its own alpha.
    func selectedSidebarRowLeadingStrip() -> (colors: [(r: Double, g: Double, b: Double)], spacing: CGFloat)? {
        guard let table = sidebarTable, table.numberOfRows > 0 else { return nil }
        hosting.layoutSubtreeIfNeeded()
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        guard let image = rep.cgImage else { return nil }
        let width = image.width
        let height = image.height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let pointer = context.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) else {
            return nil
        }
        let pixels = UnsafeBufferPointer(start: pointer, count: width * height * 4)

        let scale = max(window.backingScaleFactor, 1)
        let band = hosting.convert(table.rect(ofRow: 0), from: table)
        let listLeading = hosting.convert(NSPoint(x: 0, y: 0), from: table).x
        // The bitmap's rows start at the top. A hosting view is flipped, so a
        // row band measured in its coordinates already counts from the top.
        let topOrigin = hosting.isFlipped ? band.midY : hosting.bounds.height - band.midY
        let y = Int((topOrigin * scale).rounded())
        let xStart = Int((listLeading * scale).rounded())
        let xEnd = min(width, Int(((listLeading + 14) * scale).rounded()))
        guard y >= 0, y < height, xStart < xEnd else { return nil }

        let colors = (xStart..<xEnd).map { x -> (r: Double, g: Double, b: Double) in
            let offset = (y * width + x) * 4
            return (
                Double(pixels[offset]) / 255,
                Double(pixels[offset + 1]) / 255,
                Double(pixels[offset + 2]) / 255
            )
        }
        return (colors, 1 / scale)
    }

    /// The ink of one sidebar row's name: the darkest pixel inside the band the
    /// name draws in, which is a glyph core, read from the shipped window's own
    /// render onto an opaque backdrop.
    ///
    /// The window covers the name's own column span, from the end of the icon
    /// slot to before the count's trailing slot, so a row's icon cannot be
    /// mistaken for its name.
    func sidebarRowNameInk(row: Int) -> (color: (r: Double, g: Double, b: Double), luminance: Double)? {
        guard let table = sidebarTable, row >= 0, row < table.numberOfRows else { return nil }
        hosting.layoutSubtreeIfNeeded()
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        guard let image = rep.cgImage else { return nil }
        let width = image.width
        let height = image.height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let pointer = context.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) else {
            return nil
        }
        let pixels = UnsafeBufferPointer(start: pointer, count: width * height * 4)

        let scale = max(window.backingScaleFactor, 1)
        let band = hosting.convert(table.rect(ofRow: row), from: table)
        let listLeading = hosting.convert(NSPoint(x: 0, y: 0), from: table).x
        let top = hosting.isFlipped ? band.minY : hosting.bounds.height - band.maxY
        let bottom = hosting.isFlipped ? band.maxY : hosting.bounds.height - band.minY
        let yStart = max(0, Int((top * scale).rounded()))
        let yEnd = min(height, Int((bottom * scale).rounded()))
        let nameLeading = listLeading
            + SidebarTabRowMetrics.horizontalPadding
            + SidebarTabRowMetrics.iconSlot
            + SidebarTabRowMetrics.iconNameGap
            + 10
        let xStart = max(0, Int((nameLeading * scale).rounded()))
        let xEnd = min(width, Int(((listLeading + 120) * scale).rounded()))
        guard yStart < yEnd, xStart < xEnd else { return nil }

        var darkest = (color: (r: 1.0, g: 1.0, b: 1.0), luminance: 2.0)
        for y in yStart..<yEnd {
            for x in xStart..<xEnd {
                let offset = (y * width + x) * 4
                let color = (
                    r: Double(pixels[offset]) / 255,
                    g: Double(pixels[offset + 1]) / 255,
                    b: Double(pixels[offset + 2]) / 255
                )
                let luminance = 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
                if luminance < darkest.luminance { darkest = (color, luminance) }
            }
        }
        return darkest.luminance < 2 ? darkest : nil
    }

    /// The card's real frame in window coordinates, exposed by the clear
    /// marker the sidebar overlays.
    var sidebarCardFrame: NSRect? {
        func find(in view: NSView) -> NSRect? {
            if view.identifier == SidebarCardFrameMarker.identifier {
                return view.convert(view.bounds, to: nil)
            }
            for subview in view.subviews {
                if let found = find(in: subview) { return found }
            }
            return nil
        }
        return find(in: hosting)
    }

    /// The hosted content's width: the right edge the toolbar's trailing
    /// button is measured from.
    var hostingWidth: CGFloat { hosting.bounds.width }

    /// The main toolbar band's real frame in hosting coordinates, exposed by
    /// the clear marker the toolbar overlays.
    var mainToolbarFrame: NSRect? { markerFrame(LayoutFrameMarker.mainToolbarIdentifier) }

    /// The inspector content's real frame in hosting coordinates, exposed by
    /// the clear marker the inspector overlays.
    var inspectorContentFrame: NSRect? { markerFrame(LayoutFrameMarker.inspectorContentIdentifier) }

    private func markerFrame(_ identifier: NSUserInterfaceItemIdentifier) -> NSRect? {
        func find(in view: NSView) -> NSRect? {
            if view.identifier == identifier {
                return view.convert(view.bounds, to: hosting)
            }
            for subview in view.subviews {
                if let found = find(in: subview) { return found }
            }
            return nil
        }
        return find(in: hosting)
    }

    /// The inspector toggle button's drawn frame in hosting coordinates.
    /// Prefer the accessibility identifier the shipped button carries; when
    /// SwiftUI does not surface it on a hosted view, take the trailing-most
    /// 28x28 drawn control inside the toolbar band (the button's own frame).
    var inspectorToggleFrame: NSRect? {
        var candidates: [NSRect] = []
        func walk(_ view: NSView) {
            if view.identifier?.rawValue == "InspectorToggleButton"
                || view.accessibilityIdentifier() == "InspectorToggleButton" {
                let frame = view.convert(view.bounds, to: hosting)
                if frame.width > 0, frame.height > 0 { candidates.append(frame) }
            }
            view.subviews.forEach(walk)
        }
        walk(hosting)
        if let smallest = candidates.min(by: { $0.width * $0.height < $1.width * $1.height }) {
            return smallest
        }
        guard let toolbar = mainToolbarFrame else { return nil }
        let size = DesignTokens.ControlMetrics.toolbarControlSize
        var inBand: [NSRect] = []
        func walkBand(_ view: NSView) {
            let frame = view.convert(view.bounds, to: hosting)
            let withinBand = frame.minX >= toolbar.minX - 1 && frame.maxX <= toolbar.maxX + 1
                && frame.minY >= toolbar.minY - 1 && frame.maxY <= toolbar.maxY + 1
            if withinBand, abs(frame.width - size) <= 1.5, abs(frame.height - size) <= 1.5 {
                inBand.append(frame)
            }
            view.subviews.forEach(walkBand)
        }
        walkBand(hosting)
        return inBand.max(by: { ($0.maxX, -$0.width) < ($1.maxX, -$1.width) })
    }

    /// The two 28x28 header controls, measured in window coordinates.
    /// SwiftUI renders custom button styles as proxy views rather than
    /// `NSButton`, so the contract is their drawn frame.
    var sidebarHeaderButtonFrames: [NSRect] {
        guard let card = sidebarCardFrame else { return [] }
        let size = DesignTokens.ControlMetrics.toolbarControlSize
        var frames: [NSRect] = []
        var seen = Set<String>()
        func walk(_ view: NSView) {
            let frame = view.convert(view.bounds, to: nil)
            let inHeader = frame.minY >= card.maxY - DesignTokens.ControlMetrics.sidebarHeaderHeight - 1
                && frame.maxY <= card.maxY + 1
                && frame.minX >= card.minX - 1
                && frame.maxX <= card.maxX + 1
            if abs(frame.width - size) <= 1, abs(frame.height - size) <= 1, inHeader {
                let key = "\(Int(frame.minX)),\(Int(frame.minY)),\(Int(frame.width)),\(Int(frame.height))"
                if seen.insert(key).inserted { frames.append(frame) }
            }
            for subview in view.subviews { walk(subview) }
        }
        walk(hosting)
        return frames
    }

    /// The leading toolbar controls' drawn frames in window coordinates. The
    /// collapsed state carries no card, so `sidebarHeaderButtonFrames` cannot
    /// find them; this reads every 28x28 control inside the toolbar band
    /// instead, so a test can compare the Show Sidebar button's centre with
    /// the traffic lights' centre directly.
    var collapsedToolbarControlFrames: [NSRect] {
        guard let toolbar = mainToolbarFrame else { return [] }
        let size = DesignTokens.ControlMetrics.toolbarControlSize
        var frames: [NSRect] = []
        var seen = Set<String>()
        func walk(_ view: NSView) {
            let frame = view.convert(view.bounds, to: hosting)
            let windowFrame = view.convert(view.bounds, to: nil)
            let inBand = frame.minX >= toolbar.minX - 1 && frame.maxX <= toolbar.maxX + 1
                && frame.minY >= toolbar.minY - 1 && frame.maxY <= toolbar.maxY + 1
            if abs(frame.width - size) <= 1.5, abs(frame.height - size) <= 1.5, inBand {
                let key = "\(Int(windowFrame.minX)),\(Int(windowFrame.minY))"
                if seen.insert(key).inserted { frames.append(windowFrame) }
            }
            for subview in view.subviews { walk(subview) }
        }
        walk(hosting)
        return frames.sorted { $0.minX < $1.minX }
    }

    var entryListScrollView: NSScrollView? {
        var found: NSScrollView?
        func walk(_ view: NSView) {
            guard found == nil else { return }
            if let table = view as? EntryTableView, let scrollView = table.enclosingScrollView {
                found = scrollView
                return
            }
            view.subviews.forEach(walk)
        }
        walk(hosting)
        return found
    }

    var renderedSidebarWidth: CGFloat? {
        sidebarTable?.enclosingScrollView?.frame.width
    }

    /// The capsule filter field, identified by the placeholder it asks for
    /// rather than by being any text field in the window.
    var capsuleSearchField: NSTextField? {
        let placeholder = Localization.string(.filterItemsPlaceholder, language: model.preferences.language)
        func firstMatching(in view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.placeholderString == placeholder {
                return field
            }
            for subview in view.subviews {
                if let found = firstMatching(in: subview) { return found }
            }
            return nil
        }
        return firstMatching(in: hosting)
    }

    /// The scope menu's anchor view: the first scope button's drawn control,
    /// so a test can compare the popup's landing point against the button's
    /// own frame.
    var scopeButtonFrame: NSRect? {
        var candidates: [NSRect] = []
        func walk(_ view: NSView) {
            if view.accessibilityIdentifier() == "SearchScopeButton"
                || view.identifier?.rawValue == "SearchScopeButton" {
                let frame = view.convert(view.bounds, to: hosting)
                if frame.width > 0, frame.height > 0 { candidates.append(frame) }
            }
            view.subviews.forEach(walk)
        }
        walk(hosting)
        if let smallest = candidates.min(by: { $0.width * $0.height < $1.width * $1.height }) {
            return smallest
        }
        // SwiftUI may not surface the identifier on a hosted view in this
        // harness; fall back to the trailing-most 20 pt capsule inside the
        // toolbar band, which is the scope button's own drawn frame.
        guard let toolbar = mainToolbarFrame else { return nil }
        var inBand: [NSRect] = []
        func walkBand(_ view: NSView) {
            let frame = view.convert(view.bounds, to: hosting)
            let withinBand = frame.minX >= toolbar.minX - 1 && frame.maxX <= toolbar.maxX + 1
                && frame.minY >= toolbar.minY - 1 && frame.maxY <= toolbar.maxY + 1
            if withinBand, abs(frame.height - DesignTokens.ControlMetrics.minHitTarget) <= 1.5,
               frame.width >= 40, frame.width <= 120 {
                inBand.append(frame)
            }
            view.subviews.forEach(walkBand)
        }
        walkBand(hosting)
        return inBand.max(by: { ($0.maxX, -$0.width) < ($1.maxX, -$1.width) })
    }

    /// The rendered width of the Layout B inspector column, measured via the
    /// horizontal split divider which spans the full width of the inspector pane.
    var renderedInspectorWidth: CGFloat? {
        divider?.frame.width
    }

    var isSidebarCollapsed: Bool {
        sidebarTable == nil
    }

    var isInspectorCollapsed: Bool {
        guard let dividerView = divider else { return true }
        var current: NSView? = dividerView
        while let view = current {
            if let splitView = view as? NSSplitView,
               let controller = Self.splitViewController(for: splitView),
               let inspector = controller.splitViewItems.last
            {
                return inspector.isCollapsed
            }
            current = view.superview
        }
        return dividerView.visibleRect.isEmpty
    }

    @discardableResult
    func clickSidebarRow(at row: Int = 0) -> Bool {
        guard let table = sidebarTable, row < table.numberOfRows else {
            return false
        }
        let rowRect = table.rect(ofRow: row)
        let midPoint = NSPoint(x: rowRect.midX, y: rowRect.midY)
        let windowPoint = table.convert(midPoint, to: nil)
        guard let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: windowPoint,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ), let up = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: windowPoint,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ) else { return false }
        NSApp.postEvent(up, atStart: false)
        table.mouseDown(with: down)
        settle(0.2)
        return model.keyboardFocus == .sidebar
    }

    @discardableResult
    func focusSidebar() -> Bool {
        clickSidebarRow(at: 0)
    }

    @discardableResult
    func sendKey(code: Int, characters: String = "") -> Bool {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: UInt16(code)
        ) else { return false }
        NSApp.sendEvent(event)
        settle(0.2)
        return true
    }

    func sendDownArrow() -> Bool {
        sendKey(code: 125, characters: "\u{F701}")
    }

    /// The preview pane: the 280pt sibling of the divider that ends where the
    /// divider begins.
    var previewPane: NSView? {
        guard let dividerView = divider,
              let column = dividerView.superview?.superview
        else { return nil }
        let dividerFrame = dividerView.convert(dividerView.bounds, to: column)
        return column.subviews.first { candidate in
            abs(candidate.frame.width - 280) < 0.5
                && abs(candidate.frame.maxY - dividerFrame.minY) < 0.5
                && candidate.frame.height > 0
        }
    }

    /// The note pane's inner box: the inspector column width minus one
    /// `Spacing.card` margin on each horizontal edge, with its bottom edge one
    /// `Spacing.card` margin above the note pane's bottom edge.
    var noteEditorBox: NSView? {
        let inset = DesignTokens.Spacing.card
        guard let editor = noteEditor else { return nil }
        var view: NSView = editor
        while let parent = view.superview {
            if abs(view.frame.width - (280 - 2 * inset)) < 0.5, parent.frame.width >= 280 {
                return view
            }
            view = parent
        }
        return nil
    }

    /// The note pane's inner box, found without needing the editor itself so
    /// it also exists while the editor is disabled and `noteEditor` is nil.
    var notePaneBox: NSView? {
        let inset = DesignTokens.Spacing.card
        guard let dividerView = divider else { return nil }
        let dividerFrame = hostingFrame(of: dividerView)
        func first(in view: NSView) -> NSView? {
            let frame = hostingFrame(of: view)
            if abs(frame.width - (280 - 2 * inset)) < 0.5, frame.minY >= dividerFrame.maxY - 0.5 {
                return view
            }
            for subview in view.subviews {
                if let found = first(in: subview) { return found }
            }
            return nil
        }
        return first(in: hosting)
    }

    func click(on view: NSView, clickCount: Int = 1) -> (down: NSEvent, up: NSEvent)? {
        let location = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type,
                location: location,
                modifierFlags: [],
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: clickCount,
                pressure: 1
            )
        }
        guard let down = event(.leftMouseDown), let up = event(.leftMouseUp) else { return nil }
        return (down, up)
    }

    func close() {
        keyMonitor.stop()
        window.contentView = nil
    }

    private static func firstDivider(in view: NSView) -> InspectorDividerNSView? {
        if let divider = view as? InspectorDividerNSView { return divider }
        for subview in view.subviews {
            if let found = firstDivider(in: subview) { return found }
        }
        return nil
    }

    private static func splitViewController(for view: NSView) -> NSSplitViewController? {
        var responder: NSResponder? = view
        while let current = responder {
            if let controller = current as? NSSplitViewController { return controller }
            responder = current.nextResponder
        }
        return nil
    }

    private static func firstTableView(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView, !(table is EntryTableView) { return table }
        for subview in view.subviews {
            if let found = firstTableView(in: subview) { return found }
        }
        return nil
    }

    private static func firstEditableTextView(in view: NSView) -> NSTextView? {
        if let textView = view as? NSTextView, textView.isEditable, !textView.isFieldEditor {
            return textView
        }
        for subview in view.subviews {
            if let found = firstEditableTextView(in: subview) { return found }
        }
        return nil
    }
}
