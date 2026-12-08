---
name: roku-socket-connect
description: "roStreamSocket no Roku real: Connect assíncrono fica preso em eInProgress mesmo conectado; gravável = conectado; o bloqueante conecta em ~200 ms"
metadata:
  node_type: memory
  type: project
  modified: 2026-12-08
---

No stick do autor (08/12/2026), com `SetMessagePort` + `Connect()`: retorna `true`, `Status()=115` (EINPROGRESS) e
**`IsConnected()` nunca vira true**, mesmo com o socket já `IsWritable()`. Sem message port (bloqueante), `Connect()` volta
em ~200 ms com `status=0` e `IsConnected()=true`. O brs-node conecta na hora nos dois modos, então **não reproduz** o problema.

`transport.brs` agora tenta: [A] assíncrono, aceitando `IsWritable()` como conectado e confirmando com o envio do cabeçalho;
[B] bloqueante como fallback; portas 443, 80 e 5222; e IP alternativo do DC2.

**Confirmado no stick em 08/12/2026**: com o critério "gravável = conectado", a estratégia [A] conecta em ~145 ms
(o fallback [B] deixou de ser usado; a espera inútil de 8 s sumiu).

**Socket de escuta (servidor)**: `IsReadable()` pode ficar "true" sem conexão pendente; sempre conferir o retorno de
`Accept()` (invalid / não conectado) antes de agir. Isso derrubava a conexão do player a cada bloco (08/12).

**Why:** a primeira versão desistia quando `Connect()` não confirmava, e o app falhou no stick antes de qualquer criptografia.

**How to apply:** não usar `IsConnected()` para detectar queda no Roku (usar `IsException()`/timeout); todo teste de rede só
vale depois de rodar no aparelho, com o diagnóstico de status impresso na tela. Ver [[teste-brightscript-local]].
