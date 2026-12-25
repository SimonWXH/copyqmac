// SPDX-License-Identifier: GPL-3.0-or-later
//
// EntryRowGeometryTests.swift
//
// The item list is a column of cards: each row view is still a full-width,
// full-height row (that is what AppKit lays out and what the row-height policy
// measures), and the card is the plate it draws inside that row.
//
// The numbers the design fixes are asserted here instead of left to a
// screenshot: the plate is inset 10 pt from the column's sides and 2 pt above
// and below (which is the 4 pt gap between two cards), its corner radius is
// 10 pt, the text and the corner markers stay inside it, the pin sits in the
// top-right corner to the left of the item's number, and the list reserves the
// overlay scroller's width so that number never sits under the scroller.
//
// The pin's position is measured, not restated: the suite renders the same row
// twice - unpinned and pinned - and finds the rightmost pixel the two images
// disagree on. Everything left of the slot has to be identical, which is what
// "a row becoming pinned does not move the number beside it" means.
//
// The card also owns the pointer: a click on the plate selects the row, and a
// click on the canvas around it - the margin, the gap between two cards, or the
// space a rounded corner leaves empty - clears the selection instead. Those
// gestures are driven through the real table view, not through a restatement of
// the geometry.

import AppKit
import Foundation
import SwiftUI

func registerEntryRowGeometryTests() {
    TestRunner.currentSuite = "Entry row geometry"

    // MARK: - The card's metrics

    TestRunner.add("the row is a card inset by the canvas margin, with a 4 pt gap between cards") {
        MainActor.assumeIsolated {
            expectEqual(EntryRowMetrics.cardMarginX, 10, "the card keeps Spacing.card from the column's sides")
            expectEqual(EntryRowMetrics.cardMarginX, DesignTokens.Spacing.card)
            expectEqual(EntryRowMetrics.cardMarginY, 2, "each card leaves 2 pt of gap at its top and bottom")
            expectEqual(EntryRowMetrics.cardCornerRadius, 10, "the plate's corner radius is Radius.card")
            expectEqual(EntryRowMetrics.cardCornerRadius, DesignTokens.Radius.card)
            expectEqual(EntryRowMetrics.cardPadding, DesignTokens.Spacing.card)
            expectEqual(
                EntryRowMetrics.trailingPadding,
                EntryRowMetrics.cardMarginX + EntryRowMetrics.cardPadding,
                "the row's trailing padding is the canvas margin plus the plate's interior padding"
            )
            expectEqual(
                EntryRowMetrics.cardVerticalPadding,
                DesignTokens.Spacing.xSmall + EntryRowMetrics.cardMarginY,
                "the content adds the plate's own margin to the row's content spacing"
            )

            let fixture = scrolledList(width: 400)
            let tableView = fixture.tableView
            expectEqual(tableView.intercellSpacing, .zero, "the card gap is drawn, not intercell spacing")

            let first = tableView.rect(ofRow: 0)
            let second = tableView.rect(ofRow: 1)
            expectEqual(second.minY, first.maxY, "row views stay adjacent; the gap lives inside them")

            guard let rowView = tableView.rowView(atRow: 0, makeIfNecessary: false) as? ThemeSelectionTableRowView
            else {
                TestRunner.fail("the table has to realize the first row view")
                return
            }
            expectEqual(
                rowView.cardRect,
                rowView.bounds.insetBy(dx: 10, dy: 2),
                "the plate is the row inset by the canvas margin"
            )
            expectEqual(
                (second.minY - first.maxY) + 2 * EntryRowMetrics.cardMarginY,
                4,
                accuracy: 0.001,
                "two adjacent cards are 4 pt apart"
            )
        }
    }

    TestRunner.add("hosted EntryListView lays out card row views on its first layout pass from zero frame") {
        MainActor.assumeIsolated {
            do {
                let rows = [pinnedRow(), unpinnedRow()]
                let listView = makeListView(rows: rows)
                let hosting = NSHostingView(rootView: listView)
                hosting.frame = .zero

                guard let window = testWindow(for: hosting) else {
                    print("SKIP: no window service for hosted first-paint test")
                    return
                }
                hosting.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
                window.setContentSize(NSSize(width: 400, height: 300))
                window.layoutIfNeeded()
                drainMainQueue()
                window.layoutIfNeeded()

                guard let tableView = findTable(in: hosting) else {
                    TestRunner.fail("EntryListView must install EntryTableView")
                    return
                }
                let scrollerStyle = tableView.enclosingScrollView?.scrollerStyle ?? .overlay
                let expectedColWidth = 400 - EntryListScrollView.overlayScrollerInset(for: scrollerStyle)
                expectEqual(
                    Double(tableView.tableColumns[0].width),
                    Double(expectedColWidth),
                    accuracy: 1.0,
                    "table column must match real viewport width minus scroller gutter on first layout"
                )
                let rowRect = tableView.rect(ofRow: 0)
                expect(rowRect.height >= 40 && rowRect.width >= expectedColWidth - 1, "row 0 must have non-empty height and width on first layout")
                guard let rowView = tableView.rowView(atRow: 0, makeIfNecessary: false) as? ThemeSelectionTableRowView else {
                    TestRunner.fail("row 0 must install ThemeSelectionTableRowView")
                    return
                }
                expect(rowView.cardRect.width > 300 && rowView.cardRect.height > 30, "first-pass cardRect must be non-empty")

                let rep = try unwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds), "must render hosted list")
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                let scale = CGFloat(rep.pixelsWide) / hosting.bounds.width
                let marginColor = rep.colorAt(x: Int(4 * scale), y: Int(20 * scale))?.usingColorSpace(.sRGB)
                let plateColor = rep.colorAt(x: Int(160 * scale), y: Int(20 * scale))?.usingColorSpace(.sRGB)
                expect(marginColor != nil && plateColor != nil && marginColor != plateColor, "first-pass render must paint card plates over the canvas")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("MainWindowView installs card row views with inset plate rect at real width on first layout pass") {
        MainActor.assumeIsolated {
            do {
                let store = try ClipboardStore(inMemory: true)
                let history = ClipboardHistory(store: store)
                _ = try history.record([Fixtures.text("First card item")])
                let secondOutcome = try history.record([Fixtures.text("Second card item")])
                if case .inserted(let second) = secondOutcome {
                    _ = try history.setPinned(second.id, true)
                }

                let model = AppModel(history: history)
                model.bootstrap()

                let windowSize = NSSize(width: 900, height: 620)
                let hosting = NSHostingView(rootView: MainWindowView(model: model, onDismiss: {}))
                hosting.sizingOptions = [.minSize]

                guard let window = testWindow(for: hosting, size: windowSize) else {
                    print("SKIP: no window service for MainWindowView first-paint card test")
                    return
                }
                window.layoutIfNeeded()
                drainMainQueue()
                window.layoutIfNeeded()

                guard let tableView = findTable(in: hosting) else {
                    TestRunner.fail("MainWindowView must install EntryTableView")
                    return
                }
                expectEqual(tableView.numberOfRows, 2, "MainWindowView list must realize both entries")

                guard let scrollView = tableView.enclosingScrollView as? EntryListScrollView else {
                    TestRunner.fail("MainWindowView list must be enclosed in EntryListScrollView")
                    return
                }
                let columnWidth = tableView.tableColumns[0].width
                let expectedColumnWidth = scrollView.bounds.width
                    - EntryListScrollView.overlayScrollerInset(for: scrollView.scrollerStyle)
                expect(
                    expectedColumnWidth > 200,
                    "MainWindowView list must lay out at a real width, got \(expectedColumnWidth)"
                )
                expectEqual(
                    Double(columnWidth),
                    Double(expectedColumnWidth),
                    accuracy: 1.0,
                    "the first layout pass must size the list column clear of the scroller, got \(columnWidth) in \(scrollView.bounds.width)"
                )

                guard let rowView = tableView.rowView(atRow: 0, makeIfNecessary: false) as? ThemeSelectionTableRowView else {
                    TestRunner.fail("MainWindowView row 0 must install ThemeSelectionTableRowView")
                    return
                }
                expect(
                    rowView.bounds.width >= columnWidth - 1,
                    "MainWindowView row 0 width (\(rowView.bounds.width)) must match list column (\(columnWidth))"
                )

                let rendered = try render(rowView)
                let sampleY = rowView.bounds.midY
                var plateMinX: CGFloat?
                for x in stride(from: CGFloat(0), through: 30, by: 0.5) where !rendered.isClear(x: x, y: sampleY) {
                    plateMinX = x
                    break
                }
                expect(
                    plateMinX.map { abs($0 - 10) <= 1.5 } ?? false,
                    "the drawn card plate must start at the 10 pt canvas margin, measured \(String(describing: plateMinX))"
                )
                var plateMaxX: CGFloat?
                for x in stride(from: rowView.bounds.width, through: rowView.bounds.width - 30, by: -0.5)
                where !rendered.isClear(x: x, y: sampleY) {
                    plateMaxX = x
                    break
                }
                expect(
                    plateMaxX.map { abs($0 - (rowView.bounds.width - 10)) <= 1.5 } ?? false,
                    "the drawn card plate must end at the 10 pt trailing margin, measured \(String(describing: plateMaxX))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("the measured row height is the height the card's content asks for") {
        MainActor.assumeIsolated {
            var rows = [unpinnedRow(), pinnedRow()]
            rows.append(EntryRow(
                id: 9,
                number: 9,
                kind: .text,
                primaryText: String(
                    repeating: "A long entry that wraps across several lines in a narrow column. ",
                    count: 4
                ),
                richText: nil,
                fileNames: [],
                fileCount: 0,
                relativeTime: "now",
                pinned: false,
                hasNote: true,
                icon: nil
            ))
            let fixture = scrolledList(width: 300, rows: rows)

            for row in 0..<rows.count {
                guard let cell = fixture.tableView.view(atColumn: 0, row: row, makeIfNecessary: true)
                else {
                    TestRunner.fail("row \(row) has no cell view")
                    continue
                }
                expectEqual(
                    Double(cell.fittingSize.height),
                    Double(fixture.tableView.rect(ofRow: row).height),
                    accuracy: 1.5,
                    "row \(row): the row height must be the content height, so the plate never clips it"
                )
            }
        }
    }

    TestRunner.add("the card plate draws inside the row and the canvas margin stays empty") {
        MainActor.assumeIsolated {
            do {
                let image = try renderRowView(selected: false)
                let midY: CGFloat = 30
                let midX: CGFloat = 160

                expect(
                    image.isClear(x: 4, y: midY),
                    "the 10 pt margin left of the plate is canvas, not card"
                )
                expect(
                    image.isClear(x: midX, y: 1),
                    "the 2 pt strip above the plate is the gap between two cards"
                )
                expect(
                    !image.isClear(x: midX, y: midY),
                    "the plate has to paint its fill"
                )
                expect(
                    !image.isClear(x: 12, y: midY),
                    "the fill starts at the plate's leading edge"
                )
                // The plate is a rounded rectangle: the first point just inside
                // its top-left bounds is outside the curve.
                expect(
                    image.isClear(x: 11, y: 3),
                    "the space outside the rounded corner is canvas"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("a selected card draws the rounded fill and the accent ring for `.system` and a named palette") {
        MainActor.assumeIsolated {
            do {
                for palette in [ThemePaletteID.system, .indigoHour] {
                    let rowView = ThemeSelectionTableRowView(frame: NSRect(x: 0, y: 0, width: 320, height: 60))
                    rowView.appearance = NSAppearance(named: .aqua)
                    rowView.paletteID = palette
                    rowView.selectionHighlightStyle = .regular
                    rowView.isSelected = true
                    rowView.isEmphasized = true

                    let accent = DesignTokens.Colors.resolvedAccentNSColor(
                        for: palette,
                        appearance: NSAppearance(named: .aqua)!,
                        increaseContrast: false
                    ).usingColorSpace(.sRGB)!

                    // Assert the drawing inputs directly so colour-managed CI runners
                    // cannot mask a missing ring or shadow.
                    guard let ringInput = rowView.selectionRingColor.usingColorSpace(.sRGB),
                          let fillStart = rowView.selectionGradientColors.0.usingColorSpace(.sRGB),
                          let fillEnd = rowView.selectionGradientColors.1.usingColorSpace(.sRGB)
                    else {
                        TestRunner.fail("\(palette): could not resolve ring or fill drawing inputs in sRGB")
                        return
                    }
                    func distance(_ a: NSColor, _ b: NSColor) -> CGFloat {
                        let dr = a.redComponent - b.redComponent
                        let dg = a.greenComponent - b.greenComponent
                        let db = a.blueComponent - b.blueComponent
                        let da = a.alphaComponent - b.alphaComponent
                        return sqrt(dr * dr + dg * dg + db * db + da * da)
                    }
                    expect(
                        distance(ringInput, fillStart) > 0.15 && distance(ringInput, fillEnd) > 0.15,
                        "\(palette): the ring colour must differ materially from both selection fill stops"
                    )
                    let shadow = rowView.selectedShadow
                    guard let shadowColor = shadow.shadowColor?.usingColorSpace(.sRGB) else {
                        TestRunner.fail("\(palette): selectedShadow must have a valid shadowColor")
                        return
                    }
                    expect(shadowColor.alphaComponent > 0.1, "\(palette): selectedShadow must be visible")
                    expect(shadow.shadowBlurRadius > 0, "\(palette): selectedShadow must have a non-zero blur")
                    expect(abs(shadow.shadowOffset.height) > 0, "\(palette): selectedShadow must have a vertical offset")
                    expect(
                        abs(shadow.shadowOffset.height) + shadow.shadowBlurRadius <= EntryRowMetrics.cardMarginY,
                        "\(palette): selectedShadow extent must fit inside the 2 pt bottom margin"
                    )

                    let unselected = try renderRowView(paletteID: palette, selected: false)
                    let selected = try renderRowView(paletteID: palette, selected: true)
                    let midY: CGFloat = 30
                    let midPixel = Int((160 * selected.scale).rounded())
                    // 10.2 pt lands inside the [10.0, 11.0) ring band on both 1x and 2x renders.
                    let ringPixel = Int(floor(10.2 * selected.scale))
                    let interiorPixel = Int((14 * selected.scale).rounded())
                    let midRowPixel = Int((midY * selected.scale).rounded())

                    expect(
                        !selected.columnsEqual(to: unselected, x: midPixel),
                        "\(palette): the selected card has to paint its selection fill"
                    )
                    expect(
                        selected.isClear(x: 4, y: midY),
                        "\(palette): the selection must not bleed into the canvas margin"
                    )
                    expect(
                        !selected.columnsEqual(to: unselected, x: ringPixel),
                        "\(palette): the 1 pt accent ring sits inside the plate's leading edge"
                    )
                    guard let ringColor = selected.rep.colorAt(x: ringPixel, y: midRowPixel)?.usingColorSpace(.sRGB),
                          let interiorColor = selected.rep.colorAt(x: interiorPixel, y: midRowPixel)?.usingColorSpace(.sRGB)
                    else {
                        TestRunner.fail("\(palette): could not sample ring or interior pixel")
                        return
                    }
                    func distanceToAccent(_ c: NSColor) -> CGFloat {
                        let dr = c.redComponent - accent.redComponent
                        let dg = c.greenComponent - accent.greenComponent
                        let db = c.blueComponent - accent.blueComponent
                        return sqrt(dr * dr + dg * dg + db * db)
                    }
                    expect(
                        distanceToAccent(ringColor) < distanceToAccent(interiorColor) - 0.02,
                        "\(palette): the 1 pt ring at x=10.2 must be closer to the accent than the interior fill at x=14"
                    )
                    // The 1 pt top specular line just inside the top ring (y = 3) must remain brighter than the interior fill.
                    guard let topColor = selected.rep.colorAt(x: midPixel, y: Int(floor(3.2 * selected.scale)))?.usingColorSpace(.sRGB),
                          let bodyColor = selected.rep.colorAt(x: midPixel, y: midRowPixel)?.usingColorSpace(.sRGB)
                    else {
                        TestRunner.fail("\(palette): could not sample top specular or body pixel")
                        return
                    }
                    expect(
                        topColor.redComponent + topColor.greenComponent + topColor.blueComponent
                            > bodyColor.redComponent + bodyColor.greenComponent + bodyColor.blueComponent,
                        "\(palette): the selection fill must not paint over the top specular line"
                    )
                    // The clamped drop shadow sits in the 2 pt bottom margin below the plate (y = 58..<60).
                    let shadowPixelY = Int(floor(58.2 * selected.scale))
                    guard let shadowSample = selected.rep.colorAt(x: midPixel, y: shadowPixelY)?.usingColorSpace(.sRGB),
                          let unselectedMarginSample = unselected.rep.colorAt(x: midPixel, y: shadowPixelY)?.usingColorSpace(.sRGB)
                    else {
                        TestRunner.fail("\(palette): could not sample bottom margin shadow pixel")
                        return
                    }
                    expect(
                        unselectedMarginSample.alphaComponent <= 0.01 && shadowSample.alphaComponent > 0.005,
                        "\(palette): the clamped drop shadow must reach the bottom margin below the plate"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("each named palette draws its own gradient stops") {
        MainActor.assumeIsolated {
            do {
                let indigoSelected = try renderRowView(paletteID: .indigoHour, selected: true)
                let mossSelected = try renderRowView(paletteID: .mossLight, selected: true)
                let midY = Int((30 * indigoSelected.scale).rounded())
                let leftInteriorX = Int((24 * indigoSelected.scale).rounded())
                let rightInteriorX = Int((296 * indigoSelected.scale).rounded())

                guard let indigoLeft = indigoSelected.rep.colorAt(x: leftInteriorX, y: midY)?.usingColorSpace(.sRGB),
                      let indigoRight = indigoSelected.rep.colorAt(x: rightInteriorX, y: midY)?.usingColorSpace(.sRGB),
                      let mossRight = mossSelected.rep.colorAt(x: rightInteriorX, y: midY)?.usingColorSpace(.sRGB)
                else {
                    TestRunner.fail("could not sample selected card interior pixels")
                    return
                }
                // Indigo Hour's light grad-start (#403D6E) is cool purple-blue and grad-end (#DBA29E) is warm rose;
                // the 135-degree gradient must shift warmer (higher red relative to blue) toward the trailing edge.
                expect(
                    (indigoRight.redComponent - indigoRight.blueComponent)
                        > (indigoLeft.redComponent - indigoLeft.blueComponent) + 0.05,
                    "indigoHour selected fill must shift from cool grad-start (#403D6E) to warm grad-end (#DBA29E)"
                )
                // Moss Light's documented light grad-end (#5D765D) is dark green, so a row that ignored the
                // palette's own stops would paint the same trailing edge for both palettes.
                expect(
                    abs(indigoRight.redComponent - mossRight.redComponent) > 0.1,
                    "indigoHour's warm grad-end (#DBA29E) must not render like mossLight's dark grad-end (#5D765D)"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("selecting a row redraws its number in the primary label colour") {
        MainActor.assumeIsolated {
            do {
                let fixture = scrolledList(width: 320)
                let tableView = fixture.tableView
                guard let cell = tableView.view(atColumn: 0, row: 0, makeIfNecessary: true) else {
                    TestRunner.fail("the table has to realize the first row's cell")
                    return
                }
                let unselected = try renderView(cell)
                tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
                drainMainQueue()
                let selected = try renderView(cell)

                let unselectedInk = try unwrap(
                    darkestCornerInk(unselected, in: cell.bounds),
                    "the unselected number must draw its digits in the corner"
                )
                let selectedInk = try unwrap(
                    darkestCornerInk(selected, in: cell.bounds),
                    "the selected number must draw its digits in the corner"
                )
                expect(
                    selectedInk < unselectedInk - 0.3,
                    "a selected card's number must switch from tertiary to primary ink (got \(selectedInk) vs \(unselectedInk))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - The pin slot

    TestRunner.add("the pin slot is reserved on every row, pinned or not") {
        MainActor.assumeIsolated {
            expectEqual(EntryRowMetrics.pinSlotWidth, 16, "the pin's slot is 16 pt wide")
            expectEqual(
                EntryRowMetrics.trailingPadding,
                20,
                "the row's trailing padding is the canvas margin plus the plate's interior padding"
            )
            expectEqual(EntryRowMetrics.numberSlotWidth, 28, "the number keeps its monospaced slot")
            expectEqual(
                EntryRowMetrics.cornerBlockWidth,
                EntryRowMetrics.pinSlotWidth + DesignTokens.Spacing.xSmall + EntryRowMetrics.numberSlotWidth,
                "the top-right corner holds the pin, a gap, and the number"
            )

            let empty = NSHostingView(rootView: EntryRowPinSlot(pinned: false, language: .english, onToggle: {}))
            let pinned = NSHostingView(rootView: EntryRowPinSlot(pinned: true, language: .english, onToggle: {}))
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
            expectEqual(
                fixture.scrollView.scrollerInsets.right,
                0,
                "the legacy scroller must not keep an overlay scroller offset"
            )
        }
    }

    TestRunner.add("the vertical scroller stays flush with the list's trailing edge in overlay and legacy styles") {
        MainActor.assumeIsolated {
            // Keeps the vertical scroller flush with the trailing edge so no
            // blank strip sits beside the inspector hairline or window edge.
            let overlayWidth = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)
            let manyRows = (1...25).map { index in
                EntryRow(
                    id: Int64(index),
                    number: index,
                    kind: .text,
                    primaryText: "Clipboard entry \(index) for scrollbar gutter alignment",
                    richText: nil,
                    fileNames: [],
                    fileCount: 0,
                    relativeTime: "now",
                    pinned: index == 1,
                    hasNote: false,
                    icon: nil
                )
            }
            let fixture = scrolledList(width: 400, rows: manyRows)
            let scrollView = fixture.scrollView
            let tableView = fixture.tableView
            // Ensure enough document height so the vertical scroller is visible.
            tableView.frame = NSRect(x: 0, y: 0, width: tableView.frame.width, height: 1200)
            scrollView.scrollerStyle = .overlay
            scrollView.layoutSubtreeIfNeeded()
            scrollView.tile()

            func assertFlush(label: String, expectedContentRight: CGFloat, expectedScrollerRight: CGFloat) {
                guard let scroller = scrollView.verticalScroller else {
                    TestRunner.fail("\(label): scrollView must have a verticalScroller")
                    return
                }
                expectEqual(scroller.isHidden, false, "\(label): verticalScroller must be visible with overflowing rows")
                expectEqual(
                    Double(scrollView.contentInsets.right),
                    Double(expectedContentRight),
                    accuracy: 0.5,
                    "\(label): unexpected contentInsets.right"
                )
                expectEqual(
                    Double(scrollView.scrollerInsets.right),
                    Double(expectedScrollerRight),
                    accuracy: 0.5,
                    "\(label): unexpected scrollerInsets.right"
                )
                expectEqual(
                    Double(scrollView.bounds.maxX - scroller.frame.maxX),
                    0,
                    accuracy: 0.5,
                    "\(label): verticalScroller must end flush with scrollView trailing edge (scrollView maxX=\(scrollView.bounds.maxX), scroller maxX=\(scroller.frame.maxX))"
                )
                expect(
                    scroller.frame.minX >= tableView.frame.maxX - 0.5,
                    "\(label): verticalScroller minX (\(scroller.frame.minX)) must not overlap tableView maxX (\(tableView.frame.maxX))"
                )
            }

            assertFlush(label: "overlay 400", expectedContentRight: overlayWidth, expectedScrollerRight: -overlayWidth)

            for width in [CGFloat(520), CGFloat(260), CGFloat(400)] {
                scrollView.setFrameSize(NSSize(width: width, height: 300))
                scrollView.layoutSubtreeIfNeeded()
                scrollView.tile()
                assertFlush(label: "overlay \(Int(width))", expectedContentRight: overlayWidth, expectedScrollerRight: -overlayWidth)
            }

            scrollView.scrollerStyle = .legacy
            scrollView.layoutSubtreeIfNeeded()
            scrollView.tile()
            assertFlush(label: "legacy 400", expectedContentRight: 0, expectedScrollerRight: 0)

            scrollView.scrollerStyle = .overlay
            scrollView.layoutSubtreeIfNeeded()
            scrollView.tile()
            assertFlush(label: "overlay restored 400", expectedContentRight: overlayWidth, expectedScrollerRight: -overlayWidth)
        }
    }

    TestRunner.add("MainWindowView keeps the overflowing list scroller flush with its trailing edge and clear of cards") {
        MainActor.assumeIsolated {
            do {
                let store = try ClipboardStore(inMemory: true)
                let history = ClipboardHistory(store: store)
                for index in 1...25 {
                    _ = try history.record([Fixtures.text("Overflow item \(index) verifying scrollbar flush trailing edge")])
                }
                let model = AppModel(history: history)
                model.bootstrap()

                let hosting = NSHostingView(rootView: MainWindowView(model: model, onDismiss: {}))
                hosting.sizingOptions = [.minSize]
                guard let window = testWindow(for: hosting, size: NSSize(width: 960, height: 620)) else {
                    print("SKIP: no window service for MainWindowView scroller alignment test")
                    return
                }
                defer { window.close() }
                window.layoutIfNeeded()
                drainMainQueue()
                window.layoutIfNeeded()

                guard let tableView = findTable(in: hosting),
                      let scrollView = tableView.enclosingScrollView as? EntryListScrollView,
                      let scroller = scrollView.verticalScroller else {
                    TestRunner.fail("MainWindowView must install EntryListScrollView, EntryTableView, and verticalScroller")
                    return
                }
                scrollView.scrollerStyle = .overlay
                scrollView.layoutSubtreeIfNeeded()
                scrollView.tile()
                expectEqual(scroller.isHidden, false, "25 rows in a 620 pt window must show the vertical scroller")
                expectEqual(
                    Double(scrollView.bounds.maxX - scroller.frame.maxX),
                    0,
                    accuracy: 0.5,
                    "overlay scroller must sit flush against the list trailing edge (gap \(scrollView.bounds.maxX - scroller.frame.maxX))"
                )
                expect(
                    scroller.frame.minX >= tableView.frame.maxX - 0.5,
                    "overlay scroller (\(scroller.frame.minX)) must not overlap tableView (\(tableView.frame.maxX))"
                )
                guard let rowView = tableView.rowView(atRow: 0, makeIfNecessary: false) as? ThemeSelectionTableRowView else {
                    TestRunner.fail("MainWindowView must realize row 0 as ThemeSelectionTableRowView")
                    return
                }
                let cardMaxXInScrollView = rowView.convert(rowView.cardRect, to: scrollView).maxX
                expect(
                    scroller.frame.minX >= cardMaxXInScrollView + EntryRowMetrics.cardMarginX - 0.5,
                    "overlay scroller (\(scroller.frame.minX)) must stay clear of cardRect maxX (\(cardMaxXInScrollView))"
                )

                // Also verify after collapsing the inspector.
                NotificationCenter.default.post(name: .copyQmacToggleInspector, object: nil)
                drainMainQueue()
                window.layoutIfNeeded()
                scrollView.layoutSubtreeIfNeeded()
                scrollView.tile()
                expectEqual(
                    Double(scrollView.bounds.maxX - scroller.frame.maxX),
                    0,
                    accuracy: 0.5,
                    "with inspector collapsed, overlay scroller must sit flush against the window trailing edge"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - The pin's measured position

    TestRunner.add("the pin sits in the card's top-right corner, left of the number and clear of the scroller") {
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

                // The pin occupies the slot left of the number. Everything left
                // of that slot is identical between the two renders, and so is
                // the number to its right: the pin is what absorbs the toggle.
                let numberSlotEnd = columnWidth - EntryRowMetrics.trailingPadding
                let pinSlotEnd = numberSlotEnd - EntryRowMetrics.numberSlotWidth - DesignTokens.Spacing.xSmall
                let pinSlotStart = pinSlotEnd - EntryRowMetrics.pinSlotWidth
                let pinSlotStartPixel = Int((pinSlotStart * pinned.scale).rounded(.down))
                let pinSlotEndPixel = Int((pinSlotEnd * pinned.scale).rounded(.up))
                for x in 0..<max(0, pinSlotStartPixel) {
                    expect(
                        columnsEqual(unpinned, pinned, x: x),
                        "the metadata and number at x=\(x) must not change when the row becomes pinned"
                    )
                }
                for x in min(pinSlotEndPixel, pinned.pixelsWide)..<pinned.pixelsWide {
                    expect(
                        columnsEqual(unpinned, pinned, x: x),
                        "the number at x=\(x) must not change when the row becomes pinned"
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
                    inkClearance >= EntryRowMetrics.trailingPadding + EntryRowMetrics.numberSlotWidth + DesignTokens.Spacing.xSmall,
                    "the pin's ink ends \(inkClearance) pt from the column's trailing edge, inside its slot"
                )
                expect(
                    inkClearance <= EntryRowMetrics.trailingPadding + EntryRowMetrics.numberSlotWidth + DesignTokens.Spacing.xSmall + 3,
                    "the pin must use the slot's trailing edge, not float in the middle of the corner"
                )

                // The design's clearance: the row's canvas margin and plate
                // padding, the number slot and the gap before it, and the
                // scroller gutter the list reserves.
                expectEqual(
                    EntryRowMetrics.pinClearance(scrollerStyle: .overlay),
                    EntryRowMetrics.trailingPadding
                        + EntryRowMetrics.numberSlotWidth
                        + DesignTokens.Spacing.xSmall
                        + gutter,
                    "the pin's trailing edge is its slot plus the scroller gutter"
                )
                expectEqual(
                    Double(EntryRowMetrics.pinClearance(scrollerStyle: .overlay)),
                    69,
                    accuracy: 0.001,
                    "the pin sits 69 pt from the viewport's trailing edge"
                )
                expect(
                    Double(inkClearance + gutter) >= 69,
                    "the drawn pin is at least 69 pt from the viewport's trailing edge"
                )
                expect(
                    Double(inkClearance + gutter) <= 72,
                    "the drawn pin must stay inside the corner block"
                )
                expectEqual(
                    EntryRowMetrics.pinClearance(scrollerStyle: .legacy),
                    EntryRowMetrics.trailingPadding + EntryRowMetrics.numberSlotWidth + DesignTokens.Spacing.xSmall,
                    "the legacy style must not add the gutter twice"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("the hover tint follows the pointer and resets when the row is recycled") {
        MainActor.assumeIsolated {
            do {
                let rowView = ThemeSelectionTableRowView(frame: NSRect(x: 0, y: 0, width: 320, height: 60))
                rowView.appearance = NSAppearance(named: .aqua)
                rowView.selectionHighlightStyle = .regular
                rowView.updateTrackingAreas()
                expectEqual(
                    rowView.trackingAreas.map(\.rect),
                    [rowView.cardRect],
                    "the hover tracking area must cover only cardRect, not the whole row"
                )
                let initialArea = rowView.trackingAreas.first
                rowView.updateTrackingAreas()
                expect(
                    rowView.trackingAreas.first === initialArea,
                    "updateTrackingAreas must keep the existing area when cardRect is unchanged"
                )
                let resting = try render(rowView)
                guard let enter = NSEvent.enterExitEvent(
                    with: .mouseEntered,
                    location: .zero,
                    modifierFlags: [],
                    timestamp: 0,
                    windowNumber: 0,
                    context: nil,
                    eventNumber: 0,
                    trackingNumber: 0,
                    userData: nil
                ) else {
                    TestRunner.fail("could not synthesize a mouse-entered event")
                    return
                }

                rowView.mouseEntered(with: enter)
                let hovered = try render(rowView)
                let mid = Int((160 * hovered.scale).rounded())
                expect(
                    !hovered.columnsEqual(to: resting, x: mid),
                    "the card has to show the pointer hovering it"
                )

                rowView.prepareForReuse()
                let recycled = try render(rowView)
                expect(
                    recycled.columnsEqual(to: resting, x: mid),
                    "a row view AppKit hands to another row must not keep the hover"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - The list's background

    TestRunner.add("the list paints no stripes, no grid, and no background of its own") {
        MainActor.assumeIsolated {
            let (scrollView, tableView, _) = scrolledList(width: 300)
            expect(
                !tableView.usesAlternatingRowBackgroundColors,
                "the card list must not draw zebra stripes behind the cards"
            )
            expectEqual(tableView.backgroundColor, .clear, "table background is clear")
            expectEqual(tableView.gridStyleMask, [], "the list has no grid lines")
            expectEqual(tableView.intercellSpacing, .zero)
            expect(tableView.numberOfRows > 0, "fixture has rows")
            expectEqual(scrollView.drawsBackground, false, "the scroll view is transparent too")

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
            let betweenRows = Int(tableView.rect(ofRow: 0).maxY)
            expectEqual(
                rep.colorAt(x: 50, y: betweenRows)?.alphaComponent ?? -1,
                0,
                "the space between two rows must stay transparent so the canvas shows through"
            )
        }
    }

    TestRunner.add("the canvas behind the cards is a translucent tint that follows the palette") {
        MainActor.assumeIsolated {
            do {
                let fixture = scrolledList(width: 400)
                let tableView = fixture.tableView
                let gap = fixture.scrollView.convert(
                    NSPoint(x: tableView.bounds.midX, y: tableView.rect(ofRow: 0).maxY - 1),
                    from: tableView
                )
                let margin = fixture.scrollView.convert(
                    NSPoint(x: 4, y: tableView.rect(ofRow: 0).midY),
                    from: tableView
                )
                let system = try canvasColor(fixture.scrollView, paletteID: .system, at: gap)
                let indigo = try canvasColor(fixture.scrollView, paletteID: .indigoHour, at: gap)

                expect(
                    system.alphaComponent > 0.01 && system.alphaComponent < 0.7,
                    "the canvas is a translucent tint, not an opaque fill (alpha \(system.alphaComponent))"
                )
                let marginSystem = try canvasColor(fixture.scrollView, paletteID: .system, at: margin)
                expect(
                    marginSystem.alphaComponent > 0.01 && marginSystem.alphaComponent < 0.7,
                    "the tint reaches the margin beside the cards (alpha \(marginSystem.alphaComponent))"
                )
                expect(
                    abs(system.redComponent - indigo.redComponent) > 0.005
                        || abs(system.blueComponent - indigo.blueComponent) > 0.005,
                    "the canvas has to follow the palette's accent"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Card-only hit testing

    TestRunner.add("a click selects a row only on its card, never in the canvas around it") {
        MainActor.assumeIsolated {
            var changes: [ListSelectionChange] = []
            let fixture = scrolledList(width: 400, onSelectionChange: { changes.append($0) })
            let tableView = fixture.tableView
            let coordinator = fixture.coordinator
            let columnWidth = tableView.tableColumns[0].width
            let first = tableView.rect(ofRow: 0)
            let second = tableView.rect(ofRow: 1)

            expectEqual(
                tableView.cardRow(at: NSPoint(x: first.midX, y: first.midY)),
                0,
                "the middle of the card is the row"
            )
            expectEqual(
                tableView.cardRow(at: NSPoint(x: first.minX + EntryRowMetrics.cardMarginX + 2, y: first.midY)),
                0,
                "the plate's own left edge is inside the card"
            )
            expectNil(
                tableView.cardRow(at: NSPoint(x: 4, y: first.midY)),
                "the margin left of the card is canvas"
            )
            expectNil(
                tableView.cardRow(at: NSPoint(x: columnWidth - 4, y: first.midY)),
                "the margin right of the card is canvas"
            )
            expectNil(
                tableView.cardRow(at: NSPoint(x: first.midX, y: first.maxY - 1)),
                "the gap at the card's bottom edge is canvas"
            )
            expectNil(
                tableView.cardRow(at: NSPoint(x: second.midX, y: second.minY + 1)),
                "the gap at the row's top edge is canvas"
            )
            expectNil(
                tableView.cardRow(at: NSPoint(x: 11, y: first.minY + 3)),
                "the space outside a rounded corner is canvas"
            )

            guard let window = testWindow(for: fixture.scrollView) else {
                print("SKIP: no window service for the card click test")
                return
            }
            window.makeFirstResponder(tableView)

            // A click in the margin clears the selection and never selects the
            // row the pointer happens to be beside.
            tableView.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
            expectEqual(tableView.selectedRowIndexes, IndexSet(integer: 1))
            changes.removeAll()
            expectEqual(tableView.rowClickPassthroughs, 0, "the fixture has not been clicked yet")
            click(tableView, at: NSPoint(x: 4, y: first.midY), in: window)
            coordinator.tableViewSelectionDidChange(
                Notification(name: NSTableView.selectionDidChangeNotification, object: tableView)
            )
            drainMainQueue()
            expect(
                tableView.selectedRowIndexes.isEmpty,
                "a click on the canvas must clear the selection"
            )
            expectEqual(
                tableView.rowClickPassthroughs,
                0,
                "a canvas click must never reach the table's own row handling"
            )
            guard let reported = changes.last else {
                TestRunner.fail("the canvas click has to report its selection")
                return
            }
            expectNil(reported.clickedID, "a canvas click has no clicked row")
            expectEqual(reported.ids, Set<Int64>(), "a canvas click selects nothing")

            // The same point in the gap between two cards.
            tableView.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
            click(tableView, at: NSPoint(x: second.midX, y: second.minY + 1), in: window)
            coordinator.tableViewSelectionDidChange(
                Notification(name: NSTableView.selectionDidChangeNotification, object: tableView)
            )
            drainMainQueue()
            expect(
                tableView.selectedRowIndexes.isEmpty,
                "a click in the gap between two cards must clear the selection"
            )

            // A click on the card is handed to AppKit's own row handling, which
            // is what selects it; the canvas click never gets there.
            click(tableView, at: NSPoint(x: first.midX, y: first.midY), in: window)
            drainMainQueue()
            expectEqual(
                tableView.rowClickPassthroughs,
                1,
                "a click on the card takes the table's row-click path"
            )
        }
    }

    TestRunner.add("a right click in the canvas opens the empty-area menu without changing the selection") {
        MainActor.assumeIsolated {
            var changes: [ListSelectionChange] = []
            let fixture = scrolledList(width: 400, onSelectionChange: { changes.append($0) })
            let tableView = fixture.tableView
            guard let window = testWindow(for: fixture.scrollView) else {
                print("SKIP: no window service for the canvas context menu test")
                return
            }
            tableView.selectRowIndexes(IndexSet([0, 1]), byExtendingSelection: false)
            let selection = tableView.selectedRowIndexes
            changes.removeAll()

            let first = tableView.rect(ofRow: 0)
            let second = tableView.rect(ofRow: 1)
            let points = [
                NSPoint(x: 4, y: first.midY),
                NSPoint(x: second.midX, y: second.minY + 1)
            ]
            for point in points {
                guard let event = mouseEvent(.rightMouseDown, at: point, in: tableView, window: window) else {
                    TestRunner.fail("could not synthesize a right click in the canvas")
                    return
                }
                let menu = tableView.menu(for: event)
                expectNotNil(menu, "a right click on the canvas offers the empty-area menu")
                expectEqual(
                    menu?.items.first?.title,
                    Localization.string(.menuItemNewItem, language: .english),
                    "the canvas menu is the empty-area menu"
                )
                expectEqual(
                    tableView.selectedRowIndexes,
                    selection,
                    "a right click on the canvas must keep the selection the menu acts on"
                )
            }
            expect(changes.isEmpty, "a right click on the canvas reports no selection change at all")
        }
    }

    TestRunner.add("a click in the scroller gutter clears the selection and focuses the list") {
        MainActor.assumeIsolated {
            var changes: [ListSelectionChange] = []
            let fixture = scrolledList(width: 400, onSelectionChange: { changes.append($0) })
            let scrollView = fixture.scrollView
            let tableView = fixture.tableView
            let coordinator = fixture.coordinator
            scrollView.scrollerStyle = .overlay
            scrollView.updateScrollerGutter()
            scrollView.verticalScroller?.isHidden = true

            guard let window = testWindow(for: scrollView) else {
                print("SKIP: no window service for the scroller gutter click test")
                return
            }
            window.makeFirstResponder(nil)
            tableView.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
            changes.removeAll()

            let gutterPoint = NSPoint(x: scrollView.bounds.maxX - 4, y: scrollView.bounds.midY)
            let tablePoint = tableView.convert(gutterPoint, from: scrollView)
            expect(!tableView.bounds.contains(tablePoint), "the gutter point lies outside the table view")

            let windowPoint = scrollView.convert(gutterPoint, to: nil)
            guard let down = NSEvent.mouseEvent(
                with: .leftMouseDown,
                location: windowPoint,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 1
            ) else {
                TestRunner.fail("could not synthesize gutter mouse-down")
                return
            }
            scrollView.mouseDown(with: down)
            coordinator.tableViewSelectionDidChange(
                Notification(name: NSTableView.selectionDidChangeNotification, object: tableView)
            )
            drainMainQueue()

            expect(
                tableView.selectedRowIndexes.isEmpty,
                "a click in the scroller gutter must clear the selection"
            )
            expect(
                window.firstResponder === tableView,
                "a click in the scroller gutter must focus the list"
            )
            expectEqual(
                tableView.rowClickPassthroughs,
                0,
                "a gutter click must not select a row"
            )
        }
    }

    // MARK: - The pin button

    TestRunner.add("the pin's click region belongs to the cell's hosted content, not the row") {
        MainActor.assumeIsolated {
            guard let fixture = pinFixture() else { return }
            let tableView = fixture.tableView
            let pin = fixture.pin
            expectEqual(
                tableView.cardRow(at: pin),
                0,
                "the pin is drawn on the card, so a click there is a click on the row's card"
            )
            // `isDescendant(of:)` is true for the receiver itself, so the hit
            // has to be compared against the cell as well: the cell view would
            // forward the mouse-down through the row view to the table, which
            // is the row-select and row-activate path the pin must not take.
            guard let hit = tableView.hitTest(tableView.convert(pin, to: tableView.superview))
            else {
                TestRunner.fail("the pin has to be received by a view inside the cell, not by the table")
                return
            }
            let cell = fixture.cell
            expect(hit !== tableView, "the table's own click tracking must not receive a pin click")
            expect(hit !== cell, "the cell forwards a mouse-down to the table, so the pin has to sit below it")
            expect(hit !== cell.superview, "the row view forwards a mouse-down to the table too")
            expect(
                hit.isDescendant(of: cell),
                "the pin's click region belongs to the cell's hosted content, which is where the pin's Button consumes it"
            )
        }
    }

    TestRunner.add("clicking the pin toggles it without selecting or activating the row") {
        MainActor.assumeIsolated {
            var toggled: [Int64] = []
            var activated: [Int64] = []
            var changes: [ListSelectionChange] = []
            guard let fixture = pinFixture(
                singleClickActivates: true,
                actions: EntryRowActions(togglePin: { toggled.append($0) }),
                onSelectionChange: { changes.append($0) },
                onActivate: { activated.append($0) }
            ) else { return }
            guard let window = keyableWindow(for: fixture.scrollView) else {
                print("SKIP: no window service for the pin click test")
                return
            }
            defer {
                window.orderOut(nil)
                window.contentView = nil
            }

            let tableView = fixture.tableView
            expectEqual(tableView.rowClickPassthroughs, 0, "the fixture has not been clicked yet")
            guard let down = mouseEvent(.leftMouseDown, at: fixture.pin, in: tableView, window: window),
                  let up = mouseEvent(.leftMouseUp, at: fixture.pin, in: tableView, window: window)
            else {
                TestRunner.fail("could not synthesize a click on the pin")
                return
            }
            window.sendEvent(down)
            window.sendEvent(up)
            drainMainQueue()

            expectEqual(toggled, [pinnedRow().id], "the pin's Button has to toggle the row's pin, exactly once")
            expect(activated.isEmpty, "a click on the pin must not paste the row")
            expect(tableView.selectedRowIndexes.isEmpty, "a click on the pin must not select the row")
            expectEqual(
                tableView.rowClickPassthroughs,
                0,
                "the pin's Button consumes the mouse-down, so the table never starts its click sequence"
            )
            expect(changes.isEmpty, "a pin click reports no selection change at all")

            // The notification AppKit posts when the table's selection changes
            // must not report the pin's row either: the pin click never reached
            // the table, so the row it derives from the click is empty.
            fixture.coordinator.tableViewSelectionDidChange(
                Notification(name: NSTableView.selectionDidChangeNotification, object: tableView)
            )
            drainMainQueue()
            expectNotNil(changes.last, "the table still reports the selection after a pin click")
            expect(changes.last?.ids.isEmpty == true, "a pin click selects nothing")
            expectNil(changes.last?.clickedID, "a pin click has no clicked row")

            // The half that proves the pin's click was consumed rather than the
            // whole card being inert: the same fixture still activates when the
            // click lands on the card's text.
            let rowRect = tableView.rect(ofRow: 0)
            click(tableView, at: NSPoint(x: rowRect.midX, y: rowRect.midY), in: window)
            drainMainQueue()
            expectEqual(activated, [pinnedRow().id], "a click elsewhere on the card still activates the row")
            expectEqual(
                tableView.rowClickPassthroughs,
                1,
                "a click on the card takes the table's own row-click path"
            )
        }
    }

    TestRunner.add("the pin's click region meets the minimum control target around its glyph") {
        MainActor.assumeIsolated {
            var toggled: [Int64] = []
            var activated: [Int64] = []
            guard let fixture = pinFixture(
                singleClickActivates: true,
                actions: EntryRowActions(togglePin: { toggled.append($0) }),
                onActivate: { activated.append($0) }
            ) else { return }
            guard let window = keyableWindow(for: fixture.scrollView) else {
                print("SKIP: no window service for the pin hit region test")
                return
            }
            defer {
                window.orderOut(nil)
                window.contentView = nil
            }

            let tableView = fixture.tableView
            let pin = fixture.pin
            let halfTarget = DesignTokens.ControlMetrics.compactHitTarget / 2

            // The gap between the pin and the number is inside the target, so
            // a click that misses the 11 pt glyph still toggles the pin.
            let gap = NSPoint(
                x: pin.x + EntryRowMetrics.pinSlotWidth / 2 + DesignTokens.Spacing.xSmall / 2,
                y: pin.y
            )
            guard let down = mouseEvent(.leftMouseDown, at: gap, in: tableView, window: window),
                  let up = mouseEvent(.leftMouseUp, at: gap, in: tableView, window: window)
            else {
                TestRunner.fail("could not synthesize a click in the gap beside the pin")
                return
            }
            window.sendEvent(down)
            window.sendEvent(up)
            drainMainQueue()

            expectEqual(toggled, [pinnedRow().id], "a click in the gap beside the glyph must toggle the pin")
            expect(activated.isEmpty, "a click in the gap beside the glyph must not paste the row")
            expect(
                tableView.selectedRowIndexes.isEmpty,
                "a click in the gap beside the glyph must not select the row"
            )

            // The click region ends at the compact control target: 2 pt past it
            // is a card click again, which activates the row instead.
            let outside = NSPoint(x: pin.x, y: pin.y + halfTarget + 2)
            click(tableView, at: outside, in: window)
            drainMainQueue()
            expectEqual(toggled, [pinnedRow().id], "a click below the 24 pt region must not toggle the pin")
            expectEqual(
                activated,
                [pinnedRow().id],
                "a click below the 24 pt region is a card click that activates the row"
            )

            // The number's leading edge bounds the region on the other axis:
            // a click one point into the number slot must not reach the pin.
            let numberEdge = NSPoint(x: pin.x + halfTarget + 1, y: pin.y)
            click(tableView, at: numberEdge, in: window)
            drainMainQueue()
            expectEqual(toggled, [pinnedRow().id], "a click on the number's leading edge must not toggle the pin")
        }
    }

    // MARK: - Dragging a card

    TestRunner.add("the drag image carries the card plate, not just the cell's content") {
        MainActor.assumeIsolated {
            let fixture = scrolledList(width: 400)
            let tableView = fixture.tableView
            guard let cell = tableView.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NSTableCellView,
                  let rowView = cell.superview as? ThemeSelectionTableRowView
            else {
                TestRunner.fail("the table has to realize a cell inside its card row view")
                return
            }

            let components = cell.draggingImageComponents
            expectEqual(components.count, 1, "the drag image is one card plate")
            guard let component = components.first else { return }
            let cardInCell = cell.convert(rowView.cardRect, from: rowView)
            expectEqual(
                Double(component.frame.origin.x),
                Double(cardInCell.origin.x),
                accuracy: 0.5,
                "the drag image starts at the plate's leading edge"
            )
            expectEqual(
                Double(component.frame.origin.y),
                Double(cardInCell.origin.y),
                accuracy: 0.5,
                "the drag image starts at the plate's top edge"
            )
            expectEqual(
                Double(component.frame.width),
                Double(cardInCell.width),
                accuracy: 0.5,
                "the drag image covers the card plate inside the cell"
            )
            expectEqual(
                Double(component.frame.height),
                Double(cardInCell.height),
                accuracy: 0.5,
                "the drag image covers the card plate inside the cell"
            )
            expectEqual(
                component.frame.width,
                rowView.bounds.width - 2 * EntryRowMetrics.cardMarginX,
                accuracy: 0.5,
                "the plate is inset by the canvas margin on both sides"
            )
            expectEqual(
                component.frame.height,
                rowView.bounds.height - 2 * EntryRowMetrics.cardMarginY,
                accuracy: 0.5,
                "the plate is inset by the gap above and below"
            )
            guard let image = component.contents as? NSImage else {
                TestRunner.fail("the drag image component has to carry a rendered plate")
                return
            }
            expectEqual(image.size.width, component.frame.width, accuracy: 0.5)
            expectEqual(image.size.height, component.frame.height, accuracy: 0.5)
            expect(image.tiffRepresentation != nil, "the plate image has to be renderable")

            // The geometry above is satisfied by any image of the plate's size.
            // What the override exists for is the pixels: a plate the cell's
            // content sits on, and the content itself inside it.
            guard let pixels = image.representations.compactMap({ $0 as? NSBitmapImageRep }).first else {
                TestRunner.fail("the drag image has to carry the plate as a bitmap")
                return
            }
            let scale = CGFloat(pixels.pixelsWide) / cardInCell.width
            func pixel(atRow point: NSPoint) -> NSColor? {
                let x = Int(((point.x - rowView.cardRect.minX) * scale).rounded())
                let y = Int(((point.y - rowView.cardRect.minY) * scale).rounded())
                guard x >= 0, x < pixels.pixelsWide, y >= 0, y < pixels.pixelsHigh else { return nil }
                return pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
            }

            // The plate's bottom edge below the row's content, which is empty in
            // a cell-only image and is the plate's fill (translucent window
            // surface in light, label wash in dark) in the card image.
            let platePoint = NSPoint(x: rowView.cardRect.midX, y: rowView.cardRect.maxY - 3)
            guard let plate = pixel(atRow: platePoint) else {
                TestRunner.fail("the drag image has to cover the plate's bottom edge")
                return
            }
            expect(plate.alphaComponent > 0.03, "the drag image carries the plate's own fill, not just the cell content")

            let contentRect = NSRect(
                x: EntryRowMetrics.cardPadding,
                y: EntryRowMetrics.cardVerticalPadding,
                width: cardInCell.width - 2 * EntryRowMetrics.cardPadding,
                height: cardInCell.height - 2 * EntryRowMetrics.cardVerticalPadding
            )
            let minX = max(Int((contentRect.minX * scale).rounded(.up)), 0)
            let maxX = min(Int((contentRect.maxX * scale).rounded(.down)), pixels.pixelsWide)
            let minY = max(Int((contentRect.minY * scale).rounded(.up)), 0)
            let maxY = min(Int((contentRect.maxY * scale).rounded(.down)), pixels.pixelsHigh)
            var inkColumns = 0
            for x in minX..<max(minX, maxX) {
                var carriesInk = false
                for y in minY..<max(minY, maxY) {
                    guard let color = pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    guard color.alphaComponent > 0.5 else { continue }
                    let differs = abs(color.alphaComponent - plate.alphaComponent) > 0.25
                        || abs(color.redComponent - plate.redComponent) > 0.25
                        || abs(color.greenComponent - plate.greenComponent) > 0.25
                        || abs(color.blueComponent - plate.blueComponent) > 0.25
                    if differs {
                        carriesInk = true
                        break
                    }
                }
                if carriesInk { inkColumns += 1 }
            }
            expect(inkColumns > 0, "the drag image carries the row's text and icon on top of the plate")
        }
    }

    // MARK: - Fixtures

    /// The list's table view inside a laid-out view tree.
    @MainActor
    func findTable(in view: NSView) -> EntryTableView? {
        if let table = view as? EntryTableView { return table }
        for subview in view.subviews {
            if let table = findTable(in: subview) { return table }
        }
        return nil
    }

    @MainActor
    func makeListView(
        rows: [EntryRow],
        singleClickActivates: Bool = false,
        maxTextLines: Int = EntryRowMetrics.expandedMaxTextLines,
        actions: EntryRowActions = .none,
        onSelectionChange: @escaping (ListSelectionChange) -> Void = { _ in },
        onActivate: @escaping (Int64) -> Void = { _ in }
    ) -> EntryListView {
        EntryListView(
            rows: rows,
            rowsRevision: 0,
            selection: SelectionState(),
            font: nil,
            singleClickActivates: singleClickActivates,
            language: .english,
            maxTextLines: maxTextLines,
            paletteID: .system,
            actions: actions,
            contextActions: .none,
            onSelectionChange: onSelectionChange,
            onActivate: onActivate,
            onCopy: { _ in },
            onFocusChange: { _ in },
            onRowBecameVisible: { _ in },
            banner: nil,
            onBannerAction: {},
            onBannerDismiss: {}
        )
    }

    /// The shipped list over one pinned row, laid out at the column width the
    /// app draws, with the pin's click point in the table's coordinates.
    @MainActor
    func pinFixture(
        singleClickActivates: Bool = false,
        actions: EntryRowActions = .none,
        onSelectionChange: @escaping (ListSelectionChange) -> Void = { _ in },
        onActivate: @escaping (Int64) -> Void = { _ in }
    ) -> (
        scrollView: EntryListScrollView,
        tableView: EntryTableView,
        coordinator: EntryListView.Coordinator,
        cell: NSView,
        pin: NSPoint
    )? {
        let fixture = scrolledList(
            width: 400,
            rows: [pinnedRow()],
            singleClickActivates: singleClickActivates,
            actions: actions,
            onSelectionChange: onSelectionChange,
            onActivate: onActivate
        )
        guard let cell = fixture.tableView.view(atColumn: 0, row: 0, makeIfNecessary: true) else {
            TestRunner.fail("the table has to realize the row's cell")
            return nil
        }
        let columnWidth = fixture.tableView.tableColumns[0].width
        let rowRect = fixture.tableView.rect(ofRow: 0)
        let pin = NSPoint(
            x: columnWidth - EntryRowMetrics.trailingPadding
                - EntryRowMetrics.numberSlotWidth
                - DesignTokens.Spacing.xSmall
                - EntryRowMetrics.pinSlotWidth / 2,
            y: rowRect.minY + EntryRowMetrics.cardVerticalPadding + EntryRowMetrics.pinSlotWidth / 2
        )
        return (fixture.scrollView, fixture.tableView, fixture.coordinator, cell, pin)
    }

    /// A laid-out instance of the shipped list: the real scroll view with the
    /// real table inside it, so the gutter and the column width are the ones the
    /// app draws with rather than numbers restated by the test.
    @MainActor
    func scrolledList(
        width: CGFloat,
        rows: [EntryRow]? = nil,
        singleClickActivates: Bool = false,
        actions: EntryRowActions = .none,
        onSelectionChange: @escaping (ListSelectionChange) -> Void = { _ in },
        onActivate: @escaping (Int64) -> Void = { _ in }
    ) -> (scrollView: EntryListScrollView, tableView: EntryTableView, coordinator: EntryListView.Coordinator) {
        let listView = makeListView(
            rows: rows ?? [unpinnedRow(), pinnedRow()],
            singleClickActivates: singleClickActivates,
            actions: actions,
            onSelectionChange: onSelectionChange,
            onActivate: onActivate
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
        return (scrollView, tableView, coordinator)
    }

    /// A window for the gestures that need one. Layout suites need a window
    /// service; without it the caller prints a SKIP instead of failing.
    @MainActor
    func drainMainQueue() {
        let deadline = Date().addingTimeInterval(0.05)
        while Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.005))
        }
    }

    @MainActor
    func testWindow(
        for view: NSView,
        size: NSSize = NSSize(width: 420, height: 320)
    ) -> NSWindow? {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: size.width, height: size.height),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.layoutIfNeeded()
        guard window.contentView === view else { return nil }
        return window
    }

    /// A window that reports itself key while the app is not active, so a click
    /// synthesized with `window.sendEvent` reaches the hosted SwiftUI control.
    /// AppKit only dispatches a synthesized click to an ordered-in window, so
    /// this one is transparent and click-through for the click's lifetime
    /// rather than shown.
    @MainActor
    func keyableWindow(for view: NSView) -> NSWindow? {
        _ = NSApplication.shared
        let window = KeyableTestWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 320),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.layoutIfNeeded()
        guard window.contentView === view else { return nil }
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderFrontRegardless()
        window.makeKey()
        return window
    }

    @MainActor
    func click(_ tableView: EntryTableView, at point: NSPoint, in window: NSWindow) {
        guard let down = mouseEvent(.leftMouseDown, at: point, in: tableView, window: window),
              let up = mouseEvent(.leftMouseUp, at: point, in: tableView, window: window)
        else { return }
        // The table's own mouse-down runs a tracking loop that waits for the
        // mouse-up, so the up event has to be waiting in the queue already.
        NSApp.postEvent(up, atStart: false)
        tableView.mouseDown(with: down)
    }

    @MainActor
    func mouseEvent(
        _ type: NSEvent.EventType,
        at point: NSPoint,
        in tableView: EntryTableView,
        window: NSWindow
    ) -> NSEvent? {
        let windowPoint = tableView.convert(point, to: nil)
        return NSEvent.mouseEvent(
            with: type,
            location: windowPoint,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )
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

        /// Whether the pixel at a point, in the view's own coordinates, is
        /// transparent - which is what the canvas around a card is.
        func isClear(x: CGFloat, y: CGFloat) -> Bool {
            let pixelX = min(pixelsWide - 1, max(0, Int((x * scale).rounded())))
            let pixelY = min(pixelsHigh - 1, max(0, Int((y * scale).rounded())))
            guard let color = rep.colorAt(x: pixelX, y: pixelY) else { return true }
            return color.alphaComponent <= 0.03
        }

        func columnsEqual(to other: RowImage, x: Int) -> Bool {
            guard pixelsHigh == other.pixelsHigh else { return false }
            for y in 0..<pixelsHigh {
                guard let left = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      let right = other.rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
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
    }

    /// Renders a realized view into a bitmap at its own size.
    @MainActor
    func renderView(_ view: NSView) throws -> RowImage {
        view.layoutSubtreeIfNeeded()
        let rep = try unwrap(
            view.bitmapImageRepForCachingDisplay(in: view.bounds),
            "the view must render"
        )
        view.cacheDisplay(in: view.bounds, to: rep)
        let scale = view.bounds.width > 0 ? CGFloat(rep.pixelsWide) / view.bounds.width : 1
        return RowImage(rep: rep, scale: scale)
    }

    /// The darkest composite-over-white ink drawn in the card's corner block,
    /// in the view's own coordinates. The number is the only ink there.
    func darkestCornerInk(_ image: RowImage, in bounds: NSRect) -> CGFloat? {
        let scale = image.scale
        let cornerStart = bounds.width - EntryRowMetrics.trailingPadding - EntryRowMetrics.cornerBlockWidth
        let startX = max(0, Int((cornerStart * scale).rounded(.down)))
        var lightest: CGFloat?
        for x in startX..<image.pixelsWide {
            for y in 0..<image.pixelsHigh {
                guard let color = image.rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.alphaComponent > 0.01
                else { continue }
                let alpha = color.alphaComponent
                let overWhite = alpha * (color.redComponent + color.greenComponent + color.blueComponent) / 3
                    + (1 - alpha)
                lightest = min(lightest ?? overWhite, overWhite)
            }
        }
        return lightest
    }

    /// Renders one row's content at `width` and returns its pixels.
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

    /// Renders one card row view at the size a list row has, so the plate's
    /// own drawing can be sampled without a hosted cell in the way.
    @MainActor
    func renderRowView(
        paletteID: ThemePaletteID = .system,
        selected: Bool,
        size: NSSize = NSSize(width: 320, height: 60)
    ) throws -> RowImage {
        let rowView = ThemeSelectionTableRowView(frame: NSRect(origin: .zero, size: size))
        rowView.appearance = NSAppearance(named: .aqua)
        rowView.paletteID = paletteID
        rowView.selectionHighlightStyle = .regular
        rowView.isSelected = selected
        rowView.isEmphasized = true
        rowView.layoutSubtreeIfNeeded()
        let rep = try unwrap(
            rowView.bitmapImageRepForCachingDisplay(in: rowView.bounds),
            "the row view must render"
        )
        rowView.cacheDisplay(in: rowView.bounds, to: rep)
        let scale = size.width > 0 ? CGFloat(rep.pixelsWide) / size.width : 1
        return RowImage(rep: rep, scale: scale)
    }

    /// Paints a row view into a bitmap at the size it was given.
    @MainActor
    func render(_ rowView: ThemeSelectionTableRowView) throws -> RowImage {
        rowView.layoutSubtreeIfNeeded()
        let rep = try unwrap(
            rowView.bitmapImageRepForCachingDisplay(in: rowView.bounds),
            "the row view must render"
        )
        rowView.cacheDisplay(in: rowView.bounds, to: rep)
        let scale = rowView.bounds.width > 0 ? CGFloat(rep.pixelsWide) / rowView.bounds.width : 1
        return RowImage(rep: rep, scale: scale)
    }

    /// The canvas colour the list paints at a point, in the scroll view's own
    /// coordinates, for one palette.
    @MainActor
    func canvasColor(
        _ scrollView: EntryListScrollView,
        paletteID: ThemePaletteID,
        at point: NSPoint
    ) throws -> NSColor {
        scrollView.appearance = NSAppearance(named: .aqua)
        scrollView.configureCanvas(paletteID: paletteID)
        scrollView.displayIfNeeded()
        let rep = try unwrap(
            scrollView.bitmapImageRepForCachingDisplay(in: scrollView.bounds),
            "the list must render"
        )
        scrollView.cacheDisplay(in: scrollView.bounds, to: rep)
        let scale = CGFloat(rep.pixelsWide) / scrollView.bounds.width
        // The scroll view is flipped, and `cacheDisplay` puts a flipped view's
        // y straight at the bitmap row.
        let x = Int(((point.x - scrollView.bounds.minX) * scale).rounded())
        let y = Int(((point.y - scrollView.bounds.minY) * scale).rounded())
        guard let color = rep.colorAt(x: min(x, rep.pixelsWide - 1), y: min(max(y, 0), rep.pixelsHigh - 1)) else {
            throw UnwrapFailure()
        }
        return color.usingColorSpace(.sRGB) ?? color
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
        a.columnsEqual(to: b, x: x)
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

/// A window that can become key while the app itself is not active, so a click
/// synthesized with `sendEvent` reaches a hosted SwiftUI control without the
/// app being brought forward.
private final class KeyableTestWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var isKeyWindow: Bool { true }
}
