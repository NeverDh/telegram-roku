---
name: brightscript-armadilhas
description: "Armadilhas de BrightScript que passam no bsc e quebram em runtime: sem xor, LongInteger em roByteArray vira 0, `pos` reservado, >> trunca para 32 bits…"
metadata:
  node_type: memory
  type: project
  modified: 2026-12-08
---

Cada uma custou uma rodada de depuração no MTProto TV ([[project-mtproto-tv]]):

- **Não existe `xor`**: `a xor b` não dá erro de sintaxe no brs-node e devolve lixo. Use `(a or b) and not (a and b)` (bit a bit em Integer).
- **LongInteger gravado em `roByteArray` vira 0**: sempre `ba[i] = CInt(x&)` / `ba.Push(CInt(x&))`.
- **`>>` em LongInteger trunca para 32 bits**: use `\` (divisão inteira) e multiplicação em vez de shift para valores de 64 bits.
- **`pos` é palavra reservada** (função `Pos`), inclusive como nome de variável; usei `bp`/`ofs`.
- **`rem` inicia comentário** (como `'`): `rem = 5` vira comentário silencioso. **`mod` é operador**: não use `obj.mod`.
  Evite também nomes de funções nativas (`right`, `left`, `type`, `string`) como variáveis.
- **`continue for/while`** não existe em firmwares antigos: reestruture com `if/else`.
- **`Randomize()` não existe**; `Rnd()` já vem semeado. Não há CSPRNG: misturar `roDeviceInfo.GetRandomUUID()` + relógio num pool SHA-256.
- **Boolean `.ToStr()`** não é confiável entre firmwares: helper `if b then "true" else "false"`.
- **`m` dentro de função chamada como método** (`obj.tick()`) é o AA do objeto, não o do componente: use `GetGlobalAA().top`.
- **`for c& = 1 to 50`**: evite LongInteger como variável de `for`; use Integer e converta.
- **`Int()` e `Fix()` devolvem Integer de 32 bits** (saturam em 2147483647); conversão double→LongInteger é imprecisa no brs-node.
- **Multiplicação LongInteger estoura com wrap silencioso** (não dá erro): limbs de 30 bits mantêm `a*b + m*n + carry` < 2^62.
- **`m` não pode ser variável** (nem `for each m in`, nem parâmetro): é o escopo do componente. O Roku recusa na compilação
  ("For-Each index variable must be 'dynamic' type" + Syntax Error) e o app **fecha logo depois do ícone**; brs-node e bsc aceitam.
- **brs-node: `roEVPCipher.Process` em ECB devolve invalid**; use `Update` (sem padding dá todos os blocos). No Roku os dois funcionam.
- **`uiSet` com valor não-string**: comparar Boolean com "" dá Type Mismatch; separe a checagem por campo.
- **`Val()` é float de precisão simples**: números acima de ~16 milhões perdem precisão; use `parseLong()` (util.brs).
- **Dados grandes entre Tasks**: roByteArray não passa por campo de nó; grave em `tmp:/` (`WriteFile`/`ReadFile`).
- **Não use nomes de funções nativas como variável** (`left`, `right`, `mid`, `type`…): renomeie por precaução.
- **Variável com nome de função do escopo** (ex.: `main` com `Main()` em source/): o bsc acusa BS1104; renomeie sempre.
- **`Mid()` em string grande é caro no Roku** (~19 µs para 32 chars numa string de 8 KB; cresce com a posição): para fatiar
  muitos pedaços, corte em pedaços pequenos por divisão ao meio (`hexChunks`) e faça `Mid` só dentro deles.
- **`roRegex.MatchAll` é lentíssimo no Roku** (821 µs por resultado ao gerar milhares): no brs-node parece ótimo, no stick não.
- **`CreateObject("roArray", n, false)` não cresce**: `Push` além de n é ignorado e cada vez imprime um erro no console
  (encheu 4 MB de log e falseou um benchmark). Use `true` se não tiver certeza do tamanho.
- `try/catch` só a partir do Roku OS 9.4.
- **Observador de Task depois de soltar a Task** (09/12): `m.proxy = invalid` com evento ainda na fila (`logLine`)
  → callback faz `m.proxy.logLine` em invalid → erro de runtime. **Em modo dev o app para no Micro Debugger (porta
  8085) e a tela congela**, sem fechar — parece "travou". Regra: `unobserveField` antes de soltar a referência, ler o
  valor por `ev.getData()` e conferir `m.x.isSameNode(ev.getRoSGNode())`. Para tirar a TV do debugger: ECP `keypress/Home`.
- **Porta do servidor local por reprodução**: o proxy anterior pode segurar a porta enquanto espera um bloco; cada
  vídeo usa uma porta nova (8899..8908) e o `Listen` tenta por 3 s.
- **Relógio do Roku não é confiável** (vi ~30 s de defasagem): para protocolos com tempo, use a hora do servidor.

**Why:** o `bsc` (BrighterScript) e o brs-node não pegam nenhum desses (o caso do `m` quebrou o app no stick em 08/12); o erro aparece como resultado errado, não como exceção.

**How to apply:** ao escrever código numérico/binário, conferir esta lista e testar contra Python no brs-node antes de mandar pro stick.
