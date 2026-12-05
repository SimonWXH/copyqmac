// Tab context menu titles for sidebar layout across languages.

import Foundation

func registerTabContextMenuTests() {
    TestRunner.currentSuite = "TabContextMenu"

    TestRunner.add("sidebar layout context menu uses Move Up and Move Down in English") {
        let titles = TabContextMenu.titles(language: .english)
        expectEqual(titles.moveBackward, "Move Up", "move upward in sidebar")
        expectEqual(titles.moveForward, "Move Down", "move downward in sidebar")
    }

    TestRunner.add("sidebar layout context menu uses 上移 and 下移 in Simplified Chinese") {
        let titles = TabContextMenu.titles(language: .simplifiedChinese)
        expectEqual(titles.moveBackward, "上移", "move upward in sidebar (zh)")
        expectEqual(titles.moveForward, "下移", "move downward in sidebar (zh)")
    }
}
