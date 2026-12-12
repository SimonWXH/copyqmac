---
name: copyqmac-build-and-run
description: Build, run, sign, and re-authorize CopyQmac, deliver a landed change to /Applications, verify the installed binary, with the commands and Accessibility re-grant procedure. Load when building, running, signing, or installing the app, launching it for manual checking, or when automatic paste-back fails because the Accessibility grant no longer covers the current binary.
---

# CopyQmac build, run, sign, and Accessibility

`docs/build.md` is authoritative for procedure and rationale; it points here for the local delivery, binary verification, and grant-check steps, so this skill is a checklist, not a second source of truth. `Makefile` is authoritative for commands, `app/Info.plist` for bundle identity, and `.github/release-notes.md` for user-facing first-launch wording. Release, dmg, and CI procedures are out of scope here.

## Build

- There is no Xcode project and no `xcodebuild`; use the Xcode Command Line Tools `swiftc` and the macOS 26 SDK.
- `make build` compiles `core/*.swift`, `core/CopyQSync/Sources/CopyQSync/*.swift`, and `app/*.swift` in Swift 5 language mode, links system zlib with `-lz`, stages the binary at `build/CopyQmac-bin`, assembles `build/CopyQmac.app`, and signs it with the local `CODESIGN_IDENTITY` when installed, ad hoc otherwise.
- Staging the binary outside the bundle keeps the `.dSYM` and other side products out of the sealed signed app.
- `TARGET`, `SDK`, `SWIFTC`, `CODESIGN`, `CODESIGN_IDENTITY`, and `ARCH` are overridable; `docs/build.md` lists the defaults.
- `app/Info.plist` must stay in step with the Makefile's `APP_NAME`: bundle id `local.copyqmac.app`, executable `CopyQmac`, package type `APPL`, and `LSUIElement` true.
- `make test` runs the headless suites; a few layout suites need a window server. Details of the suites stay in `docs/build.md`.
- 构建与测试一次等到结束，不用 sleep 轮询：启动后等进程退出再读结果。

## Run

- `make run` builds and opens the bundle; `open build/CopyQmac.app` opens an existing build without rebuilding.
- Installing into `/Applications` is part of delivery, not of running: see Local delivery below.
- Launch at login registers `SMAppService.mainApp`, which also needs the bundle.
- `open build/CopyQmac.app --env COPYQMAC_DATA_DIR=/tmp/copyqmac-test` isolates real clipboard history and the sync trash for an experimental launch.

## Why the bundle matters

- Launching `build/CopyQmac.app/Contents/MacOS/CopyQmac` directly makes it a child of the shell, so it inherits the terminal's permissions.
- A trusted terminal then masks the missing grant, macOS never registers CopyQmac as its own TCC client, and no `CopyQmac` row appears under Privacy & Security ▸ Accessibility.
- Opening the bundle is what makes the app its own client and allows a grant that covers automatic paste-back.

## Signing

- `make build` signs through `tools/sign-bundle.sh`: with the local self-signed identity `CopyQmac Local Code Signing` when it is installed in the keychain, and ad hoc otherwise. `docs/build.md#creating-a-local-signing-identity` has the one-time steps for creating that certificate.
- The local identity keeps the leaf-certificate designated requirement constant across rebuilds, so the Accessibility grant survives ordinary reinstalls once granted for an identity-signed build (a first reinstall replacing an older ad-hoc copy still needs one remove-and-add); macOS reports that certificate as untrusted, which still produces a valid signature and passes `codesign --verify --strict`. A recreated certificate is a new leaf, so it is a new code identity and costs the same one-time remove-and-add.
- If a certificate matching the default or an explicitly requested `CODESIGN_IDENTITY` is present in the keychain but expired or unusable, or if an explicitly requested identity is missing, the build fails; `make CODESIGN_IDENTITY=- build` selects ad hoc signing on purpose.
- Do not turn an explicitly requested identity that is missing or unusable back into a silent ad-hoc signature: that is the failure mode that drops the grant. The default identity keeps its documented ad-hoc fallback, only when that certificate is absent from the keychain.
- Acceptance and delivery-verification builds on this machine must use the existing `CopyQmac Local Code Signing` identity, passed explicitly so a missing or unusable certificate fails the build instead of falling back: `make CODESIGN_IDENTITY='CopyQmac Local Code Signing' build`. Never verify delivery with an ad-hoc artifact (`make CODESIGN_IDENTITY=- build`, or a default build on a machine without the certificate): its designated requirement changes every rebuild, so the Accessibility grant has to be removed and re-added in System Settings each time. The ad-hoc fallback remains only for fresh clones, CI runners, and published `.dmg` releases; none of those is an acceptance build. If the local identity is missing, stop and report it; creating a replacement certificate is a one-time Keychain Access procedure for the user (see `docs/build.md#creating-a-local-signing-identity`), never something an agent does with keychain tools.
- No agent, script, or CI job may run `tccutil reset` or any other whole-machine TCC or permission reset. If the grant does not cover the installed binary, stop and report it; only the user changes permissions, by removing and re-adding CopyQmac (or toggling it) in System Settings ▸ Privacy & Security ▸ Accessibility.
- `make dmg` re-signs its staged bundle ad hoc before packaging so local builds do not produce identity-signed DMGs. No Apple Developer account and no notarization; downloaded release builds are ad hoc, and their first-launch steps belong in `.github/release-notes.md`.

## The Accessibility grant

- The first paste attempt without permission shows macOS's own accessibility dialog, which also registers `CopyQmac` in System Settings ▸ Privacy & Security ▸ Accessibility.
- While permission is missing, an orange status-bar item and a brief banner explain the problem; the status-bar item requests the dialog and opens the pane.
- Trust is re-read when the app activates and at each paste, so the notice clears without restarting once the grant works.
- A paste that actually posts its synthetic Command-V counts as trust for the rest of the launch and retires further prompts, even when macOS still reports the build as untrusted.
- Without the grant, paste-back still puts the payload on the clipboard and shows a notice explaining that a manual paste is needed.

## Re-grant after a rebuild

- Under an ad-hoc signature (downloaded releases, and builds on a machine without the local identity), the grant follows the ad-hoc signature: macOS leaves the old entry switched on while refusing the new binary, and toggling that entry off and on does not transfer the grant. A build signed with the local identity keeps the grant.
- Open System Settings ▸ Privacy & Security ▸ Accessibility, select **CopyQmac**, and remove it with the minus button.
- Add the app back with the plus button, choosing `/Applications/CopyQmac.app`, or use the app's orange status-bar item to register the current binary and open the pane.
- Return to the app; the banner clears on activation or the next paste and the status-bar item goes with it.
- The same remove-and-add procedure applies when upgrading from an earlier build, as `.github/release-notes.md` tells downloaders.

## Verifying the grant

- Launch from the bundle and confirm the process with `pgrep -fl CopyQmac.app`; a terminal that already has Accessibility hides a broken grant.
- Check paste-back in an ordinary app that does not handle its own paste keys, so an actual synthetic Command-V is exercised.
- For automated UI inspection without taking over the desktop, use `osascript` with System Events to read the accessibility tree and trigger menu items.

## Local delivery after a change lands

A merged pull request is not delivery. All five steps must pass, and step 4 is the one that decides it:

1. Quit the running app cleanly with `kill -TERM <pid>`; `osascript` quit leaves it running.
2. Run `make CODESIGN_IDENTITY='CopyQmac Local Code Signing' build` - the acceptance build. Passing the identity explicitly makes a missing or unusable certificate fail the build instead of silently falling back to ad hoc and dropping the Accessibility grant; never substitute `make CODESIGN_IDENTITY=- build` for delivery verification.
3. Install with `rm -rf /Applications/CopyQmac.app` followed by `ditto build/CopyQmac.app /Applications/CopyQmac.app`. Removing the old bundle first stops `ditto` from merging stale files into the new one.
4. Verify the installed binary carries this change, and confirm the Accessibility grant still covers it (see Binary verification and Re-grant above).
5. Batch several landed changes into one rebuild and install cycle, and name any manual step in the same message.

Until step 4 passes, report the change as merged and not yet installed. An identity-signed reinstall keeps the Accessibility grant, so ordinary acceptance reinstalls need no System Settings visit; batch several landed changes into one rebuild and install cycle anyway, and name any manual step in the same message. An ad-hoc reinstall (a downloaded release, never an acceptance build) still costs one remove-and-add Accessibility re-grant.

## Binary verification

- Swift's small-string optimization inlines literals of 15 UTF-8 bytes or fewer, so a short literal string search can miss a change that is really present.
- Verify with a literal longer than 15 bytes, or with an exported symbol: `nm -gU <binary> | grep <Name>`.
- A matching build hash is acceptable evidence too, as long as it is the hash of the binary actually installed in `/Applications`.

## Bounds

- Do not synthesize mouse or keyboard input into the live desktop outside the app's own paste path.
- Do not remove the local identity signing path or let a missing identity degrade silently to ad hoc, leave the release-note wording about ad-hoc builds untouched, run `tccutil reset` or any other whole-machine permission reset, or change permissions yourself: permission changes are the user's, in System Settings only.
