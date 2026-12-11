import AppKit
import SwiftUI

// MARK: - Sidebar Resize Handle

/// The sidebar handle's geometry and its drag rule.
///
/// The hot zone is an 8 pt transparent strip laid out in the detail column's
/// leading 8 pt at the column's full height, so it sits beside the card without
/// taking a separator slot or covering the tab list's trailing scrollbar
/// gutter. Nothing of the strip is drawn at rest, so no full-height line
/// appears between the card and the list; the 2 pt accent bar is the only
/// thing it ever paints.
enum SidebarResizeHandleMetrics {
    /// The strip's interactive width (`Spacing.medium`), the prototype's 8 px.
    static let hitWidth = DesignTokens.Spacing.medium
    /// The clearance the strip keeps from the window's top and bottom edges,
    /// so the card's shadow shows above and below the handle (the design's
    /// 8 pt vertical margin).
    static let verticalMargin: CGFloat = DesignTokens.Spacing.medium
    /// The accent bar drawn while the handle is hovered or dragged.
    static let indicatorWidth: CGFloat = 2
    /// The indicator's height, centered vertically in the strip like the
    /// prototype's 48 px bar.
    static let indicatorHeight: CGFloat = 48
    /// The bar's leading offset inside the strip: (8 - 2) / 2, so the bar's
    /// centre line is the strip's centre line.
    static var indicatorLeadingOffset: CGFloat { (hitWidth - indicatorWidth) / 2 }

    /// The width one drag frame proposes: the width the drag started from plus
    /// the pointer's horizontal travel, clamped to the sidebar's 160...300 range.
    static func proposedWidth(baseWidth: Double, translationX: CGFloat) -> Double {
        SidebarLayout.clampWidth(baseWidth + Double(translationX))
    }
}

/// One drag frame's result: the width the card renders now and the base the
/// next frame measures its travel from.
struct SidebarResizeFrame: Equatable {
    let width: CGFloat
    let base: CGFloat
}

/// Applies one drag frame: sets the live width the card renders and hands the
/// same measurement to the debouncer that commits it once the drag settles.
///
/// The gesture and the tests both drive this function, so the clamp, the live
/// width and the commit cannot drift apart.
@MainActor
enum SidebarResizeDrag {
    static func apply(
        translationX: CGFloat,
        currentWidth: CGFloat?,
        dragBase: CGFloat?,
        storedWidth: Double,
        isVisible: Bool,
        debouncer: ColumnWidthDebouncer<SidebarLayout>,
        onCommit: @escaping @MainActor (Double) -> Void
    ) -> SidebarResizeFrame {
        let base = dragBase ?? currentWidth ?? CGFloat(storedWidth)
        let proposed = SidebarResizeHandleMetrics.proposedWidth(
            baseWidth: Double(base),
            translationX: translationX
        )
        debouncer.handleWidthChange(
            measuredWidth: proposed,
            isVisible: isVisible,
            currentStoredWidth: storedWidth,
            containerWidth: 0,
            onCommit: onCommit
        )
        return SidebarResizeFrame(width: CGFloat(proposed), base: base)
    }
}

/// A drag handle pinned to the sidebar card's trailing edge.
///
/// The Layout B sidebar column width is managed explicitly (min = ideal = max
/// on the column), so the split view's own divider is inert; this handle owns
/// resizing. Dragging updates the rendered width immediately, clamped to
/// 160...300 pt, and funnels each measurement through the shared debouncer,
/// which commits the width to preferences once the drag settles.
struct SidebarResizeHandle: View {
    @Binding var width: CGFloat?
    @Binding var dragBase: CGFloat?
    let storedWidth: Double
    let isVisible: Bool
    let language: AppLanguage
    let debouncer: ColumnWidthDebouncer<SidebarLayout>
    let onCommit: @MainActor (Double) -> Void

    @Environment(\.themeAccent) private var themeAccent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    private var isActive: Bool { isHovering || dragBase != nil }

    var body: some View {
        ZStack {
            Color.clear
            RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous)
                .fill(isActive ? themeAccent.color : Color.clear)
                .frame(
                    width: SidebarResizeHandleMetrics.indicatorWidth,
                    height: SidebarResizeHandleMetrics.indicatorHeight
                )
                .background(SidebarResizeHandleIndicatorMarker())
                .animation(DesignTokens.Motion.hover(reduceMotion: reduceMotion), value: isActive)
        }
        .frame(width: SidebarResizeHandleMetrics.hitWidth)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
            if hovering {
                NSCursor.resizeLeftRight.set()
            } else {
                NSCursor.arrow.set()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    let frame = SidebarResizeDrag.apply(
                        translationX: value.translation.width,
                        currentWidth: width,
                        dragBase: dragBase,
                        storedWidth: storedWidth,
                        isVisible: isVisible,
                        debouncer: debouncer,
                        onCommit: onCommit
                    )
                    width = frame.width
                    dragBase = frame.base
                }
                .onEnded { _ in
                    if !debouncer.hasPendingCommit {
                        width = nil
                    }
                    dragBase = nil
                }
        )
        .background(SidebarResizeHandleFrameMarker())
        .accessibilityLabel(Text(Localization.string(.sidebarResizeHelp, language: language)))
    }
}

// MARK: - Handle frame marker

/// A clear, non-interactive marker that gives a layout test the handle's real
/// frame. It draws nothing and cannot steal a drag.
struct SidebarResizeHandleFrameMarker: NSViewRepresentable {
    static let identifier = NSUserInterfaceItemIdentifier("SidebarResizeHandle")

    func makeNSView(context: Context) -> NSView {
        let view = MarkerNSView()
        view.identifier = Self.identifier
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class MarkerNSView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// A clear, non-interactive marker that gives a layout test the accent bar's
/// real frame, so the bar's offset inside the strip can be measured rather
/// than recomputed.
struct SidebarResizeHandleIndicatorMarker: NSViewRepresentable {
    static let identifier = NSUserInterfaceItemIdentifier("SidebarResizeHandleIndicator")

    func makeNSView(context: Context) -> NSView {
        let view = MarkerNSView()
        view.identifier = Self.identifier
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class MarkerNSView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
