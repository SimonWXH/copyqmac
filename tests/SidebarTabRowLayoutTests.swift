// SPDX-License-Identifier: GPL-3.0-or-later
//
// SidebarTabRowLayoutTests.swift
//
// Headless layout tests for the sidebar tab rows: after any reorder (the
// .onMove drag path included) every row must fill the sidebar's column width,
// with the name truncating on the left and the count pinned right.
//
// The drag itself needs the window server's physical mouse state, which a test
// cannot synthesize without taking over the desktop, so the suite drives the
// shipped reorder handler and, for the drag-specific leftover, injects the
// stale content-hugging width a completed drag leaves on the moved row's cell
// and asserts the sidebar does not keep it.

import AppKit
import Foundation
import SwiftUI

func registerSidebarTabRowLayoutTests() {
    TestRunner.currentSuite = "SidebarTabRowLayout"

    // MARK: - Rows fill the column at every allowed sidebar width

    TestRunner.add("tab rows fill the row width at the minimum, default, and maximum sidebar widths") {
        MainActor.assumeIsolated {
            do {
                for width in [SidebarLayout.minWidth, SidebarLayout.defaultWidth, SidebarLayout.maxWidth] {
                    let harness = try SidebarTabLayoutHarness(sidebarWidth: CGFloat(width))
                    expect(harness.allRowCellsFillColumn(), "at sidebar width \(width) every tab row must fill the row width")
                    expectEqual(harness.table?.bounds.width ?? 0, CGFloat(width), "the sidebar list must render at the requested width")
                    harness.close()
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - The design's list top inset and default width

    TestRunner.add("the sidebar list starts its first row 4 pt below the header at the 210 pt default width") {
        MainActor.assumeIsolated {
            do {
                let harness = try SidebarTabLayoutHarness(sidebarWidth: CGFloat(SidebarLayout.defaultWidth))
                defer { harness.close() }
                guard let table = harness.table else {
                    TestRunner.fail("the sidebar list must render")
                    return
                }
                expectEqual(
                    table.bounds.width,
                    CGFloat(SidebarLayout.defaultWidth),
                    "the sidebar card is 210 pt wide at the default width"
                )
                let scroll = table.enclosingScrollView
                let measuredGap = table.rect(ofRow: 0).origin.y + (scroll?.contentInsets.top ?? 0)
                expectEqual(
                    measuredGap,
                    4,
                    accuracy: 0.5,
                    "the first row starts 4 pt below the list top (measured \(measuredGap): table\(table.rect(ofRow: 0).origin.y) + inset\(scroll?.contentInsets.top ?? -1))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Reordering keeps rows full width

    TestRunner.add("reordering tabs through the shipped onMove handler keeps every row full width") {
        MainActor.assumeIsolated {
            do {
                let harness = try SidebarTabLayoutHarness(sidebarWidth: 200)
                defer { harness.close() }
                let movedTab = harness.model.tabs[0]

                harness.reorder(from: IndexSet(integer: 0), to: 3)

                expect(harness.allRowCellsFillColumn(), "after a reorder every tab row must still fill the row width")
                expectEqual(harness.model.tabs.map(\.id)[2], movedTab.id, "the reorder must move the first tab to index 2")
                expectEqual(harness.model.tabs.count, 4, "the reorder must not drop or duplicate a tab")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - The drag leftover cannot survive a reorder

    TestRunner.add("a moved row left at a stale content-hugging width is replaced by a full-width row after the reorder") {
        MainActor.assumeIsolated {
            do {
                let harness = try SidebarTabLayoutHarness(sidebarWidth: 200)
                defer { harness.close() }
                let movedTab = harness.model.tabs[0]

                // What a completed drag leaves behind: the moved row's cell sized to
                // its content instead of the row. Inject that state on the row that is
                // about to move, then run the shipped reorder path.
                let staleCell = try harness.cellView(row: 0)
                let staleInstance = ObjectIdentifier(staleCell)
                harness.injectStaleContentWidth(cell: staleCell)

                harness.reorder(from: IndexSet(integer: 0), to: 3)

                expect(harness.allRowCellsFillColumn(), "a stale-width moved row must not survive the reorder; every row must fill the row width")

                // The mechanism: the reorder must replace the moved row's cell view
                // instead of reusing whatever the drag left behind.
                let movedRow = harness.model.tabs.firstIndex { $0.id == movedTab.id }
                expectNotNil(movedRow, "the moved tab must still be rendered")
                if let movedRow, let newCell = try? harness.cellView(row: movedRow) {
                    expect(ObjectIdentifier(newCell) != staleInstance, "the moved row's cell view must be recreated by the reorder, not reused from the drag")
                } else {
                    expect(false, "the moved row must still have a cell view")
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Selection still works after the reorder

    TestRunner.add("selection still follows the moved tab after a reorder") {
        MainActor.assumeIsolated {
            do {
                let harness = try SidebarTabLayoutHarness(sidebarWidth: 200)
                defer { harness.close() }
                let movedTab = harness.model.tabs[0]
                harness.model.selectTab(movedTab.id)

                harness.reorder(from: IndexSet(integer: 0), to: 3)
                harness.settle(0.3)

                expectEqual(harness.model.selectedTabID, movedTab.id, "the model selection must still point at the moved tab")
                let movedRow = harness.model.tabs.firstIndex { $0.id == movedTab.id }
                expectNotNil(movedRow, "the moved tab must still be rendered")
                if let movedRow, let rowView = harness.rowView(atRow: movedRow) {
                    expect(rowView.isSelected, "the selected tab's row must stay selected after the reorder")
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Row content fills whatever width the row offers

    TestRunner.add("the tab row content fills the offered width across sidebar row content widths") {
        MainActor.assumeIsolated {
            do {
                let harness = try SidebarTabLayoutHarness(sidebarWidth: 200)
                defer { harness.close() }

                // Content widths seen by a row across the allowed sidebar widths,
                // including one narrower than the row's ideal width.
                for offered in [CGFloat(90), 128, 168, 228] {
                    let width = harness.measureRowContentWidth(hostWidth: offered, tabName: "Beta")
                    expectNotNil(width, "the row content must render at width \(offered)")
                    if let width {
                        expectEqual(width, offered, accuracy: 0.5, "the row content must fill the offered width \(offered)")
                    }
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Design figures

    TestRunner.add("the row uses the design's 16 pt glyph, 10 pt padding, 16 pt count slot, 32 pt pill, 2 pt gap and 8 pt card inset") {
        MainActor.assumeIsolated {
            expectEqual(SidebarTabRowMetrics.symbolSize, 16, "the glyph is 16 pt inside the 16 pt icon slot")
            expectEqual(SidebarTabRowMetrics.iconSlot, 16, "the icon slot stays 16 pt")
            expectEqual(SidebarTabRowMetrics.horizontalPadding, 10, "the row pads 10 pt horizontally")
            expectEqual(SidebarTabRowMetrics.countMinimumSlot, 16, "the count reserves a 16 pt minimum slot")
            expectEqual(SidebarTabRowMetrics.nameKerning, -0.008 * SidebarTabRowMetrics.nameSize, accuracy: 0.0001, "the name tracks at -0.008 em")
            expectEqual(SidebarTabRowMetrics.iconNameGap, 8, "the icon-to-name gap is 8 pt")
            expectEqual(SidebarTabRowMetrics.pillHeight, 32, "the pill fills the design's 32 pt band")
            expectEqual(SidebarTabRowMetrics.rowGap, 2, "two neighbouring pills leave 2 pt of air")
            expectEqual(SidebarTabRowMetrics.rowBandHeight, 34, "one row's band is the pill plus the gap")
            expectEqual(SidebarTabRowMetrics.cardInset, 8, "the pill sits 8 pt from the card's edge")
            expectEqual(SidebarTabRowMetrics.dropOutlineWidth, 2, "the drop outline is 2 pt wide")

            // One shape for every state: the pill, the hover fill and the drop
            // outline all draw `pillShape`, so the selection silhouette never
            // changes when an entry drag passes over the row.
            expectEqual(SidebarTabRowMetrics.pillRadius, 8, "the one pill shape's corner radius is 8 pt")

            // The row content is the pill itself; the list's row insets carry
            // the gap, so the content measures the band minus that gap.
            do {
                let harness = try SidebarTabLayoutHarness(sidebarWidth: 200)
                defer { harness.close() }
                guard let contentHeight = harness.rowContentHeight() else {
                    TestRunner.fail("the sidebar row must measure its own content height")
                    return
                }
                expectEqual(
                    contentHeight,
                    SidebarTabRowMetrics.pillHeight,
                    accuracy: 0.5,
                    "the row content measures the 32 pt pill (measured \(contentHeight))"
                )
                guard let band = harness.rowBandHeight() else {
                    TestRunner.fail("the sidebar list must render at least one row")
                    return
                }
                expectEqual(
                    band,
                    SidebarTabRowMetrics.rowBandHeight,
                    accuracy: 0.5,
                    "the sidebar style draws the pill in a 34 pt band (measured \(band))"
                )
                guard let pitch = harness.rowPitch() else {
                    TestRunner.fail("the sidebar list must render two rows")
                    return
                }
                expectEqual(
                    pitch,
                    34,
                    accuracy: 0.5,
                    "two neighbouring rows start 34 pt apart (measured \(pitch))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - The pill spans the row and clears the card's edge

    TestRunner.add("the selected row paints a 32 pt pill 8 pt from the card on both sides") {
        MainActor.assumeIsolated {
            do {
                for width in [SidebarLayout.minWidth, SidebarLayout.defaultWidth, SidebarLayout.maxWidth] {
                    let harness = try SidebarTabLayoutHarness(sidebarWidth: CGFloat(width))
                    defer { harness.close() }
                    guard let row = harness.model.tabs.firstIndex(where: { $0.id == harness.model.selectedTabID }) else {
                        TestRunner.fail("the sidebar must select a tab at width \(width)")
                        return
                    }
                    guard let pill = harness.paintedPill(row: row) else {
                        TestRunner.fail("the selected row must paint its pill at width \(width)")
                        return
                    }
                    expectEqual(
                        pill.leading,
                        SidebarTabRowMetrics.cardInset,
                        accuracy: 1,
                        "at width \(width) the pill starts 8 pt from the card's leading edge (measured \(pill.leading))"
                    )
                    expectEqual(
                        SidebarTabRowMetrics.cardInset,
                        pill.trailing,
                        accuracy: 1,
                        "at width \(width) the pill ends 8 pt before the card's trailing edge (measured \(pill.trailing))"
                    )
                    expectEqual(
                        pill.height,
                        SidebarTabRowMetrics.pillHeight,
                        accuracy: 0.5,
                        "at width \(width) the pill is 32 pt tall (measured \(pill.height))"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - An unselected row paints no fill

    TestRunner.add("an unselected row paints no pill beside its content") {
        MainActor.assumeIsolated {
            do {
                let harness = try SidebarTabLayoutHarness(sidebarWidth: 200)
                defer { harness.close() }
                guard let selected = harness.model.tabs.firstIndex(where: { $0.id == harness.model.selectedTabID }) else {
                    TestRunner.fail("the sidebar must select a tab")
                    return
                }
                guard let row = harness.model.tabs.indices.first(where: { $0 != selected }) else {
                    TestRunner.fail("the sidebar must render more than one row")
                    return
                }
                guard let painted = harness.paintedPill(row: row) else {
                    TestRunner.fail("an unselected row still paints its icon and name")
                    return
                }
                // The icon starts 10 pt inside the pill, which starts 8 pt from
                // the card: nothing but the content paints before that.
                let iconLeading = SidebarTabRowMetrics.cardInset + SidebarTabRowMetrics.horizontalPadding
                expect(
                    painted.leading >= iconLeading - 1,
                    "an unselected row must not paint a fill outside its content (painted from \(painted.leading))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Pixel proof of the 16 pt glyph and 10 pt inner padding

    TestRunner.add("an offscreen row draws its glyph inside 16 pt and starts content 18 pt from the card edge") {
        MainActor.assumeIsolated {
            do {
                let harness = try SidebarTabLayoutHarness(sidebarWidth: 200)
                defer { harness.close() }
                guard let ink = harness.renderedInkColumns(contentWidth: 200, rowHeight: 40, tabName: "Beta") else {
                    TestRunner.fail("the row must render offscreen ink")
                    return
                }
                // The row was rendered on its own, so ink is measured from
                // the row edge. The existing pill test measures the 8 pt from
                // the card to that edge; together they put content 18 pt in.
                let contentStart = SidebarTabRowMetrics.cardInset + SidebarTabRowMetrics.horizontalPadding
                expectEqual(contentStart, 18, "the content must start 18 pt from the card edge")
                expectEqual(ink.left, SidebarTabRowMetrics.horizontalPadding, accuracy: 3, "the icon's first ink must sit at the 10 pt inner padding (measured \(ink.left))")
                expect(ink.iconInkHeight > 0, "the icon must paint ink inside its 16 pt slot")
                expect(ink.iconInkHeight <= SidebarTabRowMetrics.iconSlot + 1, "the icon's ink must fit the 16 pt slot (measured \(ink.iconInkHeight) pt tall)")
                expect(ink.iconInkWidth <= SidebarTabRowMetrics.iconSlot + 1, "the icon's ink must fit the 16 pt slot (measured \(ink.iconInkWidth) pt wide)")
                expectEqual(ink.rightMargin, SidebarTabRowMetrics.horizontalPadding, accuracy: 3, "the count must end at the 10 pt trailing padding (measured \(ink.rightMargin))")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Long names at three sidebar widths

    TestRunner.add("a long tab name truncates at the minimum, default, and maximum sidebar widths without moving the count") {
        MainActor.assumeIsolated {
            do {
                let longName = "A very long tab name that cannot fit in the sidebar at any width"
                var margins: [CGFloat] = []
                for width in [SidebarLayout.minWidth, SidebarLayout.defaultWidth, SidebarLayout.maxWidth] {
                    let harness = try SidebarTabLayoutHarness(sidebarWidth: CGFloat(width))
                    defer { harness.close() }

                    guard let long = harness.renderedContentColumns(contentWidth: CGFloat(width), tabName: longName),
                          let short = harness.renderedContentColumns(contentWidth: CGFloat(width), tabName: "Be")
                    else {
                        TestRunner.fail("the row must render at sidebar width \(width)")
                        continue
                    }

                    expectEqual(
                        long.rightMargin,
                        short.rightMargin,
                        accuracy: 2,
                        "at width \(width) a long name must not push the count off the trailing edge"
                    )
                    expectEqual(
                        long.rightMargin,
                        SidebarTabRowMetrics.horizontalPadding,
                        accuracy: 3,
                        "the count ends at the row's 10 pt trailing padding (at width \(width))"
                    )
                    expectEqual(
                        long.left,
                        SidebarTabRowMetrics.horizontalPadding,
                        accuracy: 3,
                        "the icon starts at the row's 10 pt leading padding (at width \(width))"
                    )
                    margins.append(long.rightMargin)
                }
                if let first = margins.first {
                    for margin in margins {
                        expectEqual(
                            margin,
                            first,
                            accuracy: 2,
                            "the count's trailing margin must not change with the sidebar width"
                        )
                    }
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    // MARK: - Rendered geometry: name left, count right, name truncates

    TestRunner.add("a rendered row keeps its name at the leading edge and its count at the trailing edge as the width changes") {
        MainActor.assumeIsolated {
            do {
                let harness = try SidebarTabLayoutHarness(sidebarWidth: 200)
                defer { harness.close() }

                var margins: [CGFloat] = []
                for contentWidth in [CGFloat(128), 168, 228] {
                    guard let drawn = harness.renderedContentColumns(contentWidth: contentWidth, tabName: "A very long tab name that must truncate") else {
                        TestRunner.fail("the row must render at content width \(contentWidth)")
                        continue
                    }
                    expect(drawn.left <= 12, "the row must start at the leading edge (drawn from \(drawn.left) at width \(contentWidth))")
                    let margin = drawn.rightMargin
                    expect(margin <= 14, "the count must end at the trailing edge (right margin \(margin) at width \(contentWidth))")
                    margins.append(margin)
                }
                if let first = margins.first {
                    for margin in margins {
                        expectEqual(margin, first, accuracy: 2, "the count must stay pinned to the trailing edge as the row width changes")
                    }
                }

                // A long name truncates instead of pushing the count inward.
                if let wide = harness.renderedContentColumns(contentWidth: 168, tabName: "A very long tab name that must truncate"),
                   let short = harness.renderedContentColumns(contentWidth: 168, tabName: "Be")
                {
                    expectEqual(wide.rightMargin, short.rightMargin, accuracy: 2, "a long tab name must not move the count off the trailing edge")
                } else {
                    expect(false, "the row must render with both long and short names")
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }
}

// MARK: - Harness

/// The shipped `SidebarTabView` in a real window over an in-memory store, so
/// the tests measure the same List, row, and reorder code the app ships.
@MainActor
private final class SidebarTabLayoutHarness {
    let model: AppModel
    let window: NSWindow
    private let hosting: NSHostingView<AnyView>

    init(sidebarWidth: CGFloat) throws {
        _ = NSApplication.shared
        let store = try ClipboardStore(inMemory: true)
        let history = ClipboardHistory(store: store)
        _ = try history.defaultTab()
        _ = try history.addTab(name: "Beta")
        _ = try history.addTab(name: "Gamma")
        _ = try history.addTab(name: "Delta")
        model = AppModel(history: history)
        model.bootstrap()

        hosting = NSHostingView(
            rootView: AnyView(
                SidebarTabView(model: model)
                    // The same shim the shipped window attaches, so this
                    // harness measures the shipped list.
                    .overlay(alignment: .topLeading) {
                        SidebarListPlainStyle()
                            .frame(width: 0, height: 0)
                    }
                    .background(SidebarListPlainStyle())
                    .frame(width: sidebarWidth)
            )
        )
        hosting.frame = NSRect(x: 0, y: 0, width: sidebarWidth, height: 420)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: sidebarWidth, height: 420),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        settle(0.5)
    }

    var table: NSTableView? {
        Self.firstTableView(in: hosting)
    }

    func settle(_ seconds: TimeInterval) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()
    }

    /// Runs the exact handler the shipped List attaches to `.onMove`.
    func reorder(from source: IndexSet, to destination: Int) {
        SidebarTabView(model: model).reorderTabs(from: source, to: destination)
        settle(0.5)
    }

    func rowView(atRow row: Int) -> NSTableRowView? {
        table?.rowView(atRow: row, makeIfNecessary: false)
    }

    /// The row content's height: the row fixes its own pill at 32 pt, so this
    /// is the figure the design's band is built from.
    func rowContentHeight() -> CGFloat? {
        let store: ClipboardStore
        do { store = try ClipboardStore(inMemory: true) } catch { return nil }
        let history = ClipboardHistory(store: store)
        guard let tab = try? history.addTab(name: "Beta") else { return nil }
        let renderModel = AppModel(history: history)
        renderModel.bootstrap()
        let host = NSHostingView(rootView: AnyView(SidebarTabRow(model: renderModel, tab: tab).fixedSize()))
        host.layoutSubtreeIfNeeded()
        return host.fittingSize.height
    }

    /// The band the sidebar list actually lays out for a row, not the height it
    /// would use before the hosted row's automatic height is applied.
    func rowBandHeight() -> CGFloat? {
        guard let table, table.numberOfRows > 0 else { return nil }
        return table.rect(ofRow: 0).height
    }

    /// The distance between two neighbouring rows' origins, which is the pill
    /// height plus the gap the list leaves between bands.
    func rowPitch() -> CGFloat? {
        guard let table, table.numberOfRows > 1 else { return nil }
        return table.rect(ofRow: 1).origin.y - table.rect(ofRow: 0).origin.y
    }

    /// What one row's pill covers, in the list's own points.
    ///
    /// The row's content reaches past the cell the table allocates it, so the
    /// cell's frame cannot say where the pill's edges are: the rendered pixels
    /// can. `leading` and `trailing` are measured from the list's edges, which
    /// are the card's inner edges.
    struct PaintedBand {
        let leading: CGFloat
        let trailing: CGFloat
        let height: CGFloat
    }

    /// The painted pill of the row at `row`, or nil when the row paints nothing.
    func paintedPill(row: Int) -> PaintedBand? {
        guard let table,
              let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)
        else { return nil }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let scale = max(window.backingScaleFactor, 1)
        let width = rep.pixelsWide
        let imageHeight = rep.pixelsHigh
        let band = table.convert(table.rect(ofRow: row), to: hosting)
        let yStart = max(0, Int((band.minY * scale).rounded()))
        let yEnd = min(imageHeight, Int((band.maxY * scale).rounded()))
        guard yStart < yEnd else { return nil }

        // Everything left of the list's own row inset is row background, so the
        // first column of the band is the colour a pill has to differ from.
        guard let background = rep.colorAt(x: 0, y: yStart) else { return nil }
        func paints(x: Int, y: Int) -> Bool {
            guard let color = rep.colorAt(x: x, y: y) else { return false }
            let delta = max(
                abs(color.redComponent - background.redComponent),
                abs(color.greenComponent - background.greenComponent),
                abs(color.blueComponent - background.blueComponent),
                abs(color.alphaComponent - background.alphaComponent)
            )
            return delta > 0.01
        }

        var minX = width
        var maxX = -1
        for y in yStart..<yEnd {
            for x in 0..<width where paints(x: x, y: y) {
                minX = min(minX, x)
                maxX = max(maxX, x)
            }
        }
        guard maxX >= 0 else { return nil }

        // The pill's vertical extent, read down the middle of the band, where
        // the fill runs its full height: two points inside the leading edge
        // would cut the 8 pt corner and under-report the pill.
        let probeX = (minX + maxX) / 2
        var top = yEnd
        var bottom = yStart
        for y in yStart..<yEnd where paints(x: probeX, y: y) {
            top = min(top, y)
            bottom = max(bottom, y)
        }
        return PaintedBand(
            leading: CGFloat(minX) / scale,
            trailing: CGFloat(width - 1 - maxX) / scale,
            height: bottom >= top ? CGFloat(bottom - top + 1) / scale : 0
        )
    }

    /// The row's hosted content, told apart from the full-width separator and
    /// background layers that share the row view: it is the subview that is
    /// tall enough to hold a pill.
    static func pillCell(in rowView: NSTableRowView) -> NSView? {
        rowView.subviews
            .filter { $0.frame.height > SidebarTabRowMetrics.pillHeight / 2 && $0.frame.width > 10 }
            .max { $0.frame.height < $1.frame.height }
    }

    /// The inset cell content view of a row, as opposed to the full-width
    /// separator drawing view that shares the row.
    func cellView(row: Int) throws -> NSView {
        let rowView = try unwrap(rowView(atRow: row), "row \(row) must have a row view")
        let cell = Self.pillCell(in: rowView)
        return try unwrap(cell, "row \(row) must have an inset cell content view")
    }

    /// Shrinks a row's cell content view to a content-hugging width, the state
    /// a completed drag reorder leaves on the moved row.
    func injectStaleContentWidth(cell: NSView) {
        cell.frame = NSRect(x: cell.frame.origin.x, y: cell.frame.origin.y, width: 90, height: cell.frame.height)
        cell.needsLayout = true
        cell.layoutSubtreeIfNeeded()
        settle(0.2)
    }

    /// Every rendered row's pill must fill its row view minus the design's
    /// 8 pt card insets on both sides, with a little slack.
    func allRowCellsFillColumn() -> Bool {
        guard let table else { return false }
        guard table.numberOfRows > 0 else { return false }
        for row in 0..<table.numberOfRows {
            guard let rowView = table.rowView(atRow: row, makeIfNecessary: false) else { continue }
            guard let cell = Self.pillCell(in: rowView) else {
                return false
            }
            if cell.frame.width < rowView.frame.width - 34 {
                return false
            }
        }
        return true
    }

    /// The width the shipped row content takes when a plain host view offers
    /// `hostWidth`, measured through a geometry preference.
    func measureRowContentWidth(hostWidth: CGFloat, tabName: String) -> CGFloat? {
        guard let tab = model.tabs.first(where: { $0.name == tabName }) else { return nil }
        final class Box {
            var width: CGFloat?
        }
        let box = Box()
        let row = SidebarTabRow(model: model, tab: tab)
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { box.width = geo.size.width }
                        .onChange(of: geo.size.width) { _, newWidth in box.width = newWidth }
                }
            )
        let host = NSHostingView(rootView: AnyView(row.frame(width: hostWidth)))
        host.frame = NSRect(x: 0, y: 0, width: hostWidth, height: 60)
        host.layoutSubtreeIfNeeded()
        settle(0.2)
        return box.width
    }

    struct RenderedColumns {
        let left: CGFloat
        let rightMargin: CGFloat
    }

    /// One row rendered in a window, with the pixels that carry ink measured
    /// in points. `rowHeight` can clear the pill's 32 pt so a 16 pt glyph's ink
    /// is not clipped; the icon slot and the horizontal padding are what the
    /// measured columns must prove.
    struct InkColumns {
        let left: CGFloat
        let rightMargin: CGFloat
        let iconInkWidth: CGFloat
        let iconInkHeight: CGFloat
    }

    /// Renders the shipped row and reports its ink in points. `iconInk*` looks
    /// only at the leading 16 pt icon slot, so the name's glyphs cannot inflate
    /// a measurement of the icon's painted ink.
    func renderedInkColumns(contentWidth: CGFloat, rowHeight: CGFloat, tabName: String) -> InkColumns? {
        let store: ClipboardStore
        do { store = try ClipboardStore(inMemory: true) } catch { return nil }
        let history = ClipboardHistory(store: store)
        guard let tab = try? history.addTab(name: tabName) else { return nil }
        let renderModel = AppModel(history: history)
        renderModel.bootstrap()

        let host = NSHostingView(rootView: AnyView(SidebarTabRow(model: renderModel, tab: tab).frame(width: contentWidth, height: rowHeight)))
        host.frame = NSRect(x: 0, y: 0, width: contentWidth, height: rowHeight)
        let window = NSWindow(
            contentRect: NSRect(x: 400, y: 500, width: contentWidth, height: rowHeight),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        settle(0.4)
        host.layoutSubtreeIfNeeded()

        let scaleFactor = max(host.window?.backingScaleFactor ?? 2, 1)
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        window.orderOut(nil)
        window.contentView = nil
        guard let image = rep.cgImage else { return nil }
        let width = image.width
        let pixelHeight = image.height
        guard width > 0, pixelHeight > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: width, height: pixelHeight,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: pixelHeight))
        guard let pointer = context.data?.bindMemory(to: UInt8.self, capacity: width * pixelHeight * 4) else { return nil }
        var leftMost = width
        var rightMost = -1
        for x in 0..<width {
            for y in 0..<pixelHeight where pointer[(y * width + x) * 4 + 3] > 10 {
                leftMost = min(leftMost, x)
                rightMost = max(rightMost, x)
                break
            }
        }
        let iconXStart = Int((SidebarTabRowMetrics.horizontalPadding * scaleFactor).rounded())
        let iconXEnd = min(width, Int(((SidebarTabRowMetrics.horizontalPadding + SidebarTabRowMetrics.iconSlot) * scaleFactor).rounded()))
        var iconTop = pixelHeight
        var iconBottom = -1
        var iconLeft = width
        var iconRight = -1
        for x in iconXStart..<min(iconXEnd, width) {
            for y in 0..<pixelHeight where pointer[(y * width + x) * 4 + 3] > 10 {
                iconLeft = min(iconLeft, x)
                iconRight = max(iconRight, x)
                iconTop = min(iconTop, y)
                iconBottom = max(iconBottom, y)
            }
        }
        return InkColumns(
            left: CGFloat(leftMost) / scaleFactor,
            rightMargin: CGFloat(width - 1 - rightMost) / scaleFactor,
            iconInkWidth: iconRight >= iconLeft ? CGFloat(iconRight - iconLeft + 1) / scaleFactor : 0,
            iconInkHeight: iconBottom >= iconTop ? CGFloat(iconBottom - iconTop + 1) / scaleFactor : 0
        )
    }

    /// Renders the shipped row with a real long tab name at `contentWidth` and
    /// reports the leftmost and rightmost columns that carry drawn pixels, in
    /// points. Content alpha is used, so the measurement works in any appearance.
    func renderedContentColumns(contentWidth: CGFloat, tabName: String) -> RenderedColumns? {
        let store: ClipboardStore
        do { store = try ClipboardStore(inMemory: true) } catch { return nil }
        let history = ClipboardHistory(store: store)
        guard let tab = try? history.addTab(name: tabName) else { return nil }
        let renderModel = AppModel(history: history)
        renderModel.bootstrap()

        let height: CGFloat = 28
        let host = NSHostingView(rootView: AnyView(SidebarTabRow(model: renderModel, tab: tab).frame(width: contentWidth, height: height)))
        host.frame = NSRect(x: 0, y: 0, width: contentWidth, height: height)
        let window = NSWindow(
            contentRect: NSRect(x: 400, y: 500, width: contentWidth, height: height),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        settle(0.4)
        host.layoutSubtreeIfNeeded()

        // The bitmap is in backing pixels; the design fixes every figure in
        // points, so the measurements convert back with this scale.
        let scaleFactor = max(host.window?.backingScaleFactor ?? 2, 1)
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        window.orderOut(nil)
        window.contentView = nil
        guard let image = rep.cgImage else { return nil }

        let width = image.width
        let pixelHeight = image.height
        guard width > 0, pixelHeight > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: width,
                height: pixelHeight,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: pixelHeight))
        guard let pointer = context.data?.bindMemory(to: UInt8.self, capacity: width * pixelHeight * 4) else {
            return nil
        }
        var leftMost = width
        var rightMost = -1
        for x in 0..<width {
            for y in 0..<pixelHeight where pointer[(y * width + x) * 4 + 3] > 10 {
                leftMost = min(leftMost, x)
                rightMost = max(rightMost, x)
                break
            }
        }
        guard rightMost >= 0 else { return nil }
        return RenderedColumns(
            left: CGFloat(leftMost) / scaleFactor,
            rightMargin: CGFloat(width - 1 - rightMost) / scaleFactor
        )
    }

    func close() {
        window.contentView = nil
    }

    private static func firstTableView(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView, !(table is EntryTableView) { return table }
        for subview in view.subviews {
            if let found = firstTableView(in: subview) { return found }
        }
        return nil
    }
}
