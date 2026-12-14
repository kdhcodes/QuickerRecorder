<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>Select an area. Record. Trim. Paste.</b><br>A screen recorder for macOS, built for clips you share and throw away.</p>

<p align="center">English · <a href="./README.zh-Hans.md">简体中文</a> · <a href="./README.zh-Hant.md">繁體中文</a> · <a href="./README.de.md">Deutsch</a> · <a href="./README.es.md">Español</a> · <a href="./README.fr.md">Français</a> · <a href="./README.it.md">Italiano</a> · <a href="./README.ja.md">日本語</a> · <a href="./README.ko.md">한국어</a> · <a href="./README.pt-BR.md">Português (Brasil)</a> · <a href="./README.ru.md">Русский</a></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="Choosing an area to record, with the recording toolbar below it" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## How it works

Once started (or at login), QuickerRecorder waits in the background, in the menu bar and on your shortcuts. To record:

1. **Open it** (Dock, menu bar, Spotlight or a shortcut) and you're straight into area selection: drag a box, or type its size, and pick an aspect ratio.
2. **Record** with the toolbar under the box: microphone, system audio and a camera bubble can each be switched on, and the timer menu sets a countdown or "Stop after".
3. **Stop** from the red capsule in the menu bar, or with your Stop shortcut.
4. **The trimmer opens with the clip already on your clipboard.** Paste it anywhere straight away, or trim it first: the trimmed clip replaces it on the clipboard.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="The trim window: the clip, with a filmstrip below it marking the range to keep" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

Recordings go to a temporary folder by default, which macOS clears out for you. Choose a folder in Settings to keep them.

## Also records

- **A window**, without whatever is in front of it, or **a whole display**: both on the area toolbar.
- **Apps, several windows, or a display from a list**: More › Choose from a list…
- **An iPhone or iPad** connected by cable: More › iPhone/iPad…
- **Audio only**: system audio, with the microphone as a separate track or mixed in.

While recording, the menu bar capsule pauses and stops, and its menu mutes the mic, saves a frame, switches the camera or discards the recording.

## The trimmer

| Key | |
|---|---|
| Space | Play / pause |
| I / O | Set the start / end at the playhead |
| Return or ⌘S | Save, replacing the recording, and copy it |
| Esc | Close, keeping the original (still on the clipboard) |
| ⌘⌫ | Move the recording to the Trash |

It opens MP4, MOV and M4A recordings, including ones with separate mic and system audio tracks.

## Install

Requires macOS 26 (Tahoe) or later.

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

Or download the zip from the [latest release](../../releases/latest). The app is signed and notarized, and updates itself (Settings › General › Updates).

macOS asks for **Screen Recording** permission the first time, and for the microphone and camera when you first use them.

## Languages

English, Chinese (Simplified and Traditional), French, German, Italian, Japanese, Korean, Portuguese (Brazil), Russian and Spanish. The translations haven't been reviewed by native speakers; corrections are welcome.

## Building

Xcode 26 or later. Open `QuickerRecorder.xcodeproj` and run the QuickerRecorder scheme. The app's pure logic (area geometry, trimming maths and so on) is in a Swift package with tests:

```sh
swift test --package-path Packages/QuickerRecorderCore
```

[RELEASING.md](./RELEASING.md) covers signing, notarizing and publishing releases.

## Support

If QuickerRecorder saves you time, you can support it on Ko-fi:

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## Credits and licence

QuickerRecorder is a fork of [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) by [lihaoyun6](https://github.com/lihaoyun6), redesigned around one workflow. If it's useful to you, consider supporting the original project.

It's licensed under the [GNU AGPL v3](./LICENSE), like QuickRecorder.

It builds on:
- [Azayaka](https://github.com/Mnpn/Azayaka) by Mnpn: the origin of QuickRecorder's recording engine.
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus: global shortcuts.
- [Sparkle](https://sparkle-project.org): updates.
- [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME) by Hidden Spectrum: MP3 output.
- [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) and [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector) by lihaoyun6.
