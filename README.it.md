<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>Seleziona un'area. Registra. Ritaglia. Incolla.</b><br>Un registratore dello schermo per macOS, pensato per clip da condividere e poi buttare.</p>

<p align="center"><a href="./README.md">English</a> · <a href="./README.zh-Hans.md">简体中文</a> · <a href="./README.zh-Hant.md">繁體中文</a> · <a href="./README.de.md">Deutsch</a> · <a href="./README.es.md">Español</a> · <a href="./README.fr.md">Français</a> · Italiano · <a href="./README.ja.md">日本語</a> · <a href="./README.ko.md">한국어</a> · <a href="./README.pt-BR.md">Português (Brasil)</a> · <a href="./README.ru.md">Русский</a></p>
<p align="center"><sub>Questa è una traduzione del README in inglese, che resta il testo di riferimento.</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="Selezione dell'area da registrare, con la barra di registrazione sotto" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## Come funziona

Una volta avviato (o al login), QuickerRecorder resta in attesa in background, nella barra dei menu e sulle tue abbreviazioni. Per registrare:

1. **Aprilo** (dal Dock, dalla barra dei menu, da Spotlight o con un'abbreviazione) e passi subito alla selezione dell'area: trascina un riquadro o digitane le dimensioni, e scegli le proporzioni.
2. **Registra** con la barra sotto il riquadro: microfono, audio di sistema e bolla della videocamera si attivano uno per uno, e il menu del timer imposta un conto alla rovescia o «Interrompi dopo».
3. **Interrompi** dalla capsula rossa nella barra dei menu, o con la tua abbreviazione per Interrompi.
4. **La finestra di ritaglio si apre con la clip già negli appunti.** Incollala subito dove vuoi, oppure ritagliala prima: la clip ritagliata la sostituisce negli appunti.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="La finestra di ritaglio: la clip, con sotto una striscia di fotogrammi che indica l'intervallo da tenere" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

Per impostazione predefinita le registrazioni finiscono in una cartella temporanea, che macOS svuota da solo. Per conservarle, scegli una cartella in Impostazioni.

## Registra anche

- **Una finestra**, senza ciò che le sta davanti, oppure **un intero monitor**: entrambi dalla barra dell'area.
- **App, più finestre o un monitor da un elenco**: Altro › Scegli da un elenco…
- **Un iPhone o un iPad** collegato via cavo: Altro › iPhone/iPad…
- **Solo audio**: l'audio di sistema, con il microfono su una traccia separata o mixato insieme.

Durante la registrazione, la capsula nella barra dei menu mette in pausa e interrompe; il suo menu disattiva il microfono, salva un fotogramma, cambia videocamera o elimina la registrazione.

## La finestra di ritaglio

| Tasto | |
|---|---|
| Spazio | Riproduci / pausa |
| I / O | Imposta l'inizio / la fine sull'indicatore di riproduzione |
| A capo o ⌘S | Salva, sostituisci la registrazione e copiala |
| Esc | Chiudi mantenendo l'originale (ancora negli appunti) |
| ⌘⌫ | Sposta la registrazione nel Cestino |

Apre registrazioni MP4, MOV e M4A, anche con tracce separate per il microfono e l'audio di sistema.

## Installazione

Richiede macOS 26 (Tahoe) o versione successiva.

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

Oppure scarica lo zip dall'[ultima versione](../../releases/latest). L'app è firmata e autenticata da Apple, e si aggiorna da sola (Impostazioni › Generali › Aggiornamenti).

La prima volta macOS chiede l'autorizzazione **Registrazione schermo**, e quella per microfono e videocamera quando li usi per la prima volta.

## Lingue

Inglese, cinese (semplificato e tradizionale), francese, tedesco, italiano, giapponese, coreano, portoghese (Brasile), russo e spagnolo. Le traduzioni non sono state revisionate da madrelingua: le correzioni sono benvenute.

## Compilazione

Xcode 26 o versione successiva. Apri `QuickerRecorder.xcodeproj` ed esegui lo schema QuickerRecorder. La logica pura dell'app (geometria dell'area, calcoli del ritaglio e così via) si trova in un pacchetto Swift con i relativi test:

```sh
swift test --package-path Packages/QuickerRecorderCore
```

[RELEASING.md](./RELEASING.md) spiega come firmare, autenticare e pubblicare le release.

## Sostieni

Se QuickerRecorder ti fa risparmiare tempo, puoi sostenerlo su Ko-fi:

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## Riconoscimenti e licenza

QuickerRecorder è un fork di [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) di [lihaoyun6](https://github.com/lihaoyun6), riprogettato attorno a un unico flusso di lavoro. Se ti è utile, valuta di sostenere il progetto originale.

È distribuito con licenza [GNU AGPL v3](./LICENSE), come QuickRecorder.

Si basa su:
- [Azayaka](https://github.com/Mnpn/Azayaka) di Mnpn: l'origine del motore di registrazione di QuickRecorder.
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) di Sindre Sorhus: abbreviazioni globali.
- [Sparkle](https://sparkle-project.org): aggiornamenti.
- [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME) di Hidden Spectrum: esportazione in MP3.
- [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) e [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector) di lihaoyun6.
