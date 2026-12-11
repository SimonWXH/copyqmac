import AppKit
import SwiftUI

// MARK: - Inspector Resize Handle

/// The resize handle's interactive region, measured from the list/inspector
/// boundary where the separator hairline sits.
///
/// The hot zone reaches into the inspector only, so the item list's trailing
/// scroll gutter stays clickable and its cursor stays an arrow.
enum InspectorResizeHandleMetrics {
    /// The separator's layout slot at the boundary: the visible hairline.
    static let hairlineWidth = DesignTokens.Spacing.hairline
    /// The interactive width, starting at the boundary.
    static let hitWidth = DesignTokens.Spacing.medium
    /// The width the hit region spills past the hairline's slot, reclaimed in
    /// layout so the handle still lays out in the separator's own slot.
    static var inspectorOverhang: CGFloat { hitWidth - hairlineWidth }
}

/// A drag handle pinned to the inspector column's leading edge.
///
/// It draws the boundary hairline between the list column and the inspector,
/// 1 pt at rest and the accent's 2 pt while hovered or dragged, and its hot
/// zone sits on the inspector side of that hairline.
///
/// Dragging updates the rendered width immediately, clamped to the allowed
/// range (240...560 pt) and the available container width, so the item list
/// keeps at least 320 pt whenever the container allows it and the inspector
/// holds its 240 pt minimum below that, and funnels each measurement through
/// the shared debouncer, which commits the width to preferences once the drag
/// settles.
struct InspectorResizeHandle: View {
    @Binding var width: CGFloat?
    @Binding var dragBase: CGFloat?
    let renderedWidth: CGFloat
    let storedWidth: Double
    let isVisible: Bool
    let containerWidth: CGFloat
    let language: AppLanguage
    let debouncer: ColumnWidthDebouncer<InspectorColumnLayout>
    let onCommit: @MainActor (Double) -> Void

    @Environment(\.themeAccent) private var themeAccent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    private var isActive: Bool { isHovering || dragBase != nil }

    var body: some View {
        ZStack(alignment: .leading) {
            // The clear child owns the wide hit region; the parent's layout
            // width is only the hairline, so the list's edge meets the
            // inspector at the separator with no empty slot.
            Color.clear
                .frame(width: InspectorResizeHandleMetrics.hitWidth)
            Rectangle()
                .fill(isActive ? themeAccent.color : DesignTokens.Surface.separator)
                .frame(width: isActive ? 2 : InspectorResizeHandleMetrics.hairlineWidth)
                .animation(DesignTokens.Motion.hover(reduceMotion: reduceMotion), value: isActive)
        }
        .frame(width: InspectorResizeHandleMetrics.hairlineWidth, alignment: .leading)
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
                    let base = dragBase ?? renderedWidth
                    dragBase = base
                    let proposed = InspectorColumnLayout.width(
                        baseWidth: Double(base),
                        translationX: value.translation.width,
                        containerWidth: containerWidth
                    )
                    width = CGFloat(proposed)
                    debouncer.handleWidthChange(
                        measuredWidth: proposed,
                        isVisible: isVisible,
                        currentStoredWidth: storedWidth,
                        containerWidth: containerWidth,
                        onCommit: onCommit
                    )
                }
                .onEnded { _ in
                    if !debouncer.hasPendingCommit {
                        width = nil
                    }
                    dragBase = nil
                }
        )
        .accessibilityLabel(Text(Localization.string(.inspectorResizeHelp, language: language)))
    }
}
