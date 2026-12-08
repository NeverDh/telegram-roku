---
name: feedback-tudo-nativo-roku
description: "o autor quer tudo nativo no Roku (sem servidor intermediário), foco em desempenho; testa no stick e manda foto da tela"
metadata:
  node_type: memory
  type: feedback
  modified: 2026-12-08
---

O autor rejeitou as arquiteturas com servidor (navegador remoto com Chromium, ponte Node+GramJS) e pediu a
reimplementação completa do MTProto no Roku. O critério dele é **desempenho** ("super performático, ver filme do Telegram").

**Why:** ele quer um app que rode sozinho no stick, sem PC ligado.

**How to apply:**
- Propor sempre a solução nativa primeiro; servidor só se ele pedir.
- Ser honesto sobre o que não dá (DRM, CSPRNG, limites do BrightScript) e medir antes de prometer.
- O retorno dele vem por foto da TV: colocar diagnóstico legível **na tela**, não só no console.
- Conversa em português. Ver [[project-mtproto-tv]].
