# Lumina

Uma tela inicial para o [KOReader](https://github.com/koreader/koreader), feita para leitores de tinta
eletrônica. Em vez de uma lista de arquivos, você vê o livro que está lendo, a sua biblioteca com as capas
e quanto já leu.

| Início | Biblioteca | Estatísticas |
|:---:|:---:|:---:|
| <img src="docs/telas/inicio.png" width="240" alt="Início: o livro atual, a meta do dia e os livros recentes numa estante"> | <img src="docs/telas/biblioteca.png" width="240" alt="Biblioteca: capas em grade, com o progresso de cada livro"> | <img src="docs/telas/estatisticas-semana.png" width="240" alt="Estatísticas da semana: tempo por dia, páginas e meta"> |

Em português, espanhol e inglês. A internet só é usada para buscar capas, dados de livros e novas versões,
quando você pede.

**[Baixar a última versão](https://github.com/wanderrsont1-debug/lumina.koplugin/releases/latest)** ·
[Como instalar](#instalar) · [O que mudou em cada versão](https://github.com/wanderrsont1-debug/lumina.koplugin/releases)

## O que ele faz

### Início

| Fim do livro e sua semana | Trecho do dia e calendário | Modo noturno |
|:---:|:---:|:---:|
| <img src="docs/telas/inicio-lista.png" width="240" alt="Início com a previsão de término do livro, a semana de leitura e os recentes em lista"> | <img src="docs/telas/inicio-trecho.png" width="240" alt="Início com um trecho destacado, o calendário do mês e os livros por autor"> | <img src="docs/telas/noite.png" width="240" alt="Início no modo noturno"> |

- **Cartões no topo, à sua escolha:** livro atual (e, se quiser, os dois abertos antes dele), meta diária, trecho do dia, sua semana, calendário de
  leitura, relógio, fim do livro, livros do ano, a série que você está lendo ou só o próximo volume dela, este mês, a
  sua sequência com os recordes e botões com as suas ações. Um por vez, de dois a quatro ao mesmo tempo, ou numa linha só.
- **Quando você termina o livro:** a data prevista, calculada pelo seu ritmo.
- **Abas para o que você usa:** pastas, recentes, biblioteca, séries, autores, coleções, favoritos, para ler e
  gêneros. Você liga, desliga e muda a ordem. Elas abrem no botão preto da barra de baixo ou, se preferir, ficam em linha acima dos livros.
- **O que ler depois:** os próximos volumes das séries que está lendo, a sua fila de leitura ou um sorteio.

### Biblioteca

| Autores | Gêneros | Segurar abre o menu |
|:---:|:---:|:---:|
| <img src="docs/telas/biblioteca-autores.png" width="240" alt="Autores em grade: em cada cartão, as capas dos livros, o nome e quantos já foram lidos"> | <img src="docs/telas/biblioteca-generos.png" width="240" alt="Gêneros em lista, cada um com o seu ícone e o progresso"> | <img src="docs/telas/menu-segurar.png" width="240" alt="Menu de uma série: ler o próximo, fixar e coleções"> |

- **Seus livros organizados sozinhos** por autor, série, coleção, gênero e pasta.
- **Quanto falta de cada série, autor ou gênero:** "1 de 3 lidos", com uma barra dividida por livro.
- **Do jeito que preferir ver:** em grade (nas pastas, também numa linha do tempo) ou em lista (normal, compacta, espaçosa ou só os nomes). Cada aba guarda a sua.
- **Na capa, o que você escolher:** o título, a porcentagem, as páginas, o volume e uma fita nos favoritos, cada um com o seu interruptor.
- **Livro aberto sem querer?** Zere o progresso dele nos detalhes do livro, com ou sem as anotações.
- **Segure um livro ou uma pasta** para abrir o menu: detalhes, anotações, coleções, ler o próximo, fixar no começo.
- **Ordene e filtre** por data de leitura ou de chegada, título, autor, nota ou tamanho. As mesmas ordens valem no Início.
- **Selecione vários livros** para mover, copiar, excluir ou pôr numa coleção.

### Estatísticas

| Mês | Total e recordes | Seu ano de leitura |
|:---:|:---:|:---:|
| <img src="docs/telas/estatisticas-mes.png" width="240" alt="Calendário do mês, com os dias em que a meta foi cumprida"> | <img src="docs/telas/estatisticas-total.png" width="240" alt="Toda a leitura: recordes, livros e autores mais lidos"> | <img src="docs/telas/ano-de-leitura.png" width="240" alt="Resumo do ano: livros lidos, horas, melhor mês e as capas"> |

- **Semana, mês, ano, total e metas,** sempre na mesma ordem: o resumo, o desenho e os livros.
- **O gráfico que preferir:** a semana em barras ou em linha; o mês com os dias, os minutos ou círculos que crescem; o ano em barras, em
  linha ou com todos os dias à vista.
- **Metas** de minutos por dia e de livros por ano, com a sequência de dias seguidos lendo.
- **Seus recordes:** o melhor dia, o melhor mês, a maior sequência e o mês com mais livros.
- **Seu ano de leitura** numa página, que você salva como imagem.

Os números vêm das estatísticas que o próprio KOReader guarda. O que você leu antes de instalar o Lumina
também conta.

### Detalhes do livro e tela de descanso

| Detalhes do livro | Descanso: trecho do dia | Descanso: seu mês |
|:---:|:---:|:---:|
| <img src="docs/telas/detalhes.png" width="240" alt="Detalhes de um livro: progresso, tempo lido e tempo restante"> | <img src="docs/telas/descanso-trecho.png" width="240" alt="Tela de descanso com um trecho destacado"> | <img src="docs/telas/descanso-mes.png" width="240" alt="Tela de descanso com o calendário de leitura do mês"> |

- **Tudo sobre o livro numa página só:** progresso, tempo lido, tempo que falta, a sua semana de leitura e a sinopse.
  Num livro que você ainda não abriu, quantos dias ele leva no seu ritmo. As anotações podem ser exportadas em Markdown.
- **Complete e corrija os dados:** uma busca só traz o que falta (editora, ano, gêneros, sinopse…), e você escolhe o que
  usar. A capa também sai da internet (Open Library, Google Books e Apple Books). Em livros EPUB, dá para gravar a
  correção no próprio arquivo.
- **Dê estrelas e escreva o que achou.** Ao terminar um livro, uma página mostra quanto tempo ele levou e o próximo volume da série.
- **Tela de descanso** com a capa do livro, um trecho que você destacou, o seu mês de leitura ou as três, uma de cada vez.

### E mais

| Central de ações | Quatro cartões no topo | Livros e capas |
|:---:|:---:|:---:|
| <img src="docs/telas/central.png" width="240" alt="Central de ações: Wi-Fi, modo noturno, luz e atalhos, em cartões com título"> | <img src="docs/telas/inicio-quatro.png" width="240" alt="Início com quatro cartões no topo e as séries em cartões grandes"> | <img src="docs/telas/configuracoes.png" width="240" alt="Configurações, Livros e capas: as escolhas são feitas na própria linha"> |

- **Central de ações:** desce do alto da tela, com brilho, luz quente, Wi-Fi, modo noturno e atalhos seus para qualquer ação do KOReader.
- **Aparência à escolha:** capas, cantos, sombras, progresso, fontes, barras, listas e o desenho das séries e dos autores, com sete estilos de rodapé.
- **Configurações diretas:** cada opção fica num lugar só, e as escolhas curtas são feitas na própria linha.
- **Feito para tinta eletrônica:** só a parte da tela que mudou é redesenhada.

<sub>As telas são de uma biblioteca de exemplo, com leituras inventadas e capas desenhadas para o projeto.</sub>

## Instalar

Você precisa de um aparelho com o [KOReader](https://github.com/koreader/koreader) instalado. O Lumina é usado
e conferido num Kindle Paperwhite de 12ª geração, com o KOReader v2026.07.2; em outros aparelhos ele ainda não foi testado.

1. Baixe o `lumina.koplugin.zip` da [última versão](https://github.com/wanderrsont1-debug/lumina.koplugin/releases/latest),
   abra-o e copie a pasta `lumina.koplugin` para `koreader/plugins`.
2. Reinicie o KOReader.
3. No menu principal, vá em **Iniciar com** e escolha **Lumina**.

Se você já usava o KiKome, suas configurações são copiadas na primeira abertura. As antigas ficam como estavam.

## Atualizar

Em **Configurações › Sistema › Buscar atualizações**. O Lumina procura a última versão aqui no GitHub, mostra o
que mudou e, se você aceitar, baixa, instala e reinicia o KOReader. Suas configurações e seus livros não são tocados.

Em **Canal de atualização**, na mesma página, dá para escolher o **Beta**: a próxima versão, antes de os testes terminarem. Ela pode ter
defeitos. Para voltar, escolha **Estável** e toque em **Buscar atualizações**.

<details>
<summary>Voltar para a versão anterior</summary>

A versão anterior fica guardada em `koreader/plugins/lumina.koplugin.old`, até a atualização seguinte. Para voltar
a ela, mude o nome da pasta `lumina.koplugin` para `lumina.koplugin.novo`, tire o `.old` do nome da outra e reinicie
o KOReader.

Um arquivo seu solto na pasta do plugin passa para a versão nova. Os que estiverem dentro das pastas do Lumina
(`icons`, `lumina`…) ficam só na anterior; ícones seus vão em `koreader/icons`.

</details>

## Mexer no código

O [`CLAUDE.md`](CLAUDE.md) diz onde fica cada coisa, como o código é escrito, como testar e como publicar uma versão.
Os testes rodam sem o KOReader, na pasta do plugin:

```sh
for t in tests/*.lua; do luajit "$t"; done
```

## Origem e licença

O Lumina é uma versão modificada do [KiKome](https://github.com/lautaroelkin/KiKomeScrubber.koplugin), que se
baseia no [Kobold](https://github.com/unitreign/kobold). Os ícones são do [Lucide](https://lucide.dev). Os créditos
completos estão em [`NOTICE.md`](NOTICE.md).

GPL-3.0 ([`LICENSE`](LICENSE)), com partes em AGPL-3.0, MIT e ISC. As frases do relógio literário são CC BY-NC-SA 2.5
e **não permitem uso comercial**.
