// Pause Clipboard Capture: the status-bar checkbox, the paused menu-bar symbol,
// and the precedence the pause has over every other capture rule.
//
// The pasteboard is never read while capture is paused, so "nothing was
// captured" is proven twice: no row, no sync file, and no pasteboard payload
// read at all. The read count comes from a pasteboard item data provider, the
// only place on a real `NSPasteboard` where a read is observable.

import AppKit
import Foundation

/// What the watcher reported, collected outside the fixture so the watcher's
/// callbacks can be installed before the fixture is fully initialised.
@MainActor
private final class CapturePauseState {
    var logs: [String] = []
    var captures: [ClipboardEntry] = []
    var apiKeyBlockedCount = 0
    /// The payload reads the capture path performed on the pasteboard.
    var pasteboardReads = 0
    var frontmost: SourceApplication?
}

/// Receives `data(forType:)` requests for a pasteboard item and counts them, so
/// a capture that reads nothing can be told apart from one that reads and then
/// drops what it read.
@MainActor
private final class CountingPasteboardProvider: NSObject, NSPasteboardItemDataProvider {
    private let payload: String
    private let state: CapturePauseState

    init(payload: String, state: CapturePauseState) {
        self.payload = payload
        self.state = state
    }

    func pasteboard(
        _ pasteboard: NSPasteboard?,
        item: NSPasteboardItem,
        provideDataForType type: NSPasteboard.PasteboardType
    ) {
        // The watcher reads the pasteboard on the main queue, which is where
        // every test drives it, so updating the count here is safe.
        MainActor.assumeIsolated {
            state.pasteboardReads += 1
            item.setString(payload, forType: type)
        }
    }
}

/// A synthetic AI-service key shape, built rather than typed out so no live
/// credential ever appears here.
private func syntheticOpenAIKey() -> String {
    let alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    var body = ""
    var index = alphabet.startIndex
    while body.count < 48 {
        body.append(alphabet[index])
        index = alphabet.index(after: index)
        if index == alphabet.endIndex { index = alphabet.startIndex }
    }
    return "sk-" + body
}

/// A real watcher on a private pasteboard, backed by a real store, so the pause
/// can be proven end to end without the user's pasteboard or a window server.
@MainActor
private final class CapturePauseFixture {
    let store: ClipboardStore
    let history: ClipboardHistory
    let pasteboard: NSPasteboard
    let watcher: ClipboardWatcher
    private let state: CapturePauseState
    /// The last provider, so the pasteboard's lazy read still finds it.
    private var retainedProvider: CountingPasteboardProvider?

    var logs: [String] { state.logs }
    var captures: [ClipboardEntry] { state.captures }
    var apiKeyBlockedCount: Int { state.apiKeyBlockedCount }
    /// The payload reads the capture path performed on the pasteboard.
    var pasteboardReads: Int { state.pasteboardReads }

    init(source: SourceApplication = SourceApplication(bundleIdentifier: "com.apple.finder", name: "Finder")) throws {
        let store = try ClipboardStore(inMemory: true)
        let history = ClipboardHistory(store: store)
        let pasteboard = NSPasteboard(name: .init("copyqmac-pause-test-\(UUID().uuidString)"))
        pasteboard.clearContents()
        let state = CapturePauseState()
        state.frontmost = source

        let watcher = ClipboardWatcher(
            history: history,
            pasteboard: pasteboard,
            frontmostApplication: { state.frontmost },
            ownBundleIdentifier: "local.copyqmac.app",
            logMessage: { state.logs.append($0) }
        )
        watcher.noteActivation(source)
        watcher.onCapture = { state.captures.append($0) }
        watcher.onAPIKeyCaptureBlocked = { state.apiKeyBlockedCount += 1 }

        self.store = store
        self.history = history
        self.pasteboard = pasteboard
        self.watcher = watcher
        self.state = state
    }

    func setPause(_ paused: Bool) throws {
        var preferences = try store.preferences()
        preferences.capturePaused = paused
        try store.setPreferences(preferences)
    }

    func setExclusions(_ rules: [CaptureExclusionRule]) throws {
        var preferences = try store.preferences()
        preferences.captureExclusions = rules
        try store.setPreferences(preferences)
    }

    func setFrontmost(_ bundleIdentifier: String, name: String? = nil) {
        state.frontmost = SourceApplication(
            bundleIdentifier: bundleIdentifier,
            name: name ?? bundleIdentifier
        )
    }

    /// Copies text through a counting data provider, so the watcher's read of it
    /// is visible in `pasteboardReads`.
    func copy(_ text: String) {
        let provider = CountingPasteboardProvider(payload: text, state: state)
        let item = NSPasteboardItem()
        item.setDataProvider(provider, forTypes: [.string])
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
        retainedProvider = provider
    }

    /// Polls once and lets the deferred capture decision run.
    func poll() {
        watcher.pollNow()
        drainMainQueue()
    }

    func drainMainQueue() {
        for _ in 0..<4 {
            RunLoop.main.run(until: Date())
        }
    }

    func entryCount() throws -> Int {
        try store.count()
    }
}

func registerCapturePauseTests() {
    TestRunner.currentSuite = "CapturePause"

    TestRunner.add("a paused capture stores nothing and reads no pasteboard payload") {
        MainActor.assumeIsolated {
            do {
                let fixture = try CapturePauseFixture()
                try fixture.setPause(true)

                fixture.copy("payload copied while paused 4f21")
                fixture.poll()

                expectEqual(try fixture.entryCount(), 0, "no row is created")
                expectEqual(fixture.captures.count, 0, "the capture callback never runs")
                expectEqual(fixture.pasteboardReads, 0, "the pasteboard payload is never read")
                expect(
                    fixture.logs.contains { $0.contains("clipboard capture is paused") },
                    "the skip names the pause"
                )
                expect(
                    !fixture.logs.contains { $0.contains("4f21") },
                    "no log line contains the payload"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("pause outranks the ignore list and unpausing restores it") {
        MainActor.assumeIsolated {
            do {
                // The source app is on the ignore list the whole time, so a
                // capture that happens anyway could only come from the pause
                // being decided before any rule.
                let fixture = try CapturePauseFixture(
                    source: SourceApplication(
                        bundleIdentifier: "com.example.private",
                        name: "Example Private"
                    )
                )
                let ignored = CaptureExclusionRule(
                    bundleIdentifier: "com.example.private",
                    name: "Example Private"
                )
                try fixture.setExclusions([ignored])
                try fixture.setPause(true)

                fixture.copy("paused from an app the ignore list covers 9911")
                fixture.poll()
                expectEqual(try fixture.entryCount(), 0, "the pause skips it")
                expectEqual(fixture.pasteboardReads, 0, "no rule is consulted and nothing is read")
                expect(
                    fixture.logs.contains { $0.contains("clipboard capture is paused") },
                    "the pause is the reason that is reported"
                )
                expect(
                    !fixture.logs.contains { $0.contains("excluded application com.example.private") },
                    "the ignore list is not consulted at all while paused"
                )

                try fixture.setPause(false)

                // The ignore list decides again, exactly as before the pause.
                fixture.copy("ignored after resuming 5522")
                fixture.poll()
                expectEqual(try fixture.entryCount(), 0, "the ignore list still skips its app")
                expect(
                    fixture.logs.contains { $0.contains("excluded application com.example.private") },
                    "the skip names the matched rule again"
                )

                // Emptying the list restores capture from the same app, so the
                // pause left nothing else behind.
                try fixture.setExclusions([])
                fixture.copy("captured after resuming 7733")
                fixture.poll()
                expectEqual(try fixture.entryCount(), 1, "capture works again once the rule is gone")
                expectEqual(fixture.captures.count, 1, "the capture callback runs again")
                expectEqual(fixture.pasteboardReads, 1, "the capture reads the pasteboard once")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("resuming does not backfill the change made while paused") {
        MainActor.assumeIsolated {
            do {
                let fixture = try CapturePauseFixture()
                try fixture.setPause(true)

                fixture.copy("changed while paused 8a1c")
                fixture.poll()
                expectEqual(try fixture.entryCount(), 0, "the paused change is not stored")

                try fixture.setPause(false)
                fixture.poll()
                expectEqual(try fixture.entryCount(), 0, "resuming captures nothing that was already there")
                expectEqual(fixture.pasteboardReads, 0, "resuming does not read the paused clipboard")

                fixture.copy("the next change 2b6d")
                fixture.poll()
                expectEqual(try fixture.entryCount(), 1, "resuming captures the next change")
                expectEqual(
                    FlavourDecoder.plainText(from: fixture.captures.first?.flavours ?? []),
                    "the next change 2b6d",
                    "the stored entry is the change made after resuming"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("a paused capture never runs the API-key guard") {
        MainActor.assumeIsolated {
            do {
                let fixture = try CapturePauseFixture()
                try fixture.setPause(true)

                fixture.copy(syntheticOpenAIKey())
                fixture.poll()

                expectEqual(fixture.apiKeyBlockedCount, 0, "the guard cannot fire without a read")
                expectEqual(try fixture.entryCount(), 0, "no row is created")
                expectEqual(fixture.pasteboardReads, 0, "the key is never read")
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }

    TestRunner.add("the capture pause defaults to off, persists, and survives an older blob") {
        do {
            let store = try ClipboardStore(inMemory: true)
            var preferences = try store.preferences()
            expectEqual(preferences.capturePaused, false, "capture starts running")

            preferences.capturePaused = true
            try store.setPreferences(preferences)
            expectEqual(try store.preferences().capturePaused, true, "the pause is read back on the next launch")

            preferences.capturePaused = false
            try store.setPreferences(preferences)
            expectEqual(try store.preferences().capturePaused, false, "resuming is persisted too")

            let legacy = Data(#"{"defaultMaxItems":500,"hotKeyKeyCode":9,"hotKeyModifiers":2048}"#.utf8)
            expectEqual(
                try JSONDecoder().decode(Preferences.self, from: legacy).capturePaused,
                false,
                "a blob written before this switch existed keeps capturing"
            )
        } catch {
            TestRunner.fail("threw \(error)")
        }
    }

    TestRunner.add("the checkmark and the menu-bar symbol follow the same pause flag") {
        MainActor.assumeIsolated {
            do {
                let history = ClipboardHistory(store: try ClipboardStore(inMemory: true))
                let model = AppModel(history: history, isAccessibilityTrusted: { true })
                let actions = AppActions(model: model, windowController: nil, presentPreferences: {})
                let menu = StatusMenuBuilder.build(actions: actions)

                expectEqual(
                    menu.capturePauseItem.title,
                    "Pause Clipboard Capture",
                    "the checkbox keeps one title and reports state through its checkmark"
                )
                _ = actions.validateMenuItem(menu.capturePauseItem)
                expectEqual(menu.capturePauseItem.state, .off, "capture runs before the pause")
                expectEqual(
                    StatusItemNotice.restingSymbolName(isCapturePaused: model.preferences.capturePaused),
                    "clipboard"
                )

                actions.toggleCapturePauseAction(nil)
                _ = actions.validateMenuItem(menu.capturePauseItem)

                expectEqual(model.preferences.capturePaused, true, "the command pauses capture")
                expectEqual(menu.capturePauseItem.state, .on, "pausing checks the item")
                expectEqual(
                    StatusItemNotice.restingSymbolName(isCapturePaused: model.preferences.capturePaused),
                    "clipboard.fill",
                    "the menu-bar symbol changes with the same flag"
                )
                expectEqual(
                    StatusItemNotice.restingSymbolAccessibilityDescription(
                        isCapturePaused: true,
                        language: .english
                    ),
                    "Clipboard history (capture paused)",
                    "the paused symbol says so to VoiceOver"
                )
                expectEqual(
                    StatusItemNotice.restingSymbolAccessibilityDescription(
                        isCapturePaused: true,
                        language: .simplifiedChinese
                    ),
                    "剪贴板历史（采集已暂停）",
                    "the paused symbol is labelled in the selected language"
                )

                actions.toggleCapturePauseAction(nil)
                _ = actions.validateMenuItem(menu.capturePauseItem)

                expectEqual(model.preferences.capturePaused, false, "the same command resumes capture")
                expectEqual(menu.capturePauseItem.state, .off, "resuming unchecks the item")
                expectEqual(
                    StatusItemNotice.restingSymbolName(isCapturePaused: model.preferences.capturePaused),
                    "clipboard",
                    "resuming restores the outline clipboard"
                )
                expectEqual(
                    StatusItemNotice.restingSymbolAccessibilityDescription(
                        isCapturePaused: false,
                        language: .english
                    ),
                    "Clipboard history",
                    "resuming restores the ordinary label"
                )
            } catch {
                TestRunner.fail("threw \(error)")
            }
        }
    }
}
