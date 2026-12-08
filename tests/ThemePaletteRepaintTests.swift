// SPDX-License-Identifier: GPL-3.0-or-later
//
// ThemePaletteRepaintTests.swift
//
// Choosing a different accent palette in Settings has to repaint the surfaces
// that are already on screen. The stored value was always right; the views
// that read the palette were not invalidated, so a row kept the accent it was
// last laid out with until something else - selection, a reorder, a count
// change - made it redraw. This suite renders the shipped sidebar, switches
// the palette through the shipped preference path with no selection change in
// between, and reads the accent back out of the rendered pixels.

import AppKit
import Foundation
import SwiftUI

func registerThemePaletteRepaintTests() {
    TestRunner.currentSuite = "Theme palette repaint"

    TestRunner.add("switching the accent palette repaints already rendered sidebar rows without a selection change") {
        MainActor.assumeIsolated {
            do {
                let harness = try PaletteRepaintHarness()
                defer { harness.close() }

                let selectedBefore = harness.model.selectedTabID
                // Rows that are not selected draw the palette accent itself.
                let rows = harness.unselectedRowIndexes()
                expect(!rows.isEmpty, "the sidebar must render at least one unselected row to measure")

                // Start from a palette whose accent differs from the target, so
                // a stale row is visible as the wrong colour rather than as the
                // same colour twice.
                harness.selectPalette(.indigoHour)
                guard let before = harness.sampledIconColors(rows: rows) else {
                    TestRunner.fail("the sidebar rows must render so their accent can be sampled")
                    return
                }

                harness.selectPalette(.kyotoDusk)
                guard let after = harness.sampledIconColors(rows: rows) else {
                    TestRunner.fail("the sidebar rows must still render after the palette change")
                    return
                }

                expectEqual(harness.model.selectedTabID, selectedBefore, "the palette change must not move the selection")
                expectEqual(harness.model.preferences.themePalette, .kyotoDusk, "the palette preference must hold the new value")

                let expected = try unwrap(
                    ThemePalettes.palette(for: .kyotoDusk)?.resolvedAccentSRGB(isDark: false, increaseContrast: false),
                    "Kyoto dusk must resolve a light accent"
                )
                for row in rows {
                    guard let was = before[row], let now = after[row] else {
                        TestRunner.fail("row \(row) must be sampled before and after the palette change")
                        continue
                    }
                    expect(
                        !was.isClose(to: expected, tolerance: 0.08),
                        "precondition: row \(row) must not already draw Kyoto dusk's accent (\(was.hex) vs \(expected.hex))"
                    )
                    expect(
                        now.isClose(to: expected, tolerance: 0.10),
                        "row \(row) must repaint to the new accent without any selection change (drew \(now.hex), expected \(expected.hex))"
                    )
                }
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("a palette change repaints the item rows it does not rebuild") {
        MainActor.assumeIsolated {
            do {
                let harness = try ItemListRepaintHarness()
                defer { harness.close() }

                let indigo = ThemeAccent(paletteID: .indigoHour, colorScheme: .light, increaseContrast: false)
                let kyoto = ThemeAccent(paletteID: .kyotoDusk, colorScheme: .light, increaseContrast: false)

                harness.apply(paletteID: .indigoHour, accent: indigo)
                guard let before = harness.pinColor() else {
                    TestRunner.fail("the pinned row must render so its accent can be sampled")
                    return
                }
                harness.apply(paletteID: .kyotoDusk, accent: kyoto)
                guard let after = harness.pinColor() else {
                    TestRunner.fail("the pinned row must still render after the palette change")
                    return
                }

                let expected = try unwrap(
                    ThemePalettes.palette(for: .kyotoDusk)?.resolvedAccentSRGB(isDark: false, increaseContrast: false),
                    "Kyoto dusk must resolve a light accent"
                )
                expect(!before.isClose(to: expected, tolerance: 0.08), "precondition: the pin was not already Kyoto dusk")
                expect(
                    after.isClose(to: expected, tolerance: 0.10),
                    "the pin must repaint to the new accent (drew \(after.hex), expected \(expected.hex))"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }
}

// MARK: - Item list harness

/// The shipped item list in a real window over one pinned row. A palette change
/// reaches AppKit-hosted rows through the list's coordinator, the same path
/// SwiftUI drives from `updateNSView`.
@MainActor
private final class ItemListRepaintHarness {
    let scrollView: EntryListScrollView
    let tableView: EntryTableView
    let coordinator: EntryListView.Coordinator
    private let window: NSWindow
    private var list: EntryListView

    init() throws {
        _ = NSApplication.shared
        list = Self.makeList(paletteID: .system, accent: .system)
        coordinator = list.makeCoordinator()
        tableView = EntryListView.makeTableView(coordinator: coordinator)
        tableView.frame = NSRect(x: 0, y: 0, width: 400, height: 200)
        tableView.tableColumns[0].width = 400
        scrollView = EntryListScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        scrollView.documentView = tableView
        coordinator.attach(to: tableView)
        coordinator.applyRows()

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = scrollView
        window.makeKeyAndOrderFront(nil)
        settle()
    }

    /// The update SwiftUI runs on `NSViewRepresentable.updateNSView`.
    func apply(paletteID: ThemePaletteID, accent: ThemeAccent) {
        list.paletteID = paletteID
        list.accent = accent
        coordinator.parent = list
        coordinator.applyRows()
        coordinator.applyPalette()
        settle()
    }

    /// The accent the pinned row's marker draws, read out of the rendered list.
    func pinColor() -> SRGBColor? {
        scrollView.layoutSubtreeIfNeeded()
        guard let rep = scrollView.bitmapImageRepForCachingDisplay(in: scrollView.bounds) else { return nil }
        scrollView.cacheDisplay(in: scrollView.bounds, to: rep)
        guard let image = rep.cgImage else { return nil }
        let rowRect = scrollView.convert(tableView.rect(ofRow: 0), from: tableView)
        // The marker sits in the card's top-right corner, left of the item's
        // number and clear of the text and of the focus ring AppKit draws on
        // the list's own edge.
        let rowInTable = tableView.rect(ofRow: 0)
        let pinInTable = NSRect(
            x: rowInTable.maxX
                - EntryRowMetrics.trailingPadding
                - EntryRowMetrics.cornerBlockWidth,
            y: rowInTable.minY + EntryRowMetrics.cardVerticalPadding,
            width: EntryRowMetrics.pinSlotWidth,
            height: EntryRowMetrics.pinSlotWidth
        )
        let slot = scrollView.convert(pinInTable, from: tableView)
        return PaletteRepaintHarness.mostChromaticColor(
            in: image,
            rect: slot,
            hostSize: scrollView.bounds.size,
            hostIsFlipped: scrollView.isFlipped
        )
    }

    private static func makeList(paletteID: ThemePaletteID, accent: ThemeAccent) -> EntryListView {
        EntryListView(
            rows: [
                EntryRow(
                    id: 1,
                    number: 1,
                    kind: .text,
                    primaryText: "A pinned clipboard item",
                    richText: nil,
                    fileNames: [],
                    fileCount: 0,
                    relativeTime: "now",
                    pinned: true,
                    hasNote: false,
                    icon: nil
                ),
            ],
            rowsRevision: 0,
            selection: SelectionState(),
            singleClickActivates: false,
            language: .english,
            maxTextLines: EntryRowMetrics.defaultMaxTextLines,
            paletteID: paletteID,
            accent: accent,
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
    }

    func settle() {
        let deadline = Date().addingTimeInterval(0.6)
        while Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        window.layoutIfNeeded()
        scrollView.layoutSubtreeIfNeeded()
        tableView.layoutSubtreeIfNeeded()
    }

    func close() {
        window.contentView = nil
    }
}

// MARK: - Sampling

private extension SRGBColor {
    func isClose(to other: SRGBColor, tolerance: Double) -> Bool {
        abs(red - other.red) <= tolerance
            && abs(green - other.green) <= tolerance
            && abs(blue - other.blue) <= tolerance
    }

    /// How far this colour sits from neutral grey; the accent glyph is the only
    /// strongly chromatic mark in a row's icon slot.
    var chroma: Double {
        max(red, max(green, blue)) - min(red, min(green, blue))
    }
}

// MARK: - Harness

/// The shipped `SidebarTabView` in a real window over an in-memory store, so the
/// palette is read by the same row views the app draws.
@MainActor
private final class PaletteRepaintHarness {
    let model: AppModel
    let window: NSWindow
    private let hosting: NSHostingView<AnyView>
    private let previousPalette: ThemePaletteID

    init() throws {
        _ = NSApplication.shared
        previousPalette = DesignTokens.Colors.activePaletteID
        let store = try ClipboardStore(inMemory: true)
        let history = ClipboardHistory(store: store)
        _ = try history.defaultTab()
        _ = try history.addTab(name: "Beta")
        _ = try history.addTab(name: "Gamma")
        model = AppModel(history: history)
        model.bootstrap()

        hosting = NSHostingView(rootView: AnyView(SidebarTabView(model: model)))
        hosting.frame = NSRect(x: 0, y: 0, width: 200, height: 420)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 420),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        hosting.appearance = NSAppearance(named: .aqua)
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        settle()
    }

    var table: NSTableView? {
        Self.firstTableView(in: hosting)
    }

    /// Applies a palette exactly the way the settings pane does.
    func selectPalette(_ palette: ThemePaletteID) {
        model.updatePreferences { $0.themePalette = palette }
        settle()
    }

    func unselectedRowIndexes() -> [Int] {
        guard let table else { return [] }
        return (0..<table.numberOfRows).filter { row in
            !(table.rowView(atRow: row, makeIfNecessary: false)?.isSelected ?? false)
        }
    }

    /// The accent each requested row's tab icon draws, read out of the render.
    func sampledIconColors(rows: [Int]) -> [Int: SRGBColor]? {
        guard let table, let image = snapshot() else { return nil }
        var colors: [Int: SRGBColor] = [:]
        for row in rows {
            let rowRect = hosting.convert(table.rect(ofRow: row), from: table)
            if let color = Self.mostChromaticColor(
                in: image,
                rect: rowRect,
                hostSize: hosting.bounds.size,
                hostIsFlipped: hosting.isFlipped
            ) {
                colors[row] = color
            }
        }
        return colors.isEmpty ? nil : colors
    }

    private func snapshot() -> CGImage? {
        hosting.layoutSubtreeIfNeeded()
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        return rep.cgImage
    }

    /// The most chromatic pixel inside `rect` (view coordinates), which is the
    /// core of the accent-tinted glyph rather than its antialiased edge.
    static func mostChromaticColor(
        in image: CGImage,
        rect: NSRect,
        hostSize: CGSize,
        hostIsFlipped: Bool
    ) -> SRGBColor? {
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
        guard let pointer = context.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) else {
            return nil
        }

        // The bitmap is in backing pixels and starts at the top; a host whose
        // origin is at the bottom has to be flipped to land on the same rows.
        let scale = Double(width) / Double(max(hostSize.width, 1))
        let hostHeight = Double(hostSize.height)
        let flipped = hostIsFlipped ? rect : NSRect(
            x: rect.minX,
            y: hostHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
        let minX = max(Int((flipped.minX * scale).rounded(.down)), 0)
        let maxX = min(Int((flipped.maxX * scale).rounded(.up)), width)
        let minY = max(Int((flipped.minY * scale).rounded(.down)), 0)
        let maxY = min(Int((flipped.maxY * scale).rounded(.up)), height)
        guard minX < maxX, minY < maxY else { return nil }

        var best: (chroma: Double, color: SRGBColor)?
        for y in minY..<maxY {
            for x in minX..<maxX {
                let offset = (y * width + x) * 4
                guard pointer[offset + 3] > 200 else { continue }
                let color = SRGBColor(
                    red: Double(pointer[offset]) / 255.0,
                    green: Double(pointer[offset + 1]) / 255.0,
                    blue: Double(pointer[offset + 2]) / 255.0
                )
                if best == nil || color.chroma > best!.chroma {
                    best = (color.chroma, color)
                }
            }
        }
        guard let best, best.chroma > 0.02 else { return nil }
        return best.color
    }

    func settle() {
        let deadline = Date().addingTimeInterval(0.6)
        while Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()
    }

    func close() {
        window.contentView = nil
        AppearanceManager.shared.apply(palette: previousPalette)
    }

    private static func firstTableView(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView, !(table is EntryTableView) { return table }
        for subview in view.subviews {
            if let found = firstTableView(in: subview) { return found }
        }
        return nil
    }
}
