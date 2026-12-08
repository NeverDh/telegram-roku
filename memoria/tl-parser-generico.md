---
name: tl-parser-generico
description: "Parser TL genérico guiado por schema (api.tl layer 237 -> roku/schema/api.json): como regenerar, formato, tipos devolvidos, armadilhas"
metadata:
  node_type: memory
  type: project
  modified: 2026-12-08
---

Respostas como `messages.getDialogs` trazem `Vector<Message>` antes de chats/users e TL não tem tamanho: não dá para
pular nada sem interpretar tudo. Por isso existe `roku/source/lib/tlparse.brs` guiado pelo schema oficial.

- **Schema**: `tools/api.tl` (de `telegramdesktop/tdesktop` → `Telegram/SourceFiles/mtproto/scheme/api.tl`) →
  `python3 -I tools/gen_schema.py tools/api.tl roku/schema/api.json` (1793 construtores, 256 KB, `ParseJson` em ~60 ms).
  Formato: `{ "<ctor hex LE>": ["nome", [[param, tipo, campoFlag, bit]...]], "_layer": N }`.
- **Layer**: `mtLayer()` em `mtproto.brs` **tem que ser igual** ao `_layer` do JSON (hoje 237). Atualizar os dois juntos.
- **Uso**: `obj = tlParse(r)` → AA com `obj["_"]` = nome do construtor; `long` vira hex LE (ids opacos, `tlLongVal` converte);
  `Vector` vira roArray; `gzip_packed` é aberto sozinho; erro → `invalid` e `r.fail` com o motivo e offset.
  Vetor solto: `tlParseType(r, "V:User")`.
- **Flags `true` ausentes vêm `invalid`**: comparar `x.flag = true` dá Type Mismatch; usar `tlTrue(x.flag)`.
- **Validado** no PC contra o Telegram: `help.getConfig` (960 B) e `help.getCountriesList` (17 KB gzip, 236 países) consumidos até
  o último byte. Login (auth.authorization, users.getUsers) e lista de chats já usam o parser.

**Why:** ler à mão cada construtor (como no começo do login) não escala e quebra quando o layer muda.

**How to apply:** chamada nova = montar a query com `tl.brs` (`tlCtor`, `tlInt`…), mandar com `mtInvoke`, ler com `tlParse`.
IDs de construtor e campos: procurar em `tools/api.tl`. Ver [[project-mtproto-tv]] e [[brightscript-armadilhas]].
