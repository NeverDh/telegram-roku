---
name: player-video-arquitetura
description: "Player de vídeo: 8 workers x 64 KB (getFile no DC do arquivo) -> HTTP local 127.0.0.1:8899 -> nó Video; IGE 332 KB/s por núcleo; estado, números e pendências"
metadata:
  node_type: memory
  type: project
  modified: 2026-12-08
---

## Arquitetura atual (funciona no stick)

OK num vídeo (`MainScene.onMsgSelected`) → `VideoProxyTask`:
1. `fileSession(dcId)` (`files.brs`) garante a sessão/autorização no DC do arquivo (DC ≠ conta: `auth.exportAuthorization`
   + `auth.importAuthorization` uma vez, marca `authDc_<dc>`; DC novo = handshake ~55 s na 1ª vez).
2. `parSourceNew(video, 8)` (`parsrc.brs`) cria **8 `FileWorkerTask`**, cada um com sua conexão MTProto (mesma chave),
   aquecida com ping. Worker recebe offset em `job`, faz `upload.getFile` de **64 KB** (`filePartSize`; tem que dividir
   1 MB e ser múltiplo de 4096) com timeout de 8 s, decifra, grava `tmp:/vp_<workerId>_<offset>.bin` e avisa em `done`.
3. Agendador: bloco pedido + `ahead` = 16 à frente nos workers livres; guarda até 32 prontos (descarta os mais distantes);
   bloco que o player espera há > 8 s é **duplicado** para outro worker (vale o 1º).
4. `proxyServe` (`proxy.brs`): HTTP em 127.0.0.1:8899 com Range (200/206/416), cache LRU de 32 blocos, seek = conexão nova
   (só se `Accept()` devolver socket válido). A cena põe `http://127.0.0.1:8899/video` no nó `Video`.
5. Escolha de qualidade (`history.brs`): entre o original e `alt_documents`, a maior resolução com
   `need` = tamanho/duração <= 170 KB/s (`historyKbsBudget`); senão a mais leve.
Painel sobre o vídeo (OK mostra/esconde): qualidades, "bloco N (wX): ms, decifrar ms | vazão total KB/s". Voltar para tudo.

## Números no stick (08/12/2026)

- Vídeo 8,8 MB (Mensagens salvas): **tocou sem engasgos** com 4 workers (~200 KB/s).
- HD 960p, 861 MB, sem `alt_documents`, precisa 237 KB/s: com 8 workers x 64 KB e IGE antigo (83 KB/s/núcleo) →
  ~250 KB/s, tocou ~30 s, pausou 3 s e ficou abaixo de 30 fps (CPU toda nos workers).
- **IGE otimizado** (`conhecimento/aes-ige-no-roku.md`): 46 µs/bloco = **332 KB/s por núcleo** (4x).
- **HD 960p com o IGE otimizado (08/12)**: decifrar ~220 ms por 64 KB (antes ~1300), bloco total ~640 ms (o resto é rede),
  **vazão ~391 KB/s** (vídeo pede 237). O autor: "rodando bem melhor", só uma carregada de ~1 s no fim da intro e fps ainda
  levemente abaixo de 30 (usuário comum não perceberia). Hipótese: 8 workers decifrando juntos em rajadas disputam CPU
  com o player. Teste seguinte: **3 workers x 128 KB** (~400 KB/s na conta, deixa 1 núcleo livre).
- **3 workers x 128 KB (08/12)**: O autor achou a imagem melhor (fps deixou de ser problema), mas houve **uma parada de ~5 s**
  mais cedo: menos folga para absorver um bloco lento da rede. Ideias em aberto: pipelining no worker, duplicação mais rápida,
  buffer mais fundo, nº de workers adaptativo.

## Bugs já resolvidos (não reintroduzir)

- Proxy derrubava a conexão do player a cada bloco: `IsReadable()` do socket de escuta fica "true" sem conexão → conferir `Accept()`.
- Player desistia (`connection timed out`) com blocos de 512 KB (~9 s até o 1º byte) → blocos de 64 KB.
- Worker preso num bloco travava o vídeo (33%) → duplicação após 8 s + timeout de 8 s no getFile.
- Cache de 1 bloco fazia laço 0→1→0 quando o player pulava para o moov no fim → caches maiores, não descartar o começo.
- `Val()` é float de precisão simples (erra > 16 MB) → `parseLong()`.

## Pendências

- Plano combinado com o autor (08/12): **(2) duplicação após 2,5 s + (3) buffer ~10 s** [feito: **"não travou"** no HD] →
  se der certo, (1) pipelining no worker, (4) workers adaptativos, (5) micro-otimizar o IGE.
- **(1) Pipelining (08/12) — no stick: HD com 3 workers a ~415-422 KB/s, decifrar ~450 ms/128 KB, ~800-900 ms por
  bloco, sem erros/reconexões/atrasos. O autor na TV: **"Liso"**.** (A "vazão total" é média com o buffer cheio; não é o teto.)
  Com isso, (4) workers adaptativos e (5) micro-otimizar o IGE viraram opcionais — o autor pediu os dois mesmo assim.
- **v0.11 (08/12; IGE medido no stick: 42 µs/bloco = 371 KB/s por núcleo, +10% sobre 332)**: (5) passo do IGE com 6 blocos
  `[y_{i-1}, z_i, q_i, z_i, y_i, E(y_{i+2})] → [lixo, x_i, lixo, z_{i+1}, lixo, q_{i+1}]` (o q sai do próprio passo; some o
  entrelaçamento separado; estimativa 25-30%); (4) `parSourceNew(v, 3, 6)`: 3 workers, sobe para 6 se o player esperar
  > 1 s, volta a 3 com 3/4 da janela pronta; vídeo > 300 KB/s começa com 4; rótulo "1920x960 (Full HD)" (`fmtResolution`).
  **No stick**: com o reforço em 6 workers a vazão foi a **~570-585 KB/s** (antes ~420), mas o reforço **nunca desligava**:
  a regra "3/4 da janela pronta" não se cumpre porque o player do Roku consome tudo que chega (buffer próprio grande).
  Corrigido: volta a 3 após 8 blocos seguidos entregues em < 100 ms (`fastStreak`). **No stick: liga 6 no início, volta a 3
  com folga, religa nos picos** — funcionando.
  Detalhes anteriores: `FileWorkerTask` reescrito com fila e até 2 pedidos
  em andamento (`wkMaxInflight`), respostas casadas por `msg_id` (`mtHandleObject` + ctx), reconexão reenvia o que estava
  em andamento; `mtWrapQuery` embrulha a 1ª chamada com initConnection sem esperar; `fileGetPartQuery`/`fileParsePart`;
  `parsrc` com `busy[i]` = conjunto (cap 2, `parPickWorker`), `done` = "offset|ms|decifrar". Mecânica validada no PC com
  `./test/run-local.sh pipeline` (3 pedidos simultâneos, 3 respostas).
  Implementado: `parAhead` = ~10 s pela taxa do vídeo (entre 2x workers e 24 blocos); 3 workers normais + **1 de reserva**
  que só pega bloco atrasado (com o buffer fundo os 3 ficam sempre ocupados e não sobraria quem socorrer).
- `FILE_REFERENCE_EXPIRED` (vídeos antigos de canais) não é tratado: precisa re-buscar a mensagem.
- Os botões de benchmark (↺ = `OpsBenchTask`; `BenchTask` de paralelismo) ficam no app só para diagnóstico.

**Why:** objetivo final do autor = assistir vídeo do Telegram na TV, nativo; o nó Video só aceita URL, por isso o proxy local.

**How to apply:** medir sempre no stick pelo console 8085 ([[teste-brightscript-local]]); "decifrar X ms" alto = CPU,
tempo total alto com decifrar baixo = rede. Matemática e medições do IGE em `conhecimento/aes-ige-no-roku.md`.
Ver também [[project-mtproto-tv]], [[brightscript-armadilhas]], [[roku-socket-connect]].
