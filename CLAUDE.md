# Lumina: guia do projeto

Tudo o que é preciso saber para mexer no Lumina. O `README.md` é para quem usa; este arquivo é
para quem muda o código, seja uma pessoa ou o Claude, que o lê sozinho ao trabalhar nesta pasta.

## Regras que valem sempre

1. **Versão.** A cada grande atualização do código, some 1 ao último número de `VERSION`, em
   `_meta.lua`: 1.1.1, 1.1.2, 1.1.3… (depois de 1.1.9 vem 1.1.10). Uma correção pequena pode
   esperar a próxima. O aparelho só enxerga uma mudança quando sai uma versão nova.
2. **Publicar e enviar ao aparelho só com o OK do dono do projeto.** O repositório é público.
3. **Todo texto novo da tela** entra em inglês no código, com `_("…")`, e traduzido em
   `locales/pt_BR.po` **e** `locales/es.po`.
4. **Os testes passam antes de cada commit**, e o que mudou na tela é visto na tela, não só no código.
5. **Nada pessoal no repositório:** chaves, e-mails, endereços de rede ou caminhos do computador. O KOReader
   cria uma pasta `.sdr` ao lado do arquivo que abre, com o caminho dentro: o `.gitignore` a deixa de fora.
6. **Um só estilo de ícone**, o do Lucide. Um ícone novo entra com `tools/icon.sh`, nunca copiado de
   outro lugar. Veja "Ícones".

## O que é

Uma tela inicial para o [KOReader](https://github.com/koreader/koreader), em Lua, feita para leitores
de tinta eletrônica: livro atual, biblioteca, estatísticas de leitura, anotações e tela de descanso.
É uma versão modificada do KiKome 3.0.0, que se baseia no Kobold. A marca
`kikome-3.0.0-original` do Git é o KiKome sem alterações.

| | |
|---|---|
| Versão | a de `VERSION`, em `_meta.lua` |
| Repositório | <https://github.com/wanderrsont1-debug/lumina.koplugin> |
| Licença | GPL-3.0, com partes em AGPL-3.0, MIT e ISC |
| Aparelho de referência | Kindle Paperwhite 12ª geração, tela de 1272×1696, KOReader v2026.07.2 |
| Pasta no aparelho | `koreader/plugins/lumina.koplugin` (o nome da pasta não pode mudar) |

## Onde fica cada coisa

```
_meta.lua      nome, versão, repositório e licença; o resto do código usa require("lumina.meta")
main.lua       a entrada: liga o Lumina aos menus, ao "Iniciar com", ao sono e ao fim do livro
lumina/data/   o que o Lumina sabe: livros, estatísticas, preferências, rede. Não desenha nada
lumina/ui/     o que aparece na tela
lumina/vendor/ código de terceiros (SLAXML)
lumina/i18n.lua  as traduções
locales/       pt_BR.po e es.po
icons/         os ícones, em SVG preto, todos no estilo do Lucide
kindle/        Lumina.sh, o cartão que abre o KOReader pela biblioteca do Kindle
tests/         os testes, que rodam sem o KOReader
tools/         release.sh, que publica uma versão, e icon.sh, que acrescenta ícones
docs/telas/    as imagens do README. Não entram no pacote do aparelho (.gitattributes)
```

Cada arquivo começa com um comentário que diz o que ele faz e como é usado. Leia-o antes de mexer.

### Para mudar…

| O quê | Arquivos em `lumina/ui/` | Dados em `lumina/data/` |
|---|---|---|
| Início e suas abas | `home`, `library_shelf` (a estante), `home_pages`, `home_books`, `home_folders`, `recent_parts` | `chips` (quais abas há, a ordem e as ligadas), `home`, `home_picks`, `queue`, `folders` |
| Cartões do topo, estilo Novo | `home_fresh`, `home_finish`, `home_next`, `home_year`, `home_quote`, `home_series`, `home_month`, `home_streak`, `home_actions` (os botões das ações), `home_recent` (os dois livros anteriores, no cartão do Livro atual); onde cada um fica em cada Formato: `home_slots`; peças comuns em `home_card`, `home_kit`, `charts`, `smooth`, `canvas` | `current_book`, `home` (`others`, quais são esses dois), `book_end`, `reading_time`, `daily_highlight`, `home_picks` (a série em andamento), `month_run` (o mês, dia a dia), `custom_actions` |
| Cartões do topo, estilo Clássico | `home_current`, `home_book`, `home_goal`, `home_week`, `home_calendar`, `home_clock`, `home_strip` | `stats`, `literary` |
| Biblioteca | `mybooks`, `mybooks_collections`, `mybooks_files`, `folder_index`, `group_page`, `group_card` | `mybooks`, `library`, `library_views` (a visão de cada aba), `group_order` (a ordem e o filtro das pastas), `tabs`, `genres`, `genre_icons`, `alphabet` |
| As abas, as mesmas no Início e na Biblioteca | `tab_pill` | |
| Quantos filtros estão ligados: a bolinha sobre o ícone de ajustes e o botão preto | `filter_badge`, `library_shelf` e `mybooks` (`filterCount`) | |
| As abas do Início no botão preto da barra de baixo | `tabs_card` (o cartão), `library_shelf` (`buildButton`, `openTabs`), `nav` (`button`) | `prefs` (`homeTabsAway`) |
| A ordem dos livros, a mesma no Início e na Biblioteca | `view_sheet` (a folha), `library_shelf` (`viewFiles`, `byValue`) | `mybooks` (`arrange`), `booklen` (o tamanho de cada livro) |
| Título, autor, série e capa que o KOReader já leu de cada livro | | `bookinfo` |
| O que muda no que já está salvo, ao passar de uma versão a outra | | `migrate`, chamado por `main.lua` |
| As linhas das listas, as mesmas no Início, na Biblioteca e na busca | `usual_row` (formato Normal), `book_row` (densa e espaçosa), `book_state` (como o progresso aparece numa lista), `volume_title` (o título cortado antes do número) | `reading_time` |
| Buscar, criar uma coleção e pôr livros numa coleção ou pasta | `collection_editor` | `mybooks` |
| O que a estante e a Biblioteca dizem quando não têm nada, e a página de quem ainda não tem livros | `empty_page` | `library` (`homeDir`, a pasta dos livros) |
| Menu de segurar: o cartão de livro, pasta e seleção, e os menus de poucas opções | `book_menu` | |
| Cartões de escolher uma letra (o ABC da Biblioteca) ou um número (as metas) | `letter_card`, `number_card`; a base dos dois: `small_card` | `alphabet` |
| A Linha do tempo, o modo que só as pastas têm | `grid_timeline` | `timeline` (a data de cada livro e a ordem), `prefs` (`TIMELINE_IN`: em que abas ela existe), `library_views` |
| O que o menu de uma pasta tem, no Início e na Biblioteca | `group_menu`, `pin_mark` | `pins` (as fixadas), `genre_icons` |
| Capas, selos e progresso | `rounded`, `cover_labels` (os selos dentro da capa), `cover_title` (a faixa do título), `cover_badge`, `cover_progress`, `drawn_cover`, `group_card` (o desenho de um grupo de livros, um só para tudo), `group_foot` (o cartão da grade com o nome num rodapé, e os sete estilos dele), `case_card` e `case_art` (a Cinta de papel), `folder_card` (o Cartão), `mosaic_cover` | `covers`, `cover_disk`, `cover_color`, `series_case` |
| Janela do livro: abrir, fechar, toques, o que redesenha | `book_details`; peças comuns em `book_kit` | `book_facts` (tudo o que se sabe do livro) |
| Detalhes, sinopse inteira | `book_page` | `review`, `stats` |
| Editar, Mais opções, zerar o progresso | `book_edit`, `book_fields` (os dados e como se gravam), `file_actions` | `book_tools`, `metadata`, `epub_writer`, `stable_pages`, `file_dialog_buttons` |
| Escrever um campo ou a avaliação | `book_editor`, `editor_text` | |
| Dados e capa da internet | `book_online`, `book_cover` | `online_meta`, `cover_online` |
| Anotações do livro | `book_notes` | `annotations` |
| Estatísticas | `general_stats` (a tela, as abas, os toques), `stats_cards` (o que cada aba mostra), `year_review`, `charts` | `stats`, `finished`, `prefs` (`stats_week`, `stats_month`, `stats_year`) |
| Configurações | `settings`, `pick_row` (as escolhas feitas na própria linha), `editors`, `grid_picker`, `home_thumb`, `koreader_pages`, `about` | `prefs` |
| A barra de status: o que ela mostra, a hora e a data | `widgets` (`statusIcons`, `clockWidget`), `bar_items` (os que vêm desligados), `quick_popup` (o botão único), `clock_popup` | `clock` (os formatos), `device_info` (memória e espaço), `prefs` (`BAR_ITEMS`, `BAR_EXTRAS`, `barShows`) |
| Barras, avisos e folhas | `widgets`, `nav`, `metrics`, `popup`, `toast`, `confirm_sheet`, `adjust_sheet`, `view_sheet`, `more_menu`, `refresh` | `fonts` |
| Central de ações (o painel que desce do alto) | `menu_tab` (a aba e os toques), `controls` (o que liga, a luz e em que cartão cada coisa fica), `center_page` (o desenho), `actions`, `action_flow` | `center_items`, `custom_actions`, `koreader_menu`, `plugins` |
| Desenhar um ícone (`OptionSheet.iconWidget`) | `option_sheet` | |
| Escolher um ícone | `icon_picker`, `action_icon` | `icon_themes` (os ícones por assunto), `icon_words` (as palavras da busca) |
| Escolher numa lista (coleção, pasta, ação, imagem) | `list_picker` | |
| O campo de busca das duas janelas acima | `search_field` | |
| O teclado e os acentos ao segurar uma letra | `keyboard`, `key_accents` | |
| Abrir e fechar livros | `reader`, `park`, `session`, `transition`, `end_of_book` | `stable_pages`, `memory` |
| Tela de descanso | `sleep_screen`, `koreader_hooks` | |
| Atualização pelo GitHub e o canal (Estável ou Beta) | `update`, `settings` (a página `system`) | `updater`, `prefs` (`update_channel`) |

Os dois maiores arquivos (`library_shelf` e `mybooks`) têm 3 mil
linhas: procure neles pela função, sem ler de ponta a ponta.

### O que fica salvo no aparelho

- As configurações ficam em `settings.reader.lua`, do KOReader, na chave `lumina_settings`. Quem lê e
  grava é `lumina/data/prefs.lua`, que também tem todos os valores de fábrica (`DEFAULTS`).
- Os arquivos `settings/lumina_*.lua` e `cache/lumina_*` são cópias para abrir mais rápido e se refazem
  sozinhos.
  A exceção é `lumina_finished_books.lua`, a lista dos livros terminados: não apague.
- Quando muda o que uma dessas cópias guarda, some 1 à versão dela (`CACHE_VERSION`, `DISK_VERSION`).
- Depois de só ler os dados de um livro, nunca chame `DocSettings:close()`: ele grava o arquivo, e um livro nunca aberto passa a aparecer
  como "lendo". Para gravar de verdade, `flush()`.
- O tempo de leitura vem do `statistics.sqlite3`, do KOReader. O Lumina só o lê.
- Contar os livros lidos (`LuminaStats.finished`) percorre a biblioteca inteira: nunca no que o Início pede a cada visita.

## Como o código é escrito

- Comentários e textos do código em inglês simples; mensagens de commit em português, uma frase que
  diz o que mudou para quem usa.
- Lua do LuaJIT (5.1). Nada de variável global: `local` sempre, e `_i` para o que não se usa.
- `lumina/data/` não cria nada na tela. Onde dá, os módulos do KOReader são pedidos dentro da função,
  para o arquivo rodar nos testes.
- Nomes (gênero, autor, série, busca) se comparam com `Names.lower`, de `lumina/data/names.lua`. O `lower()` do Lua não
  conhece acentos: com ele, "FICÇÃO" e "Ficção" eram dois gêneros. Quem faz a chave e quem a compara mudam juntos. Para pôr em ordem, `Alphabet.key`, e `Alphabet.fileKey` para um arquivo: a extensão
  não conta. `tests/names_test.lua` recusa uma ordenação com `lower()`.
- Se um livro está lido, quem diz é `Review.isRead` (nas listas, `item.read`), nunca uma conta com 100% feita na tela. O KOReader grava
  "lendo" sozinho em todo livro que abre: no fim do livro, só vale "lendo" se foi a pessoa que marcou (`lumina_reading`, no `summary`).
- Medidas em `Screen:scaleBySize(n)` (os arquivos têm um atalho `U(n)`), nunca em pixels. A função
  arredonda para cima, então somar muitas medidas pequenas passa do total.
- `pcall` em volta do que vem de fora: rede, arquivo de livro, partes internas do KOReader.
- Quem cria um `TextWidget` ou `TextBoxWidget` só para medir chama `free()` depois.
- `bb:viewport` não serve para recortar: um retângulo arredondado que passa da borda dele risca a tela de um lado ao outro.
- Antes de tirar uma função, procure o nome dela sozinho, sem o do módulo: ela pode ser chamada por `package.loaded["…"]` ou por um nome montado
  na hora (`LuminaWidgets[a and "x" or "y"]`). `tests/modules_test.lua` recusa uma chamada a algo que não existe em outro arquivo.
- Uma lista de tamanhos de letra precisa ter sempre ao menos um: um `for` que vai de um número menor
  para 9, descendo, não roda nenhuma vez. Foi um defeito da 1.1.0.

### Tinta eletrônica

- Só atualize a área que mudou. O que custa é o tamanho do pedaço que muda. Nas Estatísticas, cada parte da página tem uma
  chave (`zones`, em `stats_cards`), e um toque só pede ao painel as partes cuja chave mudou: o que muda com um toque tem de
  entrar na chave.
- `"fast"` é preto e branco, rápido e sem piscar: menus pequenos. `"ui"` é o normal. `"flashui"` pisca
  de propósito e limpa a tela, ao trocar de tela.
- Em Kindle, um segundo `"ui"` sobre um menu pequeno faz ele piscar. Por isso `Refresh.settle` aceita
  o modo, e o menu dos três pontos e o de segurar usam `"fast"` nas duas vezes. Por isso eles não têm cinza nem capa.
- Nada escurece a tela para abrir um menu: é uma atualização da tela inteira. A folha que fazia isso saiu na 1.1.9.
- Um widget com um campo ou método chamado `closed` não recebe a segunda atualização: para o `Refresh.settle` ele já fechou.
- São 16 tons de cinza. Preto é para o que importa: hoje, a meta alcançada, o botão principal.

### Ícones

O padrão é o do Lucide: 24×24, traço 2, pontas redondas, em preto. `tests/icons_test.lua` recusa o que
fugir dele, e também um nome que o código pede e que não está em `icons/`.

1. Ache o desenho em <https://lucide.dev/icons> e rode `tools/icon.sh nome`. Para guardar com outro nome,
   `tools/icon.sh sun=brightness`.
2. Ponha o nome num assunto de `lumina/data/icon_themes.lua`, que é a ordem do seletor de ícones.
3. Dê a ele uma linha em `lumina/data/icon_words.lua`, com o que ele mostra em português e espanhol, sem acento: é
   assim que a busca do seletor o encontra. `tests/icon_words_test.lua` recusa um ícone sem palavras.
4. Para mudar o nome de um ícone ou tirá-lo, acrescente o antigo a `RENAMED`, em
   `lumina/ui/action_icon.lua`: alguém pode ter escolhido esse ícone para uma ação.

O ícone de um gênero sai do nome dele: `lumina/data/genre_icons.lua` tem uma ou mais linhas por ícone, com as palavras que
o indicam em português, inglês e espanhol, sem acento. Vale a primeira linha que servir, então o mais específico
("ficcao cientifica") fica acima do mais geral ("ciencia"). Um gênero que não está lá ganha uma etiqueta. Ao mexer,
acrescente o caso a `tests/genre_icons_test.lua`. Quem usa pode trocar o ícone de um gênero (segurar a pasta dele): a
escolha fica em `genre_icons`, dentro de `lumina_settings`, pelo nome do gênero, e vale mais que a regra.

Numa regra de gênero, uma palavra sozinha ("morte", "acao", "japao") fica abaixo das de duas ("pena de morte", "acao e aventura"), senão
ganha delas. O que não existe no Lucide vem do Lucide Lab, dos mesmos autores e com o mesmo traço
(`LUCIDE=https://unpkg.com/@lucide/lab@0.25.0/icons tools/icon.sh bat`). O que não existe em nenhum dos dois é desenhado para o Lumina, no mesmo
padrão, e entra na lista do `NOTICE.md`.

Só `lumina` e `koreader` fogem do padrão, porque são marcas. O preenchido (`-filled`) é o mesmo desenho com o
interior em preto, e mostra o que está escolhido. Numa mesma tela, cada linha tem um ícone diferente sempre
que der.

### Rede

- Use `NetworkMgr:runWhenConnected`. O `runWhenOnline` descarta a função, sem avisar, quando há Wi-Fi
  mas não há internet.
- O HTTPS do KOReader do Kindle **não confere o certificado** sozinho. O atualizador confere, porque o
  que baixa vira código; veja `connector` em `lumina/data/updater.lua`.
- A tela não responde durante um pedido: tempos de espera curtos, e um aviso antes (`Toast.working`).
- O `User-Agent` é `KOReader-Lumina`, sem nada de quem usa.

## Escolhas de desenho a manter

- **Sua semana:** as barras ficam no formato e no padrão que têm. Só o topo do cartão mudou.
- **Calendário:** os números dos dias aparecem sempre, não só os círculos.
- **Fim do livro:** o mini gráfico fica, de uma borda à outra do cartão.
- O estilo Clássico continua existindo ao lado do Novo.
- **Cartão novo no topo:** desligado de fábrica e no fim da lista (`HOME_TOP_ORDER`). `tests/home_top_test.lua` recusa um sem nome, ícone
  próprio, ou sem `build`, `line` e `signature`. O que sai da biblioteca inteira (o cartão da série) é lido uma vez só por visita
  (`seriesPick`, em `home.lua`). Sem dado, o cartão diz isso ou sai da tela: nunca um número inventado. Este mês só compara quando há
  leitura nos dois meses; Sequência não conta livros lidos, porque isso percorre a biblioteca.
- **Série e próximo livro:** um bloco só, com dois interruptores logo abaixo dele, em que ligar um desliga o outro (`setSeriesCard`).
  "Outros livros da série" mostra as capas, e cada uma abre o seu livro; "Próximo volume" mostra só o que vem depois do que está sendo
  lido, sem outras capas. No último volume não há próximo: ficam as capas. Sem série em andamento, o bloco sai do topo. Até a 1.1.15
  eram dois cartões, e o topo mostrava a fila "Para ler": não separar de novo. Quem os tinha é convertido por `Migrate.top`.
- **Três últimos livros (1.1.33):** uma opção do Livro atual ("Mostrar os três últimos", desligada de fábrica), nunca um cartão à parte, que repetiria o
  mesmo livro. "Como mostrar" tem duas formas, a pedido do dono: **Arrastar** (de fábrica), em que o gesto sobre o cartão troca de livro, depois do último
  volta ao primeiro, e três marcas na capa dizem em qual está; e **Três à vista**, com os outros dois em capas pequenas com a barra, em que um toque abre e
  segurar mostra o menu. Com Arrastar, o gesto sobre esse cartão não troca de cartão: isso fica nos pontos. Só a área do cartão é redesenhada (`turnBook`), e
  o Início começa sempre no último livro aberto. Nas duas, os terminados ficam de fora, e também o próximo volume, que o cartão já oferece. Com Três à vista
  e a capa ao lado do texto só cabe o botão Ler agora (`LuminaPrefs.currentButtons`). Em uma linha, nada muda. Sem outro livro, o cartão é o de sempre.
- **Cartão das ações (1.1.26 e 1.1.34):** inteiro, com até 10 botões, ou na metade do topo, com até 6, tem ícone e nome. Nos lugares pequenos dos Formatos de
  três e quatro cartões, só o ícone, em placas: até 4 lado a lado no baixo (1.1.39; eram 3), e até 6 no estreito, em duas colunas (até 3, um embaixo do outro), a pedido do
  dono. Até a 1.1.33 ele tinha ali uma página só dele: não voltar com isso. Nenhum lugar fica vazio, e, sem o nome, o menu de segurar o diz no alto (`bare`).
  Em uma linha, não aparece. O "+" só ocupa um lugar que ficaria vazio e, nos pequenos, só existe quando não há ação nenhuma. Um botão em preto é o que está
  ligado. Quais ações e a ordem são dele (`"top"`, em `custom_actions`), à parte da Central. Botões redondos foram comparados na prévia e não escolhidos.
- **Central de ações (1.1.36):** um cartão só de contorno para cada assunto, com título, sempre nesta ordem: Ligar e desligar, Luz, Ações, Aparelho. O dono
  escolheu "Blocos com títulos" entre sete desenhos. Tudo tem nome: nenhum botão só com ícone, e nenhum que ligue algo igual a um que só executa. Uma
  ação trazida para o alto (`CenterItems.isTile`) vira um interruptor, se liga e desliga algo, ou fica antes das outras ações. Com mais de três interruptores, ou
  sem um dos dois primeiros cartões, cada um deles ocupa a linha inteira. As ações que não cabem na altura da tela vão para outras páginas. A hora e a bateria
  ficam no alto, sem o rodapé do KOReader, e com o menu oculto a barra das abas não é desenhada. Mexer na luz redesenha só a barra dela.
- **Formatos do topo:** um por vez, dois lado a lado, um grande e dois pequenos, três em fila, quatro pequenos e em uma linha. Tirando a linha,
  todos têm a altura de sempre: mudar de formato não tira nenhuma fila da estante. O primeiro cartão da lista é o grande, e uma página
  que sobra com menos cartões se redivide (`HomeSlots.of`). Os três com mais de dois cartões são só do estilo Novo: no Clássico valem dois
  lado a lado, e a escolha volta com o Novo (`LuminaPrefs.topLayout`). Cada cartão tem um desenho próprio para o lugar pequeno e outro para o
  estreito (`o.size`, "small" ou "tall"), com menos coisas e não com letra menor. O calendário pequeno mostra só duas semanas.
- **Estatísticas:** toda aba segue a mesma ordem (resumo, desenho, livros), com os mesmos quatro números no resumo e sem caixa
  dentro de caixa. Em Mais lidos, um livro sozinho aparece grande. O Total não tem gráfico de horas nem de dias da semana: tem os recordes.
- **Gráficos das Estatísticas (1.1.35):** Semana, Mês e Ano têm cada um a sua escolha, em Configurações › Sua leitura. De fábrica, os de sempre: barras, dias
  unidos e barras. Os outros, escolhidos pelo dono na prévia: Linha (semana e ano), Com os minutos e Círculos que crescem (mês), Todos os dias (ano). Só o
  desenho muda: o resumo, os livros e o que um toque faz são os mesmos. Os desenhos ficam em `charts`, e cada dia ou mês tem a sua parte (`zone`). O que não
  cabe sai inteiro: os minutos do mês e as horas do ano, de todos ou de nenhum. Recusados na mesma prévia: letra compacta ou grande e código já
  preparado para abrir mais rápido, que ganhava só uns 5%.
- **Pastas** (autor, série, coleção, gênero, pasta de arquivos): tocar abre, segurar mostra o menu, igual no Início e na
  Biblioteca. Cada aba da Biblioteca guarda a sua visão; mudar uma não muda as outras. O que se diz de uma pasta ("1 de 3
  lidos", "3 livros", "Vazia") sai só de `GroupProgress.words` e `things`, em `lumina/ui/group_progress.lua`: nunca escrito à parte.
  Na grade, nada se escreve embaixo da figura de uma pasta: o nome, a contagem e a barra ficam dentro dela (veja "Rodapé dos grupos").
  Na barra, cada livro é uma parte. Numa parte estreita, um livro em leitura é cinza-escuro: o pedaço preto dentro dela virava um ponto solto.
- **Livro sem capa:** a capa desenhada (`LuminaWidgets.titlePicture`), também no cartão de uma pasta, com uma capa ou em mosaico, nunca um
  quadrado cinza vazio. Só uma pasta sem nenhum livro mostra um ícone.
- **Interruptor:** um desenho só, `LuminaWidgets.switch`, em Configurações e nas folhas. `tests/switch_test.lua` recusa outro.
- **Nome da ordem:** a tela diz a ordem de verdade ("Adicionados por último"), nunca "Padrão". "Padrão" fica só para a ordem que é da própria
  lista: a de uma série, de uma pasta de arquivos e da fila "Para ler". Quem não tem ordem própria passa `usual` ao `ViewSheet`.
- **Janela Buscar:** o topo de toda janela (título à esquerda, X à direita). Com o teclado aberto, as linhas mostram só o que já se sabe: uma
  letra nunca espera um livro ser medido (`Editor:tell`).
- **Biblioteca sem livros:** a página diz em que pasta o Lumina procura e como escolher outra. O Lumina não escolhe a pasta sozinho: no Kindle seria
  a memória inteira.
- **Listas:** a linha de um livro e a de uma pasta são as mesmas no Início e na Biblioteca: linha cinza embaixo, capa na borda,
  nome em negrito com serifa, e nada de botão “…” (segurar abre o menu). O que muda numa muda na outra, então o desenho fica
  em `usual_row` e `book_row`, nunca na tela. Um título comprido é cortado antes do número do volume (`VolumeTitle`).
- **Ordenar e filtrar pastas** (autores, séries, coleções, gêneros): as mesmas ordens e situações no Início e na Biblioteca, por
  `GroupOrder.arrange`. A situação é a da pasta (por ler, em andamento, tudo lido); a dos livros só aparece dentro de uma, e cada
  uma fica guardada à parte. As fixadas vêm sempre primeiro, e "Autor desconhecido" e "Sem coleção", por último.
- **Abas:** um desenho só, `TabPill`, no Início e na Biblioteca. A aberta é uma pílula preta, sem aros e com a letra do tamanho das outras (até a 1.1.21 tinha dois aros e letra maior); as outras, cinza-escuro, sem traço
  embaixo. No Início, só aparecem em linha com "Onde ficam as abas" em "Em linha": veja o próximo item. A letra diminui antes de as abas se dividirem em páginas, e trocar de aba não muda o tamanho das outras.
- **Abas do Início no botão preto (1.1.23):** de fábrica não há linha de abas acima dos livros: o botão preto diz a aba aberta e, tocado, abre um
  cartão com todas, mais "Ordenar e filtrar" e "Mais opções". Quem quer a linha escolhe "Em linha" em "Onde ficam as abas", em Configurações › Início, e a tela
  fica como a da 1.1.22, só com a sombra nova. Sem o botão preto (outro desenho da barra, ou sem barra), a linha fica. A Biblioteca tem sempre a linha.
  Dentro de uma pasta, coleção ou série, o botão diz o nome dela, e um botão redondo ao lado volta; ao selecionar, ele é o X. A altura que sobrou foi para as capas, nunca para os cartões do topo.
- **Sem aba Ações no Início (1.1.30):** saiu, a pedido do dono: as ações ficam no cartão do topo e na Central. Não propor de novo. O "+" do cartão se
  desliga na página dos botões dele. Quem só tinha essa aba ligada fica com a primeira da lista (`Chips.list`).
- **As ordens dos livros (1.1.30)** são as mesmas no Início e na Biblioteca. Autor, nota e tamanho saem de um lugar só, `LuminaMyBooksData.arrange`, e o que a
  lista escreve nelas (as estrelas, as páginas), de `UsualRow.sortNote`. Virar a página não ordena de novo (`byValue`), e ao abrir o Início mede livros novos
  por no máximo 1 segundo.
- **Filtros ligados (1.1.25):** uma bolinha preta com o número deles, sobre o ícone de ajustes, no botão preto e em "Ordenar e filtrar": o que
  não se vê não pode valer. O nome do filtro não aparece mais na tela, nem um X para tirá-lo (a pedido do dono): isso é em ícone › Filtrar › Limpar.
- **Onde a grade começa (1.1.25):** as capas ficam logo abaixo da linha do filtro ou das abas, também com "Capas por página" escolhido, e o
  que sobra fica embaixo. Não centralizar de novo. As abas de livros e as de grupos têm as mesmas colunas e linhas.
- **Recentes com uma parte só** ("Lendo", por exemplo): sem o título dela, e as capas usam essa altura. Com duas ou três, cada uma tem o seu.
- **Capas por página:** os números e as opções dizem a grade que sai na tela, medida como a própria tela a mede (`measureGrid`), e nunca o que foi
  gravado. As setas pulam o que deixaria vão (`GridPicker.steps`), um aviso diz o mínimo, e duas opções com a mesma tela viram uma.
- **Quantas capas por fileira, no automático e sem a linha das abas:** as que cabem com o maior tamanho que a altura deixa (`automaticGrid`): 3 em
  pé. Quem escolheu "Capas por página" fica com a sua escolha. Só ao lado do índice de pastas, onde a página é estreita, pode entrar mais uma no lugar de um vão largo (`LuminaMetrics.closeRow`).
  Na Biblioteca deitada são 6 × 2: entra mais uma capa se todas ficam com quase o mesmo tamanho (`LuminaMetrics.nearlyFit`, a mesma conta do Início).
- **Capas, prateleiras e barra de baixo (1.1.21):** de fábrica, a capa tem sombra e, dentro dela, o progresso ou uma marca redonda (lido, em
  pausa, próximo). A prateleira, só no Início, passa um pouco das capas dos dois lados. A barra de baixo mostra a tela aberta num botão
  preto com o nome. Os outros desenhos da barra continuam em Configurações. **Nenhum progresso fica fora da capa** (1.1.23, a pedido do dono): na capa
  ou desligado. As fileiras são contadas com um pouco mais de altura do que ocupam (`SPARE_DP`), e ela vai para as capas. Quem tinha gravado o que
  vinha de fábrica passa para o novo uma vez só (`Migrate.look`). A última linha de uma lista do Início não tem traço quando a barra de baixo tem o seu.
- **Sombra das capas (1.1.23):** dois cinzas lisos, com bordas nítidas e nada borrado: uma faixa escura junto da capa e uma clara por fora, em
  `Rounded.shade`, a mesma em todas as telas. Embaixo ela é mais curta do que à direita (`DROP`), para não encher a prateleira até a frente
  escura: `tests/cover_shade_test.lua` mede isso. O contorno fino é quase preto de dia, para separar a capa da sombra, e
  cinza à noite. Ideia vista no Bookshelf, de outro autor (AGPL-3.0): desenho e código são próprios, e nada de lá foi copiado.
- **O que as capas mostram (1.1.22 e 1.1.39):** quatro selos em "Mostrar na capa", em Configurações › Livros e capas, ligados de fábrica, os mesmos no Início e
  na Biblioteca (`LuminaPrefs.COVER_LABELS`): porcentagem (canto de cima, à direita), páginas (canto de baixo, à esquerda, com o mesmo desenho), volume (canto
  de cima, à esquerda) e fita de favorito (ao lado do volume). Na grade e, com "Na capa" em Listas, também nas listas, sem o volume, que a linha já diz. Páginas,
  só do que está sendo lido: as de um livro nunca aberto são uma estimativa que demora. Em pausa, a porcentagem e a marca. Com o progresso desligado, só o
  volume e a fita funcionam, e os outros dois ficam cinza. Onde não cabe tudo, "Vol. 2" vira "2", e as páginas são as primeiras a sair. Numa capa sem contorno,
  o selo do volume tem o seu, ou pareceria um buraco na capa. **Não propor de novo:** barra de progresso na capa de um livro e selo redondo com a porcentagem
  (saíram na 1.1.39, a pedido do dono; `Migrate.covers` converte quem os tinha). As marcas redondas de lido, em pausa e próximo ficam.
- **Título na capa (1.1.39):** uma faixa no pé da capa, desligada de fábrica, só onde os livros aparecem um por um: Recentes, Biblioteca, Favoritos, Para ler e uma
  coleção, no Início, e Livros, na Biblioteca. Nunca nas abas de grupos nem dentro de um grupo, nem numa capa desenhada, que já é o título. Fica **dentro** da
  capa: nenhuma capa encolhe e nenhum vão muda. Sempre fundo preto e letras brancas, de dia e à noite, a pedido do dono, e sem seguir o rodapé dos grupos
  (estilo, fundo): são escolhas separadas. Numa página, todas as faixas têm a mesma altura. A letra diminui antes de o título ser cortado, e o corte não
  parte palavra, não deixa um "de" solto antes das reticências e guarda o número do volume.
- **Nada embaixo das capas (1.1.29):** a opção "Nome embaixo das capas" saiu, a pedido do dono, com o rodapé dos grupos no lugar dela. Um livro é só a
  capa; sem capa, a desenhada, com o título. Não propor de novo.
- **Desenho do grupo (1.1.29):** uma escolha só (`group_picture`) para séries, autores, gêneros, coleções e pastas, no Início, na Biblioteca e nas
  listas: Cinta de papel, Cartão, Mosaico (de fábrica), Quatro capas e Só a primeira capa. Não separar de novo por tela nem por tipo. Um grupo com um
  livro só mostra a capa dele. Quem tinha as escolhas antigas é convertido uma vez, por `Migrate.groups`. **Não propor de novo:** Caixa, Moldura e
  Lombadas (saíram a pedido do dono; quem as tinha vê o Mosaico), nem pilha, leque e automático.
- **Desenho e rodapé não se misturam (1.1.29, a pedido do dono):** o desenho diz só que capas aparecem e o que fica atrás delas (as
  folhas do Cartão, as bordas dos outros livros na Cinta). O nome, a contagem e a barra na grade são sempre os do rodapé escolhido, também
  numa série no meio dos livros (`GroupCard.series`): nenhum desenho traz um rodapé seu. `tests/group_card_test.lua` confere. A faixa de papel com o nome só
  existe na Cinta dos cartões grandes do Início e, sem o nome, das listas. "Progresso
  do grupo", em Ajustes finos, desligado, tira as barras do rodapé.
- **Rodapé dos grupos (1.1.28):** na grade, um grupo é um cartão do tamanho de uma capa: as capas em cima e, embaixo, um rodapé com o nome, a contagem e a
  barra, com um livro por parte. São sete estilos numa escolha só (`group_foot`), a mesma no Início e na Biblioteca, para todos os tipos e todos os desenhos:
  Simples (de fábrica), Barra na divisa, Selo, Centralizado, Filete, Moldura e Grafite. O Selo não tem barra (1.1.29, a pedido do dono): só o selo e o nome. Todo
  texto cabe em qualquer tamanho de cartão: num muito pequeno, o estilo passa ao arranjo do Simples (`fitting`), e o ícone do gênero sai também quando, por causa dele, uma
  palavra seria partida em duas. As capas ali são cortadas só embaixo, para não partir o título. Não entra nas listas, nos cartões grandes do Início nem na
  Linha do tempo. **Não propor de novo:** etiqueta preta solta sobre a capa e "Duas peças" (recusadas pelo dono), nem aba de pasta de papelão, que é do Bookshelf.
- **Altura e fundo do rodapé (1.1.31, aprovados pelo dono):** o rodapé tem só a altura do que diz, e o resto é das capas. A letra diminui para o nome ficar numa
  linha; se nem assim cabe, só aquele cartão ganha a segunda linha, e o rodapé dele fica um pouco mais alto que o dos vizinhos. Numa capa muito pequena, sai a
  contagem antes de o nome ser cortado. Não há opção de altura. "Fundo do rodapé" (`group_paper`, na página do Rodapé) é preto, de fábrica, ou branco, e vale o que se vê: o preto é
  preto de dia e à noite. O Grafite tem o cinza dele, também igual de dia e à noite, e com ele a opção fica cinza. As cores de `group_foot.lua` são as vistas na tela: à noite,
  o rodapé inteiro é invertido antes.
- **Filete (1.1.32, a pedido do dono):** o nome, a contagem e a barra ficam à esquerda, como no Simples, e a única linha é a fina, em volta do texto: nenhuma entre
  a capa e o rodapé, em nenhum tamanho. Só o Centralizado é centralizado.
- **Cinta de papel:** num lugar baixo, como o de uma lista, saem primeiro a barra e depois o nome. Na grade, os livros de trás tomam no máximo um décimo da
  largura: o resto é do nome. Cada desenho custa até 4 ms no computador: um novo não pode custar muito mais, porque uma página pode ter vários.
- **Capa na proporção original:** recusada duas vezes (24 e 29/12/2026). "Capas na grade" tem só "Todas iguais" e "Mesma altura": não propor de novo.
- **Configurações, a linha é a escolha (1.1.39):** uma escolha de poucas palavras se faz na própria linha (`PICKS`, em `settings`, desenhada por `pick_row`), sem
  abrir página, e só a linha tocada é redesenhada (`also` diz quando muda mais). Página própria só para o que precisa de desenho para se entender (`LOOKS`). Livros e
  capas tem três partes, Capas, grupos e Listas; o que se mexe uma vez só fica em Ajustes finos. Uma opção que não pode ser usada diz por quê na linha (`why`). Uma
  opção nova entra numa dessas partes. As páginas Modo grade, Modo lista e Capas e grupos saíram: não voltar com elas. "Livros por página" das listas saiu antes,
  a pedido do dono: cabem as que cabem.
- **Cada opção num lugar só:** o que cada tela escolhe para si fica na página dela (em Início e em Biblioteca: as abas, as Capas por página; no Início,
  também as Prateleiras, uma página com um interruptor por aba ligada); o que vale nas duas, em Livros e capas. Uma aba do Início só tem página
  própria se houver o que escolher nela. `tests/home_look_test.lua` recusa uma página aberta de dois lugares. A tela principal tem
  8 linhas, cada uma com o que há dentro dela, e cabe em uma página.
- **Abas da Biblioteca, em grade, todas iguais (1.1.26):** os cartões grandes, de duas colunas, que apareciam com até oito grupos, saíram da Biblioteca: era por isso
  que Séries parecia outra tela. Continuam só no Início. Não voltar com eles.
- **Zerar o progresso (1.1.26):** na situação do livro e em Editar › Mais opções. O livro volta a "Não lido" e sai de Recentes; as anotações e a nota ficam, a não ser
  que a pessoa desmarque; o tempo lido continua nas estatísticas.
- **Barra de status (1.1.24):** hora, brilho, Wi-Fi, bateria e busca têm cada um o seu interruptor. Com menos de dois para listar, "Um botão só"
  mostra o próprio ícone. O interruptor de 24 horas do relógio muda o do KOReader e volta o formato para "Como no KOReader".
  Lido hoje, livros na biblioteca (só o número: o toque não faz nada), memória livre, espaço livre, uma ação e modo noturno (1.1.26) vêm desligados. Quando não cabe tudo, são eles que saem primeiro. A memória é perguntada ao sistema no
  máximo de tempos em tempos, nunca a cada desenho.
- **A grade tem um desenho só, o Normal,** igual em todas as abas do Início e da Biblioteca. A única exceção é a **Linha do tempo**, só das
  pastas: `my_books_files`, a aba das pastas na Biblioteca, e `folders`, a aba Início da janela da casinha, com uma pasta aberta. Só nelas a
  folha de ajustes mostra a escolha, e a Linha do tempo não vai para outras abas com "Usar em todas as abas". Quem decide é `LuminaPrefs.timeline`:
  em outra aba, ou com qualquer outro valor gravado, é o Normal. O que ficou de versões antigas, `Migrate.grid` apaga ao abrir, sem avisar.
  **Não propor de novo:** Mural, Fichas e Destaque (existiram na 1.1.12 e saíram a pedido do dono do projeto, porque eram modos demais e deixavam
  as abas diferentes entre si), Vitrine (capas em carrossel ou sobrepostas), nem um modo que só mude o tamanho das capas. Trilha, Quadro e
  Mapa, só a pedido.
- **Datas da Linha do tempo:** só `Timeline`, em `lumina/data/timeline.lua`, decide. Livro lido: o dia em que foi marcado, depois o
  Histórico do KOReader, a última mudança dos dados dele e, por fim, a data do arquivo. Começado ou em pausa: o Histórico primeiro. A
  data do arquivo nunca passa por data de leitura: a tela diz que é ela. Quem nunca foi aberto fica depois dos meses, em "Por abrir", e
  o que não tem data nenhuma, em "Sem data"; cada parte diz quantos tem. Uma pasta fica na data do último livro lido dentro dela.
- **Menu de segurar:** um cartão pequeno ao lado do que foi segurado, sem escurecer a tela. Em cima o nome, que abre; depois
  o que ler; os ícones lado a lado, com uma palavra curta cada (Fixar é sempre o primeiro numa pasta); as outras linhas; e o
  que apaga por último, separado.
- **Cartões do ABC e das metas:** ao lado do que foi tocado, em preto e branco. No ABC, só as letras que existem, e em preto as da
  página aberta. Na meta, um toque num valor comum escolhe e fecha; − e + deixam aberto, e vale quando o cartão fecha.
- **Janela do livro:** tela inteira, sem abas e sem escurecer nada atrás. Detalhes é uma página só: topo (capa, estrelas, progresso,
  ler, situação), os quatro botões, a leitura, o que você achou, a sinopse. Editar também: tudo o que se corrige à vista, com
  "Adicionar" no que falta. Cada pedaço da página diz qual é a sua parte (`zone`, com uma chave) e o que o toque faz (`spot`): o que
  muda com um toque tem de entrar na chave, senão não é redesenhado.
- **Teclado:** ç no lugar do ñ quando o KOReader está em português. Segurar uma letra já a escreve e mostra os acentos dela.
  A tecla não escurece ao toque (1.1.26): eram duas atualizações a mais por letra, e na tinta eletrônica cada uma espera a anterior. Só o campo é desenhado a cada letra
  (`Keyboard.drawField`); o que ela muda na página, como os livros achados, espera uma pausa (`Keyboard.PAUSE`).
- **Janela de escolher** com muitos itens tem campo de busca.
- Mudança grande no visual: mostrar antes e depois e esperar a aprovação antes de programar.

## Testes

Na pasta do plugin, com o `luajit` instalado:

```sh
for t in tests/*.lua; do luajit "$t" || echo "FALHOU: $t"; done
```

Cada teste troca o KOReader por peças falsas, pequenas, no próprio arquivo. Um defeito corrigido ganha
um teste que falha sem a correção.

`tests/locales_test.lua` recusa um texto da tela sem tradução e uma tradução que nada mais mostra. Tirou um texto do código, tire-o dos
dois `.po`.

Eles não veem a tela. Para uma mudança visual, abra o plugin no KOReader de computador e confira em
pé, deitado, numa tela pequena, à noite e nos três idiomas. Cinzas e piscadas só dá para julgar no
aparelho.

## Versões e publicação

1. Mude `VERSION` em `_meta.lua`, pela regra do começo, e faça o commit no `beta`. Só depois de aprovado no Kindle ele vai para o
   `main`, de onde sai a versão (veja "O branch `beta`").
2. Escreva as novidades num arquivo `.md`, em até 8 linhas curtas: é o que cabe na folha que aparece
   no aparelho antes de atualizar. Fale do que muda para quem usa.
3. Rode `tools/release.sh novidades.md`. Ele confere que não há nada por guardar nem pasta `.sdr`, roda os testes, envia
   o `main` e cria a versão `vX.Y.Z` com o `lumina.koplugin.zip`. Precisa do `gh` conectado.

4. Registre a versão nas notas do Obsidian (veja "Histórico das versões"). Aqui só entra o que muda uma regra, um cuidado
   ou o lugar das coisas no código.

`tools/release.sh --pack arquivo.zip` só monta o pacote.

### O branch `beta`

O que ainda não foi aprovado no Kindle fica no branch `beta`, e o `main` espera. Enviar ao `beta` também precisa do OK do dono.

1. No branch `beta`, faça o commit. A primeira linha dele é o que o aparelho mostra como novidade.
2. `tools/release.sh --beta` confere, roda os testes e envia só esse branch: nem o `main` nem as versões publicadas mudam. O GitHub
   guarda a resposta por até um minuto: nesse tempo, o aparelho ainda pode ver o commit anterior.
3. Aprovado: `git switch main`, `git merge --ff-only beta` e `tools/release.sh novidades.md`. Assim a versão publicada é o mesmo commit
   que estava no beta, e quem já o tem não baixa nada de novo.

O `README.md` mostra o que o Lumina faz, com imagens. Quando uma tela que está nele muda, refaça a imagem: biblioteca de
exemplo com capas desenhadas para o projeto, nunca a de alguém nem uma capa de editora, em 720 de largura.

### Como o aparelho se atualiza

Em **Configurações › Sistema › Buscar atualizações**:

O **Canal de atualização**, na mesma página, diz o que buscar: **Estável**, de fábrica, é a última versão publicada (nunca o que está no
`main`); **Beta** é o que está no branch `BETA`, de `_meta.lua`. Escolher um canal não baixa nada.

1. Pergunta ao GitHub qual é a última versão do repositório que está em `REPO`, em `_meta.lua`.
2. Se for mais nova, mostra as novidades e pede confirmação.
3. Baixa o pacote para o lado da pasta do plugin e confere tudo: certificado, tamanho, SHA-256, nomes
   dos arquivos, a versão de dentro e se cada `.lua` carrega.
4. Só então troca as pastas e reinicia o KOReader. A anterior fica em `lumina.koplugin.old`. Se algo
   falhar, nada muda.

Um beta não tem SHA-256 no GitHub. No lugar dele vale o commit: o pacote é pedido pelo número do commit e tem de dizer o mesmo por dentro
(`COMMIT`, em `_meta.lua`, que o Git preenche ao montar o pacote; veja `export-subst` em `.gitattributes`). O que oferecer sai só de
`Updater.step`, pela versão **e** pelo commit: é o que impede uma atualização que nunca acaba ao trocar de canal. No Estável, quem tem um
beta mais novo que a versão publicada recebe a proposta de voltar a ela. Se o branch não existe ou o que veio não serve, nada muda, e a
folha que avisa já oferece voltar ao Estável.

Não mude o nome do pacote (`lumina.koplugin.zip`), o da pasta dentro dele nem o formato `vX.Y.Z`: as
versões já instaladas procuram exatamente por eles.

## Histórico das versões

Não fica aqui, para este guia não crescer a cada versão:

- **O que mudou para quem usa:** o texto de cada [versão publicada](https://github.com/wanderrsont1-debug/lumina.koplugin/releases).
- **O registro completo** (o que foi pedido, as escolhas, os testes, o que falta conferir no aparelho): as notas do dono
  do projeto, no Obsidian, fora do repositório.

## Pendências

- As frases do relógio literário são CC BY-NC-SA 2.5: enquanto estiverem no pacote, ele não pode ter
  uso comercial.
