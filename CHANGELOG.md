# Changelog

Todas as versões foram desenvolvidas e testadas em 07–08/12/2026, num Roku stick real (o "stick"), com o código
BrightScript também executado no PC pelo interpretador `brs-node`. A história completa, com os problemas e como foram
resolvidos, está em [`docs/HISTORIA.md`](docs/HISTORIA.md).

## [0.14] Som nos vídeos 5.1
- **Episódios com áudio AAC 5.1 agora tocam com som.** O Roku stick não decodifica AAC multicanal e tocava esses
  vídeos mudos. O servidor de vídeo do app passa a entregar o áudio como **mono com o canal central** (onde ficam os
  diálogos), sem decodificar o som: em cada quadro mantém só o canal central e preenche o resto com elementos de
  preenchimento do próprio AAC, no mesmo tamanho; no cabeçalho, 6 canais viram 1. Custo no stick: ~1,5 ms por quadro
  (~6% de um núcleo). Aviso na tela ao começar. Como funciona: [`conhecimento/aac-51-para-mono.md`](conhecimento/aac-51-para-mono.md).
- O app lê só o começo de cada faixa do índice do MP4 para detectar o 5.1 (episódio estéreo continua começando em
  ~8 s; 5.1 em ~10 s).
- O aviso de "vai tocar sem som" usa `audioFormat = "none"` (a contagem de faixas vem vazia até com som).
- Antes de abrir um vídeo, o app para o player de áudio (um áudio preso impedia qualquer vídeo: "only one playing
  instance").
- Testes: `AAC51_IN=x.mp4 ./test/run-local.sh aac51` e o protótipo de referência `tools/aac51_prototipo.py`.

## [0.13.1] Correções do player (relatadas por quem testou)
- **Tela travada ao sair do vídeo:** um último evento de log do proxy chegava depois de a tarefa ser descartada e
  derrubava o app (no modo dev, o Roku para no debugger e a tela congela). Agora os observadores são desligados antes
  e os eventos de uma tarefa antiga são ignorados.
- **Outro episódio não carregava:** o proxy anterior segurava a porta 8899 enquanto esperava um bloco (até 45 s) e o
  novo falhava em silêncio. Agora cada reprodução usa uma porta nova, o proxy antigo para em < 1 s e falha de porta
  aparece na tela.
- **Vídeo sem áudio: causa encontrada.** Os episódios que tocavam mudos têm áudio **AAC 5.1** (6 canais), e o Roku
  stick não decodifica AAC multicanal (teste: AAC estéreo toca, o mesmo som em 5.1 dá `malformed data`); o player
  descarta a faixa e toca só a imagem. Resolvido na 0.14. Ao começar, o app registra o formato e as faixas de áudio
  (log e painel do OK).

## [0.13] Navegação, pesquisa, fotos e áudio
- **Conversas atualizam sozinhas:** a lista é recarregada em segundo plano a cada 30 s (e ao voltar das mensagens
  para a lista, se passou mais de 10 s), mantendo o foco na mesma conversa; só redesenha se algo mudou. Pausa
  durante o vídeo para não competir com a descriptografia.
- **Navegação:** barra de rolagem nas duas listas e posição no cabeçalho ("12 de 50+ conversas", "37 de 100+
  mensagens"); « » pulam 10 itens e, apertando de novo em menos de 1 s, 100 de cada vez. A `MarkupList` trata « »
  sozinha (pula até a borda da página): o app detecta o salto e o refaz como 10/100.
- **Mais itens:** conversas carregam a próxima página (getDialogs com offset) ao chegar perto do fim; mensagens mais
  antigas (getHistory com offset_id) ao chegar no topo da conversa.
- **Pesquisa:** botão Play (ou `*` > Pesquisar) abre o teclado da Roku. Na lista filtra as conversas carregadas pelo
  nome; dentro de uma conversa usa `messages.search` (também pagina para trás). Voltar limpa a busca.
- **Fotos:** cartão com ícone na conversa; OK abre em tela cheia (maior tamanho que cabe na TV, `inputPhotoFileLocation`,
  baixada inteira por `PhotoTask` para `tmp:/`); Esq./Dir. passam para a foto anterior/próxima; Voltar fecha.
- **Áudios** (voz e música): OK toca pelo mesmo proxy HTTP local dos vídeos, num painel com título, progresso,
  OK pausar/continuar e « » ±15 s. Voz do Telegram (Opus em OGG) só toca com `streamFormat = "ogg"` explícito.
- **Legenda do vídeo** (ex.: nome do episódio no canal) dentro do cartão; também vira o título na barra do player.
- **Sair pede confirmação:** Voltar na lista de conversas (ou no login) abre "Sair do MTProto TV?"; a cena avisa o
  `main.brs` pelo campo `exitApp`.
- Correção: o painel técnico abria sozinho ao iniciar o vídeo (o OK que abre o vídeo chegava também no
  `onKeyEvent` da cena); OK nos primeiros 800 ms após abrir é ignorado.
- Teste de formatos de mídia pela rede (ECP `/input?testAudio=1&url=...&fmt=...`), sem reinstalar o app.
- Guia de instalação para usuários: [`docs/INSTALACAO.md`](docs/INSTALACAO.md).

## [0.12] Interface no estilo do Telegram
- Tema escuro do Telegram, dois painéis: conversas (avatar redondo colorido com iniciais, nome, prévia, hora, não lidas)
  e mensagens em balões (enviadas à direita, recebidas à esquerda, vídeos como cartão com play).
- Login com o QR num cartão branco e os 3 passos ao lado; espera do handshake com etapa e porcentagem.
- Log técnico escondido numa modal (botão Replay); menu no botão `*` (log, diagnóstico, benchmark, sair da conta).
- Imagens geradas para o que o SceneGraph não tem: círculo tingível e balões 9-patch.
- Login do zero com QR gerado direto no DC da conta chegou a ser recusado pelo celular ("auth token expired");
  numa tentativa seguinte funcionou e não voltou a acontecer.

## [0.11] Workers adaptativos e passo do IGE com 6 blocos
- **Workers adaptativos:** 3 normalmente; sobem para 6 quando o player espera > 1 s e voltam a 3 após 8 blocos
  entregues na hora (vídeos > 300 KB/s começam com 4). Teto medido com 6 workers: **~580 KB/s**.
- **IGE:** o passo por bloco recebe 6 blocos e o encadeamento CBC já devolve o `q` do bloco seguinte, eliminando o
  entrelaçamento separado: **42 µs por bloco = 371 KB/s por núcleo** (+10%).
- Rótulo de resolução real ("1920x960 (Full HD)") em vez de "960p".
- **Corrigido:** o reforço de workers não desligava (o critério antigo dependia de uma fila que o player sempre esvazia).

## [0.10] Pipelining no download
- Cada worker mantém **2 pedidos `upload.getFile` em andamento** na mesma conexão: enquanto decifra um bloco, o
  próximo já está viajando pela rede. Respostas casadas pelo `msg_id`.
- Agendador aceita até 2 blocos por worker; socorro prefere o worker de reserva / o mais vazio.
- `mtWrapQuery` envia a 1ª chamada da conexão já embrulhada em `invokeWithLayer(initConnection(...))` sem esperar.
- Mecânica validada contra o Telegram no PC (3 pedidos simultâneos, 3 respostas).
- No stick: vídeo HD com 3 workers a ~420 KB/s (o vídeo pede 237), sem erros nem blocos atrasados. **Na TV: liso.**

## [0.9] Vídeo HD sem travadas
- **3 workers + 1 de reserva** (deixa um núcleo livre para o player apresentar os quadros).
- Blocos de **128 KB**.
- Bloco que o player espera há **> 2,5 s** é pedido também a outro worker (vale o primeiro que chegar).
- Busca antecipada calculada pela taxa do vídeo: **~10 s à frente**.
- Resultado: vídeo HD 960p (237 KB/s) tocando sem travar.

## [0.8] AES-IGE 4x mais rápido
- Microbenchmark por operação no aparelho (`OpsBenchTask`, botão ↺): o custo estava em `Mid()` sobre strings grandes
  (19 µs a 8 KB), não no AES (3 µs).
- Tentativa com `roRegex.MatchAll` descartada (821 µs por resultado no stick; 40x mais lento).
- `hexChunks`: corta o texto em pedaços de 512 caracteres por divisão ao meio; todo `Mid` passa a rodar em strings
  pequenas. **IGE: 83 → 332 KB/s por núcleo.** Vídeo HD sobe para ~391 KB/s de vazão.

## [0.7] Vídeo HD
- Escolha automática de qualidade entre o original e as versões alternativas do Telegram (`alt_documents`).
- Blocos de 64 KB e 8 workers.
- **Corrigido:** o servidor local derrubava a conexão do player a cada bloco (`IsReadable()` do socket de escuta dava
  falso positivo no Roku; agora só age se `Accept()` devolver um socket válido).
- **Corrigido:** vídeo travava (33%) quando um worker ficava preso: socorro com pedido duplicado, timeout de 8 s por
  pedido e arquivo temporário por worker.

## [0.6] Download em paralelo
- Benchmark mostrou que as Tasks do Roku rodam em núcleos separados (1/3/4 Tasks = 83/248/318 KB/s).
- `FileWorkerTask`: vários workers, cada um com sua conexão MTProto, passando os blocos por `tmp:/`.
- Primeiro vídeo (8,8 MB) **tocou sem engasgos** na TV.
- **Corrigido:** `Val()` é float de precisão simples (erra acima de ~16 MB) → `parseLong()`.
- **Corrigido:** blocos prontos descartados quando o player pulava para o índice no fim do MP4; aquecimento das
  conexões dos workers com ping.

## [0.5] Player de vídeo
- `upload.getFile` no DC onde o arquivo mora (exporta a autorização da conta para outros DCs).
- Servidor HTTP dentro do app (`127.0.0.1:8899`) com suporte a `Range`, entregando o vídeo ao nó `Video` nativo.
- Descriptografia AES-IGE sem laço por byte: um `Update` CBC nativo por bloco de 16 bytes + XOR em lote.
- Cache de blocos no servidor (sem ele o player entrava em laço).

## [0.4] Abrir conversa
- `messages.getHistory`: remetente, data, prévia; vídeos com duração, resolução e tamanho (`tlDouble` para `double`).
- **Corrigido:** `bad_msg_notification` 16/17 (relógio): reenvio automático zerando a base do `msg_id`; diferença de
  relógio gravada no registro.

## [0.3] Parser TL genérico e lista de conversas
- Gerador de schema a partir do `api.tl` oficial (layer 237) + leitor TL genérico (`tlparse.brs`).
- `messages.getDialogs` com nome, prévia e não lidas (`MarkupList` + `ChatItem`).
- **Corrigido:** app fechava logo após o ícone: `m` usado como variável de `for each` (o Roku não compila; o simulador
  aceita).

## [0.2] Login por QR code
- Gerador de QR em BrightScript (validado bit a bit contra a biblioteca `qrcode` do Python).
- Descompressão gzip (inflate) em BrightScript.
- Chaves de autorização por DC, acks, tratamento de updates, migração de DC.
- **Corrigido:** `AUTH_TOKEN_EXPIRED` na migração (o handshake no DC novo demorava 55 s): novo QR já no DC da conta.
- **Corrigido:** relógio do Roku defasado: sincronizado pela hora embutida nas mensagens do servidor.

## [0.1] Prova de conceito: MTProto 2.0 em BrightScript
- Inteiros grandes (limbs de 30 bits, Montgomery), RSA, Diffie-Hellman, fatoração Pollard-Brent, AES-IGE, SHA,
  serialização TL, transporte TCP, handshake e mensagens criptografadas.
- Handshake completo no stick em ~74 s (só na 1ª vez por DC); com a chave salva, ~1 s.
- **Corrigido:** conexão TCP no aparelho (o `Connect()` assíncrono fica em `eInProgress`; "gravável" = conectado).
