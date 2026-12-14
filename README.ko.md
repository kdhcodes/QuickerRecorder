<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>영역을 선택하고, 녹화하고, 다듬고, 붙여넣기.</b><br>공유하고 나면 버리는 클립을 위한 macOS 화면 녹화 앱.</p>

<p align="center"><a href="./README.md">English</a> · <a href="./README.zh-Hans.md">简体中文</a> · <a href="./README.zh-Hant.md">繁體中文</a> · <a href="./README.de.md">Deutsch</a> · <a href="./README.es.md">Español</a> · <a href="./README.fr.md">Français</a> · <a href="./README.it.md">Italiano</a> · <a href="./README.ja.md">日本語</a> · 한국어 · <a href="./README.pt-BR.md">Português (Brasil)</a> · <a href="./README.ru.md">Русский</a></p>
<p align="center"><sub>이 문서는 영어 README의 번역본이며, 기준이 되는 문서는 영어 README입니다.</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="녹화할 영역을 선택하는 화면과 그 아래의 녹화 도구 막대" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## 사용 방법

실행하면(또는 로그인할 때) QuickerRecorder는 백그라운드에서 대기하며, 메뉴 막대와 단축키로 바로 쓸 수 있습니다. 녹화하려면:

1. **열면**(Dock, 메뉴 막대, Spotlight 또는 단축키) 바로 영역 선택이 시작됩니다. 상자를 드래그하거나 크기를 입력하고, 화면비를 고르세요.
2. 상자 아래의 도구 막대로 **녹화**합니다. 마이크, 시스템 오디오, 카메라 버블을 각각 켤 수 있고, 타이머 메뉴에서 카운트다운이나 '자동 중단'을 설정할 수 있습니다.
3. 메뉴 막대의 빨간 캡슐이나 중단 단축키로 **중단**합니다.
4. **다듬기 윈도우가 열릴 때 클립은 이미 클립보드에 있습니다.** 바로 어디에든 붙여넣거나, 먼저 다듬으세요. 다듬으면 클립보드의 클립이 다듬은 클립으로 바뀝니다.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="다듬기 윈도우: 클립과, 그 아래에서 남길 범위를 표시하는 필름 스트립" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

녹화 파일은 기본적으로 임시 폴더에 저장되며, macOS가 알아서 정리합니다. 보관하려면 설정에서 폴더를 선택하세요.

## 그 밖의 녹화 대상

- **윈도우**(앞을 가리는 것은 제외) 또는 **디스플레이 전체**: 둘 다 영역 도구 막대에 있습니다.
- **목록에서 고른 앱, 여러 윈도우 또는 디스플레이**: 더 보기 › 목록에서 선택…
- 케이블로 연결한 **iPhone 또는 iPad**: 더 보기 › iPhone/iPad…
- **오디오만**: 시스템 오디오를 녹음하며, 마이크는 별도 트랙으로 두거나 함께 믹스할 수 있습니다.

녹화 중에는 메뉴 막대의 캡슐로 일시 정지하거나 중단할 수 있고, 캡슐의 메뉴에서 마이크 음소거, 프레임 저장, 카메라 전환, 녹화 폐기를 할 수 있습니다.

## 다듬기 윈도우

| 키 | |
|---|---|
| 스페이스 바 | 재생/일시 정지 |
| I / O | 재생헤드 위치를 시작/끝 지점으로 설정 |
| Return 또는 ⌘S | 저장(녹화를 대치)하고 복사 |
| Esc | 닫기(원본 유지, 클립보드에도 그대로 있음) |
| ⌘⌫ | 녹화를 휴지통으로 이동 |

MP4, MOV, M4A 녹화 파일을 열 수 있으며, 마이크와 시스템 오디오가 별도 트랙으로 된 파일도 지원합니다.

## 설치

macOS 26(Tahoe) 이상이 필요합니다.

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

또는 [최신 릴리스](../../releases/latest)에서 zip 파일을 다운로드하세요. 앱은 서명 및 공증되어 있으며, 스스로 업데이트됩니다(설정 › 일반 › 업데이트).

처음 실행하면 macOS가 **화면 기록** 권한을 요청하고, 마이크와 카메라는 처음 사용할 때 권한을 요청합니다.

## 언어

영어, 중국어(간체 및 번체), 프랑스어, 독일어, 이탈리아어, 일본어, 한국어, 포르투갈어(브라질), 러시아어, 스페인어. 번역은 원어민의 검토를 거치지 않았습니다. 수정 제안을 환영합니다.

## 빌드

Xcode 26 이상이 필요합니다. `QuickerRecorder.xcodeproj`를 열고 QuickerRecorder 스킴을 실행하세요. 앱의 순수 로직(영역 기하, 다듬기 계산 등)은 테스트가 포함된 Swift 패키지에 있습니다.

```sh
swift test --package-path Packages/QuickerRecorderCore
```

서명, 공증, 릴리스 게시 방법은 [RELEASING.md](./RELEASING.md)를 참고하세요.

## 후원

QuickerRecorder가 시간을 아껴 주었다면 Ko-fi에서 후원할 수 있습니다.

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## 크레딧 및 라이선스

QuickerRecorder는 [lihaoyun6](https://github.com/lihaoyun6)의 [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder)를 포크해 하나의 워크플로를 중심으로 다시 설계한 앱입니다. 유용하게 쓰고 계신다면 원본 프로젝트의 후원도 고려해 주세요.

QuickRecorder와 마찬가지로 [GNU AGPL v3](./LICENSE) 라이선스를 따릅니다.

사용한 프로젝트:
- [Azayaka](https://github.com/Mnpn/Azayaka) (Mnpn): QuickRecorder 녹화 엔진의 출발점.
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) (Sindre Sorhus): 전역 단축키.
- [Sparkle](https://sparkle-project.org): 업데이트.
- [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME) (Hidden Spectrum): MP3 출력.
- lihaoyun6의 [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) 및 [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector).
