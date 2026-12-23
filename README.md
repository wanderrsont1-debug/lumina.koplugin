# Lumina

Uma tela inicial tranquila para o [KOReader](https://github.com/koreader/koreader): seus
livros recentes, sua biblioteca, estatísticas de leitura e anotações.

O Lumina é uma versão modificada do [KiKome](https://github.com/lautaroelkin/KiKomeScrubber.koplugin),
que por sua vez se baseia no [Kobold](https://github.com/unitreign/kobold).

## Instalar

1. Copie a pasta `lumina.koplugin` para `koreader/plugins`.
2. Reinicie o KOReader.
3. No menu principal, vá em **Iniciar com** e escolha **Lumina**.

Se você já usava o KiKome, suas configurações são copiadas na primeira abertura. As
antigas ficam como estavam.

## Testes

Na pasta do plugin:

```sh
for t in tests/*.lua; do luajit "$t"; done
```

## Licença

GPL-3.0 (`LICENSE`), com partes em AGPL-3.0, MIT e ISC. As frases do relógio literário são
CC BY-NC-SA 2.5 e **não permitem uso comercial**. Os créditos estão em `NOTICE.md`.
