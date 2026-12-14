<p align="center">
<img src="./img/icon.png" width="160" height="160" />
</p>
<h1 align="center">QuickerRecorder</h1>
<p align="center"><b>Selecione uma área. Grave. Recorte. Cole.</b><br>Um gravador de tela para macOS, feito para clipes que você compartilha e depois descarta.</p>

<p align="center"><a href="./README.md">English</a> · <a href="./README.zh-Hans.md">简体中文</a> · <a href="./README.zh-Hant.md">繁體中文</a> · <a href="./README.de.md">Deutsch</a> · <a href="./README.es.md">Español</a> · <a href="./README.fr.md">Français</a> · <a href="./README.it.md">Italiano</a> · <a href="./README.ja.md">日本語</a> · <a href="./README.ko.md">한국어</a> · Português (Brasil) · <a href="./README.ru.md">Русский</a></p>
<p align="center"><sub>Esta é uma tradução do README em inglês, que é a versão de referência.</sub></p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/area-dark.jpg">
  <img alt="Escolhendo uma área para gravar, com a barra de ferramentas de gravação logo abaixo" src="./img/area-light.jpg" width="840"/>
</picture>
</p>

## Como funciona

Depois de aberto (ou ao iniciar a sessão), o QuickerRecorder fica em segundo plano, na barra de menus e nos seus atalhos. Para gravar:

1. **Abrir**: pelo Dock, pela barra de menus, pelo Spotlight ou por um atalho. Você vai direto para a seleção de área: arraste um retângulo ou digite o tamanho dele, e escolha uma proporção.
2. **Gravar**: pela barra de ferramentas abaixo do retângulo. Microfone, áudio do sistema e uma bolha de câmera podem ser ativados individualmente, e o menu do temporizador define uma contagem regressiva ou "Parar após".
3. **Parar**: pela cápsula vermelha na barra de menus ou pelo atalho que você definiu para parar.
4. **A janela de recorte abre com o clipe já na área de transferência.** Cole onde quiser na hora, ou recorte antes: o clipe recortado o substitui na área de transferência.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./img/trim-dark.jpg">
  <img alt="A janela de recorte: o clipe, com uma faixa de quadros abaixo marcando o trecho a manter" src="./img/trim-light.jpg" width="760"/>
</picture>
</p>

Por padrão, as gravações vão para uma pasta temporária, que o macOS limpa sozinho. Para mantê-las, escolha uma pasta em Ajustes.

## Também grava

- **Uma janela**, sem o que estiver na frente dela, ou **um monitor inteiro**: os dois ficam na barra de ferramentas da área.
- **Apps, várias janelas ou um monitor de uma lista**: Mais › Escolher de uma lista…
- **Um iPhone ou iPad** conectado por cabo: Mais › iPhone/iPad…
- **Somente áudio**: áudio do sistema, com o microfone em uma faixa separada ou mixado.

Durante a gravação, a cápsula da barra de menus pausa e para, e o menu dela silencia o microfone, salva um quadro, troca a câmera ou descarta a gravação.

## A janela de recorte

| Tecla | |
|---|---|
| Espaço | Reproduzir / Pausar |
| I / O | Definir o início / o fim no indicador de reprodução |
| Return ou ⌘S | Salvar, substituindo a gravação, e copiá-la |
| Esc | Fechar, mantendo o original (ainda na área de transferência) |
| ⌘⌫ | Mover a gravação para o Lixo |

Abre gravações MP4, MOV e M4A, inclusive as que têm faixas separadas de microfone e de áudio do sistema.

## Instalação

Requer o macOS 26 (Tahoe) ou posterior.

```sh
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

Ou baixe o zip da [versão mais recente](../../releases/latest). O app é assinado e notarizado, e se atualiza sozinho (Ajustes › Geral › Atualizações).

O macOS pede permissão de **Gravação de Tela** na primeira vez, e para o microfone e a câmera quando você os usa pela primeira vez.

## Idiomas

Inglês, chinês (simplificado e tradicional), francês, alemão, italiano, japonês, coreano, português (Brasil), russo e espanhol. As traduções não foram revisadas por falantes nativos; correções são bem-vindas.

## Compilação

Xcode 26 ou posterior. Abra `QuickerRecorder.xcodeproj` e execute o esquema QuickerRecorder. A lógica pura do app (geometria da área, cálculos do recorte etc.) fica em um pacote Swift com testes:

```sh
swift test --package-path Packages/QuickerRecorderCore
```

[RELEASING.md](./RELEASING.md) explica como assinar, notarizar e publicar versões.

## Apoie

Se o QuickerRecorder economiza seu tempo, você pode apoiá-lo no Ko-fi:

<a href="https://ko-fi.com/kdhcodes"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ko-fi" height="36"></a>

## Créditos e licença

O QuickerRecorder é um fork do [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder), de [lihaoyun6](https://github.com/lihaoyun6), redesenhado em torno de um único fluxo de trabalho. Se ele for útil para você, considere apoiar o projeto original.

Ele é licenciado sob a [GNU AGPL v3](./LICENSE), assim como o QuickRecorder.

Ele se baseia em:
- [Azayaka](https://github.com/Mnpn/Azayaka), de Mnpn: a origem do motor de gravação do QuickRecorder.
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts), de Sindre Sorhus: atalhos globais.
- [Sparkle](https://sparkle-project.org): atualizações.
- [SwiftLAME](https://github.com/hidden-spectrum/SwiftLAME), de Hidden Spectrum: saída em MP3.
- [AECAudioStream](https://github.com/lihaoyun6/AECAudioStream) e [MatrixColorSelector](https://github.com/lihaoyun6/MatrixColorSelector), de lihaoyun6.
