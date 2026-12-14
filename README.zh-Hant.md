<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>選區域。錄製。修剪。貼上。</b><br>一款 macOS 螢幕錄影工具，專為隨手分享、用完即丟的短片而設計。</p>

<p align="center"><a href="./README.md">English</a> · <a href="./README.zh-Hans.md">简体中文</a> · 繁體中文 · <a href="./README.de.md">Deutsch</a> · <a href="./README.es.md">Español</a> · <a href="./README.fr.md">Français</a> · <a href="./README.it.md">Italiano</a> · <a href="./README.ja.md">日本語</a> · <a href="./README.ko.md">한국어</a> · <a href="./README.pt-BR.md">Português (Brasil)</a> · <a href="./README.ru.md">Русский</a></p>
<p align="center"><sub>本文譯自英文版 README，內容以英文版為準。</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="選擇要錄製的區域，下方是錄製工具列" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## 使用方式

啟動後（或登入時），QuickerRecorder 會在背景待命，可透過選單列或快速鍵使用。錄製步驟：

1. **打開 App**（從 Dock、選單列、Spotlight 或快速鍵），直接進入區域選擇：拖出一個框，或輸入尺寸，並選擇長寬比。
2. **錄製**：用框下方的工具列開始錄製。麥克風、系統音訊和相機疊層都能個別開啟，計時器選單可設定倒數或「自動停止」。
3. **停止**：按一下選單列中的紅色膠囊，或使用你設定的「停止」快速鍵。
4. **修剪視窗打開時，片段已經在剪貼板上了。** 可以馬上貼到任何地方，也可以先修剪：修剪後的片段會取代剪貼板上的內容。

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="修剪視窗：上方是片段，下方的膠卷條標出要保留的範圍" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

錄製內容預設存放在暫存檔案夾，macOS 會自動清理。如要保留，請在「設定」中選擇一個檔案夾。

## 其他錄製方式

- **單一視窗**（不含擋在它前方的內容），或**整個顯示器**：兩者都在區域工具列上。
- **App、多個視窗，或從列表中選擇顯示器**：更多 › 從列表中選擇…
- 以連接線連接的 **iPhone 或 iPad**：更多 › iPhone/iPad…
- **僅音訊**：錄製系統音訊，麥克風可保留為獨立音軌，也可混入其中。

錄製時，選單列膠囊可暫停和停止錄製；它的選單還能將麥克風靜音、儲存目前影格、切換相機或丟棄錄製內容。

## 修剪視窗

| 按鍵 | |
|---|---|
| 空白鍵 | 播放 / 暫停 |
| I / O | 將開頭 / 結尾設在播放磁頭位置 |
| Return 或 ⌘S | 儲存（取代原錄製內容）並拷貝 |
| Esc | 關閉並保留原始錄製內容（仍在剪貼板上） |
| ⌘⌫ | 將錄製內容丟到垃圾桶 |

可打開 MP4、MOV 和 M4A 錄製檔，包括麥克風和系統音訊分別位於獨立音軌的檔案。

## 安裝

需要 macOS 26（Tahoe）或以上版本。

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

也可以從[最新版本](../../releases/latest)下載 zip 檔。App 已簽署並經過公證，且會自動更新（設定 › 一般 › 更新）。

第一次使用時，macOS 會要求**螢幕錄製**權限；第一次使用麥克風和相機時，也會要求相應的權限。

## 語言

英文、中文（簡體與繁體）、法文、德文、義大利文、日文、韓文、葡萄牙文（巴西）、俄文和西班牙文。譯文尚未經母語人士審閱，歡迎指正。

## 建置

需要 Xcode 26 或以上版本。打開 `QuickerRecorder.xcodeproj`，執行 QuickerRecorder scheme。App 的純邏輯部分（區域幾何、修剪計算等）位於一個附有測試的 Swift 套件中：

```sh
swift test --package-path Packages/QuickerRecorderCore
```

[RELEASING.md](./RELEASING.md) 說明了簽署、公證和發佈新版本的流程。

## 支持

如果 QuickerRecorder 幫你省下了時間，歡迎在 Ko-fi 上支持它：

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## 致謝與授權

QuickerRecorder 是 [lihaoyun6](https://github.com/lihaoyun6) 開發的 [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) 的分支，圍繞單一工作流程重新設計。如果它對你有幫助，請考慮支持原專案。

與 QuickRecorder 相同，本專案採用 [GNU AGPL v3](./LICENSE) 授權。

本專案建立在以下專案之上：
- Mnpn 開發的 [Azayaka](https://github.com/Mnpn/Azayaka)：QuickRecorder 錄製引擎的源頭。
- Sindre Sorhus 開發的 [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)：全域快速鍵。
- [Sparkle](https://sparkle-project.org)：自動更新。
- Hidden Spectrum 開發的 [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME)：MP3 輸出。
- lihaoyun6 開發的 [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) 和 [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector)。
