# Créditos e licenças

A shell inclui código adaptado do [Lickintosh, de Kelian](https://github.com/kelian-4/lickintosh/tree/6e8f51b87f66ad33b295694a042e50410bc06263), sob [GPL-3.0-or-later](shell/src/LICENSE). A [procedência](upstream/SOURCES.json) e o [histórico de alterações](https://github.com/Quickintosh/quickintosh/commits/main/shell/src/) documentam a adaptação.

Os [créditos de controles e do QuickGaming](docs/controllers/LICENSES.md) detalham as dependências, o banco de mapeamentos e o tratamento das imagens opcionais.

| Componente | Origem | Licença / avisos |
| --- | --- | --- |
| Widget de música, [instalador](shell/src/installer.qml) e [efeitos da tela de bloqueio](shell/src/ui/lockscreen/mac/) | [MacShell, de Rickky](https://github.com/0-ss/MacShell/tree/a4144b3db29f9c075545524efc268e6f66e77ba5), incluindo a transição das capas | [MIT](THIRD_PARTY_LICENSES/Rickky-MIT.txt) |
| [LiquidGlass.qml](shell/src/components/glass/LiquidGlass.qml) e shaders de desfoque | [OverShifted/LiquidGlass](https://github.com/OverShifted/LiquidGlass) | [MIT](THIRD_PARTY_LICENSES/LiquidGlass-MIT.txt) |
| Ícones do player para letras, repetição e ordem aleatória | [Google Material Design Icons](https://github.com/google/material-design-icons/tree/10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7/png) · chat (outlined), repeat e shuffle (round), PNG 48dp a 2× | [Apache 2.0](THIRD_PARTY_LICENSES/Material-Icons-Apache-2.0.txt) |
| [Ícones de relógio, citações e letras na tela de bloqueio](shell/src/assets/icons/widgets/) | [Google Material Design Icons](https://github.com/google/material-design-icons/tree/10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7/png) · timer, av_timer, format_quote e chat_bubble_outline (round), PNG 48dp a 2× | [Apache 2.0](THIRD_PARTY_LICENSES/Material-Icons-Apache-2.0.txt) |
| Ícones dos Ajustes | [Apple Developer](https://developer.apple.com/documentation/uikit/supporting-dark-mode-in-your-interface) e [capturas do macOS Tahoe de Stephen Hackett](https://512pixels.net/projects/aqua-screenshot-library/macos-26-tahoe/) | A arte da Apple pertence à Apple. [Recortes e adaptações](artwork/settings-icons/README.md#sources-and-scope) |
| Tema de ícones do desktop | [MacTahoe-icon-theme de vinceliuice](https://github.com/vinceliuice/MacTahoe-icon-theme), variante bold | [GPL v3](upstream/quickintosh/assets/icons_desktop/MacTahoe/COPYING) e [autores do tema](upstream/quickintosh/assets/icons_desktop/MacTahoe/AUTHORS) |
| Fontes San Francisco, cursor e papéis de parede | [Arquivos da shell](shell/src/assets/) | As fontes San Francisco pertencem à Apple. Os demais recursos conservam os direitos dos respectivos autores. |
| [Serviço islandd, utilitário hyprdo e degradê de texto da Rosa](modules/packages/native.nix) | https://github.com/fedyaqq34356/rosa | GPL-3.0, com ajustes locais no islandd e no [shader de texto](shell/src/rosa/design/shaders/edgefade.frag) |
| Hyprland | https://github.com/hyprwm/Hyprland | BSD-3-Clause; patches locais em modules/ |
| Noctalia | https://github.com/noctalia-dev/noctalia | Licença do checkout fixado; não é re-licenciado aqui |
| Caelestia | https://github.com/caelestia-dots/shell | Licença do input fixado |
| eqSh | https://github.com/eq-desktop/eqsh | Licença do input fixado |
| Darling | https://github.com/darlinghq/darling/releases/tag/v0.1.20260608 | GPL-3.0-or-later e licenças de cada componente Darwin; avisos dos pacotes oficiais preservados na derivação |
| App Store | [Bazaar 0.10.1](https://gitlab.gnome.org/World/bazaar), com [personalizações do Quickintosh](modules/quickintosh/app-store/) | GPL-3.0-or-later |
| [Ícone monocromático do Docker](shell/src/ui/topbar/statusarea/systemtray/docker.svg) | Silhueta original, inspirada no ícone da bandeja do Docker Desktop | Marca e símbolo da baleia pertencem à Docker Inc. |
| Ícone da App Store | Arte da Apple, do mesmo conjunto Tahoe dos demais ícones do sistema | Marca e arte da Apple, sem vínculo com este projeto |
| Localizador do cursor | [hypr-dynamic-cursors de Virt](https://github.com/VirtCode/hypr-dynamic-cursors/tree/2a8d0b735328d874a78ca93b2f201649f712a74a) com ajuste local de resolução | [MIT](THIRD_PARTY_LICENSES/hypr-dynamic-cursors-LICENSE.md) |
| Sons de notificação e chamadas | [Sons](shell/src/notification-sounds/assets/SOURCES.json) e [toques](shell/src/rosa/ringtones/SOURCES.json) com origem e hashes | Verificar os direitos de redistribuição das gravações separadamente |
| Emoji e ícones de aplicativos | [Apple Color Emoji](shell/src/emoji/SOURCES.md) e [origem da arte](modules/quickintosh/layered-icons/artwork/SOURCES.md) | A licença do conversor não cobre a arte da Apple |
| GTK Tahoe | https://github.com/vinceliuice/MacTahoe-gtk-theme | GPL-3.0; baixado pela receita Nix |
| Logotipos opcionais (Claude Code, ChatGPT, Gemini) | Desenhos em `artwork/logo`; o do ChatGPT vem do ícone `openai.svg` do MacTahoe-icon-theme | Marcas de Anthropic, OpenAI e Google, sem vínculo com este projeto |
| Ícones das distribuições no README | [PNGs estilizados para o Quickintosh](docs/presentation/icons/) | As marcas pertencem aos respectivos projetos. |
| Ícones adicionais | https://github.com/MiaowCham/macOS_Tahoe_Themes_for_MDF e https://github.com/Scrimas/MacOS-Like | Consulte licenças/avisos das fontes; assets não são re-licenciados pelo GPL do código |
| Quickshell, Nautilus, Matugen, Equicord e demais dependências | Inputs/Nixpkgs fixados em flake.lock | Cada dependência conserva sua licença |
| Símbolos de ações dos menus | Google Material Design Icons, variantes outlined em PNG | [Apache 2.0](shell/src/menu-actions-LICENSE) e [aviso](shell/src/menu-actions-NOTICE) |
| Ícones Lucide do Quickshot | shell/src/capture/assets | Lucide-LICENSE incluída |
| Cápsula da bateria e ícones da Central de Controle, assistente IA e brilho/tela na barra superior | [macos-tahoe-liquid-kde](https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde) / [macos-golden-gate-liquid-kde](https://github.com/lestercorderomurillo/macos-golden-gate-liquid-kde) de Lester Cordero Murillo (`BatteryGlyph.qml`, `controlcenter.svg`, `ai-assistance.svg` e `display-sun.svg`, adaptados em 26/12/2026 sem dependências KDE) | GPL-3.0-or-later (`ai-assistance.svg` usa referência da Siri; `display-sun.svg` usa contorno da fonte SF Pro Display da Apple, fora da licença GPL) |
| Widgets desktop adicionais Liquid Glass (`LgLiquidGlass.qml`, `LgClockAnalogWidget.qml` e shaders em `shell/src/assets/shaders/lg-glass/`) | [liquidglass-kde-widgets](https://github.com/jaxparrow07/liquidglass-kde-widgets) de Jack Faith (com base de shader Snell-on-a-dome adaptada de `iyinchao/liquid-glass-studio`, adaptado em 27/12/2026 para Quickshell/Quickintosh sem dependências KDE/Plasma e sem fontes/ícones da Apple; usa `Rubik` sob SIL OFL) | [GPL-3.0](THIRD_PARTY_LICENSES/LiquidGlassKDEWidgets-GPL-3.0.txt) |

A aparência do Quickshot foi inspirada em https://github.com/simmzl/quickshot. Quick Look segue o fluxo visual do macOS; não contém binários do QuickLook da Apple. Os assets/fonts herdados do upstream conservam os direitos e condições dos respectivos titulares; a licença deste código não concede direitos adicionais sobre marcas, fontes ou artes de terceiros.

As revisões exatas dos inputs estão em flake.lock; a base da shell está identificada em upstream/SOURCES.json.

Os [clientes de streaming do QuickGaming](docs/controllers/LICENSES.md#players-de-streaming) adaptam o [OpenNOW](modules/quickintosh/gaming/cloud/OpenNOW.LICENSE) e o [Greenlight](modules/quickintosh/gaming/cloud/Greenlight.LICENSE), ambos sob MIT.

## Fontes dos widgets

O diretório de [fontes dos widgets](shell/src/assets/fonts/creative/) contém dez famílias do Google Fonts sob a SIL Open Font License. Cada família conserva seu `OFL.txt`. O [manifesto](shell/src/assets/fonts/creative/SOURCES.json) registra a revisão e o SHA-256 de cada fonte.

## Procedência do vidro e distribuição

O compositor usa [Hyprglass](https://github.com/hyprnux/hyprglass) com [ajustes locais](modules/quickintosh/compositor/hyprglass.nix). O pacote do plugin inclui sua licença. O Dock usa o compositor quando disponível e conserva uma alternativa em QML.

Os painéis e a busca usam TahoeGlass e SplitLiquidGlass da revisão 40a39c03, com efeitos adaptados de [MacTahoe Liquid KDE de Lester Cordero Murillo](https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde/commit/d71edc6) sob [GPL-3.0-or-later](THIRD_PARTY_LICENSES/MacTahoeLiquidKDE-GPL-3.0.txt).

A distribuição da shell inclui `LICENSE`, `THIRD_PARTY.md`, o registro da base em `SOURCES.json` e os avisos em `THIRD_PARTY_LICENSES/`. Os links relativos deste documento apontam para a árvore do [repositório](https://github.com/Quickintosh/quickintosh). Para reproduzir uma distribuição, use a revisão publicada com ela e seu `flake.lock`. Os avisos não substituem a disponibilização do código correspondente.

A inclusão de recursos de terceiros no repositório não comprova autorização para redistribuí-los. Antes de publicar novos pacotes, confira os termos das fontes San Francisco, da arte da App Store, dos temas de ícones, dos cursores, dos sons e dos papéis de parede. Na ausência de autorização aplicável, exclua ou substitua esses recursos na distribuição.

The monochrome toolbar PNGs in `shell/src/assets/organizer` are unmodified
[Google Material Icons, outlined](https://github.com/google/material-design-icons/tree/master/png),
distributed under the Apache License 2.0 included there. The calendar application
tile is a reference to Quickintosh's existing undated calendar artwork.

## LiquidGlass KDE Widgets (macOS Golden Gate port — 10 widgets)

The 10 `lg_*` desktop widgets (`LgClockAnalogWidget`, `LgClockAnalog2Widget`,
`LgClockAnalog3Widget`, `LgCity1Widget`, `LgCity2Widget`, `LgCity3Widget`,
`LgCalendarWidget`, `LgWeatherWidget`, `LgMusicWidget`, `LgTimerWidget`),
their shared helpers (`LgLiquidGlass`, `LgSharedBlur`, `LgHourDial`,
`LgCityDial`, `LgWorldClock`, `LgSyncedLyricsView`, `LgCylinderPicker`),
and the GLSL shaders under `shell/src/assets/shaders/lg-glass/` (`crop.frag`,
`kawase_down.frag`, `kawase_up.frag`, `blur_h.frag`, `blur_v.frag`,
`liquidglass.frag`) are adapted from
[jaxparrow07/liquidglass-kde-widgets](https://github.com/jaxparrow07/liquidglass-kde-widgets)
(referenced by
[macos-golden-gate-liquid-kde](https://github.com/lestercorderomurillo/macos-golden-gate-liquid-kde))
under [GPL-3.0-only](THIRD_PARTY_LICENSES/LiquidGlassKDEWidgets-GPL-3.0.txt).

No Apple fonts (`SF-Pro-*`, `sf_pro_rounded.otf`, `ios_*.otf`) or Apple-derived
icons (`location.png`, `no_album.png`, weather PNGs, timer SVGs) were copied;
all ported widgets use bundled SIL OFL fonts (`Rubik`, `DM Sans`) and
Quickintosh's existing SVG icons.
