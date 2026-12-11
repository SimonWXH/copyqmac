# Building, testing, and running

## Requirements

- macOS 26 or later.
- The Xcode Command Line Tools (`xcode-select --install`). A full Xcode
  installation is not required: the Command Line Tools ship the Swift compiler
  and the macOS 26 SDK, which is enough to compile, assemble, code-sign, and run
  a SwiftUI application locally.

Verified on this machine:

```
swift 6.3.3 (swiftlang-6.3.3.1.3), target arm64-apple-macosx26.0
macOS SDK 26.5 at /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk
codesign, iconutil, sqlite3 (3.51.0, FTS5 with the trigram tokenizer)
Liquid Glass surface API (.glassEffect)
typecheck against this SDK
```

## No Apple Developer account needed

Local personal use needs no Apple Developer Program membership and no Team ID.
Local builds sign with a self-signed certificate when one is installed in the
keychain, and an app bundle can always be signed ad hoc:

```sh
codesign --force --sign - CopyQmac.app
```

An Apple ID is only needed to download Xcode from the App Store. A paid
Developer Program membership is only needed for notarization, which is what
would spare downloaders the first-launch authorization. The project has no
membership, so published releases stay ad-hoc signed and unnotarized - see
[First-launch authorization](#first-launch-authorization-ad-hoc-signed-builds).

## Commands

```sh
make build   # compiles app/ and core/ into CopyQmac.app
make run     # launches the built app
make test    # runs the headless test suites and re-asserts a built bundle
make dmg     # packages build/CopyQmac.app into a compressed disk image
make clean   # removes build/ and .build/
```

`make build` compiles `core/*.swift`, `core/CopyQSync/Sources/CopyQSync/*.swift`,
and `app/*.swift` with `swiftc` against the macOS 26 SDK, copies the binary into
a bundle with a hand-written `Info.plist` (`LSUIElement` is true so the app lives
in the menu bar without a Dock icon while no window is open), prunes and installs
app resources from `resources/` into `Contents/Resources` (asserting that the
staged resources are exactly the tree's, so neither a file the tree no longer
has, nor a source resource that failed to copy or whose bundled copy differs
from it, reaches the signature), and signs the bundle last (with the local
`CODESIGN_IDENTITY` when it is installed in the keychain, or ad hoc otherwise,
see [Granting Accessibility](#granting-accessibility)). The app and
test binaries link the system zlib (`-lz`) for flavour compression; macOS ships
it, so nothing extra needs installing. The binary is staged outside the bundle
first so the `.dSYM` is not sealed inside the signed app. `make run` opens the
finished bundle through LaunchServices.

### Installing the app

To install or update the app in `/Applications`, copy the built bundle. Always
remove any existing destination bundle before copying so `ditto` does not merge
into stale bundle contents from a previous build:

```sh
make build
rm -rf /Applications/CopyQmac.app
ditto build/CopyQmac.app /Applications/CopyQmac.app
```

### Launching the app (and why it matters)

Launch the bundle, not the binary inside it:

```sh
make run                     # runs `open build/CopyQmac.app`
open build/CopyQmac.app      # equivalent, without rebuilding
```

Launch at login is registered from Preferences through
`SMAppService.mainApp`, so it also needs the app to run from its bundle. macOS
may ask the user to allow the entry under System Settings ▸ General ▸ Login
Items; a registration failure is reported in the window's notice banner and does
not stop the app from working.

`build/CopyQmac.app/Contents/MacOS/CopyQmac` starts too, but it runs as a child
of the shell rather than as its own application. The process then inherits the
terminal's permissions: if the terminal has Accessibility, so does the app for
that session, macOS never asks, and no `CopyQmac` entry is created in System
Settings. Opening the bundle is what makes the app its own TCC client, which is
the only way it can be listed in System Settings ▸ Privacy & Security ▸
Accessibility and be granted automatic paste-back.

The bundle identity in `app/Info.plist` is what LaunchServices and TCC record:
`CFBundleIdentifier` is `local.copyqmac.app`, `CFBundleExecutable` is `CopyQmac`
(matching the binary the Makefile installs), `CFBundlePackageType` is `APPL`, and
`CFBundleName`/`CFBundleDisplayName` are `CopyQmac`. Keep those in step with
`APP_NAME` in the Makefile if either is ever renamed.

### Granting Accessibility

Automatic paste-back needs Accessibility permission. Everything needed is in
the app:

1. The first time you paste an entry while the permission is missing, macOS
   shows its own "CopyQmac would like to control this computer using
   accessibility features" dialog. Say yes there, or open System Settings.
2. Either way `CopyQmac` now appears in System Settings ▸ Privacy & Security ▸
   Accessibility; switch it on. While the permission is missing, the sidebar's
   Accessibility indicator stays orange; clicking it shows the dialog again and
   opens that pane.
3. Paste again. Until the toggle is on, the entry is still put on the clipboard
   and the window's banner explains that a manual ⌘V works instead. The banner
   fades out after a few seconds; the sidebar indicator stays as the persistent
   reminder.

Once granted, the app re-reads the trust state when it becomes active
and at each paste, so the orange banner and the sidebar indicator disappear
without restarting the app. A paste that actually posts
its synthetic Command-V also counts as trust for the rest of the launch: the
notice is retired and no further system dialog is requested, even if macOS keeps
reporting the build as untrusted.

Under ad-hoc signing (for example, downloaded releases or builds without a local
signing certificate), the grant is recorded against the ad-hoc code signature, so
it belongs to the exact binary that was in the pane when it was granted. Every
ad-hoc `make build` (or app update) produces a new binary, and macOS keeps
showing the old entry switched on while refusing the new one. Toggling that old
entry off and on does **not** transfer the grant to the new binary. Re-establish
it by removing and re-adding the app:

1. Open System Settings ▸ Privacy & Security ▸ Accessibility.
2. Select **CopyQmac** and remove it with the **−** button.
3. Add the app back with **+** and choose `/Applications/CopyQmac.app` (or click
   the app's **Accessibility permission not granted** sidebar indicator, which
   registers the current binary and opens the pane).
4. Return to the app; the orange banner clears once the window is active or on
   the next paste, and the sidebar indicator goes with it.

The orange banner explains the remove-and-add path, distinguishes the case where
the switch already looks on, and has a button to the pane. It fades out after a
few seconds; while the permission is still missing, the sidebar indicator stays
orange as the persistent explanation.

When `CODESIGN_IDENTITY` (default `CopyQmac Local Code Signing`) is installed in
the keychain, `make build` signs with it, so the designated requirement stays
constant across rebuilds and ordinary reinstalls preserve the Accessibility
grant. If a previously installed `/Applications/CopyQmac.app` was signed ad hoc,
switching to the identity-signed build for the **first** time still requires
the one-time remove-with-**−** and add-with-**+** above because the existing
grant belongs to the old ad-hoc signature. Recreating the certificate - for
example after it expires - also produces a new leaf and therefore a new code
identity, so it costs that same one-time remove-and-add. Without that
certificate in the keychain, as on a fresh clone or a CI runner, the default
build falls back to ad-hoc signing by design and prints that it did. If a
certificate matching `CODESIGN_IDENTITY` (including the default name) is
present in the keychain but expired, revoked, or rejected, or if
`CODESIGN_IDENTITY` was overridden to a missing identity, the build fails
instead of silently dropping to ad-hoc and losing the grant.
`make CODESIGN_IDENTITY=- build` selects ad-hoc signing explicitly.

#### Acceptance builds must use the local identity

Every acceptance or delivery-verification build on this machine - the build
installed into `/Applications` and checked for the Accessibility grant and
automatic paste-back - must be signed with the existing
`CopyQmac Local Code Signing` identity:

```sh
make CODESIGN_IDENTITY='CopyQmac Local Code Signing' build
```

Passing the identity explicitly makes the build fail instead of falling back
when the certificate is missing or unusable, so an acceptance build can never
silently become ad hoc. Never use an ad-hoc artifact
(`make CODESIGN_IDENTITY=- build`, or a default build on a machine without
the certificate) for delivery verification: its designated requirement
changes every rebuild, macOS keeps the old Accessibility entry switched on
while refusing the new binary, and the grant has to be removed and re-added
in System Settings each time. The ad-hoc fallback stays for fresh clones and
CI runners, and published `.dmg` releases stay ad-hoc by design; neither is
an acceptance build. If the local identity is missing, stop and report it
instead of verifying with an ad-hoc build; creating a replacement identity
is the one-time procedure below, done in Keychain Access by the user.

No agent, script, or CI job may run `tccutil reset` or any other
whole-machine TCC or permission reset. If the grant does not cover the
installed binary, stop and report it; only the user changes permissions, by
removing and re-adding CopyQmac (or toggling it) in System Settings ▸
Privacy & Security ▸ Accessibility.

#### Creating a local signing identity

To create the self-signed `CopyQmac Local Code Signing` identity once on a
machine:

1. Open **Keychain Access** ▸ **Certificate Assistant** ▸ **Create a
   Certificate…**, name it `CopyQmac Local Code Signing`, set **Identity Type**
   to `Self Signed Root`, set **Certificate Type** to `Code Signing`, and set
   **Valid for** to a long period such as 3650 days (or generate a self-signed
   cert with `basicConstraints=CA:FALSE`,
   `keyUsage=critical,digitalSignature`, `extendedKeyUsage=critical,codeSigning`
   via `openssl req -x509 -days 3650 …`, export it with
   `openssl pkcs12 -export …`, and import that `.p12` into `login.keychain-db`
   with `security import … -T /usr/bin/codesign`). An
   expired certificate stops `make build`; a replacement certificate is a new
   code identity, so the long validity is what keeps the grant stable.
2. Leave its trust settings at the default: it does **not** have to be marked
   trusted in Keychain Access - signing with an untrusted self-signed certificate
   still succeeds and `codesign --verify --strict` still passes.
3. Confirm it is present with
   `security find-identity -p codesigning | grep "CopyQmac Local Code Signing"`
   (omit `-v`, which hides untrusted self-signed certificates).

A terminal that already has Accessibility is the other way this can look broken:
such an app inherits the trust, so macOS never prompts - see
[Launching the app](#launching-the-app-and-why-it-matters).

`build/` is ignored by git.

### Variables

The Makefile accepts `TARGET`, `SDK`, `SWIFTC`, `CODESIGN`, `CODESIGN_IDENTITY`,
and `ARCH` overrides. The toolchain defaults derive from `uname -m` and
`xcrun --show-sdk-path`; `CODESIGN_IDENTITY` defaults to the
`CopyQmac Local Code Signing` certificate name.

## Release flow and packaging

### Versioning

The single source of truth for the application version is the `VERSION` file at
the repository root. During `make build`, the version string from `VERSION` is
stamped into the application bundle's `Info.plist` as both
`CFBundleShortVersionString` and `CFBundleVersion`. The application version is
not repeated anywhere else in the tree.

The application's About panel (`orderFrontStandardAboutPanel`) displays this
version string read directly from the bundle, matching the release downloaded by
the user.

### Disk image (.dmg) packaging

`make dmg` packages `build/CopyQmac.app` into a compressed disk image:

```sh
make dmg
```

This creates a staging directory containing `CopyQmac.app` (re-signed ad hoc
before packaging so local builds do not leak a personal signing identity into
`.dmg` artifacts) and a symlink to `/Applications`, then invokes `hdiutil create`
with the `UDZO` format to produce `build/CopyQMac-<version>.dmg`. `make dmg-path`
prints that path without building anything; the release workflow reads it from
there instead of recomputing the file name from `VERSION`.

### Release workflow (GitHub Actions)

Releases are published automatically by `.github/workflows/release.yml`
whenever a tag matching `v*` is pushed:

1. The runner checks out the repository.
2. Fails the job unless the tag minus its leading `v` equals `VERSION`, so bump
   `VERSION` before tagging.
3. Runs `make test` and `make build`.
4. Packages the disk image with `make dmg`.
5. Creates a GitHub Release for the tag using `gh release create`, attaches
   `CopyQMac-<version>.dmg`, marks the release as a **pre-release** (beta), and
   uses the notes in `.github/release-notes.md`, which explain the ad-hoc
   signature and first-launch steps.

### First-launch authorization (ad-hoc signed builds)

Because the project does not use a paid Apple Developer account, releases are
ad-hoc signed and unnotarized, so macOS blocks the first launch of a downloaded
build; the exact authorization steps live in `.github/release-notes.md`, which is
the body of every release.

## Tests

The tests are a plain executable rather than XCTest, because XCTest and
swift-testing both ship with Xcode and this machine has only the Command Line
Tools. `tests/` contains a small assertion harness and the suites:

- flavour decoding (text encodings, HTML/RTF text extraction, JavaScript-style
  `\uXXXX` escapes and their surrogate pairs, images, file URLs)
- capture model (fingerprints, item structure, relative time, SHA-256 vectors)
- dedupe and history bounds (consecutive duplicates, global limit, pinning)
- store round-trip (every flavour, reopen, migration, at-rest compression,
  damaged-row isolation, mutations)
- search (trigram, short-query fallback, CJK, wildcards, FTS syntax safety)
- tabs, notes, global limits, preferences, and schema migrations
- item text editing and new items: editor seed and preview fallback, flavour
  rewriting and preservation, validation, in-place save identity and
  locally-edited marking, menu and sheet gating, and the hidden-filter notice
- styled editing of HTML and RTF items: the representability rules, including a
  paragraph whose base writing direction is not left or natural and an RTF font
  family the writer cannot record (non-ASCII) keeping the plain editor while
  the same family stays editable in HTML, the writer round trip that keeps an
  untouched save a byte-for-byte no-op, the five toolbar commands and their key
  equivalents, the caret style when an item opens, colour handling across copy
  and paste, the paste guard (a picture beside text, a file reference), and a
  payload that names an uninstalled font staying editable because fonts are
  otherwise not validated
- removing an item's style: every formatting spelling (HTML, RTF, RTFD, and
  webarchive, legacy and MIME) dropped while the plain text, the search body,
  the fingerprint, and a non-formatting image payload survive, a
  formatting-only entry refused so no entry is left with zero payloads, the Item
  menu and the row context menu offering the command only for a text entry with
  a formatting carrier and hiding it otherwise, a mixed selection skipping its
  non-qualifying members, a plain row inside that selection stripping nothing,
  and a sync group rewritten under the same stem so CopyQ reads it back as
  plain text, including converging after sync resumes
- entry context and status menus: row context menu (New Item, Edit Item, Activate,
  Copy, Pin/Unpin, Remove with key equivalents), empty-area table menu, and
  status menu items sharing the same action routing and validation rules
- entry drag: standard text, image, and file representations on each row's writer,
  multi-selection and outside-selection rows, unavailable and out-of-range rows,
  the drag-begin delegate rewrite, multi-file and legacy filename payloads,
  legacy and non-PNG rich or image representations, first-item-only rich text,
  custom payload containment, paste-back preserving non-standard flavours, the
  rows a drag reports as its selection (the row under the pointer leading a drag
  that starts on an unselected row, and a drag inside a multi-selection keeping
  all of it), and the drag end clearing the row the press recorded
- entry file promise: the spec a dragged entry can make (a text or rich-text
  entry promising `public.plain-text` named from its sanitised first line, with
  the character and byte caps, separator and control-character cleaning, and
  the `Text.txt` fallback; an image promising its stored format and bytes
  through both MIME and UTI spellings; file, bookkeeping-only, and
  unnamed-payload entries promising nothing), delivery writing the stored
  bytes under the proposed name on an explicit queue with the provider its own
  delegate, and drag-begin attaching one promise per entry beside the internal
  id and the standard types without promising anything for file entries
- tab move wording: the tab context menu and the Tabs menu naming the move in
  both languages (`Move Up`/`Move Down` in the sidebar) while the shortcuts, the
  backward-then-forward order, and the commands themselves stay the same
- tab cycling: `⌃⇥` as the Tabs menu's Next Tab item in both languages, carried
  by the Tab key on Control alone and the only Tab binding in the Tabs menu;
  AppKit's own key-equivalent dispatch walking the tabs forward and
  wrapping at the last one while Shift-Control-Tab resolves to nothing; the
  model refusing to cycle with a single tab; the window's key monitor leaving
  Control-Tab out of both the list keys and the type-to-search text so the menu
  can resolve it; the menu item validating off while an item editor is open, a
  note is being written, or the tab rename field has the keyboard; and a cycle
  that keeps the filter and starts a fresh selection with none of the old tab's
  ids carried across
- multi-selection and bulk actions: the selection maths behind Command-click,
  Shift-click and Shift-arrow ranges, Command-A, and Escape; focus and anchor
  handling; a selection surviving refreshes and clearing on a tab change;
  reorder up/down/top/bottom within each pin group, the order it persists, and
  a capture landing above a block moved into another tab; bulk delete asking
  once and routing every entry's owned group to the trash; history trims
  (capture, preference save, and a move into a fuller tab) deleting exactly the
  rows they trashed; and tab moves through `CopyQSyncRelocation` - the plan and
  its confirmation, rewriting into a destination folder, and trashing when the
  destination has no folder - plus the pin rule a tab move applies: a row that
  changes tab arrives unpinned while one that stays in its tab keeps it, the
  group the move writes or leaves in a shared folder carries the same state, and
  paused sync blocks the move that would clear that pin
- CopyQ sync and format bridge: itemsync folder and .cpq archive import and backup
  export, exact tab syncFolder matching, content deduplication, batch sync folder
  import, protected path safety checks, and pasteboard MIME flavour enrichment
- sync folder field and the unmapped import prompt: the debounced commit
  decision behind the per-tab Sync folder field (the last typed value wins, a
  surrounding-whitespace change writes nothing, a pending draft stays with the
  tab it was typed for, and a focused field keeps the text being typed),
  trimming and empty-means-no-folder, the same paste, pause, blur, and Return
  paths through the shipped row hosted in an unshown window, the import report's
  mapped-tab count, the banner and the delivered alert and picker copy naming
  the tab, a pick that completes after the selection moved still giving the
  folder to the named tab, the refusal when a mapping appeared or the tab is
  gone, and one row per item when adopting a folder that already holds items
- CopyQ sync write-back: live capture write-back to mapped sync folders,
  millisecond collision bumping, the single pause switch, content-edit group
  rewriting without orphans, protected path guards, and rotating sandboxed sync
  log
- CopyQ sync folder watcher: FSEvents watching, group completeness and stability,
  skipping Syncthing `.sync-conflict-` files in both enumeration and event scanning,
  durable echo-loop prevention that still sees upstream edits, data-derived stem
  ownership and content dedupe, newest-wins content updates, discarded-side
  logging, burst handling, and pause/resume gating
- CopyQ sync edit propagation: a local edit rewrites exactly one group under its
  own stem and removes stale files, a newer upstream edit updates the row in
  place, an older local or upstream edit loses with a log line, a migrated
  switches-off tab is bidirectional, and unknown files stay ignored
- CopyQ sync deletion and recovery: owned-group moves into the app trash with
  original names and metadata, non-owning entries left alone, settled upstream
  removal and rewritten-group protection, paused-sync gating, trash summary and
  emptying, one-shot reconciliation reporting and apply, read-only per-tab
  comparison with exact matched/content-difference/missing/folder-extra/
  unresolved/unreadable counts, idempotent second reports, folder read-only proof,
  refusal of a trash path inside a sync folder, tab removal leaving sync files
  untouched, and Clear Tab confirmation
- CopyQ sync resync apply: the identity model (base-name flavour, durable
  `written_sync_stems`, legacy creation-time fallback, multi-group rows, the
  legacy-only flag, and the update stem falling back to a differing stem that
  has a folder item), plan and apply of imports/removals/updates, the app-trash
  archive of removed and replaced payloads, a failed removal archive keeping its
  own row while the others proceed, reconcile keeping its shipped removal
  behaviour, a pending local edit blocking its own removal while the clean rows
  in the same run proceed, an undecodable owned group refused as conflicting,
  unsettled and in-flight groups skipped until they settle, an already-applied
  update reported as already in sync, notes and pins surviving an update, the
  four refused-conflict cases, a missing or unreadable folder failing before any
  row, trash, or file write even for a plan built while the folder existed, the
  writer barrier that settles queued captures and refuses to recreate a removed
  row's group, in-memory stem cache invalidation after each write, paused-sync
  refusal, and the two-step dialog whose default button only reports, which gets
  its report and plan from one comparison on a background task, and whose
  confirmed apply refreshes the visible list
- CopyQ sync write-back restore: planning a tab's entries into its folder
  without touching it, one complete group per entry into an emptied folder with
  unrelated and hidden files kept byte-for-byte, refusal without a sync folder
  and while paused, skipped internal-only, empty, and undecodable rows with
  exact counts, a note-only row written instead of skipped, a kept sibling file
  and pre-existing staging and backup leftovers (including numeric variants)
  surviving byte-for-byte and named in the plan and result, written stems
  recorded so a repeat writes no duplicate, an existing group with different
  content rewritten in place, a legacy-only stem kept when it matches and
  skipped when it differs, a failed write stopping the run and keeping the
  files already written, and the confirmation's counts, skip lines, and
  diagnostics in both languages
- row presentation, thumbnail, and rich-text caches: hits, misses, byte-budget
  LRU bounds, invalidation on change and delete, thumbnail downsampling, rich
  HTML/RTF rendering and appearance adaptation, the full-text line count the
  inspector reads from a cached presentation (counted with the background
  full-text read and carried through the cache), a rich-text miss leaving the
  first frame plain and publishing only on a later main-loop turn, the selected
  entry's read moving ahead of the rows already queued, and a guard that the
  render path never computes a fingerprint
- item text wrapping: primary text wrapping to a fixed row line limit, row heights
  growing with each extra wrapped line and returning to the compact height when
  the column widens again, the same height in light and dark appearance, and
  single-line secondary metadata keeping a row compact in a narrow column
- display and interaction rules that have to hold outside the GUI: file entries
  showing the file name (and being reindexed by name on upgrade), the
  Accessibility prompt policy (asked on the first untrusted attempt, never while
  trusted, and re-armed after a trusted check), an injected trust check
  governing the paste notice, selection changes committing and blurring the note
  editor, search reloads and history eviction keeping note editing attached to a
  visible entry, keys the list keeps while the note editor is focused, which
  row the list has to reveal, quick paste by visible row number (Command digits,
  plain digits in an empty search, and the modifier and editing guards), and
  type-to-search (plain text over the list or an unfocused window starting the
  real filter and focusing the field, whitespace and shifted punctuation staying
  as typed, editors, the filter, the sidebar and mapped keys keeping their own
  behavior, and a window test driving real key events)
- Paste as Plain Text: rich entries reduced to text, multi-item ordering,
  compressed-flavour decoding, the ⇧⌘V key equivalent reaching the action
  through the real menu builder, an image-only entry keeping the item enabled
  and reporting a notice instead of beeping, the global shortcut choosing the
  selected entry while the window is open, stripping the live clipboard when it
  is not, reporting an image-only clipboard (and bringing the window forward so
  the notice is visible), conflict reporting for identical or taken shortcuts,
  and a paste that leaves the stored entry and its rich flavours unchanged.
- Accessibility trust: the prompt policy and the "a paste already worked" latch
  (a successful paste retires the notice for the session, a stale grant switches
  the notice to the remove-and-add text, and a trusted or already-successful
  session is never prompted).
- transient notices, the click-through banner, and the notice strip: the
  banner's few-second lifetime on an injected timer (no test waits on the clock),
  replacement instead of stacked timers, a repeated identical message restarting
  its timer, the close control dismissing at once, the AppKit hit test that sends
  a click on the banner's plate to the list underneath while its own buttons keep
  their clicks, failure notices leaving a notice-strip record plus an app-log
  entry that outlives the banner, and the Accessibility reminder's visibility
  given granted and missing trust including its hand-over from the permission
  banner.
- launch at login: the `SMAppService` status mapping and the toggle behaviour
  (including a failed registration, pending approval, the approval notice being
  retracted once the item is usable, a failure notice and its reason surviving
  refreshes until the requested state is reached, dismissal clearing both, and
  unrelated notices surviving refreshes and toggles) against a mock service, so
  no login item is touched while testing; the launch-source decision that keeps
  a login launch in the menu bar is checked against a synthetic Apple event
- the application menu and the activation policy: the built main menu contains
  the application, File, Edit, Item, Tabs, and Help menus with About opening the
  standard about panel, Quit, and the AppKit help menu, no two items in the
  main, row, or status menus resolve to the same key equivalent (that guard is
  itself checked against AppKit's own key-equivalent
  dispatch), and the policy is regular exactly while an app window is visible and
  accessory again once the last one closes (so the menu bar is drawn and the Dock
  icon is temporary)
- click activation policy: immediate activation on single click when enabled,
  duplicate suppression across rapid clicks and double clicks in the same
  sequence, and reset
- item activation plan and path: the ordered activation plan (copy, paste,
  focus, close, move to top), coherence rules (paste implies focus, failed
  delivery keeps window open), tolerant preferences decoding, and the app's
  activation path (copy-only activation, moving to top, and fallback when
  delivery fails)
- AI-service API-key guard: the detection table and body scan (each service
  shape blocked and named, ordinary prose, short identifiers, and non-AI bearer
  credentials such as a GitHub token or a JWT untouched, UTF-16 flavours read,
  and the specific openings winning over the generic `sk-` row), the capture
  path proving a key is skipped before SQLite and the sync folder while an
  ordinary capture is stored, and the status-item notice's state machine on an
  injected timer: widen and name the skip, replacement and timer restart on a
  second blocked capture, the resting appearance restored on expiry, and a
  language change re-rendering the notice without restarting it
- capture pause: the status-bar checkbox and the menu-bar symbol following one
  persisted preference, a paused capture reading no pasteboard payload at all
  (counted through a pasteboard item data provider) and storing nothing, the
  pause decided ahead of the ignore list with that list deciding again once
  capture resumes, the API-key guard unable to fire while paused, and resuming
  capturing the next change instead of backfilling the paused one
- localization: the English and Simplified Chinese catalog (every key filled in
  both languages, the same key set in both, and no Chinese value left as the
  English text apart from the app name), the language preference round trip and
  its English default, an unrecognized stored language keeping the other
  preferences, the main and status menus built in either language, the status
  strip and settings strings resolving for the selected language (including the
  settings section headers and the Shortcuts pane title), a failure record
  switching with it, the permission banner and its controls
  rendering in it, the runtime mapping of failure and launch-at-login records,
  the relative-time wording for every interval in both languages, the row
  timestamps following a live language switch, a stored Chinese preference
  localizing the rows on launch, a row materialized after a switch using the new
  wording, and localized dialog, file-panel, and Help copy including shortcut
  labels that keep modifier glyphs and translate key names; it also checks the
  main window's toolbar search field, empty states, row help, content-kind
  badge, and text-edit copy, the translated row context menu, and the report
  summaries and notice messages that carry counts, byte sizes, file names, and
  system errors
- appearance and theme accents: the theme preference's system default, tolerant
  decoding (a stored blob without the key and an unrecognized value both keeping
  system), JSON and store round-trips, the System/Light/Dark mapping to the
  standard or Increase Contrast `NSAppearance`, and `AppearanceManager` applying
  a theme to `NSApp` and a window and clearing it again for System; the
  twenty-palette catalog (twenty complete records), the accent palette menu
  offering Follow system plus all twenty palettes in order with a distinct title
  in both languages, every palette's light and dark accent derived against the
  Appendix A stops and ratios, the 20% Increase Contrast convergence, the
  tint-only text accent falling back to the darkest stop or to nil, the published
  text-safe accent beside the tint accent, the system selection's two stops
  derived from a non-blue accent, the palette preference's default,
  tolerant decode, and store round-trip
- theme palette repaint, in `ThemePaletteRepaintTests.swift`: the shipped sidebar
  rows and an item list's pin repainted to the new accent by a palette change,
  measured from the already rendered pixels with no selection change in between
- item row geometry: the card plate's 10 pt side margin and 2 pt vertical
  margin (the 4 pt gap between two cards), the 10 pt corner radius, the plate
  drawn inside the row with the canvas margin left clear, the measured row
  height equal to the card content's, the 135-degree rounded selection fill,
  top specular line, clamped drop shadow in the bottom margin, and 1 pt accent
  ring (materially closer to the accent than the interior fill) for `.system`
  and a named palette, the hover tracking area covering `cardRect` only and
  kept when `cardRect` is unchanged, the pin's 16 pt slot reserved by a pinned
  and an unpinned row alike, the pin rendered in a row with and without it and
  measured pixel by pixel so its edge stays inside the card's top-right corner
  with the number beside it unmoved, the number redrawn in the primary colour
  once its row is selected, the pin's 24 pt hit region toggling it in the gap
  beside the glyph while a click 2 pt past the target activates the row
  instead, the pin's clearance of 69 pt from
  the viewport's trailing edge (the row content's trailing inset, the number
  slot, the gap, and the scroller gutter), the list's right content inset at
  the overlay scroller's width and zero in the legacy style that already reserves
  that column, and the shipped main window hosted at a real size: both entries
  realized on the first layout pass, the column sized clear of the scroller
  gutter in either scroller style, and the drawn plate starting and ending at
  the 10 pt side margins
- card pointer behaviour: the card-only hit test (a point inside the plate is
  the row; a point in the margin, in the gap, or outside a rounded corner is
  not), a click on the canvas or in the scroller gutter clearing the selection
  and focusing the list without selecting the row and without reaching the
  table's own row-click path, a right click in that canvas offering the
  empty-area menu without changing the selection, and a real click on the pin
  toggling it through the hosted Button without selecting or activating the row
  (its click region belongs to the cell's hosted content, not the table) while
  a click elsewhere on the card still activates it
- the drag image: the cell view's `draggingImageComponents` covering the row
  view's card rect, so a dragged card floats with its plate
- window arrangement: the inspector split ratio clamp, the pointer-to-ratio
  mapping keeping a divider drag one-for-one with the pointer from the ratio the
  divider is drawn at (the preview growing by exactly the distance the note
  shrinks, the two still summing to the column height, and each pane keeping its
  minimum), the default reset, the split ratio round-tripping through the store,
  and the shipped divider view reporting drags from a window-coordinate anchor
  so it follows the pointer while it moves itself and persisting the ratio once on
  release, a double-click asking for the default ratio without starting a drag,
  and the shipped window hosted with a stored split ratio: the metadata block
  above a split column whose preview pane, 7pt divider, and note pane fill the
  column, and whose double-click stores and redraws the default ratio; the
  empty-selection column keeping its preview and note shares with the note
  editor disabled, and the item list ending at the 1pt separator slot so the
  inspector's resize hot zone stays out of its scroller gutter; Command-E
  focusing that note editor in a window where it does not start focused; the
  same view hosted short enough for the 60pt pane minimum, where the drawn
  ratio has to differ from the stored one; and the sidebar taking keyboard
  focus from a real click on a tab row, with the window's key monitor turning
  Page/Home/End into tab selection and leaving Up/Down to the list, while Return
  never pastes and Escape still reaches the window; the sidebar's tab badges read
  the stored per-tab totals counted in one grouped query and refreshed with the
  list, so they stay correct while the visible list is capped; the sidebar
  toggle in the header toggling the card (with its Control-Command-S key
  equivalent routing through a real window); the detail column's capsule filter
  field identified by its placeholder and the inspector toggle; the inspector
  toggling via the View menu notification; the main window title displaying the
  active tab name and following tab switches; and a click on a sidebar row
  leaving the model on the tab it had until the next main-loop turn, when the
  clicked tab lands and the list keeps drawing the clicked row
- window chrome, in `WindowLayoutTests.swift`: `MainWindowView` hosted in a
  harness window that starts without `.fullSizeContentView` earning that mask,
  a transparent titlebar, and a hidden title text from the shipped
  `WindowChromeConfigurator` when the hosting view attaches; the floating
  sidebar card keeping its 8pt top, leading and bottom inset with its header
  buttons inside and the detail column flush at its trailing edge; a second
  window created the way the shipped app creates it, with
  `.fullSizeContentView` at creation so its content view spans the whole
  frame, in which the card's top edge sits 8pt below the window's top edge,
  and the header buttons and all three real traffic lights centre 28pt below
  that top edge, staying there after a resize and after a full-screen
  notification; and the sidebar
  list turning off the native selection band so the row's own accent pill is
  the only selection fill
- sidebar tab row layout: the shipped tab rows filling the sidebar column at
  the minimum, default, and maximum sidebar widths, a reorder through the
  shipped `.onMove` handler keeping every row full width, a moved row left at
  the content-hugging width a completed drag leaves replaced by a full-width
  row (the reorder recreates the moved row's cell view instead of reusing it),
  the selection following the moved tab, the row content filling whatever width
  it is offered, the selected row painting its 32pt pill 8pt from the card's
  edges inside the 34pt band the list lays out, an unselected row painting no
  fill beside its content, the row's design figures (8pt gap, 10pt padding, and
  one 8pt shape for the pill, the hover fill and the drop outline), and the
  rendered geometry in points: the name at the leading edge truncating at the minimum,
  default, and maximum sidebar widths while the monospaced-digit count keeps
  its trailing position with no capsule
- sidebar tab icons, in `SidebarWidthTests.swift` as the `Sidebar Tab Icons`
  suite: the capture arrow and tray defaults, the 24-symbol 6-column picker
  library drawn by the system, a chosen icon stored on its own tab and surviving
  a reopen, the capture tab replacing its icon without losing the capture flag,
  an unknown symbol falling back to `tray`, choosing the default changing
  nothing else, an icon never creating a file in the tab's sync folder, a
  version-9 database without the icon column migrating to version 10 and reading
  as the default icon, a version-10 database that lost the column having it
  recovered on open, and the row's accessibility label carrying its name,
  entry count, and capture state in both languages
- column widths: the shared `ColumnWidthDraft`/`ColumnWidthDebouncer` rules
  exercised against both the sidebar and inspector columns (a hidden or
  sub-minimum measurement rejected, a change within 0.5pt of the stored width
  ignored, a repeated or sub-pixel final frame at a clamp keeping the scheduled
  commit, out-of-range values clamped, only the latest dragged width kept, a
  cancel clearing the pending commit, rapid drag events coalescing into one
  commit after the delay that reaches `AppModel` and persists in the store); the
  `SidebarLayout` clamp (160...300) and the `InspectorColumnLayout` clamp
  (240...560, further capped to leave the item list 320pt whenever the container
  allows it and to hold the 240pt minimum below that, with a left drag widening
  the inspector and a right drag narrowing it, and a drag starting from a
  container-clamped rendered width moving on the first pixel), each default in
  `Preferences.defaultValue`, a missing decode key and an out-of-range stored
  value both falling back to the clamped width, and a store round trip and
  sanitization preserving the width; a hosted window renders both the sidebar
  and inspector columns at their stored widths on first layout
- layout preference: a legacy blob carrying the pre-control `windowLayout` field
  keeping it unchanged on re-encode, a blob with no legacy field not gaining
  one, and an older `windowLayoutChoice` value being ignored and dropped on
  encode; the four panes in their documented order with their symbols and titles
  in both languages (General first, with the gearshape icon), and a stored
  `history` selection opens General while any other stored pane is restored
- bundle resource validation: the assertion script
  (`tools/assert-bundle-resources.sh`) run against temporary bundles, accepting
  resources that match the source tree, and failing loudly with the offending
  name when the bundle holds a stale or untracked resource, a source resource
  never reached it, or a bundled copy differs from its source
- bundle signing helper (`tools/sign-bundle.sh`): local identity resolution
  (trusted and untrusted self-signed), ad-hoc fallback only when an
  unrequested identity is not installed, hard failure for a required or
  present-but-unusable identity, explicit `-` override, and strict verification
  of an ad-hoc signed bundle

`make test` additionally runs `tools/assert-bundle-resources.sh` against
`build/CopyQmac.app` when that bundle exists, so a stale or half-staged bundle
fails the test target as well as the build; a tree with no built bundle skips
that step.

Most of the suite runs without a window server or a GUI session. The row-height
and styled-editor tests lay out real AppKit views, and the editor focus, font
picker, sync folder field, divider drag, shipped-layout window render, sidebar
tab row layout, theme palette repaint, and appearance tests create a window, so
those need a window server. See [Architecture](architecture.md#layers) for
the core/app boundary that keeps the rest of the suite independent of the app:

```sh
make test
# Prints a summary of the test and assertion results.
```

## Keeping tests away from real data

The app stores its history under `~/Library/Application Support/CopyQmac`, never
in CopyQ's own directories. To run an experimental build against a private
directory:

```sh
open build/CopyQmac.app --env COPYQMAC_DATA_DIR=/tmp/copyqmac-test
```

`COPYQMAC_DATA_DIR` is honoured by `ClipboardStore.defaultURL()` and by
`CopyQSyncWriter` for `sync.log`. The app-side sync trash lives at
`<data directory>/trash`, so the same override keeps experiments away from the
real recovered files. `open --env` keeps the normal bundle launch, so the app
still registers itself for Accessibility while writing to the private directory.

## One-time maintenance: internal marker entries

Stores written by builds that imported payload-less sync items can contain
entries whose only flavour is the internal `application/x-copyq-itemsync-base-name`
marker, or that hold no payload flavours. Import and export refuse those items
now, so no new ones appear. To remove the ones already stored, run the cleanup
explicitly from the menu (Item ▸ "Remove Internal-Marker Entries…") or the CLI:

```sh
COPYQMAC_DATA_DIR=/path/to/store-directory \
  build/CopyQmac.app/Contents/MacOS/CopyQmac --cleanup-internal-marker-entries
```

The menu item confirms the counts before removing, while the CLI runs headless
and prints how many entries it deleted per tab (and the total), reporting
single-marker shells and other payload-less entries separately. Both paths delete only
entries that have no payload flavours, and leave every other entry, note, and pin untouched.
Re-running it is a no-op. An ordinary launch never passes the flag, so every deletion
stays user-triggered.

## What the Command Line Tools cannot do

- No Xcode SwiftUI Previews.
- No Interface Builder / `actool`, so asset catalogues are not part of the
  build. The app icon ships as a prebuilt `.icns` in `resources/` instead,
  drawn by `tools/generate-app-icon.swift`: `swift tools/generate-app-icon.swift`
  rewrites `resources/AppIcon.icns` through `iconutil`, so `iconutil` is only
  needed for that regeneration. Regenerating leaves `build/CopyQmac.app` holding
  the previous icon, which the bundle resource assertion reports as a resource
  that differs from its source, so run `make build` afterwards (and before
  `make test`, which re-asserts an existing bundle).
- No `xcodebuild`, so anything that expects an `.xcodeproj` will not work here;
  the Makefile is the build system of record.

## Verifying a build actually runs

```sh
make build
open build/CopyQmac.app --env COPYQMAC_DATA_DIR=/tmp/copyqmac-test
pgrep -fl CopyQmac.app        # the process should be alive
```

The menu-bar item should appear in the system menu bar. A manual launch opens
the main window, and the full menu bar is CopyQmac / File / Edit / View / Item
/ Tabs / Window / Help. A launch macOS starts as a login item stays in the menu bar instead (see
[Architecture](architecture.md#launch-at-login)). While a window is open the app
is regular, so the Dock shows its icon; closing the last window removes that icon
and returns the system menu bar to the previous app (see
[Architecture](architecture.md#the-menu-bar-and-the-activation-policy)).
Status-item click handling must allow AppKit's mouse-tracking loop to return
before activating the window; see [Architecture](architecture.md#ui-composition)
for the interaction invariant and right-click menu path.
Automated screenshots require granting Screen Recording permission to the
terminal once; without it, `screencapture` fails with "could not create image
from display".

Automated UI verification without a screenshot uses the Accessibility API;
`osascript` with System Events reads the window tree for structure and values
and triggers menu items through their accessibility actions. A menu-style
`Picker` exposes its items: `AXPress` on the `AXPopUpButton` opens the menu
and `AXPress` on the matching `AXMenuItem` selects a value such as the accent
palette. A SwiftUI `.popover` exposes no usable subtree while it is open, so
the tab icon picker stays a manual check, and outline rows refuse `AXPress`,
so row-level interaction is covered by the app's own tests and the captain's
hand test instead.

Automatic paste-back needs Accessibility permission for `CopyQmac.app`; the app
asks for it on the first paste attempt and is listed in System Settings ▸ Privacy
& Security ▸ Accessibility from then on. Without the grant it still copies the
entry to the clipboard and shows a notice. Running the binary from a terminal
that already has Accessibility makes it inherit that trust for the session,
which hides the prompt - see [Launching the app](#launching-the-app-and-why-it-matters).

## Verifying a delivered install

A merged pull request is not delivery: the bundle in `/Applications` is. Build
from `main` with the `CopyQmac Local Code Signing` identity (see
[Acceptance builds must use the local identity](#acceptance-builds-must-use-the-local-identity);
an ad-hoc artifact is never a delivery-verification build) and follow
"Local delivery after a change lands" in
`.agents/skills/copyqmac-build-and-run/SKILL.md` for the commands and the steps
that decide it, including installed-binary verification ("Binary verification")
and the automatic paste-back in a standard AppKit app that proves the
Accessibility grant covers the installed binary ("Verifying the grant").

The walkthrough checks each surface the batch touched and records what it shows:

- **The launch.** Exactly one process, running from `/Applications`, so a stale
  copy from another path cannot answer for the build under test.
- **Layout numbers.** Sidebar rows as 32 pt pills 2 pt apart and 8 pt in from
  the card's edges, the sidebar toggle at the column's trailing edge, and every
  other toolbar control in the detail column.
- **The sidebar boundary.** One 1 pt line from the window's top edge to its
  bottom edge, with no second line where the toolbar ends and no step into the
  detail column.
- **The card and its corner.** A list of rounded, borderless plates on the
  tinted canvas with a 4 pt gap between them, a selected card drawn with the
  rounded accent fill and the 1 pt inner ring, a click in the margin or the gap
  clearing the selection without selecting the row beside it, and the pin and
  number in the card's top-right corner clear of the overlay scroller knob.
- **The status item.** Pausing capture through Pause Clipboard Capture turns
  the outline clipboard into the filled `clipboard.fill` symbol, its menu item
  carries a checkmark, and the stored `capturePaused` value lands in
  `preferences.v1`. Opening that menu is in the manual list below.
- **Item ▸ Remove Item Style.** Appears only when the selection holds an entry
  with a formatting payload, and removes that style from the eligible entries.
- **Settings.** The four panes open in their documented order with General
  first, and no layout picker is left from the removed arrangement
  ([Design](design.md#settings-window) owns the inventory).
- **A stored preference.** Select a value with `AXPress` on the `AXPopUpButton`
  and on the matching `AXMenuItem`, then read the `preferences.v1` row in the
  `settings` table of `history.sqlite` under
  `~/Library/Application Support/CopyQmac` without writing it;
  restore by selecting the previous value in the control, so the app's own write
  path records it. The `tabs` table is the same kind of observable for the tab
  icon field, while Tabs ▸ Next Tab persists nothing - check it through the
  AX-selected sidebar row and the reloaded item list.
- **The launch console.** `open` hands the verifier no stderr, so read
  `log show --predicate 'process == "CopyQmac"' --info --debug --last 10m`
  after launch and after each interaction: that graph is where a SwiftUI
  "Publishing changes from within view updates" warning or an AttributeGraph
  failure would appear, so its absence is the evidence.

These steps stay manual because no automated step can drive them:

- The tab icon picker, a SwiftUI `.popover`.
- The status item's right-click menu: `AXPress` on the menu-bar item is a left
  click, which toggles the window, and only a right mouse-up opens the menu.
- Selecting a row.
- Dragging an entry out of the list onto a tab row, with an empty, a single, and
  a multi-selection.
- Typing into the filter and note fields.
- The Accessibility re-grant after a reinstall that changes the code signature,
  in [Granting Accessibility](#granting-accessibility).

A delivery run records its per-surface observations and this captain handoff in
the delivery write-up (the pull request body).

## Continuous integration

`.github/workflows/ci.yml` is the pull-request gate. It runs on `pull_request`
and can be started by hand with `workflow_dispatch`; it deliberately does not
run on `push`. Every merge here is a squash merge, so the commit that lands on
`main` carries exactly the tree of the `pull_request` head that was built and
tested, provided the base branch did not move between that run and the merge. A
second run for it would spend another full macOS job re-validating identical
code. The tradeoff is that `main` is not validated automatically: after a direct
push to `main`, or a merge whose tree differs from the tested pull-request head,
including one whose base moved, start the workflow manually with
`workflow_dispatch`. The workflow contains no compiler or test command of its
own, so the Makefile stays the single place to change them. The build target
compiles the app and the CopyQSync format module; the test target runs both the
app's headless suite and the CopyQSync test runner, and re-asserts a built
bundle's resources against the source tree when that bundle is present.

A pull request that only touches documentation - markdown anywhere, or the
root `NOTICE` or `LICENSE` text - skips the build and tests. Anything outside
that set runs the full build and tests, including a rename that moves a file
across the documentation boundary. The `build-and-test` check still appears and
reports success from a classifier step that finishes in seconds instead of
minutes. The classifier is a normal step rather than a workflow-level
`paths-ignore`, so the required check never goes missing.

The job runs on the GitHub-hosted `macos-26` image (arm64, 3 vCPU). The
repository has no self-hosted runners, so only GitHub-hosted labels apply;
`macos-26` is the image that ships macOS 26 and Xcode 26, and therefore the
macOS 26 SDK and a Swift 6 toolchain. `macos-15` and `macos-14` predate that
SDK, and `macos-26-intel` would double the metered minutes for the same
coverage, so CI uses one arm64 job with no matrix. Superseded runs on the same
pull request are cancelled; runs on `main` are never cancelled, because a
manual run there is explicit and must be allowed to finish.

The workflow does not cache Swift build products. A cache keyed on the sources
cannot hit for ordinary pull requests (every non-documentation pull request
changes sources, and every run recorded before this decision used a distinct
commit), and a partial restore cannot skip work because each `swiftc`
invocation compiles whole modules from all sources. The cache would add restore
and save time to every run and save none.

`xcode-select` on the image points at Xcode 26.6 rather than the Command Line
Tools used locally. The workflow prints `swift --version` and
`xcrun --show-sdk-path` so that selection is visible in every run that builds.
The build itself still uses only `swiftc` and the SDK: no `xcodebuild`, no Xcode
project.
