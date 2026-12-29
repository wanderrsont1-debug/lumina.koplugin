# Créditos e licenças

O Lumina é um plugin para o KOReader, distribuído sob a **GNU GPL, versão 3** (`LICENSE`).
Ele é uma versão modificada do KiKome 3.0.0. As modificações começaram em 22 de dezembro
de 2026 e estão no histórico do git, a partir da marca `kikome-3.0.0-original`.

Algumas partes têm licença própria, indicada abaixo, e continuam sob ela.

## De onde vem

| Projeto | Autor | Licença | O que veio dele |
|---|---|---|---|
| [KiKome](https://github.com/lautaroelkin/KiKomeScrubber.koplugin) | lautaroelkin | GPL-3.0 | o plugin em que o Lumina se baseia |
| [Kobold](https://github.com/unitreign/kobold) | unitreign | GPL-3.0 | a base do KiKome |
| [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) | AndyHazz | AGPL-3.0 | copiar e mover livros (`lumina/data/fileops.lua`); a ideia da série em uma caixa, com código e desenho próprios |
| [Literary Clock](https://github.com/readinpixels/literary-clock) | readinpixels | AGPL-3.0 | relógio literário (`lumina/data/literary.lua`, `lumina/ui/quote_layout.lua`, `lumina/data/quotes/fallbacks.lua` e `timewords.lua`) |
| ZenOS | ZenLabs | AGPL-3.0 | a ideia do card na biblioteca do Kindle e o tamanho da capa dele (`kindle/Lumina.sh`) |
| [Rebind](https://github.com/rameezk/rebind.koplugin) | Rameez Khan | MIT | gravar metadados no EPUB (`lumina/data/epub_writer.lua`) |
| [SLAXML](https://github.com/Phrogz/SLAXML) | Gavin Kistner | MIT | leitor de XML (`lumina/vendor/`) |
| [Lucide](https://github.com/lucide-icons/lucide) | Lucide Icons and Contributors | ISC e MIT | os ícones (`icons/`), da versão 1.96.0 |
| [Lucide Lab](https://github.com/lucide-icons/lucide-lab) | Lucide Icons and Contributors | ISC | 44 ícones, da versão 0.25.0: veja "Ícones" |

O texto da AGPL-3.0 está em `LICENSE-AGPL-3.0.txt`. A GPL-3.0 permite, na seção 13,
combinar código sob as duas licenças.

## Frases do relógio literário: sem uso comercial

As frases em `lumina/data/quotes/en/` são **CC BY-NC-SA 2.5**, não GPL. Enquanto elas
estiverem no pacote, ele **não pode ter uso comercial**. A origem completa está em
`lumina/data/quotes/NOTICE.md`.

## Ícones

Os ícones são do Lucide, menos estes:

- `lumina.svg` foi feito para este plugin.
- Também foram desenhados para este plugin, no estilo do Lucide: `angel`, `burst`, `cowboy-hat`, `crystal-ball`, `dagger`, `devil`,
  `dragon`, `handcuffs`, `hero`, `jolly-roger`, `katana`, `knight`, `kraken`, `spell-book`, `torii`, `wizard-hat`, `wolf` e `woman`.
- Do Lucide Lab, dos mesmos autores e com a mesma licença ISC: `astronaut-helmet`, `bat`, `bear-face`, `bee`, `butterfly`, `cactus`,
  `candle-holder-lit`, `cauldron`, `chest`, `cocktail`, `cup-saucer`, `dress`, `elephant-face`, `face-alien`, `flower-lotus`,
  `fox-face-tail`, `frog-face`, `gem-ring`, `hat-top`, `helmet-diving`, `high-heel`, `horse-head`, `house-manor`, `owl`, `peace-sign`,
  `planet`, `police-cap`, `pram`, `pumpkin`, `snowman`, `soccer-pitch`, `spider`, `stairs-arch`, `surfboard`, `sushi`, `tie-bow`, `ufo`,
  `unicorn-head`, `venn`, `waves-shark-fin`, `whale`, `windmill`, `yarn-ball` e `yin-yang`.
- `koreader.svg` é a marca do projeto [KOReader](https://github.com/koreader/koreader).

Alguns têm aqui outro nome (`brightness` é o `sun` do Lucide, `adjust` é o `sliders-horizontal`).
Os preenchidos (`*-filled` e `play`) e os níveis do Wi-Fi (`wifi-medium`, `wifi-weak`,
`wifi-disconnected`) são os mesmos desenhos, com o interior em preto ou parte dos arcos em cinza.

Até a versão 1.1.1, cerca de 20 ícones vindos do KiKome não tinham autor indicado. Eles foram trocados.

## Textos das licenças permissivas

### Rebind (MIT)

    MIT License

    Copyright (c) 2026 Rameez Khan

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.

### SLAXML (MIT)

    Copyright (c) 2013-2018 Gavin Kistner

    Permission is hereby granted, free of charge, to any person obtaining a copy of this
    software and associated documentation files (the "Software"), to deal in the Software
    without restriction, including without limitation the rights to use, copy, modify, merge,
    publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons
    to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or
    substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
    INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR
    PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE
    FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
    OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
    DEALINGS IN THE SOFTWARE.

### Lucide e Lucide Lab (ISC; os ícones derivados do Feather, MIT)

    ISC License

    Copyright (c) 2026 Lucide Icons and Contributors

    Permission to use, copy, modify, and/or distribute this software for any
    purpose with or without fee is hereby granted, provided that the above
    copyright notice and this permission notice appear in all copies.

    THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
    WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
    MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
    ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
    WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
    ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
    OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.

    The following Lucide icons are derived from the Feather project:

    airplay, alert-circle, alert-octagon, alert-triangle, aperture, arrow-down-circle, arrow-
    down-left, arrow-down-right, arrow-down, arrow-left-circle, arrow-left, arrow-right-
    circle, arrow-right, arrow-up-circle, arrow-up-left, arrow-up-right, arrow-up, at-sign,
    calendar, cast, check, chevron-down, chevron-left, chevron-right, chevron-up, chevrons-
    down, chevrons-left, chevrons-right, chevrons-up, circle, clipboard, clock, code, columns,
    command, compass, corner-down-left, corner-down-right, corner-left-down, corner-left-up,
    corner-right-down, corner-right-up, corner-up-left, corner-up-right, crosshair, database,
    divide-circle, divide-square, dollar-sign, download, external-link, feather, frown, hash,
    headphones, help-circle, info, italic, key, layout, life-buoy, link-2, link, loader, lock,
    log-in, log-out, maximize, meh, minimize, minimize-2, minus-circle, minus-square, minus,
    monitor, moon, more-horizontal, more-vertical, move, music, navigation-2, navigation,
    octagon, pause-circle, percent, plus-circle, plus-square, plus, power, radio, rss, search,
    server, share, shopping-bag, sidebar, smartphone, smile, square, table-2, tablet, target,
    terminal, trash-2, trash, triangle, tv, type, upload, x-circle, x-octagon, x-square, x,
    zoom-in, zoom-out

    The MIT License (MIT) (for the icons listed above)

    Copyright (c) 2013-present Cole Bemis

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
