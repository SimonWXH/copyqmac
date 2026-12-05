import Foundation

// MARK: - Tab Context Menu

enum TabContextMenu {
    struct Titles: Equatable, Sendable {
        let rename: String
        let moveBackward: String
        let moveForward: String
        let useAsCaptureTab: String
        let compareSyncFolder: String
        let writeBackToSyncFolder: String
        let removeTab: String
    }

    static func titles(language: AppLanguage) -> Titles {
        Titles(
            rename: Localization.string(.settingsTabRenameButton, language: language),
            moveBackward: Localization.string(.tabContextMoveUp, language: language),
            moveForward: Localization.string(.tabContextMoveDown, language: language),
            useAsCaptureTab: Localization.string(.menuTabsUseAsCaptureTab, language: language),
            compareSyncFolder: Localization.string(.tabContextCompareSyncFolder, language: language),
            writeBackToSyncFolder: Localization.string(.tabContextWriteBack, language: language),
            removeTab: Localization.string(.menuTabsRemoveTab, language: language)
        )
    }
}
