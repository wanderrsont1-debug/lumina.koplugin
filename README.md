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

A versão anterior fica guardada em `koreader/plugins/lumina.koplugin.old`, até a atualização
seguinte. Para voltar a ela, mude o nome da pasta `lumina.koplugin` para `lumina.koplugin.novo`,
tire o `.old` do nome da outra e reinicie o KOReader.

Um arquivo seu solto na pasta do plugin passa para a versão nova. Os que estiverem dentro das
pastas do Lumina (`icons`, `lumina`…) ficam só na anterior; ícones seus vão em `koreader/icons`.

## Mexer no código

Leia antes o `CLAUDE.md`: onde fica cada coisa, como o código é escrito e as regras do projeto.

## Publicar uma versão

Com tudo no Git, no ramo `main`, e o `gh` conectado à sua conta:

1. Some 1 ao último número de `VERSION`, em `_meta.lua` (de `1.1.1` para `1.1.2`), e faça o commit.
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
