# Áudio AAC 5.1 no Roku: conversão para mono sem decodificar

## O problema (medido em 09/12/2026 num Roku stick)

O Roku stick **não decodifica AAC multicanal**. Um MP4 com áudio AAC-LC 5.1 toca **mudo**: o nó `Video` mostra
`audioFormat = "none"` (num vídeo estéreo é `"aac"`). Teste direto: o mesmo som em AAC estéreo toca; em AAC 5.1 dá
`malformed data`. Muitos episódios de séries no Telegram são 5.1.

- `availableAudioTracks` vem **vazio também em vídeo com som** (MP4 via HTTP): não serve para diagnóstico.
- Trocar só o cabeçalho (dizer "1 canal" ou "2 canais") não funciona: silêncio (testado ouvindo a TV).
- Decodificar 5.1 e misturar em estéreo em BrightScript: milhares de vezes lento demais (IMDCT de 6 canais).

## A solução: só o canal central, mesmo tamanho

Num quadro AAC-LC com `channelConfiguration = 6`, os elementos vêm sempre na ordem **SCE (centro)**, CPE (frente
esq./dir.), CPE (traseiros), LFE, END. O centro carrega quase todos os diálogos.

Para cada quadro (`roku/source/lib/aac51.brs`):

1. Percorre o SCE até o fim **sem decodificar o som**: `ics_info`, `section_data`, fatores de escala (Huffman),
   `pulse`/`tns`, e os códigos espectrais (Huffman + bits de sinal + escapes do livro 11) só para achar onde acaba.
2. Depois do SCE escreve elementos **FIL** (preenchimento) até ocupar o resto e fecha com **END**. Só os bits de
   controle mudam: cabeçalho de cada FIL, 1º byte do payload = 0 (`EXT_FILL`) e o END. O resto do payload fica como
   estava (o decodificador pula pela contagem). Zerar o quadro inteiro custava 2/3 do tempo.
3. O quadro fica com **o mesmo tamanho em bytes**, então `stsz`/`stco`/`stsc` continuam válidos e o seek funciona.
4. No moov só mudam 4 bytes: `mp4a.channelcount` (6 → 1) e o `AudioSpecificConfig` (`channelConfiguration` 6 → 1).

Quadro que não dá para percorrer (bitstream estranho) vira um SCE mudo de 29 bits (`max_sfb = 0`) + FIL + END;
o contador aparece no log como "mudos".

## No proxy

- `aacPrepare(src)` (antes de liberar o vídeo): acha o `moov` e lê **só o começo de cada trak** (64 KB: `hdlr` +
  `stsd`). A faixa de áudio inteira (tabelas `stsz/stco/stsc`) só é lida se for AAC-LC 5.1. Ler o moov todo
  (2,5 MB num episódio) atrasava o início de **todo** vídeo: 22 s em vez de 8 s.
- `proxyBlock` → `aacFixBlock`: converte no lugar os quadros inteiros dentro do bloco de 128 KB; quadros que cruzam a
  borda são montados com o bloco vizinho (`proxyRange`) e guardados em `src.aacX` para o outro lado.
- `proxyRaw` guarda até 40 blocos crus. **Ao servir do cache, chama `src.schedule(off + 128 KB)`**: senão os workers
  param de baixar e o player espera (medido: 40 s para começar).

## Números no stick

| | Resultado |
|---|---|
| Custo da conversão | ~1,5 ms por quadro, ~40 ms por bloco de 128 KB (~6% de um núcleo) |
| Índice da faixa (45 min, 105.739 quadros) | ~2 s |
| Início do episódio 5.1 | ~10 s (estéreo: ~8 s, igual a antes) |
| Quadros mudos (fallback) | 0 |

No PC (brs-node) a conversão parece 3–5x mais cara do que no stick: medir sempre no aparelho.

## Como testar

- `AAC51_IN=trecho.mp4 ./test/run-local.sh aac51`: roda o mesmo caminho do proxy e imprime o MD5 da saída.
- `python3 tools/aac51_prototipo.py trecho.mp4 saida.mp4` gera o MD5 de referência (tem que ser igual) e
  `ffmpeg -i saida.mp4 -f null -` não pode reclamar.
- Trecho de um episódio que o app está tocando: o proxy escuta em todas as interfaces; com o player **pausado**,
  `curl -r INICIO-FIM http://IP_DO_ROKU:PORTA/video` (porta no console: "Servidor de vídeo em 127.0.0.1:89xx").
- Tabelas Huffman e de bandas: `tools/gen_aac_tables.py` a partir do `aactab.c` do FFmpeg (valores da ISO 14496-3).

## Limites

- Só AAC-LC (`object type 2`) com `channelConfiguration 6`, em MP4 com `stco` (arquivos < 4 GB). MKV não.
- Mono do centro: diálogos ficam; trilha e efeitos que estão só nos lados ficam mais baixos.
