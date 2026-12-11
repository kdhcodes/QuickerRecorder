# QuickerRecorder fork plan

Handover notes for the agent picking this up. Written 2026-12-10.

**Status (2026-12-10):**
- Done: change 1 (menu bar fix, commit `e80925b`) and the bundle ID, product
  name and signing team part of change 6.
- Done, builds, not yet tested by Kevin in a real recording: changes 2 and 3
  (clipboard).
- Done: change 5 (Sparkle removed entirely) and the "Workflow defaults" section
  below (2026-12-10, not yet tested by Kevin).
- Change 4 is on hold: recordings now go to the temp folder by default (see
  below), which macOS clears by itself. Revisit only if Kevin wants cleanup for
  a folder he picks.
- Not started: the version bump and the rest of the user-facing strings in change
  6, and signing/release.
- `main` is ahead of `origin` and deliberately **not pushed** yet (Kevin's call).

**Update 2026-12-11:**
- Changes 2 and 3 and the workflow defaults are tested and work.
- The macOS 27 UI overhaul is implemented; see "UI overhaul" below. Kevin is to
  test it next.

## UI overhaul (2026-12-10/11)

A Claude Design handoff (kept locally in `docs/design-handoff/`, untracked and to be
deleted after the work) was implemented in phases, adapted to this app rather than
copied 1:1. The local `IMPLEMENTATION-PLAN.md` and `TEST-PLAN.md` there have the
details. In short:
- **Minimum macOS 26**, Liquid Glass APIs used directly (`Supports/Glass.swift`).
- **App icon:** an Icon Composer `AppIcon.icon` (light and dark), plus a template
  menu bar glyph.
- **Launcher** (`ViewModel/Launcher.swift`): replaces the old main panel. Clicking a
  mode starts it (Kap style). Opening the app still goes straight to area selection;
  Esc there shows the launcher.
- **Area selection** (`ViewModel/AreaSelector.swift`): new overlay and glass
  toolbar with aspect presets, W/H, audio, camera, a timer menu, Return / Esc /
  Space.
- **Recording**:
  - the menu bar item is a red capsule with a real `NSMenu`, which replaced the
    PR #294 click workaround;
  - optional on-screen controls;
  - mute and discard;
  - restyled camera bubble (previewed and positioned before recording) and cursor
    highlight.
- **Trim window** (`ViewModel/VideoEditor.swift`): filmstrip, waveforms, yellow
  range, Save replaces the file and copies it, Copy / Share / Save As / Trash.
- **Capture picker** (`ViewModel/CapturePicker.swift`): replaces the window, app and
  display selectors.
- **Settings** (`ViewModel/SettingsView.swift`): sidebar with sections, grouped
  forms, the same setting keys.
- **Removed:** corner preview, Sparkle, seasonal decorations, mini menu bar mode,
  Window Area, `GroupForm.swift`.
- **A microphone picker** came out of debugging silent recordings: the system
  default input was an audio interface with nothing plugged in.

## Workflow defaults (asked for by Kevin, 2026-12-10)

The flow Kevin wants: open recorder → select area → record → stop → the trimmer
opens **and** the clip is on the clipboard, with no floating preview. Esc closes
the trimmer and leaves the original on the clipboard; Trim puts the trimmed clip
on the clipboard. Kevin almost never keeps recordings.

What was changed for it:
- Defaults in `QuickRecorderApp.swift`: `trimAfterRecord = true`,
  `showPreview = false`, `saveDirectory = tempSaveDirectory`
  (`<NSTemporaryDirectory>/QuickerRecorder`, defined next to `fd`). The encoder
  default stays H.264. Kevin's own stored `encoder` was reset to `h264` with
  `defaults write`.
- Settings → Save shows "Temporary folder" when that's the output folder, and has a
  "Use Temporary" button when it isn't.
- The H.265 nag on launch is removed.
- No "Recording Completed" notification for video when the trimmer opens
  (`SCContext.stopRecording`), since the trimmer is the feedback.
- Trimmer (`VideoEditor.swift`): activates the app and makes the window key so it
  gets keyboard input after a menu bar or hotkey stop; a local Esc monitor
  (`installEscToClose`) closes it; the "Clip Saved" notification says "Copied to
  clipboard" when that setting is on.
- **Untested:** whether `NSApp.activate(ignoringOtherApps:)` reliably takes focus
  on macOS 27 after a menu bar click, and whether Return triggers AVPlayerView's
  Trim button.

## Area selector fixes (2026-12-10, tested by Kevin on two displays)

Code: `ViewModel/AreaSelector.swift` (`ScreenshotOverlayView`, `ScreenshotWindow`,
`AreaSelector`) and `AppDelegate.showAreaSelectorFollowingMouse()` /
`showAreaSelector` in `ViewModel/ContentView.swift`.

- **Opening the app acts like clicking Screen Area** (setting
  `openToAreaSelection`, on by default; needs `scPerm`). Esc from that selector
  brings up the picker (`escapeAreaSelectorToPicker` / `showPickerNextOpen` in
  `QuickRecorderApp.swift`). The ⌘⇧5 hotkey and the picker's own button are unchanged
  apart from the fixes below.
- **Switching displays:** the follow-the-pointer logic was copied in three places
  (`ContentView`, `ContentViewNew`, `AppleScript`); it's now one function, also used by
  the area hotkey. It switches on click only (upstream also switched on mouse-over),
  and closes only the selector's windows, not everything.
- **Bug: no box could be drawn after switching displays.** The old control panel's
  `onWindowClose` cleanup ran asynchronously after the replacement was open, closing
  the new overlay and removing the monitors. It now skips cleanup when a visible
  "Start Recording" panel exists.
- **Crash: zero-width area** (`AVAssetWriterInput … must specify a positive width`).
  A click outside the box started a near-empty selection, and new boxes were
  clipped to the last dirty rect. Now: selections under 10 pt revert to the previous
  one, new boxes clip to `bounds`, and Start beeps and does nothing without a usable
  area.
- **No preset box:** the overlay opens dimmed with a crosshair and you drag at once
  (`acceptsFirstMouse`, an always-active tracking area for the cursor). Boxes drawn
  per display are kept in `ScreenshotOverlayView.sessionAreas` until the selector is
  opened again. The persisted `savedArea` setting was removed.
- **Esc closes the selector:** the overlay panel can now become key
  (`canBecomeKey`), and the app is activated when it opens.

## Background

- **This repo** is `github.com/kdhcodes/QuickerRecorder`, a public fork of
  `github.com/lihaoyun6/QuickRecorder`. It's cloned at
  `~/repos/personal/quicker-recorder`.
- **Starting point:** `main` is upstream HEAD `e820517` ("update appcast"). That's
  one appcast commit past the `1.6.9` tag (`0ed9b2b`), so the code is 1.6.9.
  Upstream has had no commits since 2025-06-11 and looks abandoned.
- **License:** AGPL-3.0. The fork is public, so publishing builds is fine.
- **Who uses it:** Kevin, on two Macs (`kevbook` and `claudes-MacBook-Air`) running
  macOS 27.2.x. They're managed by nix-darwin from
  `~/repos/personal/workstation-config` (see "Getting it into nix" below).
- **Why fork:** Kevin replaced Kap with QuickRecorder and wants Kap's workflow:
  record → stop → (trim) → the file is on the clipboard → paste into Slack. On
  macOS 27 the stock app can't do that, and it can't even be stopped from the
  menu bar.

## Changes to make

Listed in priority order. File and line references are for the code as forked.

### 1. Fix the menu bar Stop/Pause buttons on macOS 27 (must have) — DONE

**Done:** PR #294 cherry-picked as `e80925b`, which is identical to the PR head
`f0d2e34`. It was reviewed and builds, and Kevin click-tested it in the menu bar on
macOS 27 on 2026-12-10. The #295 event-rewrite alternative was not used. The
notes below are kept for context.

**Symptom:** during a recording, the purple bar in the menu bar shows stop, pause,
the timer and camera. Clicking any of them does nothing; the item only plays its
press animation. Kevin has reproduced this on macOS 27.2.1.

**Root cause:** taken from upstream issue #295 and PR #294; not re-verified here.
- The whole control is a SwiftUI `StatusBarItem` hosted in an `NSHostingView`. It's
  added as a subview of `statusBarItem.button`; see `updateStatusBar()` in
  `QuickRecorder/ViewModel/StatusBar.swift`.
- Since macOS 27, every mouse event inside an `NSStatusItem`'s window reports
  `locationInWindow` as the **centre** of that window. SwiftUI hit-tests that one
  point, so only a control sitting in the middle can ever fire.
- Hover still works. `NSEvent.mouseLocation` is still correct, and the status
  item button's own target/action still fires.
- Separately, the empty `.onTapGesture {}` on the outer `HStack` in
  `StatusBarItem.body` swallows the mouse-down.

**Fixes available upstream (pick one, review it, test it):**
- **PR #294**, https://github.com/lihaoyun6/QuickRecorder/pull/294
  - Branch: `dabeeeenster/QuickRecorder:fix/macos-27-menubar-controls`, head
    `f0d2e34`.
  - Touches only `StatusBar.swift` (+225/−50).
  - Approach: each control reports its frame through a `GeometryReader`. The
    button's action routes a click to whichever control's horizontal range contains
    `NSEvent.mouseLocation`. The controls turn hit testing off. Registrations carry
    a generation stamp, and repeat sends are debounced.
  - To pull it in:
    ```
    git fetch https://github.com/dabeeeenster/QuickRecorder fix/macos-27-menubar-controls
    git cherry-pick f0d2e34
    ```
- **Issue #295, comment by solei1996 (2026-10-29)**,
  https://github.com/lihaoyun6/QuickRecorder/issues/295
  - A smaller fix: `installStatusBarEventLocationFix()` rewrites mouse events in the
    status item window to use the real pointer position before AppKit dispatches
    them.
  - It's called right after `statusBarItem` is created in
    `QuickRecorderApp.swift` (around line 264).

**Don't touch:** the same `StatusBarItem` view is also used in the floating
"Recording Controller" panel (`controlPanel`). That's an ordinary window, so its
clicks already work.

**How to check it:** start an area recording, then click Stop in the menu bar.
Do the same with Pause/Resume, and the camera button. Test both the normal and
the mini (`miniStatusBar`) layouts.

**Until this lands,** the only ways to stop a recording are Control Center's
screen-recording indicator → Stop Sharing, or a Stop hotkey. The Stop hotkey has
no default and Kevin hasn't set one.

### 2. Copy the recording to the clipboard when it finishes (must have) — DONE

**Done:** setting `copyToClipboard` (on by default). The helper is
`SCContext.copyRecordingIfEnabled(_:)`, which skips `.qma` packages because they
are folders. It is called from every finish path listed below, plus iDevice
recordings (`AVOutputClass.fileOutput(_:didFinishRecordingTo:…)` in
`AVContext.swift`). The `.qma` export path uses a new `onSaved` callback on
`AudioPlayerManager.saveFile`. The notes below are kept for context.

- **What:** add a setting, "Copy recording to clipboard when done", on by default
  in this fork. Copy it **as a file**, the way Finder's ⌘C does, so pasting into
  Slack attaches it. Reuse the code the preview's Copy menu item already has in
  `PreviewView.swift` (around line 104):
  ```swift
  let pb = NSPasteboard.general
  pb.clearContents()
  pb.writeObjects([url as NSURL])
  ```
- **Where the recording finishes:** `SCContext.stopRecording()` in
  `QuickRecorder/SCContext.swift` (around lines 330–480). After
  `vW.finishWriting`, it either opens the trimmer (`trimAfterRecord`) or calls
  `showPreview(path:)`. Several branches end that way:
  - the `mixAudioTracks` remux path (about line 363)
  - system-audio-only (about line 410)
  - `.qma` (about line 437)
  - the plain video path (about line 464)
- **What to do:** put the copy in one helper and call it everywhere a final file
  path is known. When `trimAfterRecord` is on, copy the untrimmed file straight
  away anyway, so the clipboard is right even if the trimmer is cancelled or
  ignored.
- **Settings UI:** add the toggle in `QuickRecorder/ViewModel/SettingsView.swift`,
  next to "Show floating preview after recording" (about line 136). Register its
  default with the others in `QuickRecorderApp.swift` (about line 231).

### 3. Make the trimmer copy too (must have) — DONE

**Done:** the export success branch in `VideoEditor.swift` calls
`copyRecordingIfEnabled` with the cropped file. The optional Copy button was not
added: with the setting on, the untrimmed file is already on the clipboard.

- **Where the trimmer lives:** `QuickRecorder/ViewModel/VideoEditor.swift`,
  `RecorderPlayerModel.observeValue`. On `.okButton` it runs an
  `AVAssetExportSession` (passthrough) to `"<orig> (Cropped in <date>).<ext>"`,
  posts a "Clip Saved" notification and closes the window. On cancel it just
  closes.
- **What to change:**
  - In the `exportAsynchronously` success branch, copy the **cropped** file to the
    clipboard. It replaces the untrimmed file copied in change 2.
  - Cancel leaves the clipboard as it is, which still holds the original from
    change 2.
- **Optional:** a "Copy" button in `VideoTrimmerView`, so you can copy without
  trimming.
- **Kevin's current setting:** `trimAfterRecord = 1`. In that mode the floating
  preview, which is the only place upstream offers Copy, never appears. That's why
  this change matters.

### 4. Delete old recordings automatically (should have)

- **What:** add a setting, "Delete recordings older than N days" (suggest 7; 0
  means off). It runs at launch and on a timer of a few hours.
- **Which files:** only regular files in `saveDirectory` that QuickRecorder
  created. Upstream names them with these prefixes (see `SCContext.getFilePath`):
  - `"Recording at "`
  - `"Capturing at "`
  - `"… (Cropped in …)"`
  
  These strings are localized with `.local`, so match on the localized prefix *or*
  keep a list of the paths the app wrote. Never delete anything else in the
  folder.
- **Save folder:** the default is the Desktop (`QuickRecorderApp.swift` about line
  231, `"saveDirectory": userDesktop`). Suggest defaulting this fork to
  `~/Movies/QuickerRecorder`.
  - It must not be Desktop, Documents or Downloads: those are privacy-protected
    folders, which complicates background deletion.
  - Kevin can still pick any folder in Settings (about lines 221–245).

### 5. Turn off Sparkle updates from upstream (must have) — DONE

**Done:** Sparkle is removed entirely: the SPM package, `Supports/Sparkle.swift`,
the updater setup and "Check for Updates…" menu item in `QuickRecorderApp.swift`,
the "Update" section in Settings, and `SUFeedURL`/`SUPublicEDKey` in `Info.plist`.
This also removes Sparkle's XPC helpers, which would otherwise need signing for
notarization. `appcast.xml` in the repo root is upstream's and now unused.

- `QuickRecorder/Info.plist` (lines 47–49) has `SUFeedURL` and `SUPublicEDKey`,
  which point at upstream's appcast. Left as is, the fork would offer to "update"
  to upstream's build.
- **Do this:** remove both keys and hide the update UI. Or remove Sparkle
  entirely: it's an SPM dependency, so also remove its uses.
- **Why:** the app runs from a read-only nix-managed copy in
  `/Applications/Nix Apps`, so it can't update itself anyway. Updates come from
  bumping the nix package.

### 6. Rename and rebrand (should have) — PARTLY DONE

- **Done (2026-12-10, Kevin approved):**
  - Bundle ID `com.lihaoyun6.QuickRecorder` → `codes.kdh.QuickerRecorder`.
  - `PRODUCT_NAME = QuickerRecorder`, so the build is `QuickerRecorder.app`.
    `PRODUCT_MODULE_NAME` is pinned to `QuickRecorder` so the Swift module name
    doesn't change.
  - The `.qma` UTI is now `codes.kdh.QuickerRecorder.qma` (`Info.plist`,
    `QmaPlayer.swift`).
  - The two hardcoded bundle-ID checks in `QuickRecorderApp.swift` (the
    single-instance check and the screenshot exclusion) now read
    `Bundle.main.bundleIdentifier`.
  - `DEVELOPMENT_TEAM[sdk=macosx*]` is `7323Q56UFD`.
- **Still to do:** user-facing strings that say "QuickRecorder": window titles in
  `QuickRecorderApp.swift` (around lines 366 and 410, matched by title, so change
  both together), the status item's accessibility label in `StatusBar.swift`, the
  localized strings, and the copyright line in `project.pbxproj`.
- **Cost:** Kevin re-grants Screen Recording, microphone and camera once, and his
  preferences and hotkeys reset. Today he has `trimAfterRecord = 1` and
  "start area recording" bound to ⌘⇧5.
- **Version:** bump `MARKETING_VERSION` (about line 510, currently `1.6.9`). Use a
  fork suffix, e.g. `1.6.9-kdh.1`.

### Not planned unless Kevin asks

- Making GIFs in-app; upstream shells out to Gifski.
- Removing the camera overlay or the iDevice features.
- Upstreaming anything.

## Building and signing

- **Toolchain:** Xcode 27.2 is installed on kevbook (`xcodebuild -version` →
  27B52). The project targets macOS 14.2.
- **SPM dependencies:** KeyboardShortcuts (≥2.2.4), SwiftLAME,
  `lihaoyun6/MatrixColorSelector` and `lihaoyun6/AECAudioStream`. The last two track
  a branch, so pin them to revisions.
- **Current signing:** `CODE_SIGN_STYLE = Manual`,
  `CODE_SIGN_IDENTITY = "Apple Development"`, `DEVELOPMENT_TEAM = ""`,
  `ENABLE_HARDENED_RUNTIME = YES` (project.pbxproj, about lines 488–496). That's
  why upstream's release is rejected by `spctl` (Gatekeeper's check).
- **Identities in kevbook's keychain:**
  - `Developer ID Application: Kevin Hanna (7323Q56UFD)`
  - `Apple Development: Kevin Hanna (52MXCMS76H)`
- **Plan:** sign with the Developer ID identity, then notarize and staple.
  - Screen Recording permission is tied to the app's signature, and a Developer ID
    signature stays the same across rebuilds, so the permission should survive
    updates. Team 7323Q56UFD is Kevin's **personal** account: the Developer ID
    certificate's subject has `O=Kevin Hanna`, where a company team would show the
    company's name.
  - The fallback is ad-hoc signing, which works but means re-granting Screen
    Recording after every update.
- **Notarization is untested.** Upstream never notarized, so expect some work on
  entitlements (`QuickRecorder/QuickRecorder.entitlements`) and hardened runtime
  exceptions, for example for the SwiftLAME/AEC code.
- **Release artifact:** a zipped, notarized `QuickerRecorder.app`, attached to a
  GitHub release on this repo.

### Release route: A, GitHub Actions (chosen 2026-12-10)

`.github/workflows/release.yml`, written 2026-12-10, **not yet run**:
- A `v*` tag push builds Release on `macos-latest` (latest stable Xcode), signs with
  the Developer ID identity from a temporary keychain, verifies the signature,
  notarizes and staples if the notary secrets are set, zips with `ditto`, and
  creates a GitHub release. The tag minus "v" becomes `MARKETING_VERSION`; the
  run number becomes the build number. The release notes and the job summary give
  the sha256 and the nix SRI hash.
- A manual run (`workflow_dispatch`) does the same build and uploads the zip as a
  workflow artifact instead, for testing signing changes.
- Secrets: `MACOS_CERTIFICATE_P12` (base64 `.p12`) and `MACOS_CERTIFICATE_PASSWORD`
  are required. `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` and `NOTARY_KEY_P8` (an App Store
  Connect API key) are optional.
- Notarization is probably unnecessary for the nix install: Gatekeeper only checks
  quarantined files, and nix's `fetchurl` doesn't set the quarantine flag. Not
  verified yet.
- An unsigned Release build compiles locally (2026-12-10). Signing in CI is untested.

## Getting it into nix (in the workstation-config repo)

**Today, in `~/repos/personal/workstation-config`:**
- `configs/.config/nix-darwin/pkgs/quickrecorder/default.nix` packages the
  **upstream** 1.6.9 DMG. It uses `fetchurl` + `undmg` and has `dontFixup = true`
  so the signature isn't altered.
- `configs/.config/nix-darwin/darwin.nix` installs it through
  `environment.systemPackages`. nix-darwin copies it into `/Applications/Nix Apps`.
- The `kap` Homebrew cask has been removed.
- As of this writing, these changes are **built and switched on kevbook but not
  committed**.

**Once the fork has a release:**
- Point `default.nix` at the fork's release zip. `fetchurl` plus an unzip step
  replaces `undmg`; `sourceRoot` becomes `QuickerRecorder.app`.
- Update `pname`, `version` and `hash`, and the header comment.
- `darwin.nix` needs no change beyond the comment. Build both hosts:
  ```
  nix build .#darwinConfigurations.kevbook.system
  nix build '.#darwinConfigurations."claudes-MacBook-Air".system'
  ```
  New files must be `git add`ed first, because the flake only sees tracked files.
- Optional: set the fork's preferences declaratively through
  `system.defaults.CustomUserPreferences."<bundle id>"` in `darwin.nix`, for example
  `saveDirectory`, the copy and cleanup settings, and the Stop/Pause hotkeys. Hotkeys
  are stored as `KeyboardShortcuts_<name>` JSON strings such as
  `{"carbonModifiers":768,"carbonKeyCode":23}` (that one is ⌘⇧5).

**Gotcha:** nix-darwin needs the terminal running `darwin-rebuild` to have the
**App Management** permission before it can replace an app in
`/Applications/Nix Apps`. Kevin's last switch failed because that permission was
missing, though the failure was on the Slack cask, not this app.

## Verified vs. assumed

**Verified 2026-12-10:**
- This repo's `main` == upstream HEAD `e820517`; the fork is public.
- The upstream 1.6.9 DMG's signature is valid but rejected by Gatekeeper, as
  described above.
- With `trimAfterRecord` on, the preview (and its Copy item) is skipped.
- The trimmer has no copy or share action.
- There is no default Stop hotkey.
- PR #294 changes only `StatusBar.swift`.
- Xcode 27.2 and both signing identities are present on kevbook.

**Assumed, not tested:**
- The root cause of the macOS 27 bug. It comes from issue #295 and PR #294; I
  haven't built or run either fix.
- Notarization working with the current entitlements.
- The Developer ID signature keeping Screen Recording granted across updates.
  That's standard macOS behaviour, but it hasn't been observed with this app.

## Open questions for Kevin

1. Version scheme for the first tag. `CFBundleShortVersionString` should be plain
   integers (e.g. `1.7.0`), so `1.6.9-kdh.1` is probably a poor fit.

Answered on 2026-12-10: team 7323Q56UFD is personal; the new bundle ID and name
are approved (`codes.kdh.QuickerRecorder` / QuickerRecorder); the menu bar fix
uses PR #294; the release route is A (GitHub Actions); cleanup retention is
moot while recordings go to the temp folder.

## Suggested next steps

1. Change 4 (cleanup), then the rest of 6 (strings, version).
2. Kevin adds the signing secrets, then: a manual workflow run to test signing,
   then cut `1.6.9-kdh.1`, then update
   `pkgs/quickrecorder/default.nix` in workstation-config and switch both laptops.
