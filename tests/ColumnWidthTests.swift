// SPDX-License-Identifier: GPL-3.0-or-later
//
// ColumnWidthTests.swift
//
// Headless tests for the shared Layout B column width draft and debouncer.
// The sidebar and inspector differ only in their limits and container
// clamping, so each rule is exercised against both layouts.

import AppKit
import Foundation
import SwiftUI

func registerColumnWidthTests() {
    TestRunner.currentSuite = "ColumnWidth"

    // MARK: - Draft Decision Rules

    TestRunner.add("shared width draft rules hold for both column layouts") {
        exerciseColumnWidthDraft(
            SidebarLayout.self,
            name: "sidebar",
            current: 200,
            changed: 250,
            belowMin: 120,
            aboveMax: 500,
            clampedAboveMax: 300,
            containerWidth: 0
        )
        exerciseColumnWidthDraft(
            InspectorColumnLayout.self,
            name: "inspector",
            current: 280,
            changed: 350,
            belowMin: 150,
            aboveMax: 900,
            clampedAboveMax: 560,
            containerWidth: 0
        )
    }

    TestRunner.add("shared width draft keeps a commit when a clamped drag repeats its final frame") {
        var sidebar = ColumnWidthDraft<SidebarLayout>()
        expect(sidebar.record(measuredWidth: 260, isVisible: true, currentStoredWidth: 200, containerWidth: 0))
        expect(
            sidebar.record(measuredWidth: 260, isVisible: true, currentStoredWidth: 200, containerWidth: 0),
            "sidebar: a repeated clamped frame must not cancel the scheduled commit"
        )
        expectEqual(sidebar.takeCommit(), 260, "sidebar: releasing against the clamp still commits the width")

        var inspector = ColumnWidthDraft<InspectorColumnLayout>()
        expect(inspector.record(measuredWidth: 560, isVisible: true, currentStoredWidth: 280, containerWidth: 1000))
        expectEqual(inspector.pendingValue, 560)
        expect(
            inspector.record(measuredWidth: 560, isVisible: true, currentStoredWidth: 280, containerWidth: 1000),
            "inspector: a repeated clamped frame must not cancel the scheduled commit"
        )
        expect(
            inspector.record(measuredWidth: 559.7, isVisible: true, currentStoredWidth: 280, containerWidth: 1000),
            "inspector: a sub-pixel final frame must not cancel the scheduled commit"
        )
        expectEqual(inspector.takeCommit(), 559.7, "inspector: releasing against the clamp still commits the final width")
    }

    TestRunner.add("shared width draft compares container-clamped widths for the inspector") {
        var draft = ColumnWidthDraft<InspectorColumnLayout>()

        expectEqual(
            draft.record(measuredWidth: 504, isVisible: true, currentStoredWidth: 560, containerWidth: 824),
            false,
            "a drag that cannot move the clamped column leaves the stored width untouched"
        )
        expectEqual(draft.hasPendingCommit, false)

        expect(
            draft.record(measuredWidth: 464, isVisible: true, currentStoredWidth: 560, containerWidth: 824),
            "a constrained drag commits the width it renders"
        )
        expect(
            draft.record(measuredWidth: 464, isVisible: true, currentStoredWidth: 560, containerWidth: 824),
            "the final frame of a constrained drag still commits the rendered width"
        )
        expectEqual(draft.takeCommit(), 464, "the constrained drag commits the rendered width")
    }

    // MARK: - Debouncer Timing and AppModel Integration

    TestRunner.add("shared width debouncer coalesces rapid frames for both layouts") {
        func exercise<Layout: ColumnWidthLayout>(
            _ layout: Layout.Type,
            name: String,
            current: Double,
            widths: [Double],
            containerWidth: CGFloat,
            expected: Double
        ) {
            var committed: [Double] = []
            MainActor.assumeIsolated {
                let debouncer = ColumnWidthDebouncer<Layout>(delay: .milliseconds(40))
                for width in widths {
                    debouncer.handleWidthChange(
                        measuredWidth: width,
                        isVisible: true,
                        currentStoredWidth: current,
                        containerWidth: containerWidth
                    ) { committed.append($0) }
                }
            }

            // The commit is scheduled as a MainActor task, so it cannot run
            // until this synchronous scope yields. Do not pump the run loop
            // against a wall-clock window here: on a loaded host the delayed
            // task can fire before the loop's time budget expires and make
            // this assertion fail even though the debounce worked.
            expectEqual(committed.isEmpty, true, "\(name): no commit occurs before the debounce interval elapses")

            let deadline = Date().addingTimeInterval(5.0)
            while Date() < deadline && committed.isEmpty {
                _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
            }

            expectEqual(committed.count, 1, "\(name): exactly one commit occurs")
            expectEqual(committed.first, expected, "\(name): the latest dragged width is committed")
        }

        exercise(
            SidebarLayout.self,
            name: "sidebar",
            current: 200,
            widths: [220, 240, 250],
            containerWidth: 0,
            expected: 250
        )
        exercise(
            InspectorColumnLayout.self,
            name: "inspector",
            current: 280,
            widths: [300, 330, 360],
            containerWidth: 0,
            expected: 360
        )
    }

    TestRunner.add("shared width debouncer cancels a pending commit when the column hides") {
        func exercise<Layout: ColumnWidthLayout>(
            _ layout: Layout.Type,
            name: String,
            current: Double,
            changed: Double
        ) {
            var committed: [Double] = []
            MainActor.assumeIsolated {
                let debouncer = ColumnWidthDebouncer<Layout>(delay: .milliseconds(40))
                debouncer.handleWidthChange(
                    measuredWidth: changed,
                    isVisible: true,
                    currentStoredWidth: current,
                    containerWidth: 0
                ) { committed.append($0) }
                debouncer.handleWidthChange(
                    measuredWidth: 0,
                    isVisible: false,
                    currentStoredWidth: current,
                    containerWidth: 0
                ) { committed.append($0) }
            }

            let deadline = Date().addingTimeInterval(0.3)
            while Date() < deadline && committed.isEmpty {
                _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
            }

            expectEqual(committed.isEmpty, true, "\(name): hiding cancels the pending commit")
        }

        exercise(SidebarLayout.self, name: "sidebar", current: 200, changed: 260)
        exercise(InspectorColumnLayout.self, name: "inspector", current: 280, changed: 360)
    }

    TestRunner.add("shared width debouncer commits both column widths to AppModel and store") {
        do {
            let store = try ClipboardStore(inMemory: true)
            var sidebarCommitted = false
            var inspectorCommitted = false
            var appModel: AppModel?
            try MainActor.assumeIsolated {
                let history = ClipboardHistory(store: store)
                _ = try history.defaultTab()
                let model = AppModel(history: history)
                appModel = model
                model.bootstrap()

                expectEqual(model.preferences.sidebarWidth, SidebarLayout.defaultWidth, "sidebar: fresh model uses the default width")
                expectEqual(model.preferences.inspectorColumnWidth, 280, "inspector: fresh model uses the default width")

                let sidebar = ColumnWidthDebouncer<SidebarLayout>(delay: .milliseconds(30))
                sidebar.handleWidthChange(
                    measuredWidth: 250,
                    isVisible: true,
                    currentStoredWidth: model.preferences.sidebarWidth,
                    containerWidth: 0
                ) { newWidth in
                    model.updatePreferences { $0.sidebarWidth = newWidth }
                    sidebarCommitted = true
                }

                let inspector = ColumnWidthDebouncer<InspectorColumnLayout>(delay: .milliseconds(30))
                inspector.handleWidthChange(
                    measuredWidth: 350,
                    isVisible: true,
                    currentStoredWidth: model.preferences.inspectorColumnWidth,
                    containerWidth: 0
                ) { newWidth in
                    model.updatePreferences { $0.inspectorColumnWidth = newWidth }
                    inspectorCommitted = true
                }
            }

            let deadline = Date().addingTimeInterval(1.0)
            while Date() < deadline && !(sidebarCommitted && inspectorCommitted) {
                _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
            }

            MainActor.assumeIsolated {
                guard let model = appModel else {
                    TestRunner.fail("the model was not created")
                    return
                }
                expectEqual(sidebarCommitted, true, "sidebar: the debounced commit fired")
                expectEqual(inspectorCommitted, true, "inspector: the debounced commit fired")
                expectEqual(model.preferences.sidebarWidth, 250, "sidebar: preferences keep the committed width")
                expectEqual(model.preferences.inspectorColumnWidth, 350, "inspector: preferences keep the committed width")

                do {
                    let reloaded = try store.preferences()
                    expectEqual(reloaded.sidebarWidth, 250, "sidebar: the store persisted the committed width")
                    expectEqual(reloaded.inspectorColumnWidth, 350, "inspector: the store persisted the committed width")
                } catch {
                    TestRunner.fail("threw \(error)")
                }
            }
        } catch {
            TestRunner.fail("threw \(error)")
        }
    }

    // MARK: - Sidebar Resize Handle

    TestRunner.add("sidebar drag maps pointer travel one-for-one and clamps to 160 and 300") {
        expectEqual(
            SidebarResizeHandleMetrics.hitWidth,
            DesignTokens.Spacing.medium,
            "the hot zone is the 8 pt strip"
        )
        expectEqual(SidebarResizeHandleMetrics.hitWidth, 8)
        expectEqual(SidebarResizeHandleMetrics.proposedWidth(baseWidth: 200, translationX: 0), 200)
        expectEqual(SidebarResizeHandleMetrics.proposedWidth(baseWidth: 200, translationX: 20), 220)
        expectEqual(SidebarResizeHandleMetrics.proposedWidth(baseWidth: 200, translationX: 40), 240)
        expectEqual(
            SidebarResizeHandleMetrics.proposedWidth(baseWidth: 200, translationX: -50),
            160,
            "a drag that would reach 150 stops at 160"
        )
        expectEqual(
            SidebarResizeHandleMetrics.proposedWidth(baseWidth: 200, translationX: 200),
            300,
            "a drag that would reach 400 stops at 300"
        )
    }

    TestRunner.add("sidebar drag renders each frame live and commits the released width to preferences and store") {
        do {
            let store = try ClipboardStore(inMemory: true)
            var appModel: AppModel?
            var renderedWidths: [Double] = []
            var commits: [Double] = []
            try MainActor.assumeIsolated {
                let history = ClipboardHistory(store: store)
                _ = try history.defaultTab()
                let model = AppModel(history: history)
                appModel = model
                model.bootstrap()
                expectEqual(model.preferences.sidebarWidth, SidebarLayout.defaultWidth, "the fixture starts at the default width")

                let debouncer = ColumnWidthDebouncer<SidebarLayout>(delay: .milliseconds(40))
                var width: CGFloat?
                var base: CGFloat?
                @MainActor func dragFrame(_ travel: CGFloat) {
                    let frame = SidebarResizeDrag.apply(
                        translationX: travel,
                        currentWidth: width,
                        dragBase: base,
                        storedWidth: model.preferences.sidebarWidth,
                        isVisible: true,
                        debouncer: debouncer
                    ) { committed in
                        commits.append(committed)
                        model.updatePreferences { $0.sidebarWidth = committed }
                    }
                    width = frame.width
                    base = frame.base
                    renderedWidths.append(Double(frame.width))
                }

                dragFrame(20)
                dragFrame(40)
                expectEqual(renderedWidths, [SidebarLayout.defaultWidth + 20, SidebarLayout.defaultWidth + 40], "the card renders the pointer's travel frame by frame")
                dragFrame(200)
                expectEqual(renderedWidths.last, 300, "a drag past the maximum renders 300")
                dragFrame(-50)
                expectEqual(renderedWidths.last, 160, "a drag past the minimum renders 160")
            }

            let deadline = Date().addingTimeInterval(1.0)
            while Date() < deadline && commits.isEmpty {
                _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
            }

            MainActor.assumeIsolated {
                guard let model = appModel else {
                    TestRunner.fail("the model was not created")
                    return
                }
                expectEqual(commits, [160], "the settled drag commits the released width once")
                expectEqual(model.preferences.sidebarWidth, 160, "preferences keep the released width")
                do {
                    expectEqual(
                        try store.preferences().sidebarWidth,
                        160,
                        "a relaunch reads the released width from the store"
                    )
                } catch {
                    TestRunner.fail("threw \(error)")
                }
            }
        } catch {
            TestRunner.fail("threw \(error)")
        }
    }

    TestRunner.add("Layout B keeps the sidebar handle in an 8 pt strip between the card and the list, bar centered") {
        MainActor.assumeIsolated {
            do {
                let harness = try SidebarHandleLayoutHarness(sidebarWidth: 200)
                defer { harness.close() }

                guard let card = harness.cardFrame,
                      let strip = harness.handleFrame,
                      let bar = harness.indicatorFrame
                else {
                    TestRunner.fail("could not measure the sidebar card, its resize strip and the accent bar")
                    return
                }
                expectEqual(Double(strip.width), 8, accuracy: 0.5, "the strip is the 8 pt gap between the card and the list column")
                expectEqual(
                    Double(strip.minX),
                    Double(card.maxX),
                    accuracy: 0.5,
                    "the strip starts at the card's trailing edge, so the card no longer meets the list column"
                )
                expectEqual(
                    Double(strip.height),
                    Double(harness.contentHeight) - 16,
                    accuracy: 1.0,
                    "the strip keeps the design's 8 pt margin above and below"
                )
                expectEqual(
                    Double(strip.minY),
                    8,
                    accuracy: 1.0,
                    "the strip starts 8 pt above the window's bottom edge"
                )
                expectEqual(
                    Double(strip.midY),
                    Double(harness.contentHeight) / 2,
                    accuracy: 1.0,
                    "the strip is centered vertically in the window"
                )
                expectEqual(Double(bar.width), 2, accuracy: 0.5, "the accent bar is 2 pt wide")
                expectEqual(Double(bar.height), 48, accuracy: 0.5, "the accent bar is 48 pt tall")
                expectEqual(
                    Double(bar.minX - strip.minX),
                    Double(SidebarResizeHandleMetrics.indicatorLeadingOffset),
                    accuracy: 0.5,
                    "the bar sits 3 pt from the strip's leading edge, so its centre line is the strip's"
                )
                expectEqual(
                    Double(bar.midY),
                    Double(strip.midY),
                    accuracy: 0.5,
                    "the bar is centered vertically in the strip"
                )
                expectEqual(
                    Double(harness.renderedSidebarWidth ?? 0),
                    200,
                    accuracy: 1.0,
                    "the card renders the stored width"
                )
                expectEqual(
                    Double(harness.renderedInspectorWidth ?? 0),
                    280,
                    accuracy: 1.0,
                    "the inspector starts at its stored width"
                )

                harness.model.updatePreferences { $0.sidebarWidth = 300 }
                harness.settle(0.5)

                expectEqual(
                    Double(harness.renderedSidebarWidth ?? 0),
                    300,
                    accuracy: 1.0,
                    "the card renders the wider sidebar"
                )
                expectEqual(
                    Double(harness.renderedInspectorWidth ?? 0),
                    264,
                    accuracy: 1.0,
                    "the inspector gives up the 8 pt the shared strip now takes from the detail column"
                )
                guard let widerCard = harness.cardFrame, let widerStrip = harness.handleFrame else {
                    TestRunner.fail("could not re-measure the card and strip after widening")
                    return
                }
                expectEqual(
                    Double(widerStrip.minX),
                    Double(widerCard.maxX),
                    accuracy: 0.5,
                    "the strip keeps following the card's trailing edge"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("the 8 pt strip keeps the middle column usable at the window's 640 pt minimum") {
        MainActor.assumeIsolated {
            do {
                // The harness window cannot be asked for 640 pt directly:
                // SwiftUI's content fitting size grows it to the toolbar's
                // natural width, so the 640 pt case is checked from the
                // footprint the rendered 900 pt window measures plus the
                // shipped clamp the inspector applies to the remaining
                // container.
                let harness = try SidebarHandleLayoutHarness(sidebarWidth: SidebarLayout.defaultWidth)
                defer { harness.close() }

                guard let card = harness.cardFrame,
                      let strip = harness.handleFrame,
                      let inspectorWidth = harness.renderedInspectorWidth
                else {
                    TestRunner.fail("the window did not lay out the card, the strip and the inspector")
                    return
                }
                expectEqual(Double(card.minX), 8, accuracy: 1.0, "the card keeps its 8 pt leading inset")
                let occupied = Double(strip.maxX)
                expectEqual(
                    occupied,
                    SidebarLayout.defaultWidth + Double(SidebarResizeHandleMetrics.hitWidth) + 8,
                    accuracy: 1.0,
                    "the sidebar footprint is the card, its 8 pt leading inset and the 8 pt strip"
                )
                let contentWidth = Double(harness.contentWidth)
                expectEqual(
                    Double(inspectorWidth),
                    InspectorColumnLayout.clampWidth(
                        InspectorColumnLayout.defaultWidth,
                        containerWidth: CGFloat(contentWidth - occupied)
                    ),
                    accuracy: 1.0,
                    "the rendered inspector width follows the shipped clamp"
                )

                // The window never shrinks below 640 pt wide (the design and
                // `MainWindowController.minimumSize`), so apply the same
                // shipped rules to that width.
                let detailAtMinimum = 640 - occupied
                expect(
                    detailAtMinimum >= Double(InspectorColumnLayout.minItemListWidth),
                    "the detail column keeps its 320 pt minimum at 640 pt (detail \(detailAtMinimum) pt)"
                )
                let inspectorAtMinimum = InspectorColumnLayout.clampWidth(
                    InspectorColumnLayout.defaultWidth,
                    containerWidth: CGFloat(detailAtMinimum)
                )
                expectEqual(
                    inspectorAtMinimum,
                    InspectorColumnLayout.minWidth,
                    "the inspector falls back to its 240 pt minimum at 640 pt"
                )
                let listAtMinimum = detailAtMinimum - inspectorAtMinimum
                expect(
                    listAtMinimum > 0,
                    "the item list keeps a positive width at 640 pt (list \(listAtMinimum) pt)"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }
}

private func exerciseColumnWidthDraft<Layout: ColumnWidthLayout>(
    _ layout: Layout.Type,
    name: String,
    current: Double,
    changed: Double,
    belowMin: Double,
    aboveMax: Double,
    clampedAboveMax: Double,
    containerWidth: CGFloat
) {
    var draft = ColumnWidthDraft<Layout>()
    expectEqual(draft.hasPendingCommit, false, "\(name): fresh draft has nothing pending")

    expect(
        draft.record(
            measuredWidth: changed,
            isVisible: true,
            currentStoredWidth: current,
            containerWidth: containerWidth
        ),
        "\(name): recording a valid changed width schedules a commit"
    )
    expectEqual(draft.hasPendingCommit, true, "\(name): the change is pending")
    expectEqual(draft.pendingValue, changed, "\(name): the pending value is the measured width")

    expectEqual(draft.takeCommit(), changed, "\(name): takeCommit returns the recorded width")
    expectEqual(draft.hasPendingCommit, false, "\(name): taking the commit clears pending")
    expectNil(draft.takeCommit(), "\(name): a second take returns nil")

    expectEqual(
        draft.record(
            measuredWidth: changed,
            isVisible: false,
            currentStoredWidth: current,
            containerWidth: containerWidth
        ),
        false,
        "\(name): a hidden measurement is rejected"
    )
    expectEqual(draft.hasPendingCommit, false, "\(name): rejecting clears pending")

    expectEqual(
        draft.record(
            measuredWidth: belowMin,
            isVisible: true,
            currentStoredWidth: current,
            containerWidth: containerWidth
        ),
        false,
        "\(name): a width below the minimum is rejected"
    )
    expectEqual(draft.hasPendingCommit, false, "\(name): rejecting a sub-minimum width clears pending")

    expectEqual(
        draft.record(
            measuredWidth: current + 0.3,
            isVisible: true,
            currentStoredWidth: current,
            containerWidth: containerWidth
        ),
        false,
        "\(name): sub-pixel noise schedules no write"
    )
    expectNil(draft.takeCommit())

    expectEqual(
        draft.record(
            measuredWidth: current - 0.3,
            isVisible: true,
            currentStoredWidth: current,
            containerWidth: containerWidth
        ),
        false,
        "\(name): negative sub-pixel noise schedules no write"
    )
    expectNil(draft.takeCommit())

    expect(
        draft.record(
            measuredWidth: aboveMax,
            isVisible: true,
            currentStoredWidth: current,
            containerWidth: containerWidth
        ),
        "\(name): an oversized drag schedules a write"
    )
    expectEqual(draft.takeCommit(), clampedAboveMax, "\(name): an oversized drag is clamped to the maximum")

    expect(
        draft.record(
            measuredWidth: current + 10,
            isVisible: true,
            currentStoredWidth: current,
            containerWidth: containerWidth
        )
    )
    expect(
        draft.record(
            measuredWidth: current + 20,
            isVisible: true,
            currentStoredWidth: current,
            containerWidth: containerWidth
        )
    )
    expect(
        draft.record(
            measuredWidth: current + 30,
            isVisible: true,
            currentStoredWidth: current,
            containerWidth: containerWidth
        )
    )
    expectEqual(draft.takeCommit(), current + 30, "\(name): the latest dragged width wins")
    expectNil(draft.takeCommit())

    expect(
        draft.record(
            measuredWidth: current + 10,
            isVisible: true,
            currentStoredWidth: current,
            containerWidth: containerWidth
        )
    )
    draft.cancel()
    expectEqual(draft.hasPendingCommit, false, "\(name): cancel clears the pending commit")
    expectNil(draft.takeCommit())
}

// MARK: - Layout B sidebar handle harness

/// Hosts the shipped Layout B view in an unshown window so a test can read the
/// card, the resize handle's hot zone and the two columns' rendered widths.
@MainActor
private final class SidebarHandleLayoutHarness {
    let model: AppModel
    let window: NSWindow
    private let hosting: NSHostingView<AnyView>

    init(sidebarWidth: Double, size: NSSize = NSSize(width: 900, height: 460)) throws {
        _ = NSApplication.shared
        let store = try ClipboardStore(inMemory: true)
        var preferences = try store.preferences()
        preferences.sidebarWidth = sidebarWidth
        try store.setPreferences(preferences)
        let history = ClipboardHistory(store: store)
        _ = try history.defaultTab()
        model = AppModel(history: history)
        model.bootstrap()
        hosting = NSHostingView(rootView: AnyView(SidebarHandleRoot(model: model)))
        hosting.frame = NSRect(origin: .zero, size: size)
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.setContentSize(size)
        window.contentView = hosting
        // Transparent and unfocused: the test reads layout, and the window must
        // not take the captain's focus or cover other work.
        window.alphaValue = 0
        window.orderFrontRegardless()
        settle(0.5)
    }

    var contentHeight: CGFloat { hosting.bounds.height }

    var contentWidth: CGFloat { hosting.bounds.width }

    func settle(_ seconds: TimeInterval) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()
    }

    /// The card's real frame, exposed by the clear marker the sidebar overlays.
    var cardFrame: NSRect? { frame(of: SidebarCardFrameMarker.identifier) }

    /// The resize handle's real frame, exposed by its clear marker.
    var handleFrame: NSRect? { frame(of: SidebarResizeHandleFrameMarker.identifier) }

    /// The accent bar's real frame, exposed by the marker behind it.
    var indicatorFrame: NSRect? { frame(of: SidebarResizeHandleIndicatorMarker.identifier) }

    /// The tab list's scroll view width, which is the card's rendered width.
    var renderedSidebarWidth: CGFloat? {
        firstNonEntryScrollView(in: hosting)?.frame.width
    }

    /// The inspector split divider spans its column, so its width is the
    /// inspector's rendered width.
    var renderedInspectorWidth: CGFloat? {
        firstDivider(in: hosting)?.frame.width
    }

    func close() {
        window.contentView = nil
    }

    private func frame(of identifier: NSUserInterfaceItemIdentifier) -> NSRect? {
        func find(in view: NSView) -> NSRect? {
            if view.identifier == identifier {
                return view.convert(view.bounds, to: nil)
            }
            for subview in view.subviews {
                if let found = find(in: subview) { return found }
            }
            return nil
        }
        return find(in: hosting)
    }

    private func firstNonEntryScrollView(in view: NSView) -> NSScrollView? {
        if let table = view as? NSTableView,
           !(table is EntryTableView),
           let scrollView = table.enclosingScrollView
        {
            return scrollView
        }
        for subview in view.subviews {
            if let found = firstNonEntryScrollView(in: subview) { return found }
        }
        return nil
    }

    private func firstDivider(in view: NSView) -> InspectorDividerNSView? {
        if let divider = view as? InspectorDividerNSView { return divider }
        for subview in view.subviews {
            if let found = firstDivider(in: subview) { return found }
        }
        return nil
    }
}

private struct SidebarHandleRoot: View {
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
