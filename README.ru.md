<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>Выберите область. Запишите. Обрежьте. Вставьте.</b><br>Запись экрана для macOS — для клипов, которыми делятся и которые потом не нужны.</p>

<p align="center"><a href="./README.md">English</a> · <a href="./README.zh-Hans.md">简体中文</a> · <a href="./README.zh-Hant.md">繁體中文</a> · <a href="./README.de.md">Deutsch</a> · <a href="./README.es.md">Español</a> · <a href="./README.fr.md">Français</a> · <a href="./README.it.md">Italiano</a> · <a href="./README.ja.md">日本語</a> · <a href="./README.ko.md">한국어</a> · <a href="./README.pt-BR.md">Português (Brasil)</a> · Русский</p>
<p align="center"><sub>Это перевод английского README, который считается основным.</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="Выбор области для записи, под ней — панель записи" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## Как это работает

После запуска (или при входе в систему) QuickerRecorder ждет в фоне — в строке меню и на ваших сочетаниях клавиш. Чтобы записать:

1. **Откройте программу** (из Dock, строки меню, Spotlight или сочетанием клавиш) — и сразу начнется выбор области: растяните рамку или введите ее размер и выберите соотношение сторон.
2. **Нажмите «Записать»** на панели под рамкой. Микрофон, системный звук и камеру в кружке можно включить по отдельности, а в меню таймера — задать обратный отсчет или «Остановить через».
3. **Остановите запись** красной капсулой в строке меню или сочетанием клавиш, назначенным для «Остановить».
4. **Окно обрезки открывается, когда клип уже в буфере обмена.** Сразу вставьте его куда угодно или сначала обрежьте: обрезанный клип заменит его в буфере обмена.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="Окно обрезки: клип, под ним — лента кадров с отмеченным фрагментом, который останется" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

По умолчанию записи сохраняются во временную папку, которую macOS очищает сама. Чтобы сохранять их, выберите папку в Настройках.

## Что еще можно записать

- **Окно** — без того, что его перекрывает, — или **весь дисплей**: обе кнопки есть на панели области.
- **Приложения, несколько окон или дисплей из списка**: Еще › Выбрать из списка…
- **iPhone или iPad**, подключенный кабелем: Еще › iPhone/iPad…
- **Только аудио**: системный звук, а микрофон — отдельной дорожкой или вместе с ним.

Во время записи капсула в строке меню ставит запись на паузу и останавливает ее, а в ее меню можно выключить микрофон, сохранить кадр, переключить камеру или удалить запись.

## Окно обрезки

| Клавиша | |
|---|---|
| Пробел | Воспроизвести / пауза |
| I / O | Задать начало / конец по указателю воспроизведения |
| Return или ⌘S | Сохранить, заменив запись, и скопировать |
| Esc | Закрыть, оставив оригинал (он по-прежнему в буфере обмена) |
| ⌘⌫ | Переместить запись в Корзину |

Открывает записи MP4, MOV и M4A, в том числе с отдельными дорожками микрофона и системного звука.

## Установка

Требуется macOS 26 (Tahoe) или новее.

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

Или скачайте zip-архив со страницы [последнего выпуска](../../releases/latest). Программа подписана и нотаризована и обновляется сама (Настройки › Основные › Обновления).

При первом запуске macOS запросит разрешение **«Запись экрана»**, а доступ к микрофону и камере — когда вы впервые их используете.

## Языки

Английский, китайский (упрощенный и традиционный), французский, немецкий, итальянский, японский, корейский, португальский (Бразилия), русский и испанский. Переводы не проверялись носителями языка — исправления приветствуются.

## Сборка

Xcode 26 или новее. Откройте `QuickerRecorder.xcodeproj` и запустите схему QuickerRecorder. Чистая логика программы (геометрия области, расчеты для обрезки и т. д.) вынесена в пакет Swift с тестами:

```sh
swift test --package-path Packages/QuickerRecorderCore
```

В [RELEASING.md](./RELEASING.md) описано, как подписывать, нотаризовать и публиковать выпуски.

## Поддержать

Если QuickerRecorder экономит вам время, его можно поддержать на Ko-fi:

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## Благодарности и лицензия

QuickerRecorder — форк [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) от [lihaoyun6](https://github.com/lihaoyun6), переработанный под один сценарий работы. Если он вам пригодился, поддержите исходный проект.

Распространяется по лицензии [GNU AGPL v3](./LICENSE), как и QuickRecorder.

В основе:
- [Azayaka](https://github.com/Mnpn/Azayaka) от Mnpn: из него вырос движок записи QuickRecorder.
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) от Sindre Sorhus: глобальные сочетания клавиш.
- [Sparkle](https://sparkle-project.org): обновления.
- [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME) от Hidden Spectrum: сохранение в MP3.
- [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) и [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector) от lihaoyun6.
