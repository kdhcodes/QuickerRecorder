<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>Bereich wählen. Aufnehmen. Kürzen. Einsetzen.</b><br>Ein Bildschirmrekorder für macOS – gemacht für Clips, die du teilst und wieder wegwirfst.</p>

<p align="center"><a href="./README.md">English</a> · <a href="./README.zh-Hans.md">简体中文</a> · <a href="./README.zh-Hant.md">繁體中文</a> · Deutsch · <a href="./README.es.md">Español</a> · <a href="./README.fr.md">Français</a> · <a href="./README.it.md">Italiano</a> · <a href="./README.ja.md">日本語</a> · <a href="./README.ko.md">한국어</a> · <a href="./README.pt-BR.md">Português (Brasil)</a> · <a href="./README.ru.md">Русский</a></p>
<p align="center"><sub>Dies ist eine Übersetzung der englischen README, die maßgeblich ist.</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="Auswahl eines Aufnahmebereichs, darunter die Aufnahme-Symbolleiste" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## So funktioniert’s

Nach dem Start (oder bei der Anmeldung) wartet QuickerRecorder im Hintergrund, in der Menüleiste und auf deine Kurzbefehle. Zum Aufnehmen:

1. **Öffnen** (über Dock, Menüleiste, Spotlight oder einen Kurzbefehl) – und schon bist du in der Bereichsauswahl: Zieh einen Rahmen auf oder gib seine Größe ein und wähle ein Seitenverhältnis.
2. **Aufnehmen** mit der Symbolleiste unter dem Rahmen: Mikrofon, Systemaudio und eine Kamerablase lassen sich einzeln einschalten, und im Timer-Menü stellst du einen Countdown oder „Stoppen nach“ ein.
3. **Stoppen** über die rote Kapsel in der Menüleiste oder mit deinem Kurzbefehl zum Stoppen.
4. **Das Kürzungsfenster öffnet sich, und der Clip liegt schon in der Zwischenablage.** Füge ihn sofort irgendwo ein oder kürze ihn vorher: Der gekürzte Clip ersetzt ihn dann in der Zwischenablage.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="Das Kürzungsfenster: der Clip, darunter ein Filmstreifen, der den zu behaltenden Bereich markiert" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

Aufnahmen landen standardmäßig in einem temporären Ordner, den macOS für dich aufräumt. Wähle in den Einstellungen einen Ordner, um sie zu behalten.

## Nimmt auch auf

- **Ein Fenster**, ohne das, was davor liegt, oder **ein ganzes Display**: beides direkt in der Symbolleiste der Bereichsauswahl.
- **Apps, mehrere Fenster oder ein Display aus einer Liste**: Mehr › Aus Liste auswählen …
- **Ein iPhone oder iPad** per Kabel: Mehr › iPhone/iPad …
- **Nur Audio**: Systemaudio, mit dem Mikrofon als eigener Spur oder hineingemischt.

Während der Aufnahme pausiert und stoppt die Kapsel in der Menüleiste die Aufnahme; über ihr Menü schaltest du das Mikrofon stumm, sicherst ein Bild, wechselst die Kamera oder verwirfst die Aufnahme.

## Das Kürzungsfenster

| Taste | |
|---|---|
| Leertaste | Wiedergabe/Pause |
| I / O | Anfang / Ende an die Abspielposition setzen |
| Return oder ⌘S | Sichern (ersetzt die Aufnahme) und kopieren |
| Esc | Schließen und Original behalten (liegt weiter in der Zwischenablage) |
| ⌘⌫ | Aufnahme in den Papierkorb legen |

Es öffnet MP4-, MOV- und M4A-Aufnahmen, auch solche mit getrennten Spuren für Mikrofon und Systemaudio.

## Installation

Erfordert macOS 26 (Tahoe) oder neuer.

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

Oder lade die ZIP-Datei vom [neuesten Release](../../releases/latest) herunter. Die App ist signiert und notarisiert und aktualisiert sich selbst (Einstellungen › Allgemein › Updates).

macOS fragt beim ersten Mal nach der Berechtigung für **Bildschirmaufnahme** und nach Mikrofon und Kamera, sobald du sie zum ersten Mal verwendest.

## Sprachen

Englisch, Chinesisch (vereinfacht und traditionell), Deutsch, Französisch, Italienisch, Japanisch, Koreanisch, Portugiesisch (Brasilien), Russisch und Spanisch. Die Übersetzungen wurden noch nicht muttersprachlich geprüft; Korrekturen sind willkommen.

## Selbst bauen

Xcode 26 oder neuer. Öffne `QuickerRecorder.xcodeproj` und führe das Schema QuickerRecorder aus. Die reine Logik der App (Bereichsgeometrie, Berechnungen fürs Kürzen usw.) steckt in einem Swift-Paket mit Tests:

```sh
swift test --package-path Packages/QuickerRecorderCore
```

[RELEASING.md](./RELEASING.md) beschreibt das Signieren, Notarisieren und Veröffentlichen von Releases.

## Unterstützen

Wenn dir QuickerRecorder Zeit spart, kannst du es auf Ko-fi unterstützen:

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## Danksagung und Lizenz

QuickerRecorder ist ein Fork von [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) von [lihaoyun6](https://github.com/lihaoyun6), neu gestaltet rund um einen einzigen Arbeitsablauf. Wenn dir die App nützt, unterstütze doch auch das Originalprojekt.

Wie QuickRecorder steht sie unter der [GNU AGPL v3](./LICENSE).

Sie baut auf folgenden Projekten auf:
- [Azayaka](https://github.com/Mnpn/Azayaka) von Mnpn: der Ursprung der Aufnahme-Engine von QuickRecorder.
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) von Sindre Sorhus: globale Kurzbefehle.
- [Sparkle](https://sparkle-project.org): Updates.
- [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME) von Hidden Spectrum: MP3-Ausgabe.
- [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) und [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector) von lihaoyun6.
