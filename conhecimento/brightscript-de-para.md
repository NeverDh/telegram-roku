# BrightScript: de-para e lições do MTProto TV

Referência para começar um projeto novo no Roku já sabendo o que funciona. Tudo aqui foi
**usado e testado** no MTProto TV (brs-node no PC + Roku real), salvo onde está marcado *(não verificado)*.
Armadilhas curtas: `memoria/brightscript-armadilhas.md`.

---

## 1. Linguagem: de (JS/C) para (BrightScript)

| Conceito | JS / C | BrightScript | Observação |
|---|---|---|---|
| Inteiro 32 bits | `int` | `x = 5` (Integer) | Overflow faz wrap |
| Inteiro 64 bits | `BigInt`/`int64_t` | `x& = 5&` (LongInteger) | Sufixo `&` em variável **e** literal |
| Divisão inteira | `a / b \| 0` | `a \ b` | Funciona em LongInteger; prefira a `>>` |
| Resto | `a % b` | `a mod b` | Funciona em LongInteger |
| Shift | `a >> n`, `a << n` | `a >> n`, `a << n` | **Só Integer 32 bits**; em LongInteger trunca |
| AND / OR bit a bit | `&`, `\|` | `and`, `or` | Bit a bit quando os operandos são inteiros |
| NOT bit a bit | `~a` | `not a` | |
| XOR | `a ^ b` | **não existe** → `(a or b) and not (a and b)` | |
| Hex literal | `0xBE7E8EF1` | `&hBE7E8EF1` | Acima de 0x7FFFFFFF vira Integer negativo |
| Array dinâmico | `[]` | `[]` (roArray) | `Push`, `Pop`, `Shift`, `Count()`, `Join` |
| Array pré-alocado | `new Array(n)` | `CreateObject("roArray", n, false)` | |
| Objeto/mapa | `{}` | `{}` (roAssociativeArray) | Chaves **sem diferenciar maiúsculas** |
| Método com `this` | `obj.f()` | `obj.f()` com `m` = obj | Dentro dele, `m` **não** é o componente |
| Escopo global | `globalThis` | `GetGlobalAA()` | Em Task/componente dá acesso a `.top` |
| Nome `m` | — | **reservado** | Nunca use `m` como variável, parâmetro ou índice de `for each` (o Roku não compila) |
| Parâmetro default | `f(x = 1)` | `function f(x = 1 as integer)` | |
| Exceções | `try/catch` | `try … catch e … end try` | Roku OS 9.4+; `e.message` |
| Número → string | `String(n)` | `n.ToStr()` / `Str(n)` | `Str` põe espaço na frente; Boolean sem `.ToStr()` confiável |
| Substring | `s.substr(i, n)` | `Mid(s, i + 1, n)` | **Base 1**; no Roku custa proporcional à posição (19 µs a 8 KB) |
| Fatiar em pedaços fixos | laço de `substr` | `hexChunks(s, 512)` (divisão ao meio) + `Mid` dentro dos pedaços | **Não** use `roRegex.MatchAll` para isso: 821 µs por resultado no stick |
| Busca | `s.indexOf(t)` | `Instr(1, s, t)` | Base 1; 0 = não achou |
| Nomes proibidos | — | `pos`, `rem`, `mod`, `type`, `string`, `right`… | `rem` vira comentário; `pos` é a função `Pos` |
| `continue` | `continue` | reestruturar com `if/else` | `continue for/while` não existe em firmwares antigos |
| Aleatório | `Math.random()` | `Rnd(0)` | Já semeado; `Randomize()` **não existe** |

## 2. Bytes e dados binários

| Precisa de | Use | Lição |
|---|---|---|
| Buffer de bytes | `roByteArray` | `ba[i]` lê 0..255; **gravar LongInteger dá 0**: use `CInt()` |
| Hex ↔ bytes | `ba.FromHexString(h)` / `ba.ToHexString()` | Nativo e rápido; a saída é MAIÚSCULA (use `LCase`) |
| Fatiar bytes | `FromHexString(Mid(hex, i*2+1, n*2))` | Mais rápido que loop byte a byte |
| Concatenar | `ba.Append(outro)` | |
| Texto ↔ bytes | `FromAsciiString` / `ToAsciiString` | Strings são UTF-8 por dentro |
| Base64 | `ToBase64String` / `FromBase64String` | Base64url: trocar `+/` por `-_` e tirar `=` *(não verificado)* |
| Pré-alocar | `ba[n-1] = 0` | Necessário antes de `socket.Receive(ba, 0, n)` |
| Inteiros LE no fio | `tlInt`/`tlLong` em `tl.brs` | Montar byte a byte com `and 255` e `\ 256` |

## 3. Criptografia nativa (rápida) vs. feita à mão

| Primitivo | Nativo? | Como |
|---|---|---|
| SHA-1 / SHA-256 | Sim, `roEVPDigest` | `Setup("sha256")`, `Process(ba)` → hex |
| AES (ECB/CBC/CTR) | Sim, `roEVPCipher` | `Setup(encrypt, "aes-256-ecb", keyHex, ivHex, 0)`; `Update(bloco)` devolve 16 bytes por chamada |
| AES-IGE | **Não** (`aes-256-ige` falha no stick) → `crypto.brs` | Versão rápida com 1 `Update` CBC por bloco + `q` em lote: 332 KB/s por núcleo. Ver `conhecimento/aes-ige-no-roku.md` |
| HMAC | `roHMAC` existe *(não verificado)* | |
| RSA / DH / bigint | Não → `bigint.brs` | Limbs de 30 bits, Montgomery FIOS, janela de 4 bits |
| Fatoração 64 bits | Não → `mtFactorPQ` | Pollard-Brent com Montgomery escalar de 3 limbs |
| CSPRNG | **Não existe** | UUIDs v4 + relógio + `Rnd` num pool SHA-256 (`randomBytes`) |
| TLS / HTTPS | Sim, `roUrlTransfer` | `SetCertificatesFile("common:/certs/ca-bundle.crt")` *(não usado aqui)* |
| gzip/inflate | **Não existe** | Precisa escrever (em andamento no projeto) |

**Regra de desempenho:** tudo que roda em loop BrightScript custa caro; tudo que é chamada nativa
(`roEVP*`, `FromHexString`, `Mid`, `Append`) é barato. Empurre trabalho para as chamadas nativas.

## 4. Rede

| Precisa de | Use | Lição |
|---|---|---|
| TCP bruto | `roStreamSocket` + `roSocketAddress.SetAddress("ip:porta")` | No Roku real o assíncrono fica em `eInProgress`; **gravável = conectado**; bloqueante conecta em ~200 ms (`memoria/roku-socket-connect.md`) |
| Ler do socket | `GetCountRcvBuf()` + `Receive(ba, 0, n)` | Acumular num buffer e montar os pacotes |
| Esperar evento | `wait(ms, port)` com `NotifyReadable(true)` | Só dentro de Task (nunca na thread de render) |
| Detectar queda | `IsException()` + timeout | **Não** confiar em `IsConnected()` |
| HTTP/HTTPS | `roUrlTransfer` | Tem TLS, redirects e cookies prontos *(não usado aqui)* |
| UDP | `roDataGramSocket` | *(não usado)* |

## 5. Threads e UI (SceneGraph)

| Conceito | No Roku |
|---|---|
| Thread de trabalho | Componente `extends="Task"`, `m.top.functionName = "run"`, `control = "RUN"` |
| Mensagem worker → UI | Campo de interface + `observeField`; `alwaysNotify="true"` para repetir valores iguais |
| Incluir libs na Task | `<script uri="pkg:/source/lib/x.brs" />` no XML da Task |
| Tela | `Scene` com nós `Label`, `Rectangle`, `Poster` (imagem por URL), `Video` (HLS/MP4/DASH nativo) |
| Texto multilinha | `Label` com `wrap="true"`; limitar a ~20 linhas para não cortar em FHD |
| Controle remoto | `onKeyEvent(key, press)`: `OK`, `back`, `options` (\*), `up/down/left/right`, `play`, `rewind`, `fastforward` |
| OK que seleciona item de lista | O `itemSelected` dispara **e o mesmo OK ainda sobe** ao `onKeyEvent` da cena; se o observer trocou de tela (ex.: abriu o vídeo), o OK cai no handler da tela nova. Ignore OK por ~800 ms após a troca (`roTimespan`) |
| Persistência | `roRegistrySection` (pequeno; chave e salt cabem); arquivos em `tmp:/` e `cachefs:/` |
| JSON | `ParseJson(ReadAsciiFile("pkg:/x.json"))` | Nativo e rápido (256 KB em ~60 ms): ótimo para tabelas/schemas grandes |
| Lista rolável | `MarkupList` + componente de item próprio (`itemComponentName`, campo `itemContent`) | Ver `components/ChatItem.*` |
| Hora | `roDateTime.AsSeconds()` pode estar defasado (~30 s visto): sincronize com o servidor |
| Resolução | `ui_resolutions=fhd` no manifest → coordenadas 1920×1080 |

## 6. Toolchain

| Tarefa | Comando |
|---|---|
| Validar sintaxe/escopo | `bsc --rootDir roku --createPackage false` |
| Rodar no PC (TCP real) | `brs-cli main.brs libs…` com Node 20+ (`memoria/teste-brightscript-local.md`) |
| Empacotar e instalar | `./deploy.sh` (zip + `curl --digest` em `http://IP/plugin_install`) |
| Log do aparelho | `telnet IP_DO_ROKU 8085` (ou `nc`); erros de compilação aparecem aqui com arquivo e linha |
| Abrir o app sem controle | `curl -d '' http://IP_DO_ROKU:8060/launch/dev` (ECP, sem senha) |
| Feedback do usuário | Diagnóstico **na tela** (o autor manda foto) |

## 7. Desempenho medido no stick do autor (o brs-node no PC tem custos relativos MUITO diferentes)

| Operação | Roku | Técnica que fez caber |
|---|---|---|
| modexp 2048 bits, expoente 256 bits | ~20 s | Limbs 30 bits, FIOS, janela 4 bits, R² pré-calculado, expoente curto |
| modexp 2048 bits, e = 65537 | ~2 s | — |
| Fatorar 63 bits (pq) | ~12-22 s | Montgomery escalar desenrolado (sem arrays) |
| Ping criptografado (ida e volta) | 215-480 ms | o custo é a rede |
| AES-IGE decifrar | 46 µs/bloco de 16 B = 332 KB/s por núcleo | `Mid` só em strings pequenas (`hexChunks`); ver `aes-ige-no-roku.md` |
| 4 Tasks em paralelo | ~4x de 1 Task | cada Task roda num núcleo |
| `Mid` 32 chars em string de 8 KB / 1 KB | 19 µs / 4 µs | cortar em pedaços pequenos antes |
| `roRegex.MatchAll` (milhares de resultados) | 821 µs por resultado | **não usar** para fatiar |
| AES nativo (`Update` 64 B) | 3 µs | — |

Lições:
- No Roku o custo é **número de operações interpretadas** e, principalmente, **operações de string em strings grandes**.
  Diminua laços (limbs maiores, expoente menor, pré-cálculo) e mantenha strings pequenas.
- **Meça no aparelho** antes de otimizar (microbenchmark por operação, `OpsBenchTask`): o simulador engana.
- Para vazão, use **várias Tasks** (núcleos) e passe dados grandes por `tmp:/`.

## 8. E se o próximo projeto for um navegador em BrightScript?

O que já dá para reaproveitar e o que falta, pensando num navegador **nativo** (sem servidor):

| Peça | Situação |
|---|---|
| Buscar páginas (HTTP/HTTPS) | Pronto no SDK: `roUrlTransfer` (com TLS) numa Task |
| Imagens | `Poster` carrega JPG/PNG direto da URL |
| Vídeo | `Video` toca MP4/HLS/DASH nativo, ótimo para links diretos |
| Descompressão | `roUrlTransfer` deve lidar com gzip do HTTP *(não verificado)*; para outros casos, o inflate deste projeto |
| Tokenizador HTML + DOM | Escrever (Mid/Instr sobre strings; viável) |
| CSS | Só um subconjunto (cores, fontes, display block/inline, margens); cascata completa é cara |
| Layout | Escrever: fluxo de blocos + quebra de linha; posicionar `Label`/`Poster`/`Rectangle` |
| Navegação | Foco por links (setas + OK); `KeyboardDialog` para URL |
| JavaScript | **Inviável de forma útil**: um interpretador JS em BrightScript seria lento demais para os sites modernos |

Conclusão prática: um navegador nativo em BrightScript é viável como **modo leitura / HTML sem JS**
(notícias, Wikipédia, páginas simples, links diretos de vídeo). Sites que dependem de JS (SPAs, Telegram
Web, YouTube) só funcionam via renderização remota, que foi descartada neste projeto.

## Arquivos de referência no repo

- `roku/source/lib/bigint.brs`: aritmética de precisão arbitrária reutilizável (RSA, DH).
- `roku/source/lib/crypto.brs`: bytes, hashes, AES-IGE, aleatório.
- `roku/source/lib/tl.brs`: leitor/escritor binário little-endian (serve para qualquer protocolo binário).
- `roku/source/lib/transport.brs`: TCP robusto com diagnóstico, base para qualquer protocolo sobre socket.
- `roku/components/MtprotoTask.*`: modelo de Task com log para a tela.

## Inspecionar a tela do Roku pela rede (sem foto)
- `curl http://IP:8060/query/sgnodes/all` (app de desenvolvedor ativo) devolve a árvore de nós com `focused="true"`,
  `visible`, e nas listas `count` e `focusItem`: dá para testar navegação com `curl -d '' IP:8060/keypress/<Tecla>`
  (Rev, Fwd, Play, Info = *, Select, Back, Left...) e conferir o estado sem o usuário mandar foto.
- Diálogos (`m.top.dialog`) aparecem como nó raiz próprio (`StandardKeyboardDialog`).
- `MarkupList` trata « » (Rev/Fwd) como página por conta própria e nem sempre repassa a tecla ao `onKeyEvent`.

## Formatos de áudio no stick (medido 08/12/2026 com o teste via ECP)
| Arquivo | streamFormat | Resultado |
|---|---|---|
| MP3 | `mp3` | toca |
| AAC em MP4/M4A | `mp4` | toca |
| **Opus em OGG** (voz do Telegram) | **`ogg`** | **toca**; sem streamFormat → `malformed data` (código -5) |
| Opus em Matroska / WebM | `mka`, `mkv` ou vazio | toca |
| Vorbis em OGG | vazio | `malformed data` (não testado com `ogg`) |
| AAC estéreo (MP4/M4A) | `mp4` | toca |
| **AAC 5.1 (6 canais)** | `mp4` | **não toca** (`malformed data`); no nó Video o vídeo toca **mudo** (`audioFormat = "none"`) — medido 09/12. O app converte para mono: `conhecimento/aac-51-para-mono.md` |
- Também toca de `tmp:/arquivo` (não só HTTP).
- **Ler um arquivo que o app está tocando, do PC:** o proxy escuta em todas as interfaces, então
  `curl -r INICIO-FIM http://IP_DO_ROKU:8899/video` (porta da reprodução atual: 8899..8908) traz qualquer trecho; o
  `moov` no fim + `ffprobe` dizem os codecs. Pedir pelo PC interrompe a conexão do player (ele refaz sozinho).
- **Teste de formato sem reinstalar:** o app aceita `curl -d '' "IP:8060/input?testAudio=1&url=<URL codificada>&fmt=<streamFormat>&local=0|1"`
  (`local=1` baixa para `tmp:/` antes); o estado sai no console como `[teste] estado=...`. Servir arquivos do PC com
  suporte a Range (o `http.server` do Python não tem; usei um script de ~30 linhas).
