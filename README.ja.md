<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>範囲を選んで、収録して、トリムして、ペースト。</b><br>共有したらすぐ捨てるクリップのための、macOS 用画面収録 App です。</p>

<p align="center"><a href="./README.md">English</a> · <a href="./README.zh-Hans.md">简体中文</a> · <a href="./README.zh-Hant.md">繁體中文</a> · <a href="./README.de.md">Deutsch</a> · <a href="./README.es.md">Español</a> · <a href="./README.fr.md">Français</a> · <a href="./README.it.md">Italiano</a> · 日本語 · <a href="./README.ko.md">한국어</a> · <a href="./README.pt-BR.md">Português (Brasil)</a> · <a href="./README.ru.md">Русский</a></p>
<p align="center"><sub>これは英語版 README の翻訳です。基準となるのは英語版です。</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="収録する範囲を選択しているところ。その下に収録用のツールバー" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## 使い方

起動すると（またはログイン時に）、QuickerRecorder はバックグラウンドで待機し、メニューバーやショートカットからすぐ使えます。収録するには：

1. **開く**（Dock、メニューバー、Spotlight、またはショートカットから）と、すぐに範囲選択が始まります。枠をドラッグするかサイズを入力して、縦横比を選びます。
2. 枠の下のツールバーから **収録** します。マイク、システムオーディオ、カメラのバブルはそれぞれオンにでき、タイマーメニューではカウントダウンや「自動停止」を設定できます。
3. メニューバーの赤いカプセル、または停止用のショートカットで **停止** します。
4. **トリムウインドウが開いた時点で、クリップはもうクリップボードに入っています。** そのままどこにでもペーストできます。先にトリムすると、トリムしたクリップがクリップボードの内容と置き換わります。

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="トリムウインドウ：クリップと、その下で残す範囲を示すフィルムストリップ" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

収録はデフォルトで一時フォルダに保存され、macOS が自動的に片付けます。残しておきたい場合は、設定で保存先のフォルダを選んでください。

## ほかにも収録できるもの

- **ウインドウ**（手前に重なっているものは写りません）、または **ディスプレイ全体**：どちらも範囲選択のツールバーから。
- **リストから選んだ App、複数のウインドウ、ディスプレイ**：その他 › リストから選択…
- ケーブルで接続した **iPhone や iPad**：その他 › iPhone/iPad…
- **オーディオのみ**：システムオーディオを収録し、マイクは別トラックにすることもミックスすることもできます。

収録中は、メニューバーのカプセルで一時停止と停止ができます。カプセルのメニューからは、マイクの消音、フレームの保存、カメラの切り替え、収録の破棄ができます。

## トリムウインドウ

| キー | |
|---|---|
| スペース | 再生/一時停止 |
| I / O | 再生ヘッドの位置を開始/終了位置に設定 |
| return または ⌘S | 保存して収録を置き換え、コピー |
| esc | 閉じる。元の収録はそのまま残ります（クリップボードにも入ったまま） |
| ⌘⌫ | 収録をゴミ箱に入れる |

MP4、MOV、M4A の収録を開けます。マイクとシステムオーディオが別トラックになっているものにも対応しています。

## インストール

macOS 26（Tahoe）以降が必要です。

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

または、[最新リリース](../../releases/latest)から zip をダウンロードしてください。App は署名・公証済みで、自動でアップデートされます（設定 › 一般 › アップデート）。

初回は macOS から **画面収録** の許可を求められます。マイクとカメラは、初めて使うときに許可を求められます。

## 言語

英語、中国語（簡体字・繁体字）、フランス語、ドイツ語、イタリア語、日本語、韓国語、ポルトガル語（ブラジル）、ロシア語、スペイン語。翻訳はネイティブスピーカーのレビューを受けていません。修正を歓迎します。

## ビルド

Xcode 26 以降が必要です。`QuickerRecorder.xcodeproj` を開いて、QuickerRecorder スキームを実行します。App の純粋なロジック（範囲のジオメトリやトリムの計算など）は、テスト付きの Swift パッケージにあります。

```sh
swift test --package-path Packages/QuickerRecorderCore
```

署名、公証、リリースの公開については [RELEASING.md](./RELEASING.md) を参照してください。

## サポート

QuickerRecorder が時間の節約に役立ったら、Ko-fi で支援できます。

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## クレジットとライセンス

QuickerRecorder は、[lihaoyun6](https://github.com/lihaoyun6) による [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) のフォークで、ひとつのワークフローを中心に再設計したものです。役に立ったら、オリジナルのプロジェクトへの支援もご検討ください。

QuickRecorder と同じく、[GNU AGPL v3](./LICENSE) でライセンスされています。

以下のプロジェクトを利用しています。
- [Azayaka](https://github.com/Mnpn/Azayaka)（Mnpn）：QuickRecorder の収録エンジンの原点。
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)（Sindre Sorhus）：グローバルショートカット。
- [Sparkle](https://sparkle-project.org)：アップデート。
- [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME)（Hidden Spectrum）：MP3 出力。
- [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) と [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector)（lihaoyun6）。
