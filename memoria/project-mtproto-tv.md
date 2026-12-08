---
name: project-mtproto-tv
description: "Cliente Telegram 100% nativo em BrightScript no Roku: login QR, chats, conversa e vídeo funcionando no stick (08/12/2026); estado e próximos passos"
metadata:
  node_type: memory
  type: project
  modified: 2026-12-08
---

O repo `~/roku-navegadir` começou como ideia de navegador para Roku e virou um **cliente Telegram nativo**: o autor pediu
"direto pro telegram, vamos fazer nativo, reimplemente tudo", sem servidor no meio ([[feedback-tudo-nativo-roku]]).

## O que funciona no stick (08/12/2026)

| Parte | Onde | Detalhe |
|---|---|---|
| MTProto 2.0 (handshake, mensagens, RPC) | `mtproto.brs`, `bigint.brs`, `crypto.brs`, `tl.brs`, `transport.brs` | 1º handshake ~74 s por DC; com chave salva ~1 s; ping ~215-480 ms |
| Login por QR | `auth.brs`, `qr.brs` | conta de teste no DC1; migra de DC sozinho; reabrir já logado mostra o nome ([[project-login-qr-plano]]) |
| Parser TL genérico (layer 237) | `tlparse.brs`, `roku/schema/api.json` | [[tl-parser-generico]] |
| gzip | `inflate.brs` | |
| Lista de conversas | `chats.brs`, `ChatItem` | até 50, nome/prévia/não lidas |
| Abrir conversa | `history.brs` | 50 mensagens; vídeos com duração/resolução/tamanho/qualidades |
| Player de vídeo | `files.brs`, `parsrc.brs`, `proxy.brs`, `FileWorkerTask`, `VideoProxyTask` | [[player-video-arquitetura]] |

Credenciais da API (`api_id`/`api_hash` do autor) em `roku/source/lib/config.brs` — **gitignored**; modelo em
`examples/config.example.brs` (fora de `roku/` de propósito: dentro, o Roku compilaria funções duplicadas). Não publicar o zip.
Publicado no GitHub em 08/12/2026 como **NeverDh/telegram-roku** (público, MIT; criado como mtproto-tv e renomeado para aparecer na busca "telegram roku"), com guia `docs/INSTALACAO.md`; antes de cada push, conferir que não há IP local, nomes de conta/contato ou credenciais. Manter `CHANGELOG.md` e `docs/HISTORIA.md` atualizados.
**Produção**: o `api_id`/`api_hash` identifica o APP (não o usuário) e vai embutido no pacote; qualquer pessoa entra pelo
QR com a própria conta. Não publicar o hash no código; não usar nome/logo "Telegram" (termos da API).

## Teclas no app (interface estilo Telegram, 08/12)

Esquerda/Direita trocam entre conversas e mensagens; OK abre conversa / toca vídeo; Voltar volta; `*` menu (log,
diagnóstico, benchmark, sair); Replay abre/fecha o log. Vídeo: OK mostra/esconde o painel, Voltar para. Ver [[ui-layout-telegram]].

## Próximos passos (em ordem de valor)

1. ~~Vídeo HD fluido~~ — **feito (08/12): HD 960p liso** (3 workers + reserva, 128 KB, pipelining, buffer 10 s). Opcionais: workers
   adaptativos, micro-otimizar o IGE.
2. `FILE_REFERENCE_EXPIRED` (vídeos antigos de canais).
3. Interface estilo Telegram implementada (08/12) e instalada no stick (login testado; conversas/mensagens ainda sem
   foto) — **antes, resolver o login em aberto** ([[telegram-login-qr-armadilhas]] item 4); depois miniaturas, paginação.
4. 2FA (SRP; PBKDF2 com 100k iterações é o risco de desempenho).

**Why:** o objetivo do autor é assistir vídeos do Telegram na TV com desempenho máximo, sem servidor.

**How to apply:** toda peça nova em `roku/source/lib/`, testada no PC ([[teste-brightscript-local]]) e depois no stick
pelo console 8085 (o autor instala o zip; eu abro o app e leio o console). Armadilhas em [[brightscript-armadilhas]];
de-para em `conhecimento/brightscript-de-para.md`; IGE em `conhecimento/aes-ige-no-roku.md`.
