# Verificação de compatibilidade da shell

## Relógios

A referência desta etapa é o pacote Arch da revisão `296e68c79baa38f8f1554c9c0274836069c2da39`. O pacote original ficou preservado na Nix store antes das mudanças. A nova implementação compartilha o cálculo de prazos entre Foco e Temporizador e o acionamento dos sons com Alarmes. O Cronômetro acumula intervalos de execução. Os arquivos de interface e o Liquid Glass nativo permaneceram intactos.

O teste visual usa os widgets reais de tamanho médio em um compositor privado. São 40 capturas em estados estáveis e 56 durante as animações, nos temas claro e escuro e nas escalas 100%, 125%, 150% e 200%. O anel de Foco dura 500 ms e o de Temporizador dura 1.000 ms. A união dos instantes 0%, 25%, 50%, 75% e 100% das duas animações dá sete quadros por combinação de tema e escala. O teste confere os valores interpolados antes de gravar os pixels, inclusive a curva cúbica de Foco.

Capturas iniciais baseadas no tempo de espera do sistema apresentaram diferenças em 7 de 40 imagens aos 900 ms e em 2 de 40 aos 1.450 ms. Esses ensaios foram guardados em separado. Para reproduzir os mesmos instantes, o teste final avança o relógio do Qt em um processo privado com OpenGL e o laço de renderização básico. O plugin é exclusivo dos testes. Nenhum arquivo da shell é modificado para a captura.

### Reprodução

Use a mesma versão de Qt do Quickshell, com os módulos de importação do pacote, Pillow, Sway e um diretório novo de trabalho. Defina `BASE` e `NEW` com os caminhos dos dois pacotes Arch, `QUICKINTOSH_TEST_QS` e `QUICKINTOSH_TEST_SWAY` com os respectivos executáveis. Para o teste em GPU, defina `QUICKINTOSH_TEST_DRM` com o nó de renderização privado. O teste também admite OpenGL por software. Compare os dois pacotes no mesmo ambiente.

```sh
set -eu
work=$(mktemp -d)
sh tools/visual/build_review_time.sh "$work/ReviewClock"
python3 tools/visual/review_clocks.py --plugins "$work" --source "$BASE/shell" --output "$work/base"
chmod -R a-w "$work/base"
python3 tools/visual/review_clocks.py --plugins "$work" --source "$NEW/shell" --output "$work/new" --reference "$work/base"
QUICKINTOSH_TEST_SOURCE="$NEW/shell" python3 tests/test_clock_services.py
QI_REFERENCE_BUNDLE="$BASE" QI_CANDIDATE_BUNDLE="$NEW" python3 tests/test_bundle_upgrade.py
```

A ferramenta verifica o manifesto SHA-256 da referência, recusa diretórios de saída existentes e registra as diferenças em `results.json` sem máscaras ou redimensionamento. A comparação local usou uma Radeon RX 580, Mesa 26.2.1 e Qt 6.11.2. O hash SHA-256 do manifesto de referência foi `fe76e9a58642f2a10378c578d2bcb5c851336f9d43e5e030de70d82e78c4c2d5`. Outros drivers, fontes ou versões do Qt podem gerar imagens diferentes.

As 96 comparações do pacote com os novos serviços foram idênticas pixel a pixel. Em três execuções de quatro segundos por versão com os três relógios ativos, as duas versões registraram 16 atualizações do Temporizador, 15 do Foco e 121 do Cronômetro por execução. Durante uma janela de três segundos, as medianas do tempo de CPU do processo foram 20 ms e 10 ms, respectivamente, com resolução de 10 ms. As medianas de memória residente foram 69.236 e 69.312 KiB. A amostra é curta demais para concluir que houve ganho de desempenho ou para avaliar o custo da sessão completa.

Os testes de serviço usam saída de som simulada e preferências temporárias. A ativação limpa, a atualização e a desinstalação são feitas em diretórios pessoais descartáveis. A comparação cobre os três widgets e as duas animações descritas. A ilha, a tela de bloqueio, a reprodução de áudio real, o login e uma sessão completa em outra máquina exigem validação própria.

## Procedência

Ainda há componentes herdados na shell, por exemplo os glifos e os efeitos da tela de bloqueio, os menus e partes do painel da ilha. Os [avisos de distribuição](../THIRD_PARTY.md) continuam aplicáveis. A igualdade de pixels mede a compatibilidade visual. A análise da origem do código é feita separadamente.

## Shaders

A referência anterior à limpeza é `9ccfa524`. O pacote passou de 54 para 44 binários QSB. Todos os 44 presentes na nova compilação são idênticos byte a byte aos correspondentes anteriores, incluindo `splitglass.frag.qsb`, agora compilado do fonte. A verificação de variantes OpenGL ES passou.

A primeira comparação da tela inteira capturou de seis a oito pixels de diferença fora da área do vidro, na notificação temporária do Hyprland privado. Após dispensar a notificação em ambas as execuções, os três quadros de 1920 × 1080 foram idênticos, incluindo o quadro após recarregar a configuração. O teste valida os erros de configuração antes da captura.

Na primeira comparação dos widgets, dois quadros a 150% variaram em um nível de cor no rótulo do botão. Com a semente de hash do Qt fixada em zero somente no teste, a nova comparação passou em 96 de 96 quadros. O manifesto dessa referência tem SHA-256 `affbfb3fac05666721be46ce6d8062580b40aedb3cd3f3629521b671ec19e863`. As capturas anteriores continuam separadas.

## Tarefas e menus

A referência é `71e750ac`. O teste `tests/test_menu_services.py` usa um instalador simulado, uma lista de tarefas nova e outra com dados antigos. Ele exercita os quatro eventos de troca de área de trabalho, os pedidos de confirmação de energia, a seleção de uma página do instalador e o histórico XBEL com caracteres especiais. Nenhuma ação de energia é executada.

Para repetir a comparação do widget de tarefas e da lista na ilha, use `--scene TaskReview` nas duas chamadas de `review_clocks.py`, com novos diretórios de saída. O teste captura 13 instantes por combinação de tema e escala. Eles incluem os quartos das animações de opacidade, altura e rotação do editor, que duram 220, 280 e 320 ms. As duas execuções locais coincidiram com a referência nos 104 quadros. O manifesto tem SHA-256 `37af0e8fc48ffd83d6080307e90dce7dfa4e184295986616b80ca1e18fa0475f`.

## Inventário de fontes

Use `python3 tools/reviews/source_inventory.py ARVORE.json --revision HEAD` com a resposta recursiva completa da API Git Trees da revisão de origem. O relatório compara os identificadores de conteúdo do Git em toda a pasta `shell`, incluindo `shell/src` e `shell/shaders`, para QML, JavaScript, GLSL, Lua, shell, Python, C e C++. Ele detecta cópias idênticas mesmo quando o caminho mudou. Arquivos adaptados, binários e recursos gráficos precisam de revisão separada.

| Revisão externa | Em `296e68c7` | Após as mudanças nos serviços e shaders |
| --- | ---: | ---: |
| `6e8f51b87f66ad33b295694a042e50410bc06263` | 64 | 51 |
| `a4144b3db29f9c075545524efc268e6f66e77ba5` | 3 | 3 |

As três correspondências da segunda linha também aparecem na primeira. São o auxiliar de vídeo da tela bloqueada e os shaders de transição de capa e de degradê. Compilar a partir dos fontes mantém a procedência desses componentes.

## Degradê vertical da tela bloqueada

A partir de `b3a6dcac`, a variante vertical usa a máscara de texto da Rosa. O fonte horizontal original tem SHA-256 `672081544d92c232043e26e70ad16b4f3542ae6d76367a51d58b7c5262787cb9`, idêntico ao arquivo `config/quickshell/f/design/shaders/edgefade.frag` da revisão `19445006164bd7b1aae3b775f52deade131b3f20` de Rosa fixada no projeto. A versão horizontal recompilada manteve o binário original.

O teste `--scene EdgeReview` usa texto de teste e uma faixa de cor sólida para conferir a opacidade, sem ativar a tela de bloqueio. As 40 imagens da rolagem coincidiram com a referência, cujo manifesto tem SHA-256 `509f6c0fc69af670ff0ab792de3c0a467ccf1db9bd56a867802dacc5bb11a90d`. O inventário passou a 50 e 2 correspondências, respectivamente.

Em um barramento privado, os 16 comandos de reprodução e pausa com o serviço MPRIS simulado funcionaram em cada versão. A latência mediana foi de 128 ms antes e 139 ms depois. O máximo passou de 174 ms a 152 ms, abaixo do limite de 600 ms do teste. Essas medições incluem a comunicação do teste com o processo e não isolam o custo da GPU.

## Estágio de vértices do vidro

Na revisão `bd641b45`, cinco fontes de vértices eram idênticos e outro invertia o eixo vertical da textura. O [estágio de vértices compartilhado](../shell/shaders/grxframe.vert) do Quickintosh agora compila as variantes necessárias. A opção `GLASS_UV=1` preserva as coordenadas e `GLASS_UV=2` inverte o eixo vertical. O [manifesto](../shell/shaders.json) conserva os nomes dos binários usados pelos componentes QML. Os avisos originais continuam a documentar a origem dos materiais.

Use `python3 tools/visual/compare_shaders.py "$BASE/shell" "$NEW/shell"` para conferir todos os arquivos QSB de duas compilações. O comando falha se faltar um arquivo, se aparecer um arquivo extra ou se qualquer conteúdo mudar. Para verificar o próprio comparador, a comparação entre a revisão anterior ao novo degradê de texto e `bd641b45` detectou exatamente a troca de `fade.frag.qsb`.

A comparação com `bd641b45` confirmou que todos os 44 arquivos QSB permaneceram idênticos. O pacote passou em 71 testes de serviços, interface e distribuição e em 49 verificações no ambiente gráfico privado, com cobertura parcialmente comum. As comparações exatas passaram em 96 imagens de relógios, 104 de tarefas, 40 de degradê e três do vidro nativo. A ativação em diretório pessoal vazio e a atualização desde `296e68c7` preservaram as preferências de teste. O inventário de fontes passou a 44 e 2 correspondências. A consolidação de estágios de vértices elimina arquivos duplicados e mantém os créditos dos materiais que ainda são distribuídos.

## Troca de páginas e fechamento dos painéis

A referência da revisão `e33a04e3` tem manifesto SHA-256 `411d75033cdf8d33b5605fd7c9e1627d2948930132912e39c5b74c8e74c54edb`. A cena `--scene PageReview` usa o componente de navegação da ilha com as páginas reais de Foco e Temporizador. Cada sentido da troca é capturado em dez instantes, incluindo os quartos da saída de 120 ms, da entrada de 240 ms e da transição completa. O painel de teste usa fundos fixos, sem dados da sessão do usuário.

O teste `tests/test_panel_lifetime.py` interrompe a troca de página, solicita uma terceira página, reabre o painel durante a saída e alterna para movimento reduzido. O teste `tests/test_dock_glass_exit.py` também verifica se a captura do Dock continua ativa até o fim do movimento. Use `QUICKINTOSH_TEST_SOURCE` com o diretório da shell montada e `QUICKINTOSH_TEST_QS` com seu executável Quickshell.

O pacote manteve os 160 quadros idênticos pixel a pixel, com as mesmas posições e opacidades registradas pelo Qt. Todos os 44 shaders permaneceram idênticos. A instalação limpa e a atualização isolada passaram. O teste de reversão da ilha usava o antigo marcador `waves` e um caminho desatualizado para `demoWide`. Com a leitura limitada ao bloco de rastro e os dados de teste atualizados, ele passou tanto na referência quanto no pacote novo.

## Menus de teclado dos aplicativos

A cena `MenuReview` usa a referência de `45c42c44` com manifesto SHA-256 `fca13969f90c235bb92465945f1a2c85682f8aa397d9aea273650e00ad6ece7c`. Nos dois temas e nas quatro escalas, os 136 quadros do primeiro menu de cada categoria e da abertura do menu do navegador coincidiram pixel a pixel. A captura visual cobre o inglês. O teste `review_application_menus.py` comparou os 13 catálogos em inglês, português brasileiro e espanhol, incluindo o VS Code como controle. Os 39 resultados coincidiram com a referência de SHA-256 `e83ff499f762e423fe6bfce72fa8373e51f18861cbd203ca9c54fa51721bf503`.

O pacote passou em 76 testes, na instalação limpa e na atualização isolada. Os 44 shaders permaneceram idênticos. Em uma rodada de 13 mil consultas por idioma, a referência levou 27, 22 e 35 ms e o pacote novo levou 23, 39 e 44 ms, respectivamente. A variação exige novas medições antes de concluir sobre desempenho. A centralização de 12 perfis conserva os dados de compatibilidade e as atribuições.

Em seis rodadas alternando a ordem das duas versões, as medianas das 13 mil consultas foram de 26, 24 e 35,5 ms na referência e 23,5, 33,5 e 28,5 ms no novo catálogo. O resultado em português ainda precisa de investigação. A comparação de conteúdo passou nas doze execuções.

Com afinidade fixa em um núcleo e 130 mil consultas, quatro rodadas por versão deram medianas de 220, 189 e 186 ms na referência e 215,5, 197 e 178 ms no novo catálogo. A diferença em português caiu para cerca de 0,06 µs por consulta. Esse ensaio mede a consulta em memória, sem a renderização do menu.

## Transição de capas e histórico de bateria

A cena `CoverReview` exercita o shader empacotado com gradientes sintéticos, sem acessar um reprodutor ou bloquear a sessão. A referência de `7626484a` tem manifesto SHA-256 `edcd127d226657ccfedb1c5a7e852c777c2c579476c1f1a18923bdd0a65015a1`. A cena contém uma capa de 384 px e duas de 58 px com três sementes fixas. Duas usam a curva cúbica de 1.100 ms e uma usa progresso linear. O teste verifica as cores das duas capas, a presença de ambas no meio da transição e o recorte dos cantos. Nos dois temas e nas quatro escalas, os 40 quadros coincidiram pixel a pixel.

O shader processa as linhas da célula em paralelo e, nos extremos, usa uma única textura sem calcular o ruído. O campo de interpolação mantém os parâmetros visuais da adaptação de Rickky. A comparação cobre o OpenGL do ambiente de teste e não mede o tempo de GPU em outros drivers.

O teste `tests/test_battery_collector.py` simula UPower e Hyprland. Verifica a retenção de dez dias, a migração de linhas sem estado de tela, monitores ligados e desligados e a ausência de bateria ou porcentagem. Com 1.441 amostras sintéticas e 20 execuções alternadas por versão, a mediana da coleta caiu de 34,03 para 22,97 ms. O tempo inclui os processos simulados. A interface dos gráficos e o formato CSV permanecem iguais.

A instalação limpa, a atualização desde `7626484a` e a restauração em diretórios temporários passaram. Dos 44 shaders compilados, só o de transição das capas mudou. A verificação final comparou 23.688.000 pixels sem diferenças.

## Animações de fundo do player

A referência do auxiliar vem do pacote de `5b511926`. Os cinco testes iniciais de `tests/test_canvas_art.py` foram executados primeiro nessa versão. O novo auxiliar também passou nos casos de falha ao publicar um arquivo e de remoção de dados sensíveis dos diagnósticos. A simulação usa respostas em memória, diretórios temporários, identificadores fictícios e um substituto de `playerctl`. Nenhuma conta ou mídia externa foi usada. A disponibilidade do serviço real e a decodificação de vídeos do serviço permanecem sem validação.

O teste de cache com arquivo sintético incluiu a abertura de um novo processo Python em cada consulta. Em 20 execuções alternadas por versão, a mediana caiu de 94,11 para 40,69 ms. O pacote passou na instalação limpa, na atualização e na restauração isoladas. A única diferença entre as árvores montadas da shell foi `assets/lockscreen/spotify-canvas.py`. Os 44 shaders permaneceram idênticos e a cena `CoverReview` repetiu os 40 quadros sem diferenças.

O teste `test_control_media_events_ui.py` usou um serviço MPRIS privado nas quatro escalas. Os 16 estados coincidiram após excluir o tempo de resposta da comparação. A latência máxima foi de 161 ms na referência e 163 ms na revisão, dentro do limite de 600 ms. O teste verifica o player, a capa alternativa e os controles. Ele não aciona o serviço externo de animações.

As oito capturas assíncronas feitas após cliques variaram tanto ao repetir a própria referência (96,65 a 99,92% de pixels iguais) quanto na revisão (94,53 a 99,81%). Elas ficam fora da contagem de quadros idênticos. A variação precisa ser investigada com o tempo de animação controlado.

A busca por blocos de três linhas normalizadas em 105 fontes de MacShell e MacLock encontrou 38 arquivos com pelo menos três blocos em comum, incluindo declarações genéricas de shaders. A tela de bloqueio e os componentes do player têm correspondências extensas. Os avisos de autoria foram mantidos.

## Rolagem e substituição de texto no player

A referência de `abcf7713` para `TitleReview` tem manifesto SHA-256 `4b45384b27b1d87fd210d635fb23ef81f841910dd99b9ee60a3f287e2c81c684`. A cena combina texto curto, rolagem após 2.400 ms, troca com corte à direita, alinhamento, relógio com renderização de curvas e mudança instantânea sem desfoque. Uma segunda troca interrompe a anterior. A nova versão mede a própria legenda visível e usa duas curvas de animação para coordenar as camadas de texto.

As 120 imagens do pacote, com 15 instantes por tema e escala, reproduziram os 71.064.000 pixels da referência. Também coincidiram os registros de largura, posição e desfoque. A instalação limpa, a atualização e a restauração em diretórios temporários passaram. Os 44 shaders permaneceram idênticos.

Com `QI_SETTLE_MEDIA=1`, o teste `test_control_media_events_ui.py` mede o clique, aguarda 1,3 s e captura a coluna de texto do player e o desktop privado. Os 16 estados MPRIS coincidiram. A latência mediana passou de 137 para 138 ms e o máximo de 186 para 160 ms. Na primeira comparação, 11 das 16 imagens da coluna foram idênticas. Nas outras cinco variaram um ou dois pixels por imagem, com diferença máxima de dois níveis por canal. As 16 capturas de desktop inteiro apresentaram diferenças, inclusive entre pacotes com o mesmo QML. Elas não entram no total de imagens idênticas da cena controlada.

Na repetição com `QT_HASH_SEED=0` e `QSG_RENDER_LOOP=basic`, os 16 pares de imagens da coluna coincidiram pixel a pixel, tanto entre versões quanto em duas execuções da referência. Os desktops completos ainda diferiram nas duas comparações. O resultado de igualdade se limita aos componentes de texto. A busca de blocos semelhantes em 105 fontes do MacShell deixou de apontar os dois componentes revisados e ainda aponta 36 arquivos que precisam de avaliação.

## Iluminação do campo de senha

A cena isolada `GlowReview` usa a referência de `1f50dd9e` com manifesto SHA-256 `af10078848c6f880a3deb6cafcf7f754b6c58842c99658f06ef2f873e52d41e2`. Ela testa quatro cápsulas de larguras 189, 210, 236 e 295 px, com o ponteiro no centro, nas pontas ou perto da borda. Cada entrada, pressão e saída é observada em 0, 80, 160, 240 e 320 ms. O teste verifica o valor da intensidade durante a curva e o retorno à imagem inicial. A cena não instancia autenticação nem bloqueia a sessão.

O efeito calcula a distância até o segmento central da cápsula, dispensa o cálculo de iluminação fora do campo e usa uma única intensidade para os canais branco e alfa. O componente atende ao único uso na shell, com brilho branco e raio de metade da altura. A referência ao contorno foi retirada da lista de adaptações. A atribuição de Rickky permanece para os demais componentes, incluindo a transição das capas.

A instalação limpa, a atualização e a restauração em diretórios temporários passaram, assim como 64 testes no ambiente isolado. Apenas `ui/lockscreen/mac/contourglow.frag.qsb` mudou entre os 44 shaders. A verificação dos fontes do MacShell encontrou 34 arquivos com pelo menos três blocos normalizados em comum. Esse inventário também inclui declarações padrão de shaders.

Na comparação final do pacote em OpenGL, coincidiram os 71.064.000 pixels dos 120 quadros nos temas claro e escuro e nas escalas de 100, 125, 150 e 200%. Não foi medido o tempo de GPU em outros drivers.

## Identificação de aplicativos e menus do editor

Para verificar a classificação, execute `tools/visual/review_menu_routing.py` com a shell montada de `90aa90c2` e um caminho de saída novo. Execute novamente com o pacote candidato e passe o arquivo anterior em `--reference`. A lista de entradas é derivada da referência para detectar uma eventual remoção de aplicativos. O arquivo de referência tem SHA-256 `2379527c8395c3f8e62963248d96af8637856eab9445cae66e806d7390747ce6`. O teste inclui variações de caixa, nomes com pontos, canais de atualização, nomes desconhecidos e as 16 combinações dos quatro modificadores. O comando `node tests/test_application_menus.cjs` também testa o índice e os atalhos em sequência sem precisar da referência.

O índice separa nomes completos de prefixos. O perfil do VS Code usa o catálogo compartilhado, agora com suporte a submenus e sequências de teclas. A lista de identificadores e os dados dos menus continuam derivados dos perfis anteriores. A mudança de implementação preserva as atribuições.

A referência de `MenuReview` tem manifesto SHA-256 `fca13969f90c235bb92465945f1a2c85682f8aa397d9aea273650e00ad6ece7c`. A cena adicional `EditorReview` abre os oito grupos do editor e mostra os itens de Preferências no mesmo painel. Seu manifesto de referência tem SHA-256 `c6a5e2c4d40f308e86518ecf2bc969836bade36b7faf55b8c68147ab9657b527`. A tentativa inicial de consolidar a medição e a exibição de atalhos alterou pixels em 125 e 150%. O componente de exibição original foi restaurado.

O pacote corrigido reproduziu as 1.846 classificações, as combinações de modificadores e os 39 catálogos de ações em inglês, português brasileiro e espanhol. Com afinidade de CPU fixa e quatro rodadas alternadas por versão, a mediana para classificar o conjunto inteiro passou de 1.043 para 95,5 ms. O teste inclui a primeira consulta no processo. O tempo de abertura de janelas não faz parte dessa medição. Os 64 testes no ambiente isolado, a instalação limpa, a atualização e a restauração passaram. Os 44 shaders permaneceram idênticos.

As duas cenas corrigidas reproduziram os 136 quadros dos menus gerais e os 104 quadros do editor, sem diferenças de pixels nas quatro escalas e nos dois temas.

## Papel de parede e prévia de vídeos

A cena `BackdropReview` usa imagens de cores sólidas e um vídeo MPEG-4 sintético sem áudio. A referência de `dd75815e` tem manifesto SHA-256 `f7b3538f706a4a4840f5adbdec08444ad59305cf9a69b45d10215975467b32d0`. A cena usa 400 ms para dividir a animação em quatro intervalos iguais. A duração padrão da shell continua em 350 ms. A comparação inclui ida, volta e substituição da imagem no meio da transição. O fundo preto e a imagem da camada de entrada recebem a mesma opacidade.

Os 120 quadros do pacote coincidiram nos dois temas e nas quatro escalas. Os 44 shaders permaneceram idênticos. A instalação limpa, a atualização e a restauração passaram em diretórios isolados. A prévia foi verificada com um vídeo local de cor constante. O ambiente recorreu à decodificação por software para esse perfil MPEG-4. A comparação não mede a latência de outros codecs nem garante o mesmo instante de pausa em um vídeo com movimento.

A suíte passou em 67 testes. Em `tests/test_preview_lifecycle.py`, um carregador reutilizado seleciona dois arquivos de durações diferentes, incluindo espaços e os caracteres `#`, `%` e `?`. O teste confirma a duração de cada arquivo, a pausa antes do final e a ausência de saída de áudio. O teste de imagem simula uma resposta tardia, cancela uma troca durante a animação e verifica a liberação da camada anterior.

## Páginas de manutenção do instalador

A referência de `8192bdc4` para `InstallerReview` tem manifesto SHA-256 `150ece77b6b6f26e3fbe9a734a6c4e5c03813e97e8e8a800c8b2feb1a3e47c69`. A cena substitui o serviço de instalação por um objeto local que registra as ações. Ela verifica os destinos de projeto, backups e diário, além do bloqueio das ações durante uma execução. Nenhum botão inicia processos reais.

As 104 capturas do pacote coincidiram pixel a pixel nos temas claro e escuro, a 100%, 125%, 150% e 200%. A amostra inclui Sobre, diagnóstico vazio, atualização com instalação detectada e cinco pontos de cada barra de progresso em ciclos de 1.100 ms. O diário contém 45 linhas com cinco estilos e quebra de texto.

Passaram 179 testes isolados e a verificação de instalação limpa, atualização e restauração do pacote. Os 44 shaders permaneceram idênticos. Essa comparação cobre o fluxo simulado das páginas e não mede o tempo de uma atualização real do sistema.

## Expressões do Spotlight

O analisador por precedência substitui as funções separadas por nível de operação. A interface continua usando o valor numérico e a mesma formatação local. O teste `node tests/test_spotlight_expressions.cjs` verifica 4.833 entradas, valores, textos de exibição e erros contra o SHA-256 de referência de `8192bdc4`. A referência também foi reproduzida com o pacote de `f47bd6c7`. O resumo usa a serialização JSON do Node, que converte valores infinitos em null. A verificação em Quickshell confere o texto exibido para infinito, entre outros casos.

Outras 20 mil combinações de tokens, incluindo entradas incompletas, produziram as mesmas respostas no Node. Em nove rodadas medidas, alternando os pacotes com afinidade de CPU fixa após um aquecimento, a mediana das 4.833 consultas foi de 33,61 ms antes e 30,38 ms depois. A variação entre rodadas foi alta. Essa medição cobre o cálculo no Node, sem medir a abertura do Spotlight.

Passaram o teste de consultas do Spotlight, 180 testes isolados, a instalação limpa, a atualização e a restauração. Os 44 shaders permaneceram idênticos. Nenhum componente visual foi alterado nesta etapa.

## Histórico do assistente

A cena `ChatReview` abre uma conversa local de duas mensagens no painel real, com uma superfície de captura temporária. A referência de `b994707d` tem manifesto SHA-256 `6c67345e897ae5a48ff1320cbba47eb0d5abdf30eb58d56eb0c0ec3adbb94bcb`. Os 40 quadros do pacote coincidiram pixel a pixel em 0%, 25%, 50%, 75% e 100% da abertura de 300 ms, nos dois temas e nas quatro escalas.

Os 18 cenários de `tests/test_ai_conversation_ui.py` rodaram em três grupos isolados com provedores locais simulados. As requisições, mensagens, estados dos controles e arquivos normalizados reproduziram `tests/fixtures/ai-conversation.json` nas duas versões (SHA-256 `ac806722146e4719a8c41e392984562c7c4b232d0ba4ca59c778ffae5d326ced`). Os registros de cancelamento ainda contêm avisos do provedor ao receber dados após o fechamento da janela, também presentes na referência.

O teste de armazenamento cobre leitura de histórico anterior, 20 atualizações seguidas, reinício, título, espaços e apóstrofo no caminho, Unicode, mensagem de 150 mil caracteres e exclusão. A pasta legada permanece para leitura e gravação. Em seis rodadas alternadas por versão, o tempo mediano entre salvar e recuperar uma mensagem de 7.500 caracteres foi de 28,5 ms antes e 2 ms depois. A medição usa uma pasta temporária em memória e repete a leitura quando o arquivo ainda não está disponível. Não mede persistência em disco físico.

Passaram 181 testes isolados, a instalação limpa, a atualização e a restauração. Os 44 shaders permaneceram idênticos.

Nas capturas adicionais do desktop, os caminhos aleatórios dos arquivos de teste apareciam no texto. Repetindo com caminhos iguais e 650 ms extras para estabilizar a edição, 10 das 16 imagens estáticas foram idênticas. As seis restantes variaram na faixa de dois pixels em y=34–35, acima do painel. Duas delas também variaram em uma coluna de 1 × 18 pixels no campo de entrada após reabrir a janela. As quatro imagens durante o recebimento de texto variaram no indicador animado de 18 × 18 pixels e, em alguns casos, na faixa superior. Essas capturas não usam o relógio controlado da cena de abertura.

## Painel do notch

A cena `DashboardReview` usa dados locais para os indicadores, tarefas, eventos e ciclos de foco. Ela fixa a data em 31 de janeiro de 2026 para incluir a passagem de mês e usa o tema de ícones do pacote em um diretório temporário. A referência de `5e586637` tem manifesto SHA-256 `aa2651067264da527646ddeb402deed3ccaf9a328a5112906dba762a21723bb3`.

As 128 capturas do pacote final coincidiram pixel a pixel nas quatro escalas e nos dois temas. A cena cobre os cinco pontos das transições de 300 ms nas abas e indicadores, modo de jogo com movimento reduzido, estados vazio e preenchido, tarefas compactas e expandidas e a pausa do temporizador. Também verifica os comandos do temporizador e simula cliques nas abas, calendário, tarefas, botão desativado e fechamento do indicador de jogo.

Uma versão intermediária usou as dimensões intrínsecas dos arquivos e aumentou alguns ícones. O componente final usa o carregador compartilhado com tamanho explícito. Uma execução com os fontes sobrepostos ao pacote apresentou diferenças de um nível de cor no tema claro a 150%. A repetição nessa escala e a comparação integral do pacote final reproduziram a referência sem tolerância nem máscaras.

Em seis rodadas alternadas por versão, a mediana de criação de 50 conjuntos de abas, indicadores, calendário, tarefas compactas e temporizador em Quickshell passou de 1.669,5 para 1.065 ms. O ensaio inclui a criação dos objetos após um aquecimento e exclui o desenho dos quadros. Passaram 181 testes isolados, a instalação limpa, a atualização e a restauração. Os 44 shaders permaneceram idênticos.

## Transparência, desfoque e contorno do Spotlight

A referência de `2548e774` para `GlassReview` tem manifesto SHA-256 `47d7e62e9059bdaf29c8655047ab44527c7c0a8b6e65e15a9635f03cd4afb6cb`. A cena usa um degradê, faixas de contraste e texto para exercitar a transparência por luminância e as passagens horizontal e vertical do desfoque. A barra usa o componente real `SplitGlass` com e sem uma textura local de fundo. As duas direções variam o raio dos cantos, a luz e a suavização das junções.

Uma versão intermediária mudou um nível em um canal de um pixel em nove quadros. Depois de ajustar a ordem das operações no contorno, o pacote reproduziu os 80 quadros sem tolerância em 0%, 25%, 50%, 75% e 100% das duas sequências, nas quatro escalas e nos dois temas. Em quatro rodadas alternadas por versão, a mediana de 40 capturas a 200% após dez quadros de aquecimento passou de 4.572 para 4.568,5 ms. Os tempos incluem a sincronização e a leitura dos pixels da GPU. A diferença é pequena frente à variação entre rodadas.

`tools/visual/check_glass_passes.py` confere os formatos compilados, as entradas, as texturas e o layout dos parâmetros das quatro variantes alteradas contra o pacote anterior. Os outros 40 programas QSB ficaram idênticos byte a byte. O teste de imagem usa OpenGL. Os demais formatos foram verificados no pacote, sem execução em outros drivers. Também passaram os 181 testes isolados e a verificação de instalação limpa, atualização e restauração.

O novo `shell/shaders/capture.frag` calcula os pesos do desfoque a partir da linha 16 do triângulo de Pascal. As variantes de `shell/shaders/spotlight.frag` compartilham um único contorno. Foram mantidos os avisos do OverShifted e do MacTahoeLiquidKDE. A revisão de `b169663a` com o inventário ampliado para toda a pasta `shell` encontrou seis arquivos idênticos à primeira revisão externa da tabela e nenhum à segunda. A ampliação mantém os shaders compartilhados no escopo da auditoria.

## Transições dos controles de reprodução

As cenas de referência de `af914a01` têm manifestos SHA-256 `6576e9739fd6cd408aa9494bd0a8746aa0ac159ecea851940078866303e91612` para `TransportReview` e `4b45384b27b1d87fd210d635fb23ef81f841910dd99b9ee60a3f287e2c81c684` para `TitleReview`. A cena de controles usa os desenhos existentes, sem abrir um reprodutor ou bloquear a sessão. Ela alterna reprodução e pausa com uma inversão no meio da terceira sequência. As amostras são espaçadas em 90 ms, incluindo início e fim da janela de 360 ms.

Os 120 quadros de texto foram idênticos. Na primeira comparação do pacote com os 120 quadros de controles, 104 coincidiram. No tema escuro a 200%, 13 a 17 pixels por quadro variaram um nível de cor. A própria versão anterior reproduziu todos esses quadros da candidata byte a byte em outra execução. A 100%, um pixel em um quadro variou um nível. A repetição lado a lado dos dois pacotes nas escalas de 100% e 200% produziu 60 pares idênticos, sem máscaras ou tolerâncias. A captura original a 200% não é determinística entre execuções.

O teste `test_transport_motion.py` verifica a troca instantânea, seis interrupções sucessivas e a desativação das camadas de efeito em repouso. Em cinco rodadas alternadas, a mediana de 2.000 mudanças de estado sem desenho de quadros passou de 41 para 33 ms. Esse ensaio mede apenas o custo de iniciar e interromper as transições. Passaram 182 testes, a instalação limpa, a atualização e a restauração isoladas. Os 44 programas QSB permaneceram idênticos.

## Busca de emojis no Spotlight

Em `c4dcd7b7`, o manifesto SHA-256 das respostas e capturas de referência é `6b153e616fef52547be9b550e445552c27184fb21c8a1cf8799ca076ee2d0b67`. O índice usa o catálogo Unicode do seletor para 269 dos 372 títulos. Mantém os outros 103 títulos, os termos em francês, a ordem e as variantes de apresentação da lista de Kelian. Esses dados continuam cobertos pela atribuição em `THIRD_PARTY.md`.

No Node, todas as substrings não vazias dos títulos e termos originais, mais a consulta vazia, `zzz`, `💛` e `é`, deram 29.763 consultas distintas. A sequência de respostas de `emojis()`, em JSON com uma linha por consulta e tradução identidade, teve o mesmo SHA-256 antes e depois, `6de931a80f49f7e4d632a13a80943197f8345c89e0e1d7df371a1efc2e80053e`. A execução local passou de 2,62 s para 1,14 s em uma rodada. Essa medição inclui serialização e não mede o tempo de abertura da janela.

No compositor privado, os 51 casos de `test_answers` produziram arquivos idênticos. A primeira busca com o catálogo frio também passou nos dois pacotes. Na captura de `>:cat` a 1920 × 1080, todos os pixels abaixo do campo de busca coincidiram. Comparando o pacote novo com a repetição do anterior, 36 pixels diferiram na coluna do cursor piscante e outros três variaram um nível de cor no campo. A versão anterior também apresentou variação de um nível entre execuções. A captura da tela inteira não foi idêntica. Não houve alteração em QML, arte ou animações nesta etapa.

Passaram os três testes do Spotlight no compositor, os 182 testes da suíte de regressão e as verificações isoladas de instalação, atualização e restauração. Os 44 shaders compilados permaneceram idênticos.

## Carregamento das capas na tela de bloqueio

A referência de `c0bdb06b` para `AlbumReview` tem manifesto SHA-256 `8e10dec32e123a0e80057de08d850d36506f3ab830eac46842aaa97f9e259ff9`. A cena usa o painel completo em uma sessão privada, duas fotografias locais e um reprodutor simulado. Na cópia de teste, as consultas externas ficam desligadas e a semente do shader é fixa. O fundo claro permanece estático e o escuro acompanha a arte. Os instantes 0, 163, 275, 325, 488, 550, 650, 825 e 1.100 ms cobrem os quartos das duas animações com arredondamento para o milissegundo mais próximo.

O novo componente `AlbumTransition` mantém duas superfícies, cancela a troca pendente ao retornar à faixa atual e descarta ambas quando a URL fica vazia. A seleção do monitor primário dispara a carga mesmo se a URL não mudar. O teste `test_album_transition.py` cobre esses casos e a substituição de uma imagem ausente. O shader de transição continua sendo uma adaptação creditada a Rickky.

Os 72 quadros do pacote final coincidiram pixel a pixel nas escalas de 100%, 125%, 150% e 200%. O primeiro pacote omitiu o registro em `qmldir`. O teste agora importa o módulo e reproduziu a falha nesse pacote. Com o registro corrigido, passaram os 183 testes, a instalação limpa, a atualização e a restauração isoladas. Os 44 shaders compilados permaneceram idênticos.

## Posição e comandos do reprodutor na tela de bloqueio

O manifesto de referência de `PlaybackReview` em `e3bb299b` tem SHA-256 `6c3d47f6e00d9135c3c9d2bf5c999fe8743b7d6906f2c77be39d28165097425b`. A cena usa um reprodutor local simulado de 65 minutos e começa em 1 min 12 s. Ela envia cliques à barra e aos três botões do painel. As capturas acompanham o avanço de 480 ms e as duas trocas de símbolo de 360 ms em 0%, 25%, 50%, 75% e 100%. O teste também tenta avançar, trocar de faixa e iniciar a reprodução com as ações desativadas.

O componente `PlaybackTimeline` separa a consulta de posição a cada 500 ms da estimativa entre amostras. A estimativa usa um temporizador de 50 ms apenas durante a reprodução com o texto sincronizado aberto ou em transição. A busca binária preserva o adiantamento de 250 ms e seleciona a última marcação em caso de empate. O teste exige no máximo 13 leituras para localizar uma marcação em 4.096 entradas sintéticas. Verifica também a troca de reprodutor, a ausência de consultas com o painel oculto, a duração desconhecida e a retomada da leitura. Os desenhos dos botões permanecem os existentes.

Os 120 quadros dos controles e os 72 quadros da troca de capas foram idênticos às respectivas referências nos dois fundos e nas quatro escalas. Passaram os 184 testes, a instalação limpa, a atualização e a restauração em ambiente isolado. Os 44 shaders compilados continuaram idênticos.

## Símbolos em uso e botões de mídia

Antes da limpeza, a revisão de `e903b01d` registrou os seguintes manifestos SHA-256 em sessão isolada.

| Cena | Manifesto |
| --- | --- |
| `WidgetSymbolsReview` | `86739e5897ffc997aa296801d38729a9e3dd734ce81ddb1c7204e02b1047bf05` |
| `ClockReview` | `affbfb3fac05666721be46ce6d8062580b40aedb3cd3f3629521b671ec19e863` |
| `MediaButtonsReview` | `d7085da09bcd7bd21ca698868d112ebe4ba9770182bab7c47dffef4ad5d811fd` |

A tela de bloqueio usa somente `prev`, `play`, `pause`, `next` e `note` dos 50 nomes atendidos pelo antigo componente. Foram excluídas as outras 45 opções, além de `moon` do conjunto de dispositivos, `alarm` dos relógios e `waves` do reprodutor. A revisão dos consumidores incluiu as opções selecionadas dinamicamente por tipo de dispositivo e estado de reprodução. Os nove estados do clima têm uso e foram mantidos. A retirada de código sem uso reduz a contagem de arquivos idênticos, mas os desenhos ativos ainda são adaptações e os créditos permanecem.

A cena de símbolos verifica três tamanhos e cinco níveis de opacidade. A cena dos botões testa cinco tamanhos, controles bloqueados, ausência de reprodutor, cliques, pausa, retomada e inversão durante a animação. As amostras incluem os quartos de 340 e 410 ms arredondados para milissegundos inteiros. O teste `test_media_button.py` verifica que o botão oculto desativa ambas as camadas, o botão parado mantém uma e uma troca em andamento usa as duas. O teste inclui movimento reduzido.

Os 40 quadros de símbolos, 96 dos widgets de tempo e 240 dos botões coincidiram pixel a pixel nos fundos claro e escuro a 100%, 125%, 150% e 200%. Passaram os 185 testes, a instalação limpa, a atualização e a restauração isoladas. Os 44 shaders compilados permaneceram idênticos.

## Previsão no widget de clima

A cena `WeatherReview` usa a classificação de condições do pacote e dados locais. O manifesto da referência de `1762d33d` tem SHA-256 `d0d7886727a74afebd8953514864b3480f3ebbc58107a7f51839ca97e7ed5a5b`. A cena cobre os três tamanhos do widget, ausência de dados, noite, temperaturas iguais, localização oculta e previsões em inglês, espanhol e português. A chuva é amostrada em cinco instantes igualmente espaçados, de 8 a 13 no relógio do shader.

Os tamanhos médio e grande compartilham a mesma linha de horas. O tamanho pequeno não cria colunas de horas e somente o grande cria as linhas diárias. `Forecast.js` calcula as proporções a partir dos cinco dias visíveis. O teste `node tests/test_forecast.cjs` cobre o ciclo de 24 horas nos três idiomas, a virada da semana, temperaturas negativas, extremos fora dos cinco dias, dados vazios e intervalo nulo. As imagens PNG de outros painéis têm proporções diferentes. O componente de ícones existente e sua atribuição foram preservados.

Os 80 quadros do pacote coincidiram pixel a pixel nos dois temas a 100%, 125%, 150% e 200%. O teste `test_weather_atmosphere_ui.py` passou nos 78 casos de clima e apresentação e em dois estados sem dados. Verificou nove condições animadas, suspensão dos efeitos e recuperação após falha do shader. Passaram os 185 testes de regressão, a instalação limpa, a atualização e a restauração isoladas. Os 44 shaders compilados permaneceram idênticos.

## Encaixe do painel de mídia

A cena `PlacementReview` em `2a3f31fc` gerou o manifesto SHA-256 `d89880abbecac07068d5de5f4fbe47f6ebaeebd2b05eb612b6f01a145605c130`. O teste simula arrastos além dos limites superior e inferior do painel, solta o ponteiro e verifica o retorno ao ponto de encaixe. Também expande e recolhe a capa. Os quatro movimentos de 650 ms são capturados a 0, 163, 325, 488 e 650 ms. A cena utiliza uma fotografia local e um reprodutor simulado, sem bloquear a sessão.

O componente `MediaPlacement` separa a posição determinada pelo relógio e pela área de login do deslocamento durante o gesto. A capa e o texto usam estados independentes, e o relógio continua recebendo o maior dos dois fatores de expansão. O teste `test_media_placement.py` cobre a resistência nas bordas, o empate entre os dois encaixes, a interrupção do retorno, a alteração do limite inferior durante o movimento e a ocultação em monitor secundário.

Os 160 quadros coincidiram pixel a pixel nos dois temas e nas quatro escalas. Os registros de posição vertical, escala e redução do relógio também coincidiram nas 160 amostras. Passaram os 186 testes, a instalação limpa, a atualização e a restauração isoladas. Os 44 shaders compilados permaneceram idênticos.

O ensaio de integração MPRIS mediu o tempo entre clicar na Central de Controle e observar o novo estado do botão. Em 48 eventos por pacote, a mediana passou de 138,62 para 133,79 ms e o máximo passou de 187,18 para 235,49 ms. Todos ficaram abaixo do limite de 600 ms do teste. Essa medição inclui a comunicação com o processo de teste e não mede o custo de desenho do painel.

## Vidro do painel de mídia e da senha

A cena `LockGlassReview` usa uma fotografia local e um degradê para exercitar a refração sobre áreas claras e escuras. A referência em `336aa8c1` tem manifesto SHA-256 `e7a5e985fbc3c193b6508ab82a31b34bec820e383df1ded10a25eb1e300cf676`. Uma segunda captura e o pacote de `8b532a26` reproduziram os 40 quadros. A animação de 800 ms move os campos e altera a posição e a escala do painel. As capturas ocorrem em 0%, 25%, 50%, 75% e 100%, nos temas claro e escuro e nas escalas de 100%, 125%, 150% e 200%.

O shader agrupa os parâmetros de geometria e iluminação e usa uma única leitura RGB por amostra quando os três canais coincidem. Nesse caso são 24 leituras por fragmento em vez de 72. A borda com dispersão mantém as três leituras por amostra. O nível de mipmap fixo depende do desfoque de 1,5 px usado nas duas superfícies. A opção `inspectBackdrop` permite conferir o alinhamento do fundo sem a refração. As variantes que alteraram um único nível de cor em quatro quadros foram descartadas. O perfil óptico ainda conserva ajustes de Rickky, com o aviso em `THIRD_PARTY.md`.

O pacote Arch passou nos 187 testes, na instalação limpa, na atualização e na restauração em diretórios temporários. Dos 44 shaders compilados, só mudou `ui/lockscreen/mac/liquidglass.frag.qsb`. Os 40 quadros da cena de vidro coincidiram pixel a pixel.

Para medir o intervalo entre capturas, a cena percorreu 51 posições no tema escuro a 150%, com `grabToImage` encadeado por `Qt.callLater`, sem gravar PNGs. Cada uma das quatro execuções descartou 20 amostras iniciais e registrou 150 intervalos. A ordem foi referência, candidato, candidato, referência. Nos dois pacotes a mediana foi 16 ms e o percentil 95 foi 20 ms. A média passou de 16,07 para 16,12 ms. A medição inclui o compositor e a leitura da imagem pela CPU.

Os 160 quadros de arrasto e expansão do painel e os 72 quadros de transição de capas também coincidiram pixel a pixel com as referências anteriores.

## Fundo do reprodutor na tela de bloqueio

A cena `MediaBackdropReview` usou o pacote `91fc3fd8` como referência. O manifesto SHA-256 é `ae13434fd094c09a3a35b240375a44eeec03f1cf0863738c3f16c2b78a02fb2d`. A cena abre e recolhe o painel com uma fotografia local e repete o fechamento com um vídeo azul sintético sem áudio. Antes de comparar os pixels, o teste verifica se o vídeo chegou à tela e se a animação avançou. As três sequências de 650 ms são registradas em 0, 163, 325, 488 e 650 ms, nos dois temas a 100%, 125%, 150% e 200%.

O componente `MediaBackdrop` mantém a textura do vidro separada do conteúdo visível por trás do painel. Ele cria os efeitos das fotos ou o reprodutor de vídeo somente quando o fundo aparece. A atualização da textura durante o vídeo continua limitada a uma solicitação a cada 83 ms. O componente `ArtworkClip` descarta o processo e o coletor da consulta anterior ao trocar de faixa. O teste `test_artwork_clip.py` usa um processo local com resposta atrasada, passa rapidamente por uma faixa intermediária e verifica a limpeza quando o reprodutor desaparece.

Os 120 quadros do fundo e os 72 da transição de capas coincidiram pixel a pixel. Passaram 195 testes, a instalação limpa, a atualização e a restauração isoladas. Os 44 shaders compilados permaneceram idênticos. O vídeo de teste foi decodificado por software após a falha da inicialização VA-API nos dois pacotes.

Com a foto local e a animação em tempo real, o teste alternou abertura e fechamento a cada 50 capturas a 150% no tema escuro. Cada execução descartou 50 capturas de aquecimento e mediu 150 intervalos entre retornos de `grabToImage` sem salvar PNGs. Em 300 amostras por pacote, a mediana permaneceu em 16 ms e o percentil 95 em 19 ms. A média passou de 16,06 para 16,05 ms. Esse ensaio não mede a decodificação do vídeo.

## Texto sincronizado do painel de mídia

A cena `CueReview` usa dez etiquetas fictícias, incluindo uma pausa, sem consultar provedores externos. O manifesto SHA-256 da referência em `748275f0` é `d8c19aae52b007e9a8d411213f2d158ec3aee1980587c445714a3cd59e0c4fb1`. As capturas mostram a abertura do painel, o avanço para outra linha, a disposição lateral com a capa e o retorno ao texto simples. Cada sequência registra 0%, 25%, 50%, 75% e 100% nos temas claro e escuro, a 100%, 125%, 150% e 200%. O avanço usa 500 ms e as mudanças de disposição usam 650 ms.

O componente `CueSheet` concentra o destaque, o desfoque das linhas próximas, as pausas e a navegação. Só as linhas vazias carregam a animação de pausa. O leitor de horários em `LyricsTiming.js` agora atende também à tela de bloqueio, preservando ali as marcações internas literais e os intervalos sem texto. Os testes cobrem horários repetidos, estados de resposta e filtragem de metadados. O ensaio de interação em janela isolada verifica os cliques, o bloqueio da navegação sem permissão para avançar, a rolagem manual e o retorno automático.

Os 160 quadros do pacote coincidiram pixel a pixel com a referência. Passaram 203 testes em conjunto e o teste separado de interação com `CueSheet`. A instalação limpa, a atualização e a restauração isoladas passaram e os 44 shaders compilados permaneceram idênticos.

No ensaio com 80 linhas sintéticas, o relógio de reprodução mudou a cada 25 capturas, alternando entre 0, 25, 50 e 75 segundos. O teste mediu o intervalo entre retornos de `grabToImage` no tema escuro a 150%, descartando 50 capturas iniciais por execução. Em 300 amostras por pacote, a mediana passou de 20 para 17 ms e o percentil 95 de 35 para 33 ms. A medição inclui a leitura dos pixels e se limita a essa cena.

## Consulta e cache do texto sincronizado

A cena `CachedCueReview` alimenta o cache de uma conta temporária com dez etiquetas fictícias antes de abrir o reprodutor. A cena espera o painel ler o arquivo e confere a quantidade de linhas e a última etiqueta. O manifesto SHA-256 da referência em `bc60deee` é `169c46af9911db7c3c6ab69354330bc8614717fd0df8d08aa67d81627de93e7b`. A comparação cobre abertura, avanço, disposição lateral e volta ao texto simples em 0%, 25%, 50%, 75% e 100%, nos temas claro e escuro a 100%, 125%, 150% e 200%.

O componente `CaptionRequest` lê o cache com `FileView` e descarta a consulta anterior quando a faixa muda. Em caso de falha de leitura ou arquivo inválido, o painel chama `caption-source.py` com argumentos separados. Esse utilitário substitui o script de shell embutido e o programa `genius-lyrics.py`. Aceita os registros anteriores e grava o resultado por substituição atômica. O leitor de HTML restaura o contexto ao fechar cada elemento para evitar incorporar o rodapé ao texto.

Os ensaios usam respostas HTTP simuladas, sem consultar serviços de música. Cobrem a seleção por duração, a preferência por texto sincronizado, o limite de requisições, a indisponibilidade, caracteres especiais, o cache antigo, a separação dos blocos de HTML e uma falha ao publicar o arquivo. A compatibilidade com as respostas atuais dos provedores externos não foi testada ao vivo.

O pacote Arch passou nos 212 testes em conjunto e no teste isolado de troca de faixa com uma resposta atrasada, um título acentuado em cache e a remoção do reprodutor. Os 160 quadros de `CachedCueReview` e os 160 de `CueReview` coincidiram pixel a pixel com suas respectivas referências. Os 44 shaders compilados permaneceram idênticos. Passaram a instalação limpa, a atualização e a restauração em diretórios temporários.

O ensaio de cache mediu do pedido explícito até o estado sincronizado, sem incluir a espera de 400 ms pela estabilização dos metadados. O primeiro protótipo, que iniciava Python a cada leitura, levou 59 ms de mediana em 40 amostras e foi descartado. No comparativo final foram 80 consultas por pacote, em quatro execuções na ordem referência, candidato, candidato, referência. A mediana caiu de 26 para 11 ms e o percentil 95 de 30 para 15 ms. Esses dados se aplicam ao cache local.

## Capa, título e artista na tela de bloqueio

A referência de `TrackHeaderReview` em `6e15e961` tem manifesto SHA-256 `e46b9dfea88c1777f07addd16fba7503ec274179a274910970ff2fb63b2e861d`. O teste substitui o título por uma etiqueta longa, abre a capa com um clique, remove o nome do artista para mostrar a identidade do reprodutor e fecha a capa com outro clique. Mede as transições de texto de 420 ms e de posição de 650 ms em 0%, 25%, 50%, 75% e 100%, nos temas claro e escuro a 100%, 125%, 150% e 200%.

O componente `TrackHeader` calcula o espaço das duas linhas de texto e a posição da barra de progresso com base nas dimensões da miniatura. A capa permanece no sistema de coordenadas da tela para evitar que a compressão do painel durante o arrasto altere suas dimensões. O teste `test_track_header.py` verifica os dois cliques, as posições inicial, intermediária e final sem imagem, a escala do painel e a ocultação da capa.

Na primeira execução do pacote, quatro capturas da troca de título a 125% no tema escuro divergiram apenas na miniatura. O estado `Image.Ready` indica que a foto foi decodificada. A transição de opacidade de 400 ms pode ainda estar em curso. O teste passou a avançar 500 ms no relógio controlado após a decodificação antes de trocar o título. A referência original foi mantida.

Com a espera, os pacotes anterior e novo produziram o mesmo manifesto SHA-256 `8b0081a02fe948ae8813cce61382237b6f5c50442abe04c950ea01ac3e0d4cac`. A comparação direta dos canais RGBA confirmou igualdade nos 160 quadros. Comparados com a referência sem espera, ambos divergiram nos mesmos 32 quadros iniciais, exclusivamente dentro dos limites da miniatura. A espera existe só no teste.

Passaram os 213 testes de regressão e o teste isolado de geometria e cliques. O pacote Arch passou pela instalação limpa, atualização e restauração em diretórios temporários. Os 44 shaders compilados permaneceram idênticos. Os 72 quadros da troca de capa e os 160 de encaixe coincidiram pixel a pixel com as referências anteriores. As 160 amostras de posição vertical, escala e redução do relógio também coincidiram.

O ensaio de abertura e fechamento alternou a capa a cada 50 capturas em tempo real no tema escuro a 150%. Cada execução descartou 50 capturas e registrou 150 intervalos entre retornos de `grabToImage`. Nas 300 amostras por pacote, a mediana ficou em 16 ms e o percentil 95 em 19 ms. As médias foram 16,04 e 16,05 ms. As capturas de outras cenas rodavam em paralelo durante esse ensaio.

Em uma repetição separada com o mesmo pacote e a cena sem a espera adicional, os 160 quadros também coincidiram pixel a pixel com a referência inicial. A primeira divergência mostra que o início da decodificação assíncrona pode variar entre execuções.

## Widget de mídia nos três tamanhos

A cena `PlayerWidgetReview` em `35c3c891` registrou o manifesto SHA-256 `7a13158740fd8311554f4bd2558f9e95f9e162ef72bb6144e59c8bac2ea2b257`. Cada quadro mostra os tamanhos pequeno, médio e grande. O reprodutor simulado usa uma fotografia local e etiquetas sintéticas. A cena inclui o estado sem reprodutor, a troca de reprodução para pausa em 340 ms, a abertura e o fechamento do texto em 240 ms e um clique em 75% da barra. As três animações são capturadas em 0%, 25%, 50%, 75% e 100% nos dois temas e nas escalas de 100%, 125%, 150% e 200%.

O widget compartilha os controles entre tamanhos. `AlbumPalette` calcula as cores da foto quando o fundo está visível e `MediaProgress` mantém a posição escolhida por 900 ms enquanto aguarda a confirmação do reprodutor. O acompanhamento da posição usa a janela do próprio widget. O teste `test_player_widget.py` roda sem um elemento externo chamado `root` e confere os contadores dos dois serviços durante a troca de tamanho, a prévia estática, a ocultação da janela, a transparência total e a destruição. Também verifica reprodução, avanço, retorno, repetição, modo aleatório, arrasto além do limite e bloqueio da busca. Os componentes de arte e símbolos do reprodutor continuam em uso e o aviso de atribuição foi preservado.

Os 136 quadros do pacote coincidiram pixel a pixel com a referência. Passaram os 215 testes, a instalação limpa, a atualização e a restauração em diretórios temporários. Os 44 shaders compilados permaneceram idênticos.

O ensaio em tempo real a 150% no tema escuro avançou a posição a cada captura e alternou reprodução e texto a cada 25 capturas. Cada execução descartou 50 capturas e mediu 150 intervalos entre retornos de `grabToImage`. A primeira série de 300 intervalos por pacote apresentou medianas de 17 e 17,5 ms. Repetimos a série invertendo a ordem dos pacotes. No conjunto de 600 intervalos por pacote, a mediana permaneceu em 17 ms, o percentil 95 passou de 30 para 28 ms e a média passou de 18,35 para 18,33 ms. O ensaio usa dados sintéticos e inclui a leitura da imagem pela CPU.

## Relógio e calendário da área de trabalho

A cena `DateWidgetsReview` usa o pacote de `65389f7a` como referência. O manifesto SHA-256 é `72e1f52205290392f8209a05e07e970f8139ea1e7fdb99e32731358de8a3e431`. A cópia de teste substitui a hora do sistema e a agenda por dados locais. Os três tamanhos do calendário e três proporções do relógio aparecem juntos. As capturas cobrem o último segundo de fevereiro de 2024, a passagem para março e a agenda com quatro compromissos em setembro. Cada transição de 220 ms tem amostras em 0%, 25%, 50%, 75% e 100%, em ambos os temas e nas escalas de 100%, 125%, 150% e 200%.

O relógio instancia somente o mostrador selecionado. Cada marca calcula sua posição pela distância até a borda ou o arco do canto. O calendário cria um único destaque para o dia atual e um texto por data válida. A agenda substitui a grade e exibe até três compromissos. O primeiro ensaio apontou um conflito entre o nome de uma função e a propriedade `left` do Qt. Depois da correção, os 120 quadros do pacote final coincidiram pixel a pixel com a referência.

O teste `test_date_widgets.py` usa o relógio do sistema, troca os mostradores, muda o tamanho digital e verifica a primeira coluna da semana, a contagem de dias e a alternância entre agenda e mês. Os 216 testes passaram, assim como a instalação limpa, a atualização e a restauração em diretórios temporários. Os 44 shaders permaneceram idênticos.

No ensaio em tempo real, a cena escura a 150% avançou um segundo por captura, incluindo a meia-noite. Executamos os pacotes na ordem referência, candidato, candidato e referência. Cada execução descartou 50 capturas e mediu 150 intervalos entre retornos de `grabToImage`. Nos 300 intervalos por pacote, a mediana passou de 21 para 19 ms, o percentil 95 de 33 para 29 ms e a média de 22,36 para 19,95 ms. Os tempos incluem a leitura da imagem e se aplicam a essa cena sintética.

## Símbolos de reprodução da tela de bloqueio

A revisão `9fc25ce2` forneceu as referências antes da substituição de `ui/lockscreen/mac/Glyph.qml`. Os manifestos SHA-256 são os seguintes.

| Cena | Manifesto |
| --- | --- |
| `TransportReview` | `20dd7a25c397ca2ad61fc8f51c2ebcf50fe3d2167f8f4098f7228d66d89c1026` |
| `WidgetSymbolsReview` | `86739e5897ffc997aa296801d38729a9e3dd734ce81ddb1c7204e02b1047bf05` |
| `TrackHeaderReview` | `8b0081a02fe948ae8813cce61382237b6f5c50442abe04c950ea01ac3e0d4cac` |

O componente carrega cinco PNGs existentes em `island-shelf/icons/review`, usados para voltar, reproduzir, pausar, avançar e indicar a ausência de capa. O primeiro ensaio deu peso excessivo às setas e reduziu o da pausa. O ajuste de tamanho considera a margem transparente de cada arquivo. A nota musical tem desenho próprio e a pausa tem cantos mais arredondados. Os temporizadores, áreas de clique e dimensões externas dos controles permanecem iguais.

A comparação integral acusou diferenças nos 320 quadros. Para localizar as mudanças, execute `python tools/visual/check_transport_png.py CENA REFERENCIA CANDIDATO` com os diretórios que contêm os manifestos de cada par de capturas. Use `transport`, `symbols` e `header`, respectivamente. O verificador exige igualdade exata fora das áreas de reprodução e da linha de símbolos. As comparações passaram nos dois temas e nas escalas de 100%, 125%, 150% e 200%, em 0%, 25%, 50%, 75% e 100% das transições. O teste inclui a inversão durante a troca entre reproduzir e pausar.

Nos 240 controles em repouso da cena de reprodução, o maior deslocamento do centro ponderado pelo contraste em um eixo foi de 0,836 pixel lógico, arredondado para cima. A maior variação da soma do contraste foi de 7,73%, também arredondada para cima. Os limites de revisão foram de um pixel lógico e 10%. A medida inclui os botões desabilitados e pressionados em diferentes tamanhos. O teste funcional verifica o carregamento dos PNGs, a nota colorida, o símbolo desconhecido e o fim das animações interrompidas. Passaram os 216 testes, a instalação limpa, a atualização e a restauração isoladas. Os 44 shaders permaneceram idênticos.

O ensaio em tempo real usou a cena de reprodução escura a 150%, com mudança de estado a cada 25 capturas e 50 capturas iniciais descartadas por execução. Em 300 intervalos entre retornos de `grabToImage` por pacote, ambos apresentaram mediana de 16 ms e média de 16,29 ms. O percentil 95 passou de 22 para 21 ms. O resultado inclui a leitura da imagem e se limita aos controles simulados.

A busca ampliada para fora da pasta `shell` também encontrou a cópia de teste `tests/fixtures/FlatBackdrop.qml`. O fragmento pré-compilado de `GlassRim` continua listado na [revisão de distribuição](DISTRIBUTION-REVIEW.md). A substituição destes cinco símbolos não encerra a revisão de procedência.

## Contorno do vidro e textura de teste

O inventário agora aceita `--repository` para incluir os fontes fora da shell e os shaders QSB. Em `6fa2397e`, esse modo encontrou três arquivos idênticos na revisão externa `6e8f51b8`. Eram o binário do contorno, a textura de teste e o componente de símbolos do clima. Nenhum arquivo dessas categorias coincidiu com a revisão `a4144b3d`. O levantamento por conteúdo não identifica adaptações ou a autoria dos recursos gráficos.

A cena `RimReview` registrou antes das alterações o manifesto SHA-256 `e97ea6a9a354cc89d00cb14c688d161cf0c23f6696db9e48f17c45a7ba9afc7f`. Ela cobre bordas de largura zero, 1, 1,4 e 4 unidades, luz diagonal e vertical, cantos animados, transparência e rasterização em dobro. A faixa inferior separa preenchimento e reflexo em canais de cor distintos. As amostras de 0%, 25%, 50%, 75% e 100% da animação de 400 ms foram capturadas nos dois temas a 100%, 125%, 150% e 200%.

O único consumidor direto do contorno, `BoxGlass`, fornece um raio uniforme. Conferimos a interface e o comportamento matemático do material compilado anterior com `qsb --dump` e capturas. O novo [shader](../shell/shaders/rim.frag) calcula a distância às laterais e só usa o comprimento do vetor nos cantos. Dispensa a textura vazia e os quatro raios redundantes. O primeiro ensaio mostrou diferenças de um nível em até seis pixels por quadro com as cores pré-multiplicadas pelo Qt. Ao transferir a multiplicação pelo alfa para o fragmento, os 40 quadros do pacote coincidiram pixel a pixel. Entre os 44 shaders, só o fragmento do contorno mudou. A compilação agora usa o manifesto e preserva o caminho de carregamento.

O teste do painel usa uma textura local que registra os três consumidores e as solicitações de atualização. O manifesto inicial das capturas tinha SHA-256 `aa39396c172deac68aec441925a22aed45ff523943706125460cd39cbdc34c31`. Os textos variaram em um nível de cor mesmo ao executar a versão anterior duas vezes. Com `QT_HASH_SEED=0` e `QSG_RENDER_LOOP=basic`, a referência da versão anterior tem manifesto `2c10978d40316d10a060150a68af1efcf2486b491dd190ef1eaec33e133c1ea1`. O teste cobre os estados normal, sob o ponteiro, com foco e pressionado, além do arrasto do controle de volume nas quatro escalas.

O ensaio de desempenho alterou o raio e a opacidade a cada captura no tema escuro a 150%. Foram duas execuções por versão, com 50 capturas iniciais descartadas e 150 intervalos entre retornos de `grabToImage` por execução. A mediana foi 16 ms e o percentil 95 foi 18 ms em ambos os pacotes. A média passou de 16,05 para 16,06 ms. Os valores incluem a leitura da imagem pela CPU.

Os 16 arquivos PNG do painel coincidiram com a referência estabilizada. Passaram os 217 testes, a instalação limpa, a atualização e a restauração em diretórios temporários. A revisão mantém os avisos das adaptações ainda presentes.

## Símbolos da previsão do tempo

As referências da revisão `91d0a4f9` têm manifestos SHA-256 `d0d7886727a74afebd8953514864b3480f3ebbc58107a7f51839ca97e7ed5a5b` para `WeatherReview` e `d253ae076362fd24591a3d34e7f54be95d9e8f675af4da2ac4719bb0d6c7997a` para `ForecastSymbolsReview`. Os nove estados usam agora o [conjunto de PNGs da ilha](../shell/src/island-shelf/icons/weather/provenance.json). O componente conserva o espaço de cada ícone na grade. A ilustração mudou, especialmente os flocos de neve, a lua e as gotas de chuva.

A cena de símbolos inclui seis tamanhos e uma transição de opacidade de 400 ms em 0%, 25%, 50%, 75% e 100%. A primeira versão perdeu contraste nas gotas sobre o fundo claro a 18 pixels. O ajuste final usa uma largura menor abaixo de 17 pixels para preservar a nitidez nesse tamanho. Nos 432 símbolos em repouso, o deslocamento máximo do centro da caixa visível em um eixo foi de 2 pixels lógicos. As dimensões das caixas variaram de 76,2% a 125% das anteriores. O verificador delimita a caixa pelo contraste mínimo de 40 níveis em pelo menos um canal RGB e aceita deslocamento de até 2 pixels e dimensões entre 70% e 130%.

Para repetir a verificação, execute `python tools/visual/check_forecast_png.py CENA REFERENCIA CANDIDATO` com os diretórios dos manifestos e use `symbols` ou `weather`. Os 40 quadros de símbolos e 72 dos 80 quadros dos widgets diferiram na comparação integral. Todos os pixels externos aos espaços dos ícones coincidiram nos dois temas e nas quatro escalas, incluindo as cinco fases da chuva. Os oito quadros sem dados permaneceram idênticos.

Passaram os 219 testes do pacote, `node tests/test_forecast.cjs`, a instalação limpa, a atualização e a restauração isoladas. A verificação inclui a procedência dos nove PNGs, a troca de condição e o estado sem ícone. Os 44 shaders permaneceram idênticos.

O ensaio a 150% no tema escuro alternou as condições de 54 ícones a cada dez capturas, com 50 capturas iniciais descartadas por execução. Nos 300 intervalos entre retornos de `grabToImage` por pacote, a mediana passou de 17 para 16 ms, o percentil 95 de 38 para 21 ms e a média de 18,35 para 16,40 ms. A cena sintética inclui a leitura da imagem pela CPU.

## Triagem de arquivos adaptados

Use `python tools/reviews/source_overlap.py ARVORE.json --revision HEAD` com a árvore recursiva completa da revisão externa. Os conteúdos devem estar no Git local ou em `--cache DIRETORIO`, com cada arquivo nomeado pelo identificador Git do blob. O programa verifica os arquivos em cache e interrompe a análise se faltar conteúdo. O escopo local é `shell/src` e as extensões são QML, JavaScript, Python, Lua e fragmentos GLSL.

A triagem compara trios consecutivos de linhas após descartar linhas curtas, importações e algumas formas de comentário, normalizar os nomes dos projetos e remover espaços. Ela lista arquivos com três ou mais trios distintos em comum com um mesmo arquivo externo. A revisão anterior à troca dos ícones tinha 176 candidatos em relação aos 293 fontes de `6e8f51b8` e 24 em relação aos 105 fontes de `a4144b3d`. A troca removeu um candidato de cada lista. Há padrões genéricos entre os resultados, especialmente nas declarações de shaders. A ausência de trios também não exclui adaptação.

Entre os resultados extensos estão a página de Wi-Fi, o tema, o instalador e as ilustrações de mídia. O inventário de arquivos inteiros não basta para dispensar os avisos desses componentes.

## Janela do instalador em relação a 14797735

A cena `InstallerWindowReview.qml` carrega a janela do pacote com um plano simulado. Em cada combinação de tema claro ou escuro e escala, são 16 capturas das sete páginas, da pesquisa com e sem resultados, da navegação pelo histórico e do destaque a 0, 25, 50, 75 e 100% de 100 ms.

O manifesto inicial tem SHA-256 `83dbf2ed076265765c92990c41464e296b5207e05e3887a7ca7ca3f514726923`. Duas páginas exibiam caminhos temporários aleatórios. Para comparar os pacotes com o mesmo texto, repetimos a captura da versão original com caminhos XDG fixos e preservamos o manifesto `131897cad558e7dbb7198876b592351cf4c2e6811380a8c18d71cf6f8800a969`. Na repetição do original, 122 de 128 quadros ficaram idênticos. Os seis restantes variaram em até três níveis por canal no tema claro a 100%.

| Escala | Quadros idênticos | Menor fração de pixels idênticos | Maior diferença por canal |
| --- | ---: | ---: | ---: |
| 100% | 26/32 | 99,98369% | 1 |
| 125% | 0/32 | 99,92912% | 21 |
| 150% | 0/32 | 99,98041% | 2 |
| 200% | 32/32 | 100% | 0 |

A comparação estrita falhou em 70 quadros. A 125%, as diferenças nas bordas dos caracteres excedem a variação observada na repetição. A média absoluta por canal ficou abaixo de 0,002 nível por quadro. O teste mantém o critério de igualdade exata.

Passaram os 220 testes do pacote, `node tests/test_install_report.cjs` e a verificação de sintaxe do lançador com `sh -n`. A instalação limpa, a atualização e a restauração isoladas do pacote passaram com 44 shaders idênticos. O fluxo legado da janela depende de um `setup.fish` externo ausente no pacote e no repositório. O teste do serviço simula Fish, Git e a detecção do agente polkit. Ele verifica os argumentos, a concorrência e os códigos de saída sem executar uma instalação privilegiada.

No tema escuro a 150%, alternamos a página a cada dez capturas e invertemos a ordem dos pacotes na segunda série. Descartamos os primeiros 50 intervalos de cada execução. Nos 600 intervalos por pacote entre retornos de `grabToImage`, a mediana permaneceu em 21 ms, a média passou de 23,17 para 23,06 ms e o percentil 95 subiu de 43 para 45 ms. A captura inclui leitura pela CPU e não permite descartar uma regressão nos quadros mais lentos.

## Capa do widget de música em relação a a13787e7

O componente usa o PNG existente `island-shelf/icons/review/music.png` (blob `edd6ba3ef192cef94ecbac1221e28511cc662184`, ausente nas duas árvores externas comparadas). O widget libera a nota e seus efeitos quando a capa termina de carregar. O teste de interação percorre os três layouts, verifica o carregamento na versão média e a volta ao estado sem capa na pequena.

Antes da troca, preservamos o manifesto de `PlayerWidgetReview` com SHA-256 `3e16e78532f24100d51f7d27e8d0f0a8885e2d7b4f04f777cd9ad586f66424c6`. São 136 quadros dos temas claro e escuro, com reprodução, abertura e fechamento das letras a 0, 25, 50, 75 e 100%, além da espera e da busca na faixa.

| Escala | Quadros idênticos com capa | Máximo de pixels diferentes por quadro com capa | Maior diferença por canal com capa |
| --- | ---: | ---: | ---: |
| 100% | 32/32 | 0 | 0 |
| 125% | 32/32 | 0 | 0 |
| 150% | 4/32 | 17 | 1 |
| 200% | 0/32 | 10 | 1 |

A comparação estrita falhou em 68 quadros. Nos oito quadros sem capa, apenas a área da nota mudou. A silhueta e o relevo diferem do desenho antigo. Em 24 notas, as bordas variaram até 1,6 pixel lógico pelo limiar de luminância 120. O comando `python tools/visual/check_player_art.py REFERENCIA CANDIDATO` valida os manifestos, mede as bordas e acusa os outros 60 quadros com diferenças fora da nota. Uma repetição do original no tema escuro a 150% também variou um nível de verde em um pixel no início da reprodução. Isso não explica todas as diferenças.

Passaram os 220 testes, a instalação limpa, a atualização e a restauração isoladas. Os 44 shaders permaneceram idênticos. A medição sem capa alternou letras e reprodução a cada 25 capturas no tema escuro a 150%. Após descartar as primeiras 50 capturas por execução, medimos 300 intervalos entre retornos de `grabToImage` por pacote. A mediana ficou em 18 ms, a média passou de 19,74 para 18,65 ms e o percentil 95 de 36 para 33 ms.

## Controles de mídia em relação a 6ed519b0

O player carrega os quatro PNGs de transporte de `island-shelf/icons/ai` com sufixo `-bounded.png`. A troca de faixa, a animação e as áreas clicáveis continuam em `PlayerBtn`. A função vazia descarrega o ícone anterior. O teste de interação verifica o arquivo e a cor de cada função, o descarregamento e as camadas durante animações interrompidas.

A [coleção do Google](https://github.com/google/material-design-icons/tree/10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7/png) fornece três PNGs de 96 × 96. O balão já presente no menu é idêntico ao arquivo `communication/chat/materialiconsoutlined/48dp/2x/outline_chat_black_48dp.png`. Os outros dois vêm de `av/{nome}/materialiconsround/48dp/2x/round_{nome}_black_48dp.png`, com os nomes `shuffle` e `repeat`. A distribuição inclui a licença Apache 2.0. Os contornos do balão e das setas mudaram. O botão de repetição mantém o indicador numérico no centro.

Os manifestos SHA-256 são `d7085da09bcd7bd21ca698868d112ebe4ba9770182bab7c47dffef4ad5d811fd` para `MediaButtonsReview` e `74c97b81e36dddd34599b6f3567e901a14cf7bd52537577aa117c0892510ee16` para `PlayerWidgetReview` do pacote anterior. A primeira cena mostra cinco tamanhos e dez instantes de pausa, retomada e interrupção. A segunda mostra os três tamanhos do widget. Ambas cobrem os dois temas e as quatro escalas, incluindo os quartos das transições.

A comparação exata dos 240 quadros de botões e dos 136 quadros do widget apontou diferenças em todos. O percentual máximo de pixels diferentes em cada quadro do widget foi 1,73% a 100%, 1,72% a 125%, 1,63% a 150% e 1,49% a 200%. O verificador `python tools/visual/check_player_controls.py REFERENCIA CANDIDATO` validou os manifestos e encontrou os 13 botões após a busca na faixa. Fora das áreas clicáveis, os 68 quadros a 100% e 125% coincidiram. A comparação estrita falhou em 32 quadros a 150% e 28 a 200%, com variação máxima de um nível por canal fora dos botões.

Passaram os 220 testes, a instalação limpa, a atualização e a restauração isoladas e a comparação dos 44 shaders. A medição dos 30 botões a 150% no tema escuro alternou reprodução e acionou as setas a cada 25 capturas. Após descartar os 50 intervalos iniciais de cada execução e inverter a ordem na segunda série, os 600 intervalos por pacote entre retornos de `grabToImage` tiveram mediana de 17 ms e percentil 95 de 33 ms nas duas versões. A média passou de 18,33 para 18,58 ms.

### Revisão das semelhanças com a árvore a4144b3d

Em 14 fragmentos GLSL, os três trios que coincidem com os 15 arquivos externos mais próximos se resumem às declarações de coordenadas de textura, saída de cor, bloco de uniformes, matriz e opacidade do Qt. A triagem continua incluindo esses resultados. Em `TimerPanel.qml` as coincidências são declarações do delegado e âncoras. Em `ExtraAGlyph.qml` são notificações de redesenho e em `Glass.qml`, propriedades da interface e parâmetros iniciais. Esses dados, por si só, não determinam a origem do restante dos arquivos.

Ainda requerem análise o painel de mídia e o gradiente da tela de bloqueio, os ícones de relógio e as adaptações documentadas da navegação dos Ajustes. A troca dos botões do widget não dispensa os avisos de terceiros.

## Relógios, citações e botão de letras em relação a def78a58

O cronômetro e o temporizador usam respectivamente os PNGs `image/timer` e `av/av_timer`. O widget de citação mostra `editor/format_quote` invertido verticalmente. O botão de letras combina as aspas com `communication/chat_bubble_outline`. Os quatro arquivos de [Material Design Icons](https://github.com/google/material-design-icons/tree/10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7/png) seguem o caminho `png/{categoria}/{nome}/materialiconsround/48dp/2x/round_{nome}_black_48dp.png`. A distribuição inclui a licença Apache 2.0. As aspas ficaram mais quadradas e o temporizador ganhou marcadores.

O painel mantém o último reprodutor durante a saída. A área clicável das letras preserva a margem de quatro pixels lógicos e ganhou um nome e estado acessíveis. Após a última captura, a cena aciona o botão duas vezes e verifica os modos da capa e da letra. Ao desconectar o reprodutor simulado, verifica também o início da saída do painel e a referência da faixa.

As duas cenas cobrem temas claro e escuro e escalas de 100%, 125%, 150% e 200%. O verificador `python tools/visual/check_caption_icons.py CENA REFERENCIA CANDIDATO` confere os hashes, as dimensões e todos os pixels fora das regiões dos ícones.

| Cena | SHA-256 do manifesto de referência | Quadros idênticos fora dos ícones | Máxima fração alterada no quadro inteiro |
| --- | --- | ---: | ---: |
| `symbols` · três tamanhos e cinco opacidades | `766e3439e1a08b986a21fddc3197be790253c150894d01f8256487b83ace267b` | 35/40 | 0,62314% |
| `caption` · abertura, avanço, painel lateral e texto simples | `6b0893b3ef325a7077edd67a84a49d2a37b25dee3d8b6bf561db32e029f3bca2` | 160/160 | 0,04273% |

A comparação integral detectou os novos PNGs em todos os 200 quadros. Fora dos nove ícones dos widgets, a comparação estrita falhou somente no tema escuro a 150%, com diferença máxima de um nível por canal em uma coluna do ícone de fones. Os 160 quadros das letras incluem 0, 25, 50, 75 e 100% de cada transição. Nenhum pixel fora do botão mudou.

Passaram os 220 testes e as operações de instalação limpa, atualização e restauração em diretórios temporários. Os 44 shaders compilados permaneceram idênticos.

No tema escuro a 150%, a cena avançou a letra a cada 25 capturas. Medimos 600 intervalos entre retornos de `grabToImage` por pacote, descartando 50 por execução e invertendo a ordem na segunda série. A mediana caiu de 21 para 20 ms e a média de 23,56 para 21,01 ms. O percentil 95 subiu de 34 para 36 ms. A variação entre execuções não permite excluir uma regressão nos quadros mais lentos.

## Wi-Fi e inventário de arquivos em c3b1d86c

A referência anterior à troca do serviço é o commit `c3b1d86c4842cd84054710c2f3565253cd424277`. O SHA-256 de `NetworkManager.qml` era `db8a7b260705176c611f70b5396ba24b09bf16c746f56d508b8d59f89b751b75`. O manifesto de imagens da referência tem SHA-256 `b4ef696e2cdd4e82760cd2fe0f4900b44799c415ea1349a55adeae1c2906eac0`.

O serviço passa a indexar pontos de acesso por SSID. A rede ativa tem prioridade sobre sinais mais fortes com o mesmo nome. A atualização reaproveita os objetos da lista e descarta respostas de detalhes que chegam depois da troca de seleção. Uma falha de conexão preserva o perfil salvo. A exclusão exige a ação de esquecer a rede.

A cena `WifiReview` usa o painel da Central de Controle em modo de prévia. Foram idênticas as 160 capturas de conexão, troca de rede, ausência de conexão e rádio desligado, nos temas claro e escuro e escalas de 100%, 125%, 150% e 200%. Os cinco pontos de cada transição de 250 ms correspondem a 0, 63, 125, 188 e 250 ms. A página dos Ajustes não entrou nessa comparação.

Em seis lotes de 40 atualizações por tamanho, com dois pontos por SSID e endereços escapados, as medianas por lote passaram de 11 para 8,5 ms com 10 redes, de 135 para 51 ms com 80 e de 800,5 para 174 ms com 240. A medição cobre a atualização da lista em memória. Os testes de conexão usaram serviços simulados, sem avaliar hardware, autenticação real ou latência de rede.

A opção `--repository --all-files` de `tools/reviews/source_inventory.py` compara arquivos regulares, excluindo links simbólicos dos dois lados. Na referência, havia 21.748 arquivos iguais aos da árvore `6e8f51b8`, incluindo 21.122 do tema de ícones do desktop. Na árvore `a4144b3d`, os cinco resultados eram duas licenças, dois arquivos vazios e um ícone do tema. A igualdade de conteúdo não estabelece autoria. A busca também não identifica adaptações por si só. Os avisos de procedência permanecem.

Passaram 233 testes no ambiente isolado, além de `node tests/test_network_snapshot.cjs`. O pacote passou pela instalação limpa, atualização e restauração em diretórios temporários. Os 44 shaders compilados ficaram idênticos aos da referência.

## Listas da Central de Controle e dos Ajustes em baf06f42

A comparação usa o pacote de `baf06f429b5a665c9a95e3059a9d74f28b2ba25b`. Antes da mudança, registramos os seguintes hashes SHA-256.

| Referência | SHA-256 |
| --- | --- |
| `CCWifiPanel.qml` | `c26e3685b85bb2cbf828a65d1b421542191d0612cd03324ce20c3a952a9b6a75` |
| `WifiPage.qml` | `ed1c72a9ff525a0896800715dd1bd36550b61b5ba38cd270b61291e9b30c7f3d` |
| Manifesto da cena `WifiReview` com as duas telas | `2f1f81597d2707a0d3c396c4cc6a5ade037dac5e5e2c20ca5ab917d4b5003c98` |

Cada tela tem sua própria instância de `WifiActions`. O clique, o controle e o menu de contexto usam a mesma decisão de conectar, solicitar senha ou desconectar. `WifiNetworkRow` carrega o editor apenas enquanto a senha é solicitada. Os Ajustes reutilizam as linhas das redes salvas quando a rede ativa muda. A Central de Controle mantém a animação de entrada das linhas.

O ensaio `python tools/visual/bench_wifi.py PACOTE_ANTERIOR PACOTE_NOVO` alterna as duas telas entre duas redes, nenhuma conexão e rádio desligado. Cada pacote foi executado duas vezes em ordem invertida, descartando o primeiro lote por execução. Em 12 lotes por pacote, a mediana de 40 mudanças caiu de 862 para 681 ms. O teste mede o trabalho síncrono do QML em prévia, sem renderização dos quadros intermediários nem autenticação em rede física.

A instalação limpa, a atualização e a restauração em diretórios temporários passaram. Os 44 shaders compilados permaneceram idênticos. A cena de 1080 × 720 cobre as duas listas em quatro estados, com capturas a 0, 25, 50, 75 e 100%, em dois temas e quatro escalas. Uma segunda execução da referência reproduziu os 160 quadros integralmente.

| Escala | Quadros idênticos | Menor coincidência por quadro | Maior diferença por canal de 8 bits |
| --- | ---: | ---: | ---: |
| 100% | 40/40 | 100% | 0 |
| 125% | 0/40 | 99,99753% | 2 |
| 150% | 0/40 | 99,99719% | 1 |
| 200% | 40/40 | 100% | 0 |

A comparação estrita falhou nos 80 quadros das escalas fracionárias. O verificador preserva o critério de igualdade exata. Os 245 testes funcionais e de integração passaram, incluindo senha rejeitada, reabertura sem a senha anterior, menu de contexto e entrada manual em prévia. Os diálogos de detalhes e de entrada manual ainda não têm comparação visual nesta cena.

A triagem de blocos de três linhas deixou de apontar `CCWifiPanel.qml`. Há trechos comuns na página dos Ajustes, inclusive nos diálogos. Mantivemos os avisos de procedência.

## Diálogos de Wi-Fi em df3ffb8f

Antes de alterar a página, registramos os seguintes hashes SHA-256 do pacote de `df3ffb8f057c111e874b21335ba60fa6a1fe382f` e das capturas de referência.

| Referência | SHA-256 |
| --- | --- |
| `WifiPage.qml` | `cc314bfb632de3b9a960a9f7c2874e4cf14a8eb619ee3b00342c837f106f9f69` |
| Manifesto de `WifiDialogsReview` | `602ee0f4416d82a0ebfd30e17a66ce7e4b7818ba73d75b0c4377b6d714796682` |
| Manifesto de `WifiReview` | `8e538be433d51037a817197cddfffca1769d900aff3c99d13e31dc58674ace6f` |

Os diálogos compartilham cartão, ações e rodapé. O formulário manual é destruído ao fechar, incluindo o campo de senha. A página mantém a estrutura dos detalhes após a primeira abertura, limpando os endereços no fechamento. A cena de 600 × 720 cobre o formulário inicial, erro de nome vazio, rede aberta, rede protegida, detalhes sem endereços, IPv4 e IPv6 preenchidos e perda da conexão. Cada estado foi capturado em 0, 63, 125, 188 e 250 ms nos temas claro e escuro.

| Escala | Diálogos idênticos | Listas idênticas | Maior diferença por canal nos diálogos / listas |
| --- | ---: | ---: | ---: |
| 100% | 70/70 | 20/40 | 0 / 1 |
| 125% | 0/70 | 0/40 | 27 / 9 |
| 150% | 0/70 | 0/40 | 3 / 2 |
| 200% | 70/70 | 40/40 | 0 / 0 |

A comparação integral falhou em 240 dos 440 quadros. Cada quadro dos diálogos manteve pelo menos 99,988% dos pixels idênticos. Em 125%, até quatro pixels por quadro dos diálogos e um das listas diferiram em mais de quatro níveis por canal. A diferença máxima de 27 níveis ocorreu em uma coluna do texto do método de conexão no diálogo sem endereços. Nenhuma região foi excluída da medição.

O ensaio `python tools/visual/bench_wifi.py --dialogs ANTERIOR NOVO` mede dez ciclos de abertura e fechamento de cada diálogo por lote, com validação de nome vazio. A mediana de 12 lotes por pacote caiu de 110 para 58 ms. O ensaio mede trabalho síncrono após aquecimento. Não mede tempo até o primeiro quadro nem acesso ao hardware. Passaram os 245 testes isolados, a instalação limpa, a atualização e a restauração. Os 44 shaders permaneceram idênticos. As ações de renovar e esquecer foram acionadas em prévia, sem mudar a rede real.

A opção `--repository` de `tools/reviews/source_overlap.py` inclui também scripts de shell, shaders de vértices, configurações e modelos com extensão `.in`. O relatório localiza a maior sequência de linhas normalizadas para cada origem com a maior pontuação. A triagem encontrou 177 candidatos frente a 309 fontes de Lickintosh e 22 frente a 128 fontes de MacShell. As contagens incluem declarações comuns e fontes com procedência independente. Por exemplo, as linhas 81 a 131 de `shell/shaders/spotlight.frag` contêm 28 linhas normalizadas consecutivas em comum com SplitLiquidGlass. O [aviso do MacTahoe Liquid KDE](../THIRD_PARTY_LICENSES/MacTahoeLiquidKDE-GPL-3.0.txt) já documenta essa origem. Em `WifiPage.qml`, a contagem de trios compartilhados caiu de 186 para seis, incluindo formatação de título e a chave de tradução do formulário. Os três testes do inventário passaram separadamente.

## Serviço de aparência em f1f3166d

O pacote de referência é `f1f3166de433670e7ce01396447b13f3518b6c40`. Os hashes SHA-256 abaixo identificam o serviço antes das alterações, as imagens e os registros usados para verificar o comportamento.

| Referência | SHA-256 |
| --- | --- |
| `services/Theme.qml` | `263e1e600926d625ffb1a965a860075ffedc1c25c3b05fe9cf8adacedfdba21f` |
| Manifesto de `ThemeReview` | `5f30b95bf72d37ca11e5a95cb72a4085c6be959b5c87ecd2a65cb57fad9345d7` |
| Manifesto de `WifiDialogsReview` | `8839eea583f9007b2eff7428bf097e4ea621f4ea93152538850dad50b3f1084e` |
| 23 registros de `test_theme_service.py` | `616b51847a7be393b54c75c885061ecd33ee2b4889b9a460978588e4eb287607` |

O modelo de aparência monta as paletas clara e escura a partir das intensidades de cada função visual. A paleta de vidro conserva seus valores próprios. O serviço calcula os parâmetros do desfoque quando as opções mudam e aceita apenas os campos numéricos e booleanos previstos para o perfil. O auxiliar de sistema usa os diretórios de configuração e dados definidos pelo usuário.

Os 23 registros coincidiram em duas execuções da referência e no novo pacote. Eles cobrem os rótulos em inglês, espanhol e português do Brasil, valores RGBA, os cinco perfis, configuração legada, regras de janela e camada e precedência das opções de vidro. Em seis lotes de 2.000 pares de leituras de `blurValue` e `glassValue`, a mediana da primeira referência foi de 19 ms e a do candidato foi de 2 ms. Essa medição não inclui tempo de GPU nem a aplicação dos efeitos pelo compositor.

A cena `ThemeReview` registra o painel de Wi-Fi e 22 amostras de cor durante a troca de tema, a alteração do destaque, a entrada no modo vidro e a restauração. As 160 capturas a 0, 25, 50, 75 e 100% da transição de 300 ms ficaram idênticas em ambos os temas e nas escalas de 100%, 125%, 150% e 200%.

A sincronização entre dois processos passou em cinco níveis de opacidade nos três modos, incluindo acessibilidade e restauração após reinício. Os testes de integração usaram um compositor privado, comandos simulados para Hyprland, dconf e GSettings e arquivos temporários para GTK, Qt e KDE. A instalação limpa, a atualização e a restauração passaram, com 44 shaders idênticos.

Também coincidiram integralmente as 280 capturas dos diálogos de Wi-Fi em relação ao pacote imediatamente anterior. Passaram 256 testes da suíte e o teste separado de filtros nos três idiomas. A triagem de blocos do repositório não apontou `Theme.qml`, `AppearanceModel.js` ou `apply-appearance.sh` em nenhuma das duas comparações. Isso não encerra a revisão dos demais componentes.

## Preferências do assistente em c8b9ec0a

A referência é o pacote de `c8b9ec0ae1f26a93835874bd0a5b4d5b9252cdea`. Antes da troca, foram preservados o arquivo `ui/topbar/statusarea/ai/AiConfig.qml` (SHA-256 `f2df01d30cbdd03af11df3ac359596fa20b51f36b05639467d1218b3a37f6555`) e o manifesto da cena `ChatReview` (SHA-256 `6c67345e897ae5a48ff1320cbba47eb0d5abdf30eb58d56eb0c0ec3adbb94bcb`).

O serviço lê o formato atual de `ai.json` e conserva o identificador do cofre do sistema. As gravações passam pela entrada padrão. Quando falta o utilitário do cofre, a chave continua no arquivo local em texto simples. A nova gravação cria um arquivo temporário com modo 0600 no mesmo diretório e o renomeia depois de escrever o conteúdo.

O teste `tests/test_ai_config.py` usa um diretório pessoal temporário e substitutos locais para Ollama e secret-tool. Verifica a primeira inicialização, a recuperação de configurações existentes, a seleção do modelo disponível, o cadastro de provedor, a troca e a remoção de chaves, o texto multilíngue e a releitura de uma alteração externa depois de salvar. Não testa provedores remotos nem um cofre real.

Na triagem contra os mesmos 309 arquivos do Lickintosh e 128 do MacShell, o bloco de 138 linhas normalizadas de `AiConfig.qml` deixou de aparecer. O arquivo não gerou outras correspondências no filtro. Essa verificação só cobre o serviço de preferências e não resolve a autoria dos outros componentes.

As 40 capturas da abertura do chat foram idênticas pixel a pixel nos temas claro e escuro, a 100%, 125%, 150% e 200% de escala, nos pontos 0%, 25%, 50%, 75% e 100% da animação. A mediana de 18 lotes de 20.000 leituras de chave em memória, descartado o aquecimento de cada cenário, ficou em 9 ms nos dois pacotes. Essa medição não inclui a latência do cofre nem a inferência de modelos.

A compilação Arch passou, os 44 shaders permaneceram idênticos e os 259 testes selecionados passaram. A instalação limpa, a atualização e a reversão em diretórios temporários preservaram as preferências, incluindo `ai.json`.

## Calendário expandido e instalação guiada em a06a4f53

A referência é `a06a4f536ee05dc77d2a169b6df447db940e8f7b`. Os arquivos originais e as capturas da cena `CalendarAndDepsReview` foram registrados antes da alteração.

| Arquivo | SHA-256 |
| --- | --- |
| `CalendarExpanded.qml` | `74d676f88c60b5f8967f6c0152b8a6000de5fe6e2f03442c479628b8cb60f6fc` |
| `DepsStepper.qml` | `bce2d06ae3a37164ae6035f4503d5be2778cf591f70c110eb65e010f8288d451` |
| Manifesto das 128 capturas | `31c6ef682a309ac8b76c6cf7b8b026f542597376ce63bd7783f35a6bec3c4f3f` |

O calendário calcula o início, o fim e o destaque do mês uma vez por página. A grade usa números de dias civis, inclusive para as datas visíveis dos meses vizinhos. O teste percorre 97 meses em torno de 29 de fevereiro de 2024 e confere os números das células, o negrito da data atual e os limites das semanas. A cena inclui fevereiro de 2021 e setembro de 2024 para cobrir quatro e seis semanas, o limite de quatro compromissos e o fechamento da agenda.

No instalador, as etapas têm nomes e uma única função controla o avanço. O estado dos pacotes determina a ação disponível. A cena usa um serviço simulado e verifica os botões de retorno, avanço, instalação e reinício, a passagem ao resumo após sucesso e o bloqueio durante a instalação. Exercita também plano ausente, distribuição sem instalação automática, cancelamento, falha com log longo e resumo com pendências.

Na comparação com o Lickintosh, os blocos de 78 e 99 linhas normalizadas deram lugar a uma única sequência de quatro propriedades de layout do separador do calendário. São a largura de 1, o preenchimento vertical e as margens de 4. A triagem não encontrou correspondências nesses dois arquivos contra o MacShell. Os demais componentes ainda exigem análise de procedência.

Os 128 quadros do pacote compilado foram idênticos pixel a pixel nos temas claro e escuro, em escalas de 100%, 125%, 150% e 200%. A barra de progresso foi amostrada a 0%, 25%, 50%, 75% e 100% do ciclo de 1.100 ms. Foram preservadas as 27 chaves literais de tradução dos dois arquivos.

Em seis lotes isolados de 36 mudanças de mês após aquecimento, a mediana passou de 322,5 ms para 130 ms. O teste mede a atualização síncrona dos componentes, sem esperar pela GPU. Passaram os 260 testes selecionados, a compilação Arch, a instalação limpa, a atualização e a reversão em diretórios temporários. Os 44 shaders permaneceram idênticos.

## Indicadores de volume, brilho e bateria em f4876a69

A referência é o pacote de `f4876a697aaedda98cb8c406b3ae34791dce68d7`. O conjunto completo da cena `OsdReview` foi preservado antes da troca e reproduzido em uma segunda execução do pacote original.

| Referência | SHA-256 |
| --- | --- |
| `OSD.qml` | `bbbac16c34282574ce60dca841066d73a8b9f15eafd760db346024967e31ba5a` |
| `BatteryOSD.qml` | `2c86404c9930afc532b909adb9a8f9cc6a65de1ba45ed83878a876c1be59cfaa` |
| `BTBatteryPopup.qml` | `144138e4bf9a99b70ed506dad7c306084aff74d67c1e81a3ee7a2637d39c86cf` |
| Manifesto dos 440 quadros | `5f773e6048b325c3c18096766c370ea5e9f710ce66cd0fda8534046113d3d970` |

Os três indicadores compartilham uma janela com animações de entrada e saída. O medidor de carga atende à bateria do notebook e aos dispositivos Bluetooth, preservando as diferenças de cor, ícone e texto. A leitura de iluminação do teclado mantém o mecanismo introduzido pelo Quickintosh em `38e3dcbb`. A seleção da bateria agora acompanha a lista do UPower. Sem bateria, o teste contou uma consulta em 2.350 ms, contra 11 na referência. A reabertura antes do fim da saída cancela o descarregamento anterior.

O teste visual injeta sinais de áudio, luminosidade e energia no pacote, usa uma área de captura sem escala adicional e adia a liberação da janela de bateria em 1 ms para registrar o último quadro transparente. Os 440 quadros finais coincidiram pixel a pixel com a referência, nos temas claro e escuro e a 100%, 125%, 150% e 200%. A cena cobre abertura, ajustes, mudo, iluminação da tela e do teclado, bateria baixa e crítica, carregamento, carga completa, Bluetooth com e sem porcentagem, fones e fechamento. As animações foram amostradas em 0%, 25%, 50%, 75% e 100% de cada intervalo ensaiado. O compositor privado não comprova o desfoque nativo do Hyprland nem a integração com dispositivos físicos.

A triagem dos 309 arquivos do Lickintosh e 128 do MacShell não apontou arquivos em `ui/osd` nesta versão. Em todo o repositório, a soma das contagens de trios de linhas normalizadas em comum caiu de 13.638 para 7.171 contra o Lickintosh e de 1.520 para 68 contra o MacShell, comparando `296e68c7` com esta etapa. A redução conjunta de 52,24% mede apenas esse indicador de semelhança. Uma mesma sequência pode aparecer nas duas comparações. O resultado não determina autoria, obrigatoriedade dos créditos ou prazo.

A compilação Arch foi concluída retomando a mesma derivação Nix após uma interrupção. Os 44 shaders permaneceram idênticos. A instalação limpa, a atualização e a reversão passaram em diretórios isolados. A primeira execução da suíte não localizou o material do Bluetooth no arquivo antigo e pulou dois testes sem a variável de caminho da shell compilada. O teste agora segue a seleção da superfície compartilhada e confere a cor nessa superfície. A reexecução com o caminho configurado passou nos seis casos selecionados, totalizando 216 testes distintos aprovados entre as execuções.

## Widgets de bateria, volume e foco em 6eee03a7

A comparação parte do pacote Arch de `6eee03a7de571990676480fcf6c9ba17bdfd75a3`. Os seis arquivos e o manifesto da cena `MeterReview` foram preservados antes das mudanças.

| Referência | SHA-256 |
| --- | --- |
| `BatteryWidget.qml` | `24c08f25d179583225b85da03b1aeb1085491cc41b8741c8857ecd3fe4f354ac` |
| `VolumeWidget.qml` | `b121826f8840b32bd7b8854d16d8ca209f7b72ff0225e7078e6b5656c31c359e` |
| `FocusWidget.qml` | `c091786eb695bfb7ff3c5e83bfc8eb0b6f8d8bcb313450dd9c43ef02eb75f038` |
| `ExtraABtn.qml` | `73c8eb9a92f3afb1ddc3d033824c5493fbb603bea7b1a3ae126fa61e991c664e` |
| `ExtraARing.qml` | `634b9aa8dedbb8e9745c79741c2339e7c7d1c242f2883fb63da5c4e3b713d544` |
| `ExtraASlider.qml` | `3ba7a4c0d961ffb56fb30466b7ddbad485c72256678dfef2bf3559eb0bb52972` |
| Manifesto das 360 capturas | `61d709a0dfde59d1344039110984d7997a0becead8b49d61a8ee212bc19ed2f9` |

Os três widgets usam as mesmas regras de escala, tipografia e contraste. No volume, três rótulos atendem aos três tamanhos. O monitor mantém as quatro barras do tamanho médio ao receber leituras. Um protótipo também mantinha as superfícies circulares do tamanho grande, mas deixou diferenças nas bordas fracionárias. A versão final renova os quatro círculos em conjunto. O contador de assinaturas distingue o monitoramento de recursos da leitura da lista de processos.

A cena usa dados locais para o áudio, a bateria, os recursos do computador e os ciclos de trabalho. O QtTest pressiona o botão de mudo, move e arrasta o controle de volume, inicia o foco, pula para a pausa e reinicia o temporizador. A cena cobre carga baixa, alimentação externa, ausência de bateria, nomes longos, lista de processos vazia, saída de áudio desconectada e volume acima de 100%. O teste de funcionamento mede 120 atualizações síncronas por lote e verifica os limites de volume e o registro de assinaturas ao redimensionar, ocultar, exibir e gerar uma prévia. A medição não inclui o tempo de apresentação da GPU.

Os 360 arquivos PNG do pacote compilado têm os mesmos hashes da referência nos temas claro e escuro, em 100%, 125%, 150% e 200% de escala, nos pontos 0%, 25%, 50%, 75% e 100% de cada intervalo. Após uma interrupção no último tema, a escala de 200% foi recapturada por inteiro. O teste usa tamanhos de 158×158, 338×158 e 338×338 para cada widget. Os dispositivos são simulados e a janela fica em um compositor privado.

Passaram 234 testes, a compilação Arch, a instalação limpa, a atualização e a reversão em diretórios temporários. Os 44 shaders permaneceram idênticos. Em execuções consecutivas dos dois pacotes, a mediana de seis lotes após aquecimento passou de 896,5 ms para 696 ms por 120 atualizações.

A triagem não apontou os seis arquivos reescritos nem os dois novos componentes nas comparações com os 309 fontes do Lickintosh e os 128 do MacShell. No repositório, restaram 6.753 e 68 trios normalizados em comum, respectivamente. A comparação inclui declarações usuais de Qt e material de fontes comuns. O desenho dos ícones em `ExtraAGlyph.qml` continua em revisão.

## Notas e tarefas

O pacote de referência foi compilado a partir de `89abe8add19a9f45a66e14b2ef9fe6888640e255`. Os dois arquivos de origem foram comparados com o pacote e guardados em modo somente leitura antes das alterações. A cena `ListReview` usa arquivos de dados temporários e os serviços de persistência da shell.

| Referência | SHA-256 |
| --- | --- |
| `NotesWidget.qml` | `9c0c36b3dcf25d4f55d8432cdeca4acb3bdcc00994c7d613925771275806272b` |
| `TasksWidget.qml` | `027e937a68f7bf941c889d307c5a6aabdd2a8ca795bd90bdda36d0fc4348fb6c` |
| Manifesto das 240 capturas | `0c3d2f2000a2fbd15d2db36fd62fc3046a1b477c52d76a3041166ccf16bbaa85` |

`ListWidgetBase` controla o cabeçalho, o espaço do formulário, a mensagem de lista vazia e a rolagem. Cada widget controla o foco do próprio editor, os dados e a apresentação das linhas. O primeiro protótipo alterava a altura disponível ao abrir o formulário. O contêiner final reserva o espaço diretamente no layout da coluna.

O teste de interação envia teclas, transfere o foco e lê os dois arquivos JSON após o fechamento. A nota é salva ao perder o foco e aceita uma quebra de linha com Shift+Enter. Em tarefas, Enter salva e mantém o editor aberto para a próxima entrada. Escape e perda de foco descartam a tarefa em edição. A cena visual inclui os três tamanhos e interage com os widgets médios. A última ação verifica a mudança na contagem de tarefas ao marcar uma pendência, sem medir a animação da marca de conclusão.

A triagem apontou 46 trios de linhas normalizadas em comum em notas e 53 em tarefas frente ao Lickintosh. Permanecem em revisão os controles gráficos e a apresentação das linhas. O total no repositório passou de 6.753 para 6.623 frente ao Lickintosh e permaneceu em 68 frente ao MacShell. As atribuições continuam em `THIRD_PARTY.md`.

O cursor de texto piscava conforme o relógio do sistema. A primeira comparação mostrou diferenças verticais de um pixel de largura na área de edição. O controlador de tempo de teste passou a manter o cursor visível em ambos os pacotes. Com esse ajuste, as 240 imagens do pacote anterior e do novo foram iguais pixel a pixel e os dois manifestos tiveram SHA-256 `688875e254d3743fdf7632b50bf45b7fbd615e44a82e1aff06527f7dacda35b9`. Nenhum pixel foi excluído da comparação. A cena cobre seis intervalos nos pontos 0%, 25%, 50%, 75% e 100%, nos temas claro e escuro e escalas de 100%, 125%, 150% e 200%.

A compilação Arch, a instalação limpa, a atualização isolada e a reversão passaram. Os 44 shaders permaneceram idênticos. Em um protótipo, o teste de troca de tema excedeu 15 segundos enquanto as capturas estavam em andamento. No pacote final, com a captura já concluída, os 235 testes passaram em uma execução de 126,494 segundos.

O primeiro componente compartilhado acessava os dois editores por uma propriedade genérica. Em um teste com os dois pacotes no mesmo processo, os 600 ciclos de abertura e fechamento levaram cerca de 35 ms com essa implementação e 24 ms na referência. A versão final acessa cada campo diretamente no próprio widget e mantém o foco e a limpeza do texto no mesmo componente que recebe o teclado.

A medição final alternou a ordem das duas versões em cada par e descartou o primeiro par de cada uma das três execuções por cenário. Em 42 pares de lotes de 600 ciclos síncronos, a mediana foi de 25 ms nos dois pacotes. Em 27 pares de lotes de 200 ciclos com uma ação por vez na fila de eventos do Qt, a mediana foi de 22 ms nos dois pacotes. A mediana das diferenças pareadas foi zero nos dois casos. O relógio tem resolução de 1 ms e o teste mede a execução na interface, sem medir a apresentação dos quadros pela GPU.

## Aprovação de ações do assistente

O pacote de referência corresponde a `1c42e639cfd469d280ca3255ae5576119ccdb9e4`. A cópia local em modo somente leitura inclui os dois arquivos originais e as capturas da janela de confirmação.

| Referência | SHA-256 |
| --- | --- |
| `AiTools.qml` | `9f1b1ec85b3785b05c5f193dfcc77d204da851ae0d05948b74d038650b7543af` |
| `AiToolSchema.qml` | `6a74bdf9235ed4d5355f6a3d4d84b1a0cc3d4736e96cfc171b59b348ddd8895b` |
| Manifesto de `ActionReview` | `f30c79b8e78c3ff773b2cc943fa750890a39822604d600d70a01ff99e05b8b88` |

A cena abre a janela real em uma sessão privada com uma conversa local. Percorre a fila de execução, gravação, edição e leitura sem aprovar as ações. São cinco amostras por estado, de 0% a 100% em passos de 25%, nos temas claro e escuro, em 100%, 125%, 150% e 200%. As 160 capturas do pacote final têm os mesmos pixels da referência. A instalação limpa, a atualização e a reversão em diretórios temporários passaram. Os 44 shaders compilados permaneceram idênticos.

`ActionText.js` interpreta os blocos da resposta e calcula as substituições de texto. As chamadas nativas passam pela validação dos campos exigidos em `AiToolSchema.qml`. A fila mantém a confirmação manual e usa uma geração por conversa para impedir que uma resposta atrasada remova a primeira ação de outra conversa. Limpar a fila não desfaz uma operação que já foi aprovada e iniciada. As regras de bloqueio são uma proteção adicional e não isolam o processo que executa o comando aprovado.

O caminho do arquivo segue como argumento separado, e o texto segue pela entrada padrão. A edição preserva o conteúdo fora dos trechos solicitados, inclusive espaços iniciais e quebras de linha finais. O teste local inclui um arquivo com 40 mil caracteres de quatro bytes, aspas no caminho, texto de substituição literal, recusa, aprovação duplicada, erro de leitura, saída de erro e troca de conversa durante uma ação.

A triagem contra os mesmos 309 fontes do Lickintosh e 128 do MacShell deixou de apontar `AiTools.qml` e `AiToolSchema.qml` e não apontou `ActionText.js`. No repositório, restaram 6.451 e 68 trios de linhas normalizadas em comum, respectivamente. O painel, os comandos de barra e a entrada por voz ainda precisam de revisão.

Passaram os 238 testes no ambiente isolado. O teste de leitura de 6.400 ações por lote mediu uma mediana de 61 ms na referência e 24 ms no pacote final, após o aquecimento. Esse valor inclui a montagem e limpeza da fila e não inclui a execução dos comandos.

Em `tests/test_ai_conversation_ui.py`, as 18 conversas com provedores locais simulados produziram as mesmas requisições e estados dos controles em ambos os pacotes. O arquivo esperado já divergia do pacote anterior na ordem das chaves de dois objetos de configuração, sem alteração de valores. A única mudança de conteúdo entre as duas execuções foi a quebra de linha final preservada em `note.txt` nas conversas com Anthropic, Google e OpenAI simulados. O arquivo esperado foi atualizado nesses cinco registros. O SHA-256 do resultado normalizado anterior é `9d80029d9989af48302db28be418b0237e03913d5c8481ddbf901877340ad510` e o do novo é `de0559a6c064bee25461a7cbfb487f13ff62315ad775e31bb3273083f1a4e28d`.

## Histórico dos Ajustes

O commit `29a6a81d` introduziu uma adaptação com uma cápsula de 66×36, dois botões de 30×32 e uma imagem recortada. A inspeção da revisão `a4144b3db29f9c075545524efc268e6f66e77ba5` do MacShell identificou uma cápsula de 66×36, glifos em texto, dois itens de 26×28 e duas pilhas de histórico. A referência visual aqui é a interface já modificada do Quickintosh em `c490d322d34e17b55455de69f421bfebc168dbe4`.

| Referência | SHA-256 |
| --- | --- |
| `SettingsNavigation.qml` | `aa56b24360f17c855f6f8dd46ee241a2dfa413a10be48a443da7841b9a617a12` |
| `history-chevron.png` | `0831b9fae8a02a6abcf69accc63eb0f0760ca0f9a33e65e09b3226696523fbe4` |
| Manifesto de `HistoryReview` | `3c1b49541d252d501f2140724fd3bb742fe47ac97b873f8d52def98d02f40ada` |

O controle usa duas instâncias fixas de um botão do histórico, cada uma com largura de 37 e altura de 36 na dimensão preferida. Cada botão recebe o sentido do movimento e abre a lista de destinos a partir da posição atual na sequência de páginas dos Ajustes. O desenho usa o PNG introduzido em `bf9ab641` e os shaders dos Ajustes. A triagem não apontou o componente frente aos dois projetos. A menção à navegação foi retirada da tabela de adaptações. O aviso MIT foi mantido no pacote e os créditos do instalador, do widget de música e da tela de bloqueio permanecem.

As 280 capturas do pacote compilado coincidiram pixel a pixel com a referência. A cena cobre entrada e saída do ponteiro, pressão, soltura, mudança de direção e ativação e desativação do vidro durante a rolagem. Cada intervalo tem amostras em 0%, 25%, 50%, 75% e 100%, nos temas claro e escuro e nas escalas 100%, 125%, 150% e 200%. O teste de interação verificou o tamanho dos botões, os cliques, o estado desabilitado, a ordem de foco, Tab, Espaço e a escolha de uma página em cada um dos dois menus pelo teclado.

Um teste local alternou a ordem dos dois componentes no mesmo processo em 12 pares de lotes após o aquecimento. Para 2.000 mudanças nas propriedades de navegação e rolagem, a mediana passou de 18 ms para 16,5 ms. A medição cobre as atualizações síncronas do controle, sem medir a apresentação na GPU. A compilação Arch, a instalação limpa, a atualização e a reversão isoladas passaram. Os 44 shaders mantiveram os mesmos bytes.

Os 238 testes da suíte isolada passaram em 130,926 segundos.

Após integrar as mudanças até `116062cd`, a comparação foi repetida com a navegação anterior sobre a mesma árvore da shell atualizada. O manifesto das 280 imagens manteve o SHA-256 acima nos dois casos. O teste do histórico e 16 testes de regressão passaram nessa versão. A compilação Arch, a instalação limpa, a atualização e a reversão passaram novamente. A cópia de `THIRD_PARTY.md` instalada no pacote corresponde ao arquivo do repositório e mantém o aviso MIT de Rickky junto às licenças distribuídas.

### Comandos e sugestões do histórico

A referência é `d29fd391`. Antes de editar a shell, foram preservados o arquivo de comandos, as respostas a 52 entradas sintéticas e os quadros do menu. Os respectivos SHA-256 são os seguintes.

| Referência | SHA-256 |
| --- | --- |
| `AiCommands.qml` | `f8672f13e455fcdefdc2e1b8521d068b7357c7e19ca241f456f4d5d8ee7b08a8` |
| JSON dos casos de `tests/test_ai_commands.py` | `853f65a4cdd24bcb380edbc5c68943337505ad3ebac6a506bc19b79f352f2945` |
| Manifesto de `CommandReview` | `b24991d053d4c8250e743220c4e410c1ba908cc4fc00bbcae02e64bfed2be99a` |

A busca de conversas para `/chat load` e `/chat delete` passou a percorrer o histórico uma vez. Na comparação com o arquivo correspondente de Lickintosh em `6e8f51b8`, os trios de linhas normalizadas em comum passaram de 120 para 2. Essa medida ajuda a localizar trechos para revisão e não determina autoria.

No pacote Arch compilado, os 52 resultados de identificação, validação e sugestões coincidiram com a referência. Para reproduzir a comparação, defina `QI_COMMAND_REPORT` como um caminho JSON gravável dentro do ambiente isolado em cada execução. A mediana de seis lotes após aquecimento, cada um com 40 consultas sobre 100 conversas sintéticas, passou de 39 para 25 ms. A medição cobre somente essa operação local.

A cena `CommandReview` usa o menu real para ajuda, modelos, provedores, conversas, chaves e formatos. A seleção muda da primeira para a segunda opção. Foram comparados os quadros de 0, 20, 40, 60 e 80 ms em modo claro e escuro a 100%, 125%, 150% e 200%. As 240 capturas do pacote coincidiram pixel a pixel e os 44 shaders permaneceram idênticos em bytes.

A instalação limpa, a atualização e a restauração passaram em diretórios pessoais temporários. Os 18 cenários de conversa com provedores simulados passaram com o novo arquivo sobre a shell de referência. A comparação dos diretórios da shell compilada confirmou que somente esse arquivo mudou. Não houve ativação na sessão do usuário nem consultas a provedores reais.

Três falhas da suíte isolada foram reproduzidas também no pacote anterior. O ambiente de teste da rede passou a carregar o componente `Retry` e o tema simulado da galeria passou a definir `fillHover`. Os três casos passaram nos dois pacotes após esse ajuste. A nova execução dos 239 testes selecionados passou em 137,048 segundos no pacote atualizado.

### Entrada de comandos na janela do assistente

A referência `e11a9a0f` foi registrada antes da alteração. O SHA-256 de `AiWindow.qml` era `9a31c34d89f7b84fc01abeb1c67d4b4c5eb21ec439226926f5e63e28f98bd3df`.

O menu agora mantém sua própria seleção. Ao completar um comando, a mudança de texto dispara a atualização das sugestões uma só vez. Quando o texto permanece igual, o editor atualiza a lista explicitamente. A navegação com setas, Tab, Escape e Enter diante de um comando inválido foi exercitada no compositor privado. A transcrição do cenário de comandos coincidiu nas duas versões. A triagem de `AiWindow.qml` contra `6e8f51b8` passou de 202 para 143 trios normalizados em comum, com trechos ainda em revisão.

As cenas foram capturadas nos dois temas, em escalas de 100%, 125%, 150% e 200%, a 0%, 25%, 50%, 75% e 100% da animação. Os manifestos do pacote Arch coincidiram com os das referências protegidas contra escrita.

| Cena | Quadros idênticos | SHA-256 do manifesto |
| --- | ---: | --- |
| `ChatReview` | 40 | `6c67345e897ae5a48ff1320cbba47eb0d5abdf30eb58d56eb0c0ec3adbb94bcb` |
| `ActionReview` | 160 | `f30c79b8e78c3ff773b2cc943fa750890a39822604d600d70a01ff99e05b8b88` |

O pacote passou por instalação limpa, atualização e restauração em diretórios temporários. A comparação das shells encontrou mudança apenas em `AiWindow.qml`. Os 44 shaders coincidiram em bytes. Passaram os dez testes selecionados de comandos, ferramentas, histórico, configuração e materiais de menu. Não foi medido o tempo de resposta do teclado em hardware real.

Os 18 cenários com provedores simulados passaram com a janela revisada sobre o pacote de referência, incluindo cancelamento, erros de transporte e execução de comandos.

### Mensagens e ações do assistente

A janela de `4af2437f` tinha SHA-256 `ee5f0636f86fdc17f7b91eba8636eb47b30ba64d4cba804779b22717f7755c8e`. As capturas protegidas do pacote anterior, com os dois manifestos registrados acima, serviram de referência. A nova janela usa componentes locais para mensagens, prévias de texto, alterações de arquivos e decisões. Os trios normalizados em comum com a janela de `6e8f51b8` passaram de 143 para 75.

Os 40 quadros da conversa e 160 das ações coincidiram pixel a pixel nos dois temas e nas quatro escalas. A janela testada era idêntica em bytes à do novo pacote Arch, única diferença entre os diretórios das shells. Passaram dez testes selecionados e 18 cenários com provedores simulados. A instalação limpa, a atualização e a restauração temporárias passaram e os 44 shaders permaneceram idênticos.

Capturas adicionais de desktop sem relógio controlado variaram com os caminhos temporários. Em seis capturas com caminhos fixos de Google e Ollama, três foram idênticas e as demais diferiram numa faixa superior de dois pixels e, em uma delas, numa coluna de 1 × 18 pixels compatível com o cursor. Os quatro cenários de cancelamento registraram acesso a `_aborted` após a destruição da janela nas duas versões. A validação de transcrições excluía esses casos da busca de erros QML.

### Cancelamento de respostas e fundo da tela de bloqueio

Em `f2db3053`, foram preservados os manifestos das duas cenas do assistente e as transcrições dos 18 cenários. O SHA-256 de `AiProvider.qml` era `d4cc767e4f657cf151ea99e7c7e073925eb6f4f1e17091210d4673ed72e98392`. Com a verificação de erros QML habilitada nos cancelamentos, os quatro provedores simulados reproduziram o acesso a uma janela destruída. A primeira tentativa, que aceitava apenas a resposta mais recente, descartou retornos simultâneos em conversas com ferramentas e foi rejeitada. A versão final mantém as requisições de resposta em um conjunto e invalida o conjunto antes de cancelar cada requisição. Os títulos continuam independentes. Os 18 cenários passaram com o arquivo revisado sobre a shell de referência e o mesmo SHA-256 de transcrição, `de0559a6c064bee25461a7cbfb487f13ff62315ad775e31bb3273083f1a4e28d`.

O SHA-256 original de `LockSurface.qml` era `c426828c79ab818c6d80ce860127a4b9d05af9f8b2ab7c9dc1bc0fd8557066d1`. O novo componente `LockBackdrop` vincula a saída de vídeo ao par sessão e monitor e mantém o perfil de contraste do MacLock. A cena `LockShadeReview` usa o fundo original extraído do pacote anterior e o novo componente diretamente no pacote atualizado. Troca o monitor, desvincula a sessão e reconecta a saída simulada. O papel de parede sintético expõe o contraste sobre branco e sobre cor. Os quadros de 0, 50, 100, 150 e 200 ms em dois temas e quatro escalas deram 40 imagens idênticas, com SHA-256 do manifesto `66b96814fcaa3b8697d456725f3b7c7a7992079036dcafb4f0479fbd468ccc8d`.

O pacote Arch passou por instalação limpa, atualização e restauração temporárias. Os 44 shaders coincidiram em bytes e os 23 testes selecionados de bloqueio e assistente passaram. O ensaio não ativa o bloqueio real, autentica usuários nem mede a reprodução de vídeo em vários monitores físicos.

Na comparação final do pacote, os 40 quadros da conversa e os 160 das ações coincidiram pixel a pixel com os respectivos manifestos da janela anterior.

### Paleta das capas nos widgets

Na referência `3b0d76f6`, o SHA-256 de `AlbumPalette.qml` era `6093192bdf516a0e9a45f9ada5d544d416f19002961a1c7f94239c3c1f06496b`. Antes da alteração, os dois conjuntos de imagens foram protegidos contra escrita.

| Cena | Capturas | SHA-256 do manifesto original e do pacote final |
| --- | ---: | --- |
| `AlbumPaletteReview` | 120 | `fb245b211e291219835bd8a42ec799cd39823b002a1770a2ddaddf9149bf497c` |
| `PlayerWidgetReview` | 136 | `3afecfeec7439b7cfb67421fc3f02d047e7a0c49fee56f5f2706297c5ed3f9a2` |

As três dimensões de cartão compartilham um leitor por URL enquanto houver consumidores visíveis com fonte ativa. Ao terminar a amostragem, o leitor libera a imagem e mantém a cor. O último consumidor libera o leitor. O teste de ciclo de vida cobre duas fotos simultâneas, trocas rápidas, recriação, ocultação e URL vazia. A ponderação por croma e os tons da adaptação de MacShell foram mantidos.

A cena de paleta mede carga, troca e remoção da foto em 0, 100, 200, 300 e 400 ms, nos dois temas e nas quatro escalas. A primeira execução da cena completa mostrou o fundo sem tinta em parte das capturas. O relógio sintético avançava enquanto a imagem ainda era decodificada. A cena agora aguarda os três cartões com o relógio parado antes de testar reprodução, letras, retorno e busca. Tanto o pacote anterior com essa espera quanto o novo reproduziram os 136 quadros originais sem tolerância. A medição não estabelece a latência de carregamento em tempo real.

Passaram 22 testes selecionados, a compilação Arch, a instalação limpa, a atualização e a restauração isoladas. Os 44 shaders permaneceram idênticos em bytes.

### Resumo de dependências do instalador

A revisão seletiva usa como referência `7f19ed3f`. As duas páginas passaram a usar `PlanStatus`, e as listas de pacotes dos grupos e dos extras passaram a usar o mesmo componente. A tela inicial agora mostra a orientação de instalação manual para uma distribuição sem suporte. Antes, a contagem zero de pacotes ausentes nesse estado podia gerar uma confirmação incorreta de que tudo estava instalado. Essa correção de texto foi testada separadamente dos cenários visuais de distribuição suportada.

Foram preservadas 360 capturas de referência em tema claro e escuro, nas escalas 100%, 125%, 150% e 200%, incluindo cinco pontos das transições. Os SHA-256 dos manifestos originais são os seguintes.

| Cena | Quadros | SHA-256 |
| --- | ---: | --- |
| `InstallerWindowReview` | 128 | `410a1de64db6079d2e0fc81c2e0d0203ef1f247e2e78939cd97b55f94e0cc798` |
| `CalendarAndDepsReview` | 128 | `31c6ef682a309ac8b76c6cf7b8b026f542597376ce63bd7783f35a6bec3c4f3f` |
| `InstallerReview` | 104 | `b5d48019e46022a65b03f2965ce926321a91dca39609721158c69325337c5ab2` |

Uma repetição da janela sem alterações variou em oito imagens a 200%, por até um nível por canal. Na primeira comparação paralela com o pacote atualizado, 315 dos 360 quadros coincidiram. As diferenças ocorreram a 125% na janela (32 quadros, até 25 níveis por canal) e nas páginas de diagnóstico e atualização (`InstallerReview`, 13 quadros, até 19 níveis). A repetição da janela em sequência reproduziu os 128 quadros originais. Uma nova captura de `InstallerReview` a 125% com o pacote antigo reproduziu exatamente os 26 quadros do pacote novo, inclusive as 13 diferenças da execução paralela. As comparações mantiveram a tolerância zero.

Passaram 180 testes de estado, resumo, instalação Arch, motor e terminal, além de `node tests/test_install_report.cjs`. O pacote Arch compilado passou por instalação limpa, atualização e restauração em diretórios temporários. Os 44 shaders coincidiram em bytes. As cenas do instalador gráfico usam planos simulados e não executam o `setup.fish`, ausente na árvore de referência. Não houve alteração da sessão do usuário nem instalação de pacotes do sistema.

Na verificação final, 347 quadros coincidiram com a primeira referência. Os outros 13, todos de `InstallerReview` em modo escuro a 125%, coincidiram com a repetição do pacote anterior nessa escala. A referência inicial foi preservada. A verificação do README também confirmou 13 ícones de distribuições em PNG RGBA de 180 × 180 pixels, apresentados a 36 × 36. Os créditos de Lickintosh e MacShell foram mantidos porque continuam presentes adaptações no código.

### Conferência integrada da revisão seletiva

O pacote de `a6813d89` reúne as mudanças no assistente, na tela de bloqueio, nos widgets de música e no instalador. O inventário de arquivos regulares em todo o repositório contra as árvores completas de Lickintosh (`6e8f51b8`) e MacShell (`a4144b3d`) não encontrou arquivos inteiros idênticos com as extensões verificadas por `tools/reviews/source_inventory.py --repository` (QML, JS, GLSL em .frag e .vert, Lua, shell .sh, Python, C, C++, .h e .qsb). Essa comparação não detecta trechos adaptados. O inventário de todos os arquivos ainda inclui imagens, temas, dados e avisos coincidentes. A procedência e as licenças permanecem no pacote.

A auditoria recalculou o SHA-256 de cada PNG das referências protegidas e dos resultados das nove cenas de comandos, conversa, ações, fundo de bloqueio, paleta, player, calendário e dependências, janela do instalador e páginas de diagnóstico e atualização. Cada cena foi comparada com sua etapa correspondente. Dos 1.096 quadros, 1.083 coincidiram com a primeira referência e 13 com a repetição a 125% descrita acima. Não se trata de uma captura de todo o desktop.

O gerador das páginas em inglês, português e espanhol passou a preservar os créditos de código do README principal. A regeneração não gerou diferenças adicionais. Os 15 testes de documentação, imagens e avisos passaram, inclusive a conferência dos arquivos de licença no pacote. A verificação dos caminhos locais não encontrou arquivos ausentes nas quatro páginas.

No mesmo pacote, passaram 309 testes integrados em ambiente isolado e 18 cenários de conversa com provedores simulados. O SHA-256 das transcrições coincide com o de `tests/fixtures/ai-conversation.json` (`de0559a6c064bee25461a7cbfb487f13ff62315ad775e31bb3273083f1a4e28d`).

### Leitura de atalhos da área de trabalho

A referência é o commit `1bf3f30c`. Antes da alteração, arquivamos o serviço
`DesktopFiles.qml` (SHA-256 `c062eef5b6e6f398e6458f8423f3a5d1e3f6028d1fd720c025e7c9bd8f3e6010`)
e as capturas de `LauncherReview` (SHA-256 do manifesto
`3b00c7020ea9f4388502d1e87adb943b5c122411798e966c03020d0f6dcf5e46`).

A leitura agora para no primeiro campo `Icon=` e dispensa a execução de
`sed` e `head` para cada arquivo. Pares separados por NUL preservam nomes com
tabulações ou quebras de linha. Se outra atualização for solicitada durante
a leitura, o temporizador tenta novamente.

Medições locais com uma leitura de aquecimento e mediana de sete execuções
de cada comando em diretório temporário, incluindo a inicialização do shell.
Cada arquivo tinha quatro linhas, com `Icon=` na terceira. Os tempos cobrem
apenas a coleta, sem o temporizador de 300 ms, o QML ou a renderização.

| Atalhos | Antes | Depois |
| ---: | ---: | ---: |
| 0 | 2,31 ms | 2,45 ms |
| 1 | 4,28 ms | 2,34 ms |
| 100 | 239,39 ms | 8,68 ms |

No pacote Arch, as 40 capturas do atalho selecionado em movimento coincidiram
pixel a pixel com a referência. A cena usa o componente real `DesktopIcon`
nos temas claro e escuro, escalas de 100%, 125%, 150% e 200% e instantes de
0%, 25%, 50%, 75% e 100% da animação de 220 ms. A comparação começa após o
carregamento da imagem e não mede a latência até sua primeira exibição.

Passaram 17 testes da área de trabalho, incluindo 30 idas e voltas ao espaço
especial no compositor privado. Os testes de arquivos usaram Python com Gio.
A instalação limpa, a atualização e a desinstalação em diretórios temporários
preservaram as preferências. Os 44 shaders permaneceram idênticos em bytes.
Mantivemos os créditos pelas adaptações de Lickintosh e MacShell.
