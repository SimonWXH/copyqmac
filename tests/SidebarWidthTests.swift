// SPDX-License-Identifier: GPL-3.0-or-later
//
// SidebarWidthTests.swift
//
// Headless tests for Layout B sidebar column width persistence, clamping,
// and debounced commit behavior, plus the sidebar's per-tab icon store and the
// row content rules that do not need a window server.

import AppKit
import Foundation

func registerSidebarWidthTests() {
    TestRunner.currentSuite = "SidebarWidth"

    // MARK: - Clamping and Constraints

    TestRunner.add("SidebarLayout clamping enforces 160...260 range") {
        expectEqual(SidebarLayout.defaultWidth, 200)
        expectEqual(SidebarLayout.minWidth, 160)
        expectEqual(SidebarLayout.maxWidth, 260)

        // Below minimum
        expectEqual(SidebarLayout.clampWidth(159), 160)
        expectEqual(SidebarLayout.clampWidth(100), 160)
        expectEqual(SidebarLayout.clampWidth(0), 160)
        expectEqual(SidebarLayout.clampWidth(-50), 160)

        // Above maximum
        expectEqual(SidebarLayout.clampWidth(261), 260)
        expectEqual(SidebarLayout.clampWidth(500), 260)
        expectEqual(SidebarLayout.clampWidth(1000), 260)

        // In range
        expectEqual(SidebarLayout.clampWidth(160), 160)
        expectEqual(SidebarLayout.clampWidth(200), 200)
        expectEqual(SidebarLayout.clampWidth(255.5), 255.5)
        expectEqual(SidebarLayout.clampWidth(260), 260)
    }

    // MARK: - Preferences Default & Serialization

    TestRunner.add("sidebarWidth defaults to 200 in Preferences.defaultValue") {
        let prefs = Preferences.defaultValue
        expectEqual(prefs.sidebarWidth, 200)
    }

    TestRunner.add("sidebarWidth decode fallback for missing key resolves to default") {
        let json = #"{"defaultMaxItems":250,"language":"en"}"#
        let decoded = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
        expectEqual(decoded.sidebarWidth, 200, "missing sidebarWidth must fall back to 200")
    }

    TestRunner.add("sidebarWidth in json is clamped on decode") {
        let jsonLow = #"{"sidebarWidth":50.0}"#
        let decodedLow = try JSONDecoder().decode(Preferences.self, from: Data(jsonLow.utf8))
        expectEqual(decodedLow.sidebarWidth, 160, "sub-minimum width is clamped to 160")

        let jsonHigh = #"{"sidebarWidth":750.0}"#
        let decodedHigh = try JSONDecoder().decode(Preferences.self, from: Data(jsonHigh.utf8))
        expectEqual(decodedHigh.sidebarWidth, 260, "above-maximum width is clamped to 260")

        let jsonValid = #"{"sidebarWidth":220.0}"#
        let decodedValid = try JSONDecoder().decode(Preferences.self, from: Data(jsonValid.utf8))
        expectEqual(decodedValid.sidebarWidth, 220, "valid width is preserved")
    }

    TestRunner.add("sidebarWidth survives store round-trip") {
        let store = try ClipboardStore(inMemory: true)
        var prefs = try store.preferences()
        expectEqual(prefs.sidebarWidth, 200, "fresh store defaults to 200")

        prefs.sidebarWidth = 240
        try store.setPreferences(prefs)

        let reloaded = try store.preferences()
        expectEqual(reloaded.sidebarWidth, 240, "persisted sidebarWidth is restored")

        prefs.sidebarWidth = 175
        try store.setPreferences(prefs)

        let reloadedB = try store.preferences()
        expectEqual(reloadedB.sidebarWidth, 175, "updated sidebarWidth is restored")
    }

    TestRunner.add("sanitized preferences clamps sidebarWidth") {
        var prefs = Preferences.defaultValue
        prefs.sidebarWidth = 999
        let sanitizedHigh = prefs.sanitized()
        expectEqual(sanitizedHigh.sidebarWidth, 260)

        prefs.sidebarWidth = 20
        let sanitizedLow = prefs.sanitized()
        expectEqual(sanitizedLow.sidebarWidth, 160)
    }
}

// MARK: - Per-tab sidebar icons

/// The icon store and the row content rules the sidebar redesign fixed. None of
/// these need a window server, so they run in every environment.
func registerSidebarTabIconTests() {
    TestRunner.currentSuite = "Sidebar Tab Icons"

    TestRunner.add("the default icon is the capture arrow for the capture tab and tray for every other tab") {
        expectEqual(
            ClipboardTab(name: "Notes", isDefault: true).resolvedIconName,
            "arrow.down.to.line",
            "the capture tab's default stays the download arrow"
        )
        expectEqual(
            ClipboardTab(name: "Notes").resolvedIconName,
            "tray",
            "every other tab's default stays the tray"
        )
    }

    TestRunner.add("the picker library is a 6-column grid of 24 distinct symbols the system can draw") {
        expectEqual(TabIcon.library.count, 24, "the grid holds 24 symbols")
        expectEqual(TabIcon.gridColumns, 6, "the grid is 6 columns wide")
        expectEqual(Set(TabIcon.library).count, 24, "the library must not repeat a symbol")
        for symbol in TabIcon.library {
            expect(
                NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil,
                "\(symbol) must be a symbol this system can draw"
            )
        }
    }

    TestRunner.add("a chosen icon is stored on its own tab and survives a reopen") {
        let directory = try Fixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("history.sqlite").path

        let store = try ClipboardStore(path: path)
        let capture = try store.defaultTab()
        expectNotNil(capture, "the initial tab must exist")
        let other = try store.insertTab(ClipboardTab(name: "Reading"))

        var starred = try unwrap(store.tab(id: other.id), "the new tab must be readable")
        starred.icon = "star"
        try store.updateTab(starred)

        let reopened = try ClipboardStore(path: path)
        expectEqual(try reopened.tab(id: other.id)?.icon, "star", "the chosen symbol is stored on the tab")
        expectEqual(
            try reopened.tab(id: other.id)?.resolvedIconName,
            "star",
            "the row draws the chosen symbol"
        )
        expectEqual(
            try reopened.tab(id: capture?.id ?? 0)?.icon,
            nil,
            "another tab keeps its own icon"
        )
    }

    TestRunner.add("the capture tab can replace its icon and stays the capture tab") {
        let store = try ClipboardStore(inMemory: true)
        let capture = try unwrap(try store.defaultTab(), "the initial tab must exist")

        var updated = capture
        updated.icon = "lightbulb"
        try store.updateTab(updated)

        let stored = try unwrap(try store.tab(id: capture.id), "the capture tab must still be readable")
        expectEqual(stored.resolvedIconName, "lightbulb", "the capture tab draws its own icon")
        expect(stored.isDefault, "changing the icon must not move the capture tab")
    }

    TestRunner.add("an unknown symbol falls back to tray, capture tab or not") {
        expectEqual(TabIcon.resolve(stored: "no.such.symbol", isCaptureTab: false), "tray")
        expectEqual(
            TabIcon.resolve(stored: "no.such.symbol", isCaptureTab: true),
            "tray",
            "an unknown symbol falls back to tray even on the capture tab"
        )
        expectEqual(TabIcon.resolve(stored: "", isCaptureTab: false), "tray", "an empty name is the default")
    }

    TestRunner.add("choosing the default changes nothing but the icon") {
        let store = try ClipboardStore(inMemory: true)
        let folder = try Fixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tab = try store.insertTab(ClipboardTab(name: "Shared", syncFolder: folder.path))

        var updated = tab
        updated.icon = "tag"
        try store.updateTab(updated)
        expectEqual(try store.tab(id: tab.id)?.resolvedIconName, "tag", "the chosen icon applies")

        // Back to the default: the row draws the default icon again and every
        // other property is exactly what it was.
        updated.icon = nil
        try store.updateTab(updated)
        let restored = try unwrap(try store.tab(id: tab.id), "the tab must still be readable")
        expectEqual(restored.icon, nil, "the default stores no symbol")
        expectEqual(restored.resolvedIconName, tab.resolvedIconName, "the default icon is what the tab started with")
        expectEqual(restored.name, tab.name, "the default must not rename the tab")
        expectEqual(restored.position, tab.position, "the default must not reorder the tab")
        expectEqual(restored.isDefault, tab.isDefault, "the default must not change the capture tab")
        expectEqual(restored.syncFolder, tab.syncFolder, "the default must not change the sync mapping")
    }

    TestRunner.add("a tab icon never reaches the tab's sync folder") {
        let folder = try Fixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try ClipboardStore(inMemory: true)
        let tab = try store.insertTab(ClipboardTab(name: "Synced", syncFolder: folder.path))

        var updated = tab
        updated.icon = "heart"
        try store.updateTab(updated)

        let contents = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        expectEqual(contents, [], "an icon is local: it must not create or change a file in the sync folder")
        expectEqual(try store.tab(id: tab.id)?.icon, "heart", "the icon is still stored locally")
    }

    TestRunner.add("a selected row's icon switches from the accent to the label colour") {
        expectEqual(
            SidebarTabRow.iconColor(isSelected: false, accent: DesignTokens.Colors.selection),
            DesignTokens.Colors.selection,
            "an unselected row draws its icon in the accent"
        )
        expectEqual(
            SidebarTabRow.iconColor(isSelected: true, accent: DesignTokens.Colors.selection),
            DesignTokens.Colors.label,
            "a selected row draws its icon in the system's emphasized label colour"
        )
        expectNotEqual(
            SidebarTabRow.iconColor(isSelected: true, accent: DesignTokens.Colors.selection),
            DesignTokens.Colors.selection,
            "the icon must never sit on the accent selection fill in the accent colour"
        )
    }

    TestRunner.add("a version-9 database without the icon column still opens and reads as the default icon") {
        let directory = try Fixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("history.sqlite").path

        let rawDB = try SQLiteDatabase(path: path)
        rawDB.userVersion = 9
        try rawDB.execute("""
            CREATE TABLE tabs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                position INTEGER NOT NULL,
                is_default INTEGER NOT NULL DEFAULT 0,
                sync_folder TEXT
            );
            CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
            CREATE TABLE entries (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                created_at REAL NOT NULL,
                position REAL NOT NULL DEFAULT 0,
                pinned INTEGER NOT NULL DEFAULT 0,
                tab_id INTEGER NOT NULL DEFAULT 0,
                note TEXT NOT NULL DEFAULT '',
                locally_edited INTEGER NOT NULL DEFAULT 0,
                last_imported_fingerprint TEXT NOT NULL DEFAULT '',
                sync_updated_at REAL NOT NULL DEFAULT 0,
                fingerprint TEXT NOT NULL
            );
            CREATE TABLE flavours (
                entry_id INTEGER NOT NULL,
                item_index INTEGER NOT NULL,
                type TEXT NOT NULL,
                data BLOB NOT NULL,
                compressed INTEGER NOT NULL DEFAULT 0,
                PRIMARY KEY (entry_id, item_index, type)
            );
            CREATE TABLE written_sync_stems (
                stem TEXT NOT NULL,
                folder TEXT NOT NULL,
                written_at REAL NOT NULL,
                entry_id INTEGER,
                tab_id INTEGER,
                PRIMARY KEY (stem, folder)
            );
            CREATE VIRTUAL TABLE search_fts USING fts5(text, tokenize='trigram');
        """)
        try rawDB.execute("INSERT INTO tabs (id, name, position, is_default, sync_folder) VALUES (1, 'Old', 1, 1, NULL)")
        try rawDB.execute("INSERT INTO tabs (id, name, position, is_default, sync_folder) VALUES (2, 'Older', 2, 0, NULL)")

        let store = try ClipboardStore(path: path)
        expectEqual(store.database.userVersion, ClipboardStore.currentSchemaVersion, "the old database migrates to the current schema")
        expectEqual(store.database.userVersion, 10, "the icon column is schema version 10")

        let tabs = try store.tabs()
        expectEqual(tabs.count, 2, "the old tabs survive the migration")
        expectEqual(tabs.first?.icon, nil, "an old tab has no icon")
        expectEqual(tabs.first?.resolvedIconName, "arrow.down.to.line", "the old capture tab draws the default arrow")
        expectEqual(tabs.last?.resolvedIconName, "tray", "an old tab draws the default tray")

        // The migrated database accepts an icon like any other.
        var updated = try unwrap(tabs.last, "the second tab must exist")
        updated.icon = "bookmark"
        try store.updateTab(updated)
        expectEqual(try store.tab(id: updated.id)?.resolvedIconName, "bookmark", "the migrated column stores an icon")
    }

    TestRunner.add("a version-10 database that lost its icon column recovers it on open") {
        let directory = try Fixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("history.sqlite").path

        let store = try ClipboardStore(path: path)
        let tab = try store.insertTab(ClipboardTab(name: "Kept"))
        try store.database.execute("ALTER TABLE tabs DROP COLUMN icon")

        let reopened = try ClipboardStore(path: path)
        expectEqual(reopened.database.userVersion, 10, "the store stays at schema version 10")
        let tabs = try reopened.tabs()
        let recovered = try unwrap(tabs.first { $0.id == tab.id }, "the stored tab must survive reopening")
        expectEqual(recovered.name, "Kept", "the other tab columns are untouched")
        expectEqual(recovered.icon, nil, "the recovered column reads as the default icon")
    }

    TestRunner.add("the sidebar row reads its name, entry count, and capture state") {
        let capture = ClipboardTab(name: "Inbox", isDefault: true)
        let other = ClipboardTab(name: "Reading")
        expectEqual(
            SidebarTabRow.accessibilityLabel(for: capture, count: 0, language: .english),
            "Inbox, 0 items, capture tab",
            "the capture row says so in its accessibility label"
        )
        expectEqual(
            SidebarTabRow.accessibilityLabel(for: other, count: 1, language: .english),
            "Reading, 1 item",
            "an ordinary row is read by its name and its singular count"
        )
        expectEqual(
            SidebarTabRow.accessibilityLabel(for: other, count: 12, language: .english),
            "Reading, 12 items",
            "the entry count is part of what VoiceOver reads"
        )
        expectEqual(
            SidebarTabRow.accessibilityLabel(for: capture, count: 12, language: .simplifiedChinese),
            "Inbox，12 个条目，捕获标签页",
            "the count and the capture state are localized"
        )
    }
}
