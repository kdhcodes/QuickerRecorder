<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>Selecciona un área. Graba. Recorta. Pega.</b><br>Un grabador de pantalla para macOS, pensado para clips que compartes y luego desechas.</p>

<p align="center"><a href="./README.md">English</a> · <a href="./README.zh-Hans.md">简体中文</a> · <a href="./README.zh-Hant.md">繁體中文</a> · <a href="./README.de.md">Deutsch</a> · Español · <a href="./README.fr.md">Français</a> · <a href="./README.it.md">Italiano</a> · <a href="./README.ja.md">日本語</a> · <a href="./README.ko.md">한국어</a> · <a href="./README.pt-BR.md">Português (Brasil)</a> · <a href="./README.ru.md">Русский</a></p>
<p align="center"><sub>Esta es una traducción del README en inglés, que es la versión de referencia.</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="Selección de un área para grabar, con la barra de herramientas de grabación debajo" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## Cómo funciona

Una vez iniciado (o al iniciar sesión), QuickerRecorder espera en segundo plano, en la barra de menús y con tus atajos listos. Para grabar:

1. **Abrir**: desde el Dock, la barra de menús, Spotlight o con un atajo de teclado. Entras directamente en la selección de área: arrastra un recuadro o escribe su tamaño, y elige una relación de aspecto.
2. **Grabar**: con la barra de herramientas que hay bajo el recuadro. Puedes activar por separado el micrófono, el audio del sistema y una burbuja de cámara, y el menú del temporizador configura una cuenta atrás o «Detener tras».
3. **Detener**: desde la cápsula roja de la barra de menús o con el atajo que hayas definido para detener.
4. **La ventana de recorte se abre con el clip ya en el portapapeles.** Pégalo donde quieras al momento, o recórtalo antes: el clip recortado lo sustituye en el portapapeles.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="La ventana de recorte: el clip, con una tira de fotogramas debajo que marca el tramo que se conserva" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

Por defecto, las grabaciones van a una carpeta temporal que macOS vacía por ti. Para conservarlas, elige una carpeta en Ajustes.

## También graba

- **Una ventana**, sin lo que tenga delante, o **una pantalla entera**: ambas opciones están en la barra de herramientas del área.
- **Apps, varias ventanas o una pantalla de una lista**: Más › Elegir de una lista…
- **Un iPhone o iPad** conectado por cable: Más › iPhone/iPad…
- **Solo audio**: el audio del sistema, con el micrófono en una pista aparte o mezclado.

Durante la grabación, la cápsula de la barra de menús pausa y detiene, y su menú silencia el micrófono, guarda un fotograma, cambia la cámara o descarta la grabación.

## La ventana de recorte

| Tecla | |
|---|---|
| Espacio | Reproducir/pausa |
| I / O | Fijar el inicio / el final en el cursor de reproducción |
| Retorno o ⌘S | Guardar, sustituyendo la grabación, y copiarla |
| Esc | Cerrar y conservar el original (sigue en el portapapeles) |
| ⌘⌫ | Trasladar la grabación a la papelera |

Abre grabaciones MP4, MOV y M4A, incluidas las que tienen pistas separadas de micrófono y de audio del sistema.

## Instalación

Requiere macOS 26 (Tahoe) o posterior.

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

O descarga el zip de la [última versión](../../releases/latest). La app está firmada y notarizada, y se actualiza sola (Ajustes › General › Actualizaciones).

macOS pide permiso de **Grabación de pantalla** la primera vez, y del micrófono y la cámara cuando los usas por primera vez.

## Idiomas

Inglés, chino (simplificado y tradicional), francés, alemán, italiano, japonés, coreano, portugués (Brasil), ruso y español. Las traducciones no las han revisado hablantes nativos; las correcciones son bienvenidas.

## Compilación

Xcode 26 o posterior. Abre `QuickerRecorder.xcodeproj` y ejecuta el esquema QuickerRecorder. La lógica pura de la app (geometría del área, cálculos del recorte, etc.) está en un paquete de Swift con tests:

```sh
swift test --package-path Packages/QuickerRecorderCore
```

[RELEASING.md](./RELEASING.md) explica cómo firmar, notarizar y publicar versiones.

## Apoyar

Si QuickerRecorder te ahorra tiempo, puedes apoyarlo en Ko-fi:

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## Créditos y licencia

QuickerRecorder es un fork de [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) de [lihaoyun6](https://github.com/lihaoyun6), rediseñado en torno a un único flujo de trabajo. Si te resulta útil, plantéate apoyar el proyecto original.

Se distribuye bajo la [GNU AGPL v3](./LICENSE), como QuickRecorder.

Se basa en:
- [Azayaka](https://github.com/Mnpn/Azayaka) de Mnpn: el origen del motor de grabación de QuickRecorder.
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) de Sindre Sorhus: atajos globales.
- [Sparkle](https://sparkle-project.org): actualizaciones.
- [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME) de Hidden Spectrum: salida en MP3.
- [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) y [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector) de lihaoyun6.
