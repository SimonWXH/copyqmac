// SPDX-License-Identifier: GPL-3.0-or-later
//
// EntryRowGeometryTests.swift
//
// Where the pin lands in an item row, and the gutter the list reserves for the
// overlay scroller. Both are numbers the design fixes, so they are asserted
// here instead of left to a screenshot: every row reserves the pin's 16 pt
// slot, the row keeps 10 pt of trailing padding, the list insets its content by
// the overlay scroller's width only while the scroller floats over the rows,
// and the pin therefore ends 27 pt from the column's trailing edge and never
// under the scroller.
//
// The pin's position is measured, not restated: the suite renders the same row
// twice - unpinned and pinned - and finds the rightmost pixel the two images
// disagree on. Everything left of the slot has to be identical, which is what
// "a row becoming pinned does not move the metadata beside it" means.

import AppKit
import Foundation
import SwiftUI

func registerEntryRowGeometryTests() {
    TestRunner.currentSuite = "Entry row geometry"

    // MARK: - The pin slot

    TestRunner.add("the pin slot is reserved on every row, pinned or not") {
        MainActor.assumeIsolated {
            expectEqual(EntryRowMetrics.pinSlotWidth, 16, "the pin's slot is 16 pt wide")
            expectEqual(EntryRowMetrics.trailingPadding, 10, "the row's trailing padding is Spacing.card")

            let empty = NSHostingView(rootView: EntryRowPinSlot(pinned: false, language: .english))
            let pinned = NSHostingView(rootView: EntryRowPinSlot(pinned: true, language: .english))
            expectEqual(Double(empty.fittingSize.width), 16, accuracy: 0.5, "an unpinned row still reserves the slot")
            expectEqual(Double(pinned.fittingSize.width), 16, accuracy: 0.5, "a pinned row's slot is the same width")
        }
    }

    TestRunner.add("the pin is the pin.fill symbol drawn at the documented metrics") {
        expectEqual(PinMarker.symbolName, "pin.fill")
        expectEqual(PinMarker.pointSize, 11)
        expectEqual(PinMarker.weight, Font.Weight.semibold)
        expectEqual(PinMarker.font, Font.system(size: 11, weight: .semibold))
        expectNotNil(
            NSImage(systemSymbolName: PinMarker.symbolName, accessibilityDescription: nil),
            "pin.fill must resolve to an SF Symbol on this system"
        )
    }

    // MARK: - The scroller gutter

    TestRunner.add("the list reserves the overlay scroller's width and nothing in the legacy style") {
        MainActor.assumeIsolated {
            let overlayWidth = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)
            expectEqual(Double(overlayWidth), 17, accuracy: 1, "macOS 26's overlay scroller is 17 pt wide")
            expectEqual(EntryListScrollView.overlayScrollerInset(for: .overlay), overlayWidth)
            expectEqual(
                EntryListScrollView.overlayScrollerInset(for: .legacy),
                0,
                "the legacy column already reserves that space"
            )

            let fixture = scrolledList(width: 400)
            expectEqual(
                Double(fixture.scrollView.contentInsets.right),
                Double(overlayWidth),
                accuracy: 0.5,
                "an overlay scroller gets a right content inset"
            )
            expectEqual(
                Double(fixture.tableView.tableColumns[0].width),
                Double(400 - overlayWidth),
                accuracy: 0.5,
                "the gutter shrinks the column the rows draw in"
            )

            fixture.scrollView.scrollerStyle = .legacy
            fixture.scrollView.layoutSubtreeIfNeeded()
            expectEqual(
                fixture.scrollView.contentInsets.right,
                0,
                "the legacy scroller must not be inset twice"
            )
        }
    }

    // MARK: - The pin's measured position

    TestRunner.add("the pin's right edge sits 27 pt from the column's trailing edge and clear of the scroller") {
        MainActor.assumeIsolated {
            do {
                let gutter = EntryListScrollView.overlayScrollerInset(for: .overlay)
                let fixture = scrolledList(width: 400)
                let columnWidth = fixture.tableView.tableColumns[0].width
                expectEqual(Double(columnWidth + gutter), 400, accuracy: 0.5, "the column plus the gutter is the list's width")

                let unpinned = try renderRow(unpinnedRow(), width: columnWidth)
                let pinned = try renderRow(pinnedRow(), width: columnWidth)
                expectEqual(unpinned.pixelsWide, pinned.pixelsWide, "both renders have the same width")
                expect(
                    hasDrawnInk(unpinned),
                    "the row render must draw something; an empty bitmap means this runner cannot render a hosted SwiftUI view"
                )

                // Everything left of the slot has to be pixel-identical: the
                // slot is what absorbs the pin, so metadata never moves.
                let padding = EntryRowMetrics.trailingPadding
                let slotStart = columnWidth - padding - EntryRowMetrics.pinSlotWidth
                let slotStartPixel = Int((slotStart * pinned.scale).rounded(.down))
                for x in 0..<max(0, slotStartPixel) {
                    expect(
                        columnsEqual(unpinned, pinned, x: x),
                        "the metadata at x=\(x) must not change when the row becomes pinned"
                    )
                }

                let edge = try unwrap(
                    rightmostDiffColumn(unpinned, pinned),
                    "the pinned and unpinned renders must differ; the pin has to be drawn"
                )
                let pinRightEdge = (CGFloat(edge) + 1) / pinned.scale
                // What is measured is the drawn ink, and an SF Symbol keeps a
                // side bearing of up to 3 pt inside its own image at 11 pt.
                let inkClearance = columnWidth - pinRightEdge

                expect(
                    inkClearance >= padding,
                    "the pin must not reach into the \(padding) pt trailing padding; its ink ends \(inkClearance) pt from the row's edge"
                )
                expect(
                    inkClearance <= padding + 3,
                    "the pin must use the slot's trailing edge, not stop \(inkClearance - padding) pt short of it"
                )

                // The 27 pt the design fixes: the slot's layout edge is the
                // row's 10 pt padding line, and the rows sit the overlay
                // scroller's width inside the list, so 10 + 17 = 27 pt of
                // clearance, and the pin's ink is at least that far out.
                expectEqual(
                    EntryRowMetrics.pinClearance(scrollerStyle: .overlay),
                    padding + gutter,
                    "the pin's trailing edge is the padding plus the scroller gutter"
                )
                expectEqual(
                    Double(EntryRowMetrics.pinClearance(scrollerStyle: .overlay)),
                    27,
                    accuracy: 0.001,
                    "the pin sits 27 pt from the column's trailing edge"
                )
                expect(
                    Double(inkClearance + gutter) >= 27,
                    "the drawn pin is at least 27 pt from the column's trailing edge"
                )
                expect(
                    Double(inkClearance + gutter) <= 30,
                    "the drawn pin must stay inside the slot, not float in the middle of the row"
                )
                expectEqual(
                    EntryRowMetrics.pinClearance(scrollerStyle: .legacy),
                    padding,
                    "the legacy style must not add the gutter twice"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("alternating row background does not paint below the last row") {
        MainActor.assumeIsolated {
            let (_, tableView) = scrolledList(width: 300)
            expect(tableView.usesAlternatingRowBackgroundColors, "table uses alternating row backgrounds")
            expectEqual(tableView.backgroundColor, .clear, "table background is clear")
            expect(tableView.numberOfRows > 0, "fixture has rows")

            let lastRowMaxY = tableView.rect(ofRow: tableView.numberOfRows - 1).maxY
            expect(lastRowMaxY < tableView.bounds.height - 20, "table has empty space below the last row")

            let width = Int(tableView.bounds.width)
            let height = Int(tableView.bounds.height)
            guard let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: width,
                pixelsHigh: height,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ) else {
                TestRunner.fail("failed to allocate bitmap")
                return
            }

            NSGraphicsContext.saveGraphicsState()
            if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
                NSGraphicsContext.current = ctx
                NSColor.clear.setFill()
                NSRect(x: 0, y: 0, width: width, height: height).fill()
                // Flip to match NSTableView's flipped coordinate system.
                let transform = NSAffineTransform()
                transform.translateX(by: 0, yBy: CGFloat(height))
                transform.scaleX(by: 1, yBy: -1)
                transform.concat()
                tableView.drawBackground(inClipRect: tableView.bounds)
            }
            NSGraphicsContext.restoreGraphicsState()

            let sampleY = Int(lastRowMaxY) + 10
            let belowColor = rep.colorAt(x: 50, y: sampleY)
            expectEqual(belowColor?.alphaComponent ?? -1, 0, "region below the last row must remain transparent")
        }
    }

    // MARK: - Fixtures

    /// A laid-out instance of the shipped list: the real scroll view with the
    /// real table inside it, so the gutter and the column width are the ones the
    /// app draws with rather than numbers restated by the test.
    @MainActor
    func scrolledList(width: CGFloat) -> (scrollView: EntryListScrollView, tableView: EntryTableView) {
        let listView = EntryListView(
            rows: [unpinnedRow(), pinnedRow()],
            rowsRevision: 0,
            selection: SelectionState(),
            font: nil,
            singleClickActivates: false,
            language: .english,
            maxTextLines: EntryRowMetrics.expandedMaxTextLines,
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
        let coordinator = listView.makeCoordinator()
        let tableView = EntryListView.makeTableView(coordinator: coordinator)

        let scrollView = EntryListScrollView(frame: NSRect(x: 0, y: 0, width: width, height: 300))
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = tableView

        // Without a window the table does not resize itself into the clip view,
        // so give it the width the gutter leaves, which is what AppKit's own
        // layout does in the app.
        let columnWidth = width - EntryListScrollView.overlayScrollerInset(for: .overlay)
        tableView.frame = NSRect(x: 0, y: 0, width: columnWidth, height: 300)
        tableView.tableColumns[0].width = columnWidth

        coordinator.attach(to: tableView)
        coordinator.applyRows()
        scrollView.layoutSubtreeIfNeeded()
        tableView.layoutSubtreeIfNeeded()
        return (scrollView, tableView)
    }

    func unpinnedRow() -> EntryRow {
        EntryRow(
            id: 7,
            number: 7,
            kind: .text,
            primaryText: "A clipboard item",
            richText: nil,
            fileNames: [],
            fileCount: 0,
            relativeTime: "now",
            pinned: false,
            hasNote: false,
            icon: nil
        )
    }

    func pinnedRow() -> EntryRow {
        let row = unpinnedRow()
        return EntryRow(
            id: row.id,
            number: row.number,
            kind: row.kind,
            primaryText: row.primaryText,
            richText: row.richText,
            fileNames: row.fileNames,
            fileCount: row.fileCount,
            relativeTime: row.relativeTime,
            pinned: true,
            hasNote: row.hasNote,
            icon: row.icon
        )
    }

    struct RowImage {
        let rep: NSBitmapImageRep
        let scale: CGFloat

        var pixelsWide: Int { rep.pixelsWide }
        var pixelsHigh: Int { rep.pixelsHigh }
    }

    /// Renders one row at `width` and returns its pixels.
    @MainActor
    func renderRow(_ row: EntryRow, width: CGFloat) throws -> RowImage {
        let hosting = NSHostingView(
            rootView: EntryRowContent(
                row: row,
                actions: .none,
                language: .english,
                width: width,
                font: nil
            )
        )
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: 80)
        hosting.layoutSubtreeIfNeeded()
        let rep = try unwrap(
            hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds),
            "the row must render"
        )
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let scale = width > 0 ? CGFloat(rep.pixelsWide) / width : 1
        return RowImage(rep: rep, scale: scale)
    }

    /// Whether the image drew anything at all.
    func hasDrawnInk(_ image: RowImage) -> Bool {
        for y in stride(from: 0, to: image.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: image.pixelsWide, by: 2) {
                if let color = image.rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                   color.alphaComponent > 0.5,
                   color.redComponent + color.greenComponent + color.blueComponent < 2.9
                {
                    return true
                }
            }
        }
        return false
    }

    /// Whether the two images agree on every pixel of one column.
    func columnsEqual(_ a: RowImage, _ b: RowImage, x: Int) -> Bool {
        guard a.pixelsHigh == b.pixelsHigh else { return false }
        for y in 0..<a.pixelsHigh {
            guard let left = a.rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                  let right = b.rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
            else { continue }
            if abs(left.redComponent - right.redComponent) > 0.01
                || abs(left.greenComponent - right.greenComponent) > 0.01
                || abs(left.blueComponent - right.blueComponent) > 0.01
                || abs(left.alphaComponent - right.alphaComponent) > 0.01
            {
                return false
            }
        }
        return true
    }

    /// The rightmost column where the two images differ.
    func rightmostDiffColumn(_ a: RowImage, _ b: RowImage) -> Int? {
        guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return nil }
        for x in stride(from: a.pixelsWide - 1, through: 0, by: -1) where !columnsEqual(a, b, x: x) {
            return x
        }
        return nil
    }
}
