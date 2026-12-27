# Lumina

Uma tela inicial tranquila para o [KOReader](https://github.com/koreader/koreader): seus
livros recentes, sua biblioteca, estatísticas de leitura e anotações.

O Lumina é uma versão modificada do [KiKome](https://github.com/lautaroelkin/KiKomeScrubber.koplugin),
que por sua vez se baseia no [Kobold](https://github.com/unitreign/kobold).

## Instalar

1. Baixe o `lumina.koplugin.zip` da [última versão](https://github.com/wanderrsont1-debug/lumina.koplugin/releases/latest),
   abra-o e copie a pasta `lumina.koplugin` para `koreader/plugins`.
2. Reinicie o KOReader.
3. No menu principal, vá em **Iniciar com** e escolha **Lumina**.

Se você já usava o KiKome, suas configurações são copiadas na primeira abertura. As
antigas ficam como estavam.

## Atualizar

Em **Configurações › Sistema › Buscar atualizações**. O Lumina procura a última versão aqui no
GitHub, mostra o que mudou e, se você aceitar, baixa, instala e reinicia o KOReader. Suas
configurações e seus livros não são tocados.

A versão anterior fica guardada em `koreader/plugins/lumina.koplugin.old`. Para voltar a ela,
apague a pasta `lumina.koplugin` e tire o `.old` do nome da outra.

## Publicar uma versão

Com tudo no Git, no ramo `main`, e o `gh` conectado à sua conta:

1. Mude o `VERSION` em `_meta.lua` (por exemplo, `1.2.0`) e faça o commit.
2. Escreva num arquivo o que mudou. Esse texto aparece no aparelho antes de atualizar.
3. Rode `tools/release.sh notas.md`. Ele roda os testes, envia o código e cria a versão com o pacote.

## Testes

Na pasta do plugin:

```sh
for t in tests/*.lua; do luajit "$t"; done
```

## Licença

GPL-3.0 (`LICENSE`), com partes em AGPL-3.0, MIT e ISC. As frases do relógio literário são
CC BY-NC-SA 2.5 e **não permitem uso comercial**. Os créditos estão em `NOTICE.md`.
