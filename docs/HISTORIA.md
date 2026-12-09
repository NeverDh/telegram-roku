# História do projeto: um cliente Telegram 100% nativo no Roku

Este documento conta como o projeto chegou à versão atual: as decisões, os problemas encontrados no aparelho real e
como cada um foi resolvido. O resumo por versão está no [`CHANGELOG.md`](../CHANGELOG.md); a referência técnica da
otimização de criptografia está em [`conhecimento/aes-ige-no-roku.md`](../conhecimento/aes-ige-no-roku.md).

---

## 0. De "navegador para Roku" a "Telegram nativo"

A ideia inicial era um navegador para o Roku stick. O Roku não oferece motor web (sem WebView, sem engine HTML/JS para
apps), então as opções eram um navegador "de texto" ou renderização remota num servidor (Chromium headless mandando
imagens ou vídeo para a TV). O objetivo real era **assistir vídeos do Telegram na TV com desempenho máximo**, e a decisão
foi a mais ambiciosa: **reimplementar o protocolo do Telegram (MTProto 2.0) inteiro em BrightScript**, rodando no
próprio stick, **sem nenhum servidor intermediário**.

Não foi preciso engenharia reversa: o protocolo é documentado em core.telegram.org e os clientes oficiais são abertos.
O desafio era outro: BrightScript é uma linguagem interpretada, sem inteiros grandes, sem XOR, sem modo AES-IGE e
com custos de execução muito diferentes de um PC.

---

## 1. Prova de conceito: o handshake (v0.1)

**Objetivo:** criar a chave de autorização com o servidor do Telegram e trocar uma mensagem criptografada.

O que precisou ser escrito do zero:
- **Inteiros grandes** para RSA e Diffie-Hellman de 2048 bits (`bigint.brs`): limbs de 30 bits em `LongInteger`,
  multiplicação de Montgomery, exponenciação com janela de 4 bits.
- **Fatoração do `pq`** (~63 bits) por Pollard-Brent.
- **AES-256-IGE** sobre o AES-ECB nativo (`roEVPCipher`), SHA-1/SHA-256 nativos (`roEVPDigest`).
- **Serialização TL** (o formato binário do Telegram) e o transporte TCP "intermediate" sobre `roStreamSocket`.

Problemas da linguagem descobertos no caminho (todos passavam no validador `bsc` e quebravam em execução):
- Não existe operador `xor` → `(a or b) and not (a and b)`.
- Gravar um `LongInteger` num `roByteArray` grava **0** → sempre `CInt()`.
- `>>` em `LongInteger` trunca para 32 bits → usar divisão inteira.
- `pos` e `rem` são palavras reservadas (`rem` vira comentário!).

**Desempenho:** a primeira versão levaria ~5 minutos no handshake. Limbs maiores, expoente DH de 256 bits (mesma
segurança do grupo de 2048 bits), `R²` pré-calculado e uma fatoração escalar desenrolada levaram a **~33 s no PC** e
**~74 s no stick**, só na primeira vez por DC (a chave fica salva; depois, ~1 s).

**Primeiro teste no aparelho:** falhou já na conexão TCP. No Roku real, o `Connect()` assíncrono responde `eInProgress`
e o `IsConnected()` **nunca** vira verdadeiro, mesmo com o socket pronto. Solução: tratar "socket gravável" como
conectado, com fallback bloqueante, portas e IPs alternativos e diagnóstico na tela.

---

## 2. Login por QR code (v0.2)

- **Gerador de QR em BrightScript** (`qr.brs`, algoritmo de referência do Project Nayuki), validado bit a bit contra a
  biblioteca `qrcode` do Python em 27 casos.
- **Descompressão gzip** em BrightScript (`inflate.brs`), validada contra o `zlib` do Python.
- Acks, tratamento de updates (o servidor avisa quando o QR foi escaneado), chaves por DC.

**No aparelho**, o QR foi lido de primeira e o Telegram mandou migrar para o **DC1**, onde a conta mora. Dois problemas:
1. **`AUTH_TOKEN_EXPIRED`**: o token de migração vale poucos segundos, mas o handshake no DC novo levou 55 s.
   Solução: quando isso acontece, gerar um QR novo já no DC da conta (agora com chave pronta), e lembrar esse DC.
2. **Relógio do Roku ~30 s defasado**: o app achava que todo QR já tinha expirado e pedia outro sem parar.
   Solução: acertar o relógio pela hora do servidor, que vem embutida em cada `msg_id` recebido.

Resultado: **"Conectado como <nome da conta> (DC1)"**.

---

## 3. Parser TL genérico e lista de conversas (v0.3)

A resposta de `messages.getDialogs` traz diálogos, **mensagens**, chats e usuários, nessa ordem, e o TL não tem
marcadores de tamanho: para chegar aos nomes é preciso interpretar cada mensagem inteira. Ler à mão não escala.

Solução: um gerador (`tools/gen_schema.py`) transforma o `api.tl` oficial (layer 237, 1793 construtores) num JSON
que o Roku carrega com `ParseJson` em ~60 ms, e um **leitor TL genérico** (`tlparse.brs`) interpreta qualquer resposta.

**No aparelho**, o app "nem iniciava": abria o ícone e voltava ao menu. O console de debug do Roku (porta 8085),
lido pela rede, mostrou o motivo: `m` usado como variável de `for each`. No Roku, `m` é reservado; o simulador e o
validador aceitam. Também foi preciso corrigir a cor do item focado (branco sobre branco).

---

## 4. Abrir conversa (v0.4)

`messages.getHistory` com remetente, data, prévia e dados técnicos dos vídeos (duração em `double` decodificada à mão).

**No aparelho**, reabrir uma conversa às vezes falhava com `bad_msg_notification` código 17 ("msg_id no futuro"): a
diferença de relógio salva ficava velha quando o Roku acertava o próprio relógio. O reenvio automático também falhava,
porque o `msg_id` precisa sempre crescer e partia do valor errado. Solução: reenviar **zerando a base do `msg_id`** e
gravar a diferença corrigida. Um teste local simula relógio adiantado e atrasado.

---

## 5. Player de vídeo (v0.5)

O nó `Video` do Roku só toca a partir de uma URL. Arquitetura:

```
Telegram (upload.getFile, MTProto/AES-IGE)  →  workers no app  →  servidor HTTP local 127.0.0.1:8899  →  nó Video
```

- Download no DC onde o arquivo mora (exportando a autorização da conta quando é outro DC).
- **Servidor HTTP dentro do app** com suporte a `Range` (o player pede o índice no fim do MP4 e pedaços ao avançar).

**Primeiro teste:** o player aceitou o servidor local (o maior risco técnico), mas a descriptografia levava **8,2 s por
bloco de 512 KB (~62 KB/s)**, e o player desistia e recomeçava em laço.

O gargalo é o AES-IGE: o Roku não tem esse modo nativo. A matemática mostrou que cada bloco de 16 bytes pode ser obtido
com **um único `Update` de AES-CBC nativo**, configurado uma vez, recebendo `[y_{i-1}, z_i, q_i, z_i]`, e que os `q_i`
saem em lote. Também se provou que **não há como eliminar o passo por bloco** com os modos nativos disponíveis.

---

## 6. Paralelismo (v0.6)

Um benchmark no aparelho mostrou que **as Tasks do Roku rodam em núcleos separados** e escalam quase linearmente
(1/3/4 Tasks = 83/248/318 KB/s). Daí os **workers paralelos**: cada um com sua conexão MTProto (mesma chave), baixando e
decifrando blocos diferentes e passando o resultado por arquivos em `tmp:/` (dados grandes não atravessam threads por
campo de nó).

**Marco: o primeiro vídeo (8,8 MB) tocou sem engasgos na TV.**

Correções: `Val()` do BrightScript é float de precisão simples (erraria offsets acima de ~16 MB) → `parseLong()`;
blocos prontos eram descartados quando o player pulava para o fim do arquivo; conexões dos workers aquecidas com ping.

---

## 7. Vídeo HD (v0.7)

Um vídeo 960p de 861 MB pede ~237 KB/s. Primeiras tentativas: `connection timed out` do player.

- Blocos menores (512 → 128 → 64 KB) para o primeiro byte sair antes.
- Escolha automática de qualidade entre as versões alternativas que o Telegram gera (`alt_documents`), como os apps
  oficiais — este vídeo não tinha.
- **O bug principal:** o player abria uma conexão nova depois de **todo** bloco, até dos servidos do cache em 0 ms. Era
  o servidor local derrubando a conexão: no Roku, `IsReadable()` do socket de escuta dava "sim" sem conexão nova.
  Corrigido, foram **86 blocos em 5 conexões** e ~250 KB/s.
- **Travamento em 33%:** um worker ficou preso num bloco que ninguém mais refazia. Solução: socorro com pedido duplicado,
  timeout menor por pedido e arquivo temporário por worker.

O vídeo tocava, mas com pausas e abaixo de 30 fps: os 8 workers ocupavam todos os núcleos.

---

## 8. A otimização que fez a diferença (v0.8)

Em vez de otimizar no escuro, um **microbenchmark por operação no aparelho** mostrou:

| Operação | µs |
|---|---|
| `Mid` de 32 chars numa string de 8 KB | 19 |
| AES nativo (`Update` 64 B) | 3 |

Quase todo o tempo ia em **fatiar texto**, não em decifrar. A primeira ideia (fatiar com `roRegex.MatchAll`) era ótima
no simulador e **40x pior no aparelho** (821 µs por resultado) — descartada graças à medição. A solução final corta o
texto em pedaços de 512 caracteres por divisão ao meio e faz todo `Mid` em strings pequenas (4 µs):
**descriptografia 4x mais rápida (83 → 332 KB/s por núcleo)**, vazão do vídeo HD de ~250 para ~391 KB/s.

Lição: **medir no aparelho**. O simulador (JavaScript) tem custos relativos completamente diferentes do Roku.

---

## 9. Fluidez (v0.9)

Com a descriptografia sobrando, a prioridade virou deixar CPU para o player:
- **3 workers** (um núcleo sempre livre) com blocos de 128 KB: imagem visivelmente melhor, mas uma parada de 5 s.
- **Socorro após 2,5 s** (antes 8 s) num **worker de reserva** que só pega blocos atrasados.
- **Buffer de ~10 s** calculado pela taxa do vídeo.

Resultado: **vídeo HD 960p tocando sem travar.**

---

## 10. Pipelining (v0.10)

Cada worker passava metade do tempo parado esperando a rede. Agora mantém **2 pedidos em andamento**: decifra um bloco
enquanto o próximo viaja. A mecânica foi validada contra o Telegram no PC (pedidos simultâneos na mesma conexão,
respostas casadas pelo `msg_id`). No aparelho, o vídeo HD passou a ser servido a ~420 KB/s com só 3 workers, sem erros, e **tocou liso na TV**.

---

## 11. Workers adaptativos e o último ajuste do IGE (v0.11)

- **Workers adaptativos:** 3 normalmente, 6 quando o player espera. A primeira versão nunca voltava a 3: o critério
  ("fila de blocos prontos cheia") nunca se cumpria, porque o player do Roku consome tudo o que chega para o buffer dele.
  O critério certo foi "o player parou de esperar" (8 blocos seguidos entregues na hora). No aparelho: liga no início,
  desliga com folga, religa nos picos. Teto medido: ~580 KB/s.
- **IGE com passo de 6 blocos:** o encadeamento CBC calcula `D(E(y_{i+2})) xor y_i = q_{i+1}` no próprio passo. Ganho
  medido de 10% (42 µs por bloco, 371 KB/s por núcleo) — menor que o estimado, porque a concatenação de 6 pedaços pesa.
  Desde a primeira versão do player, a descriptografia ficou ~6x mais rápida (62 → 371 KB/s por núcleo).

---

## 12. Interface no estilo do Telegram (v0.12)

O skills.sh não tem nenhuma skill de interface para TV/Roku; foram aplicados princípios gerais de design (escala
tipográfica, paleta com papéis) e as regras de TV (margens de segurança, foco visível, texto para 3 m de distância).
O resultado imita o Telegram escuro: conversas com avatares coloridos à esquerda, mensagens em balões à direita, QR num
cartão branco com os passos, log técnico escondido numa modal (botão Replay) e menu no botão `*`. Círculos e cantos
arredondados, que o SceneGraph não oferece, saem de imagens geradas (círculo tingível e balões 9-patch).

No primeiro teste, o registro do app tinha sido apagado e o login recomeçou do zero, expondo dois pontos: a espera do
handshake sem explicação (corrigido com etapa e porcentagem na tela) e um QR gerado direto no DC da conta recusado pelo
celular como "token expirado", que não se repetiu na tentativa seguinte.

## 13. Navegação, pesquisa, fotos e áudio (v0.13)

Com a interface no lugar, o uso real mostrou o que faltava: a lista não se atualizava (era preciso reabrir o app para
ver um canal novo), não havia como saber a posição na lista nem pular rápido, não havia pesquisa, e fotos e áudios
apareciam só como texto.

- **Testar sem foto da TV.** O ECP do Roku tem `query/sgnodes/all`, que devolve a árvore de nós da tela com foco,
  visibilidade e, nas listas, `count` e `focusItem`. Com `keypress` pela rede, deu para testar navegação, pesquisa e o
  diálogo de saída daqui do PC, lendo o estado em vez de pedir foto.
- **« » não chegavam ao app.** A `MarkupList` usa essas teclas para paginar e nem sempre repassa a tecla. Em vez de
  brigar com ela, o app percebe quando o foco andou mais de um item sem ter sido ele e refaz o salto como 10 (ou 100,
  apertando duas vezes rápido). Em listas curtas a lista pula **e** ainda repassa a tecla quase 1 s depois; esse eco é
  ignorado.
- **Sair que não saía.** O primeiro diálogo de confirmação fechava, mas o app continuava aberto. O índice do botão
  passou a vir do próprio evento e o `main.brs` passou a observar o campo `exitApp` depois do `Show()`.
- **Voz do Telegram.** O player recusou o áudio de voz com "malformed data". Para não reinstalar a cada tentativa, o
  app ganhou um modo de teste pela rede (`/input?testAudio=1&url=...&fmt=...`) e o PC serviu arquivos gerados com
  ffmpeg. Resultado: Opus em OGG toca, **desde que o `streamFormat` seja `"ogg"`**; sem ele o Roku tenta adivinhar e
  falha. Opus em Matroska/WebM, MP3 e AAC também tocam; Vorbis em OGG, não.

## 14. Vídeos 5.1 sem som (v0.13.1 e v0.14)

Quem testou relatou três coisas: a tela travava ao sair do player, outro episódio não carregava, e às vezes o vídeo
tocava sem som. As duas primeiras eram o mesmo erro: uma mensagem de log da tarefa do player chegava depois de a
tarefa ser descartada e derrubava o app (no modo dev o Roku para no depurador, a tela congela); e o servidor de vídeo
anterior segurava a porta enquanto o próximo tentava abri-la.

O som deu mais trabalho. Os episódios mudos têm áudio **AAC 5.1**, e o stick não decodifica AAC multicanal. Lendo o
índice do arquivo pelo próprio servidor do app (com o player pausado) e passando no ffprobe, a diferença ficou clara:
5.1 nos mudos, estéreo nos outros. Um teste com sons sintéticos (voz no canal central, bipes nos da frente) tocado
na TV, um de cada vez, mostrou que só trocar o cabeçalho não adianta.

A saída foi não decodificar nada: em cada quadro AAC o primeiro elemento é o canal central, onde ficam os diálogos.
O app percorre esse elemento até o fim com as tabelas Huffman do padrão, troca o resto do quadro por elementos de
preenchimento e mantém o tamanho, de modo que o índice do MP4 continua valendo. Primeiro em Python (validado com
ffmpeg e ouvido na TV), depois em BrightScript com saída byte a byte igual. No stick custa ~1,5 ms por quadro.

Duas armadilhas na integração: ler o índice inteiro antes de liberar o vídeo atrasou todos os episódios (agora só o
começo de cada faixa é lido), e os blocos servidos do cache não pediam os próximos aos workers, parando o download.

---

## Próximos passos

1. Miniaturas de fotos e vídeos dentro dos balões; estéreo de verdade para 5.1 (hoje mono do centro).
2. `FILE_REFERENCE_EXPIRED` (mídia antiga de canais) e contas com senha em duas etapas (2FA/SRP).
3. Pesquisa global de conversas (hoje filtra só as já carregadas) e GIFs/figurinhas.

## Como o trabalho foi feito

- O mesmo código BrightScript roda no PC pelo interpretador `brs-node`, inclusive contra os servidores reais do
  Telegram, e cada peça (bigint, QR, inflate, IGE, servidor HTTP) foi validada contra uma referência em Python.
- No aparelho, o console de debug do Roku (porta 8085) e o protocolo de controle (ECP, porta 8060) permitem abrir o
  app e ler os logs pela rede; o dono do aparelho instala o pacote e descreve o que vê na TV.
- Tudo o que foi aprendido está em `memoria/` (fatos curtos) e `conhecimento/` (referência longa), indexado em
  `INDICE.md`.
