import AppKit
import SwiftUI

// MARK: - Inspector Split Divider

final class InspectorDividerNSView: NSView {
    var availableHeight: CGFloat = 0
    var currentRatio: Double = InspectorSplitLayout.defaultRatio
    var onRatioChange: ((Double) -> Void)?
    var onRatioCommit: ((Double) -> Void)?
    var onReset: (() -> Void)?

    private var dragAnchorY: CGFloat = 0
    private var initialRatio: Double = InspectorSplitLayout.defaultRatio
    private var lastReportedRatio: Double?
    private var isDragging = false
    private var isHovering = false
    private var hoverTrackingArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.splitter)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setAccessibilityElement(true)
        setAccessibilityRole(.splitter)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        needsDisplay = true
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .resizeUpDown)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onReset?()
            return
        }
        dragAnchorY = event.locationInWindow.y
        initialRatio = currentRatio
        isDragging = true
        needsDisplay = true
        NSCursor.resizeUpDown.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging, availableHeight > 0 else { return }
        let newRatio = InspectorSplitLayout.ratio(
            startRatio: initialRatio,
            pointerDelta: dragAnchorY - event.locationInWindow.y,
            availableHeight: availableHeight
        )
        lastReportedRatio = newRatio
        onRatioChange?(newRatio)
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
        needsDisplay = true
        if let ratio = lastReportedRatio {
            lastReportedRatio = nil
            onRatioCommit?(ratio)
        }
        window?.invalidateCursorRects(for: self)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let gripWidth: CGFloat = 22
        let gripHeight: CGFloat = 2
        let gripX = (bounds.width - gripWidth) / 2
        let gripY = (bounds.height - gripHeight) / 2
        let gripRect = NSRect(x: gripX, y: gripY, width: gripWidth, height: gripHeight)
        let gripPath = NSBezierPath(roundedRect: gripRect, xRadius: 1, yRadius: 1)
        let gripColor = (isHovering || isDragging)
            ? NSColor.secondaryLabelColor
            : NSColor.separatorColor.withAlphaComponent(0.6)
        gripColor.setFill()
        gripPath.fill()
    }
}

struct InspectorDividerRepresentable: NSViewRepresentable {
    let availableHeight: CGFloat
    let currentRatio: Double
    let helpText: String
    let onRatioChange: (Double) -> Void
    let onRatioCommit: (Double) -> Void
    let onReset: () -> Void

    func makeNSView(context: Context) -> InspectorDividerNSView {
        let view = InspectorDividerNSView()
        view.availableHeight = availableHeight
        view.currentRatio = currentRatio
        view.toolTip = helpText
        view.setAccessibilityLabel(helpText)
        view.onRatioChange = onRatioChange
        view.onRatioCommit = onRatioCommit
        view.onReset = onReset
        return view
    }

    func updateNSView(_ nsView: InspectorDividerNSView, context: Context) {
        nsView.availableHeight = availableHeight
        nsView.currentRatio = currentRatio
        nsView.toolTip = helpText
        nsView.setAccessibilityLabel(helpText)
        nsView.onRatioChange = onRatioChange
        nsView.onRatioCommit = onRatioCommit
        nsView.onReset = onReset
    }
}
