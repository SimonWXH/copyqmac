// Reordering rules for the item list.
//
// The list is ordered pinned entries first, then newest first, and the store
// keeps that order in a dedicated `position` column so reordering never has to
// rewrite an entry's creation time. These rules work on the display order and
// return the order the store should persist.
//
// Moving more than one entry preserves their relative order, and each entry
// moves within its own pin group: an unpinned entry cannot be moved above a
// pinned one, because the pinned block always floats to the top.

import Foundation

public enum ItemMoveCommand: Equatable, Sendable {
    case up
    case down
    case top
    case bottom
}

public enum ItemReorderPolicy {
    /// Returns `order` with the selected entries moved by `command`.
    ///
    /// `order` is the full display order of the tab and `pinned` says which
    /// entries belong to the pinned block. Nothing changes when the selection
    /// is empty or already at the requested edge.
    public static func reorder(
        order: [Int64],
        pinned: [Int64: Bool],
        selection: Set<Int64>,
        command: ItemMoveCommand
    ) -> [Int64] {
        let selected = selection.intersection(order)
        guard !selected.isEmpty else { return order }

        let pinnedOrder = order.filter { pinned[$0] == true }
        let unpinnedOrder = order.filter { pinned[$0] != true }

        let movedPinned = move(pinnedOrder, selection: selected, command: command)
        let movedUnpinned = move(unpinnedOrder, selection: selected, command: command)

        // Pinned entries always sort above unpinned ones, so the stored order
        // has to keep the two blocks apart even when the selection mixes them.
        if pinnedOrder.isEmpty { return unpinnedOrder.isEmpty ? order : movedUnpinned }
        if unpinnedOrder.isEmpty { return movedPinned }
        return movedPinned + movedUnpinned
    }

    /// Whether dragging `draggedIDs` to insert before `destinationRow` is
    /// allowed without disturbing pinned entries.
    public static func canDropByDrag(
        order: [Int64],
        pinned: [Int64: Bool],
        draggedIDs: Set<Int64>,
        toRow destinationRow: Int
    ) -> Bool {
        let dragged = draggedIDs.intersection(order)
        guard !dragged.isEmpty else { return false }
        // Never allow dragging pinned entries to reorder within a tab.
        if dragged.contains(where: { pinned[$0] == true }) { return false }
        let pinnedCount = order.reduce(0) { $0 + (pinned[$1] == true ? 1 : 0) }
        guard destinationRow >= pinnedCount else { return false }
        return true
    }

    /// Returns `order` with the dragged unpinned entries moved so they appear
    /// immediately before `destinationRow` in the display order, preserving
    /// their relative order.
    ///
    /// Pinned entries keep their exact slots at the top of the list. A drag
    /// that includes a pinned entry or targets a slot inside the pinned block
    /// returns `order` unchanged.
    public static func moveByDrag(
        order: [Int64],
        pinned: [Int64: Bool],
        draggedIDs: Set<Int64>,
        toRow destinationRow: Int
    ) -> [Int64] {
        guard canDropByDrag(
            order: order,
            pinned: pinned,
            draggedIDs: draggedIDs,
            toRow: destinationRow
        ) else { return order }

        let dragged = draggedIDs.intersection(order)
        let pinnedOrder = order.filter { pinned[$0] == true }
        let unpinnedOrder = order.filter { pinned[$0] != true }

        let clampedDestination = min(max(destinationRow - pinnedOrder.count, 0), unpinnedOrder.count)
        let moving = unpinnedOrder.filter { dragged.contains($0) }
        var remaining = unpinnedOrder.filter { !dragged.contains($0) }
        let removedBefore = unpinnedOrder[0..<clampedDestination].filter { dragged.contains($0) }.count
        let insertIndex = clampedDestination - removedBefore
        remaining.insert(contentsOf: moving, at: insertIndex)
        return pinnedOrder + remaining
    }

    private static func move(
        _ order: [Int64],
        selection: Set<Int64>,
        command: ItemMoveCommand
    ) -> [Int64] {
        guard !order.isEmpty else { return order }
        switch command {
        case .up:
            var moved = order
            for index in 1..<moved.count
            where selection.contains(moved[index]) && !selection.contains(moved[index - 1])
            {
                moved.swapAt(index, index - 1)
            }
            return moved
        case .down:
            var moved = order
            for index in stride(from: moved.count - 2, through: 0, by: -1)
            where selection.contains(moved[index]) && !selection.contains(moved[index + 1])
            {
                moved.swapAt(index, index + 1)
            }
            return moved
        case .top:
            let selected = order.filter { selection.contains($0) }
            let rest = order.filter { !selection.contains($0) }
            return selected + rest
        case .bottom:
            let selected = order.filter { selection.contains($0) }
            let rest = order.filter { !selection.contains($0) }
            return rest + selected
        }
    }
}
