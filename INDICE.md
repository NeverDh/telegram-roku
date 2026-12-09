# Índice do roku-navegadir

Mapa por assunto: onde está cada conhecimento, memória e código. Caminhos relativos à raiz de `~/roku-navegadir`.
Atualize este arquivo junto com `memoria/MEMORY.md` sempre que entrar um assunto, conhecimento ou memória novos.

## Como começar uma sessão
Leia nesta ordem: `memoria/MEMORY.md` (índice das memórias, uma linha cada) → a memória do assunto em jogo → o
conhecimento longo, se for escrever código.
- Estado atual e próximos passos: `memoria/project-mtproto-tv.md`
- Player de vídeo (HD liso, workers adaptativos): `memoria/player-video-arquitetura.md`
- Login por QR (funciona; histórico de armadilhas em `memoria/telegram-login-qr-armadilhas.md`): `memoria/project-login-qr-plano.md`
- Interface, navegação, pesquisa, fotos e áudio: `memoria/ui-layout-telegram.md`
- Vídeo sem som (AAC 5.1 → mono com o canal central): `memoria/audio-51-mono.md` e `conhecimento/aac-51-para-mono.md`
- Como o autor quer trabalhar: `memoria/feedback-tudo-nativo-roku.md`

## Projeto: MTProto TV (Telegram nativo no Roku)
Cliente Telegram escrito 100% em BrightScript, sem servidor intermediário. Versão 0.13 (08/12/2026): login por QR,
conversas e mensagens com atualização, pesquisa, vídeo HD, fotos e áudio. Publicado no GitHub (NeverDh/telegram-roku).
- Visão geral e desempenho: `README.md`; **guia para usuários instalarem**: `docs/INSTALACAO.md`
- Histórico: `CHANGELOG.md` (por versão, 0.1 → 0.13) e `docs/HISTORIA.md` (narrativa com problemas e soluções)
- Antes de publicar: nada de IP da rede local, nome de conta/contatos ou credenciais nos arquivos (ver `.gitignore`)
- Credenciais: `examples/config.example.brs` → copiar para `roku/source/lib/config.brs` (gitignored)
- Memórias: `memoria/project-mtproto-tv.md` (estado e roadmap), `memoria/project-login-qr-plano.md` (plano técnico do login QR),
  `memoria/feedback-tudo-nativo-roku.md` (preferências do autor)
- Código: `roku/source/lib/auth.brs` (login por QR, sessão, logout), `roku/source/lib/poc.brs` (diagnóstico), `roku/components/` (tela com QR + Task)
- Configuração: `roku/source/lib/config.brs` (`api_id`/`api_hash`)

## Protocolo MTProto / Telegram
Handshake (req_pq, fatoração, RSA_PAD, DH), mensagens criptografadas 2.0, RPC, persistência da chave.
- Memórias: `memoria/reference-telegram-rsa-dc.md` (chave RSA de produção, IPs dos DCs, primo DH),
  `memoria/telegram-login-qr-armadilhas.md` (token de migração x handshake lento, relógio, conta no DC1)
- Código: `roku/source/lib/mtproto.brs` (núcleo), `roku/source/lib/tl.brs` (serialização TL), `roku/source/lib/tlparse.brs` (parser genérico),
  `roku/source/lib/chats.brs` (lista de conversas), `roku/source/lib/history.brs` (mensagens e dados de vídeo), `roku/source/lib/rsakeys.brs`
- Schema da API: `tools/api.tl` → `tools/gen_schema.py` → `roku/schema/api.json` (layer 237); memória `memoria/tl-parser-generico.md`
- Fonte externa: https://core.telegram.org/mtproto e `telegramdesktop/tdesktop` (`mtproto_dc_options.cpp`)

## BrightScript: linguagem, cripto e desempenho
O que funciona, o que não existe e como contornar; base para qualquer projeto Roku novo (inclusive um navegador).
- Conhecimento: `conhecimento/brightscript-de-para.md` (de-para JS/C → BrightScript, bytes, cripto nativa, rede, threads,
  toolchain, desempenho medido, viabilidade de um navegador nativo), `conhecimento/aes-ige-no-roku.md` (otimização no stick)
- Memórias: `memoria/brightscript-armadilhas.md` (bugs silenciosos da linguagem)
- Código reutilizável: `roku/source/lib/bigint.brs` (RSA/DH), `roku/source/lib/crypto.brs` (hash, AES-IGE, aleatório),
  `roku/source/lib/qr.brs` (gerador de QR), `roku/source/lib/inflate.brs` (gzip/deflate)

## Interface (estilo Telegram)
- Memória: `memoria/ui-layout-telegram.md` (paleta, layout, teclas, técnicas de círculo e 9-patch)
- Código: `roku/components/MainScene.*`, `ChatItem.*`, `MessageItem.*`; imagens em `roku/images/` (circle, bubble.9, card.9, play)

## Player de vídeo
Download de arquivos por DC, servidor HTTP local com Range e nó Video; gargalo e truques do AES-IGE.
- Memórias: `memoria/player-video-arquitetura.md` (arquitetura, números, bugs resolvidos, pendências)
- Conhecimento: `conhecimento/aes-ige-no-roku.md` (matemática do IGE rápido, custo de cada operação no stick, evolução 40 → 332 KB/s)
- Código: `roku/source/lib/files.brs`, `roku/source/lib/proxy.brs`, `roku/source/lib/parsrc.brs` (workers paralelos),
  `roku/components/FileWorkerTask.*`, `roku/components/BenchTask.*` (benchmark ↺), `roku/source/lib/crypto.brs` (`aesIgeDecryptFast`),
  `roku/components/VideoProxyTask.*`, `roku/components/MainScene.*` (nó Video)

## Rede no Roku (sockets)
Conexão TCP no aparelho real, que se comporta diferente do interpretador do PC.
- Memórias: `memoria/roku-socket-connect.md`
- Código: `roku/source/lib/transport.brs` (estratégias A/B, portas e IPs alternativos, diagnóstico na tela)

## Testes, build e deploy
- Memórias: `memoria/teste-brightscript-local.md` (brs-node com Node 20+, bsc, referência Python)
- Scripts: `test/run-local.sh` (diagnóstico real no PC; `login` = QR no terminal; `browse` = páginas de conversas, mensagens antigas e busca), `deploy.sh` (zip + instalação no Roku), `test/qr_test.brs`
- Ferramentas: `.tools/` (brs-node, bsc, venv Python), reinstalar com `cd .tools && npm i`
- Log do aparelho: `telnet IP_DO_ROKU 8085`; o autor também manda foto da tela

## Ideias descartadas (não reabrir sem o autor pedir)
- Navegador remoto (Chromium headless no PC → screenshots/HLS para o Roku) e ponte Node+GramJS: descartados porque o
  o autor quer tudo nativo. Contexto em `memoria/feedback-tudo-nativo-roku.md`.
