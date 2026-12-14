<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>选区域。录制。修剪。粘贴。</b><br>一款 macOS 录屏工具，专为随手分享、用完即弃的短片而设计。</p>

<p align="center"><a href="./README.md">English</a> · 简体中文 · <a href="./README.zh-Hant.md">繁體中文</a> · <a href="./README.de.md">Deutsch</a> · <a href="./README.es.md">Español</a> · <a href="./README.fr.md">Français</a> · <a href="./README.it.md">Italiano</a> · <a href="./README.ja.md">日本語</a> · <a href="./README.ko.md">한국어</a> · <a href="./README.pt-BR.md">Português (Brasil)</a> · <a href="./README.ru.md">Русский</a></p>
<p align="center"><sub>本文译自英文 README，内容以英文版为准。</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="选择要录制的区域，下方是录制工具栏" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## 使用方法

启动后（或登录时），QuickerRecorder 会在后台待命，可通过菜单栏或快捷键使用。录制步骤：

1. **打开 App**（通过程序坞、菜单栏、聚焦搜索或快捷键），直接进入区域选择：拖出一个框，或输入尺寸，并选择宽高比。
2. **录制**：用框下方的工具栏开始录制。麦克风、系统音频和摄像头浮窗都可单独打开，计时器菜单可设置倒计时或“自动停止”。
3. **停止**：点按菜单栏中的红色胶囊，或使用你设定的“停止”快捷键。
4. **修剪窗口打开时，片段已经在剪贴板上了。** 可以立即粘贴到任何地方，也可以先修剪：修剪后的片段会替换剪贴板中的内容。

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="修剪窗口：上方是片段，下方的胶片条标出要保留的范围" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

录制内容默认存放在临时文件夹中，macOS 会自动清理。如需保留，请在“设置”中选择一个文件夹。

## 其他录制方式

- **单个窗口**（不含挡在它前面的内容），或**整个显示器**：两者都在区域工具栏上。
- **App、多个窗口，或从列表中选择显示器**：更多 › 从列表中选择…
- 通过线缆连接的 **iPhone 或 iPad**：更多 › iPhone/iPad…
- **仅音频**：录制系统音频，麦克风可作为单独的音轨，也可混入其中。

录制时，菜单栏胶囊可暂停和停止录制；它的菜单还可以将麦克风静音、存储当前帧、切换摄像头或丢弃录制内容。

## 修剪窗口

| 按键 | |
|---|---|
| 空格键 | 播放/暂停 |
| I / O | 将开头/结尾设在播放头位置 |
| Return 键或 ⌘S | 存储（替换原录制内容）并拷贝 |
| Esc 键 | 关闭并保留原始录制内容（仍在剪贴板上） |
| ⌘⌫ | 将录制内容移到废纸篓 |

可打开 MP4、MOV 和 M4A 录制文件，包括麦克风和系统音频分别位于独立音轨的文件。

## 安装

需要 macOS 26（Tahoe）或更高版本。

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

也可以从[最新版本](../../releases/latest)下载 zip 文件。App 已签名并经过公证，并可自动更新（设置 › 通用 › 更新）。

首次使用时，macOS 会请求**录屏**权限；首次使用麦克风和摄像头时，也会请求相应的权限。

## 语言

英语、中文（简体和繁体）、法语、德语、意大利语、日语、韩语、葡萄牙语（巴西）、俄语和西班牙语。译文尚未经过母语人士审校，欢迎指正。

## 构建

需要 Xcode 26 或更高版本。打开 `QuickerRecorder.xcodeproj`，运行 QuickerRecorder scheme。App 的纯逻辑部分（区域几何、修剪计算等）位于一个带测试的 Swift 包中：

```sh
swift test --package-path Packages/QuickerRecorderCore
```

[RELEASING.md](./RELEASING.md) 介绍了签名、公证和发布新版本的流程。

## 支持

如果 QuickerRecorder 为你节省了时间，欢迎在 Ko-fi 上支持它：

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## 致谢与许可证

QuickerRecorder 是 [lihaoyun6](https://github.com/lihaoyun6) 开发的 [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) 的分支，围绕单一工作流程重新设计。如果它对你有帮助，请考虑支持原项目。

与 QuickRecorder 一样，本项目采用 [GNU AGPL v3](./LICENSE) 许可证。

本项目基于：
- Mnpn 开发的 [Azayaka](https://github.com/Mnpn/Azayaka)：QuickRecorder 录制引擎的源头。
- Sindre Sorhus 开发的 [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)：全局快捷键。
- [Sparkle](https://sparkle-project.org)：自动更新。
- Hidden Spectrum 开发的 [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME)：MP3 输出。
- lihaoyun6 开发的 [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) 和 [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector)。
