<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>Sélectionnez une zone. Enregistrez. Découpez. Collez.</b><br>Un enregistreur d’écran pour macOS, pensé pour les extraits que l’on partage puis que l’on jette.</p>

<p align="center"><a href="./README.md">English</a> · <a href="./README.zh-Hans.md">简体中文</a> · <a href="./README.zh-Hant.md">繁體中文</a> · <a href="./README.de.md">Deutsch</a> · <a href="./README.es.md">Español</a> · Français · <a href="./README.it.md">Italiano</a> · <a href="./README.ja.md">日本語</a> · <a href="./README.ko.md">한국어</a> · <a href="./README.pt-BR.md">Português (Brasil)</a> · <a href="./README.ru.md">Русский</a></p>
<p align="center"><sub>Ceci est une traduction du README anglais, qui fait référence.</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="Sélection d’une zone à enregistrer, avec la barre d’outils d’enregistrement en dessous" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## Fonctionnement

Une fois lancé (ou à l’ouverture de session), QuickerRecorder attend en arrière-plan, dans la barre des menus et sur vos raccourcis. Pour enregistrer :

1. **Ouvrir l’app** (Dock, barre des menus, Spotlight ou raccourci) : vous arrivez directement dans la sélection de zone. Tracez un cadre ou saisissez sa taille, puis choisissez des proportions.
2. **Enregistrer** avec la barre d’outils sous le cadre : le micro, l’audio système et une bulle caméra s’activent chacun séparément, et le menu du minuteur règle un compte à rebours ou « Arrêter après ».
3. **Arrêter** depuis la capsule rouge de la barre des menus, ou avec votre raccourci d’arrêt.
4. **La fenêtre de découpage s’ouvre, l’extrait déjà dans le presse-papiers.** Collez-le tout de suite où vous voulez, ou découpez-le d’abord : l’extrait découpé le remplace dans le presse-papiers.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="La fenêtre de découpage : l’extrait, avec en dessous une bande d’images qui délimite la partie à conserver" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

Par défaut, les enregistrements vont dans un dossier temporaire que macOS vide pour vous. Choisissez un dossier dans les Réglages pour les conserver.

## Enregistre aussi

- **Une fenêtre**, sans ce qui se trouve devant, ou **un écran entier** : les deux depuis la barre d’outils de la zone.
- **Des apps, plusieurs fenêtres ou un écran depuis une liste** : Plus › Choisir dans une liste…
- **Un iPhone ou un iPad** connecté par câble : Plus › iPhone/iPad…
- **L’audio seul** : l’audio système, avec le micro sur une piste séparée ou intégré au mixage.

Pendant l’enregistrement, la capsule de la barre des menus permet de mettre en pause et d’arrêter ; son menu coupe le micro, enregistre une image, change de caméra ou supprime l’enregistrement.

## La fenêtre de découpage

| Touche | |
|---|---|
| Espace | Lecture / Pause |
| I / O | Placer le début / la fin sur la tête de lecture |
| Retour ou ⌘S | Enregistrer en remplaçant l’enregistrement, puis copier |
| Échap | Fermer en gardant l’original (toujours dans le presse-papiers) |
| ⌘⌫ | Placer l’enregistrement dans la corbeille |

Elle ouvre les enregistrements MP4, MOV et M4A, y compris ceux dont le micro et l’audio système sont sur des pistes séparées.

## Installation

Nécessite macOS 26 (Tahoe) ou ultérieur.

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

Ou téléchargez le zip de la [dernière version](../../releases/latest). L’app est signée et notarisée, et se met à jour toute seule (Réglages › Général › Mises à jour).

macOS demande l’autorisation d’**enregistrement de l’écran** la première fois, puis l’accès au micro et à la caméra lors de leur première utilisation.

## Langues

Anglais, allemand, chinois (simplifié et traditionnel), coréen, espagnol, français, italien, japonais, portugais (Brésil) et russe. Les traductions n’ont pas été relues par des locuteurs natifs ; les corrections sont les bienvenues.

## Compilation

Xcode 26 ou ultérieur. Ouvrez `QuickerRecorder.xcodeproj` et lancez le schéma QuickerRecorder. La logique pure de l’app (géométrie de la zone, calculs du découpage, etc.) se trouve dans un package Swift doté de tests :

```sh
swift test --package-path Packages/QuickerRecorderCore
```

[RELEASING.md](./RELEASING.md) explique comment signer, notariser et publier les versions.

## Soutenir

Si QuickerRecorder vous fait gagner du temps, vous pouvez le soutenir sur Ko-fi :

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## Remerciements et licence

QuickerRecorder est un fork de [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) de [lihaoyun6](https://github.com/lihaoyun6), repensé autour d’un seul flux de travail. S’il vous est utile, pensez à soutenir le projet d’origine.

Comme QuickRecorder, il est distribué sous licence [GNU AGPL v3](./LICENSE).

Il s’appuie sur :
- [Azayaka](https://github.com/Mnpn/Azayaka) de Mnpn : à l’origine du moteur d’enregistrement de QuickRecorder.
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) de Sindre Sorhus : raccourcis globaux.
- [Sparkle](https://sparkle-project.org) : mises à jour.
- [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME) de Hidden Spectrum : sortie MP3.
- [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) et [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector) de lihaoyun6.
