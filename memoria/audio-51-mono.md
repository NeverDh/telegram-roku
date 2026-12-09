---
name: audio-51-mono
description: "Roku stick não toca AAC 5.1 (vídeo mudo); o proxy converte para mono com o canal central sem decodificar. Validado no stick 09/12"
metadata:
  type: project
  modified: 2026-12-09
---

Relato de quem testou (09/12/2026): "o vídeo às vezes reproduz sem áudio". Causa medida: os episódios mudos têm
áudio **AAC-LC 5.1** e o stick não decodifica AAC multicanal (`audioFormat = "none"`); os estéreo tocam (`"aac"`).
Trocar só o cabeçalho para 1 ou 2 canais não funciona (silêncio, ouvido na TV).

Solução em `roku/source/lib/aac51.brs`: em cada quadro mantém só o 1º elemento (SCE = canal central, diálogos),
percorrido com as tabelas Huffman, e preenche o resto com FIL + END no **mesmo tamanho**; no moov troca 4 bytes
(6 → 1 canal). Validação: protótipo Python (`tools/aac51_prototipo.py`) com MD5 igual ao BrightScript; ffmpeg sem
erros; o autor ouviu o diálogo do episódio 5 inteiro, liso. Custo no stick ~1,5 ms/quadro (~40 ms por bloco).
Detalhes e números em `conhecimento/aac-51-para-mono.md`.

Duas armadilhas da integração: (1) ler o moov inteiro antes de liberar o vídeo atrasava todo episódio (22 s);
agora só o começo de cada trak; (2) servir do cache cru sem `src.schedule` parava os workers (40 s para começar).

**Why:** o objetivo do autor é assistir séries do Telegram na TV; episódios 5.1 tocavam mudos.

**How to apply:** áudio que o Roku não toca → primeiro medir `audioFormat` e o codec (ffprobe no `moov`, lido pelo
proxy com o player pausado); preferir mexer no bitstream mantendo tamanhos a recodificar. Medir custo no stick,
não no brs-node. Ver [[player-video-arquitetura]] e [[brightscript-armadilhas]].
