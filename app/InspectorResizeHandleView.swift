import AppKit
import SwiftUI

// MARK: - Inspector Resize Handle

/// A drag handle pinned to the inspector column's leading edge.
///
/// It draws the boundary hairline between the list column and the inspector,
/// 1 pt at rest and the accent's 2 pt while hovered or dragged.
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
    @State private var isHovering = false

    private var isActive: Bool { isHovering || dragBase != nil }

    var body: some View {
        ZStack {
            Color.clear
            Rectangle()
                .fill(isActive ? themeAccent.color : DesignTokens.Surface.separator)
                .frame(width: isActive ? 2 : DesignTokens.Spacing.hairline)
                .animation(.easeOut(duration: DesignTokens.Motion.hoverDuration), value: isActive)
        }
        .frame(width: DesignTokens.Spacing.medium)
        .contentShape(Rectangle())
        .padding(.horizontal, -(DesignTokens.Spacing.medium - DesignTokens.Spacing.hairline) / 2)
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
