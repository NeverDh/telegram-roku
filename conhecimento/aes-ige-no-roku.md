# AES-256-IGE rápido no Roku (BrightScript)

O Telegram cifra toda mensagem MTProto com AES-256-IGE. O Roku **não tem IGE nativo** (`roEVPCipher.Setup("aes-256-ige")`
falha, testado no stick), só ECB/CBC/CFB/OFB. Vídeo exige decifrar centenas de KB/s, então o IGE é o gargalo do player.
Código: `roku/source/lib/crypto.brs` (`aesIge` = versão simples, `aesIgeDecryptFast` = versão rápida, usada em pacotes > 4 KB).

## A matemática

IGE decifrar, com cifrado `y_i`, claro `x_i` e iv = `y_{-1} || x_{-1}`:

```
x_i = D(y_i xor x_{i-1}) xor y_{i-1}
```

Definindo `z_i = y_i xor x_{i-1}`:

```
x_i     = D(z_i) xor y_{i-1}
z_{i+1} = D(z_i) xor q_i        com  q_i = y_{i+1} xor y_{i-1}
```

- **"D(z) xor v" é exatamente um bloco de AES-CBC decifrar** com v como bloco anterior. Então um único
  `Update` de 64 bytes num decifrador CBC configurado **uma vez** recebe `[y_{i-1}, z_i, q_i, z_i]` e devolve
  `[lixo, x_i, lixo, z_{i+1}]`: o próprio encadeamento do CBC faz os dois XORs.
- **`q` depende só do cifrado**, então sai em lote: CBC decifrar de `[y_{i-1}, E(y_{i+1})]` dá, no 2º bloco,
  `D(E(y_{i+1})) xor y_{i-1} = q_i`. Monta-se a sequência entrelaçada `[V_0, E(U_0), V_1, E(U_1), …]` com `E(U)` vindo
  de um ECB cifrar em lote; as saídas ímpares são os `q`.
- **Não dá para eliminar o passo por bloco**: decifrar IGE precisa de D com realimentação da *saída*, e nenhum modo
  nativo faz isso (CBC realimenta a entrada; CFB/OFB usam E). Revisado várias vezes: 1 passo interpretado a cada
  16 bytes é o piso. O que dá para otimizar é o custo desse passo.

## O que custa no Roku (medido no stick, 08/12/2026, `OpsBenchTask` no botão ↺)

| Operação | µs |
|---|---|
| `Mid` de 32 chars numa string de **8 KB** | **18-19** (cresce com o tamanho/posição) |
| `Mid` de 32 chars numa string de **1 KB** | **4** |
| concatenar 4 x 32 chars | 5-6 |
| `roEVPCipher.Update` 64 ou 128 B (o AES em si) | 3 |
| `ToHexString` 64/128 B | 2-3 |
| `FromHexString` 64 B | 1 |
| `Push`, laço vazio | ~0-1 |
| **`roRegex.MatchAll` (por resultado, gerando milhares)** | **821** (no brs-node parecia ótimo: no stick, inútil) |

O AES é barato; quase todo o custo era **fatiar texto** com `Mid` em strings grandes.

## Evolução (stick, por núcleo)

| Versão | µs/bloco | KB/s por núcleo |
|---|---|---|
| Laço por byte (XOR em BrightScript) | — | ~40 (estimado) |
| 2 `Setup` + 2 `Process` por bloco | ~250 | ~62 |
| 1 `Update` por bloco, fatias de 8 KB (`Mid` grande) | ~120 (57 passo + 64 q) | ~83 |
| Fatiar com `roRegex.MatchAll` | 5081 | 3 (descartado) |
| **`hexChunks` (pedaços de 512 chars) + `Mid` só em strings pequenas** | **46** | **332** |
| **+ passo de 6 blocos que já devolve o `q` seguinte (v0.11)** | **42** | **371** (+10%; estimativa era 25-30%: a concatenação de 6 pedaços custa mais) |

Como fica hoje (`aesIgeDecryptFast`):
1. `hexChunks(data.ToHexString(), 512)`: corta o hex em pedaços de 16 blocos por **divisão ao meio**
   (cada corte é barato; total O(n log n)).
2. Por pedaço: `win = último bloco do pedaço anterior + pedaço + 1º bloco do próximo`; `q` do pedaço com um
   `e.Update` (ECB) e um `d.Update` (CBC) contínuos, entrelaçando com `Mid` em strings de ~0,5-1 KB.
3. Passo por bloco: `inp.FromHexString(Mid(win) + z + Mid(qo) + z)` → `c.Update(inp).ToHexString()` →
   `Mid(o, 33, 32)` (x) e `Mid(o, 97, 32)` (próximo z). Tudo em strings pequenas.

## Paralelismo

Tasks rodam em núcleos separados e escalam quase linearmente (benchmark no stick: 1/3/4 Tasks = 83/248/318 KB/s com a
versão de 83 KB/s). Com 332 KB/s por núcleo, o teto teórico com 4 núcleos passa de 1 MB/s; aí o limite tende a ser a
rede e a CPU que sobra para o player apresentar os quadros.

## Lições gerais

- Medir **no aparelho**: o brs-node é JavaScript, com custos relativos completamente diferentes (lá o `Update` domina,
  no Roku é o `Mid`; lá o regex é rápido, no Roku é 200x pior).
- Correção sempre conferida contra a versão simples (`aesIge`) em vários tamanhos e contra tráfego real do Telegram.
