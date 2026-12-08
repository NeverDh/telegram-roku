---
name: reference-telegram-rsa-dc
description: "Chave RSA de produção do Telegram (fp d09d1d85de64fd85) vem do tdesktop; as do Telethon v1 estão velhas; IPs dos DCs e primo DH"
metadata:
  node_type: memory
  type: reference
  modified: 2026-12-08
---

- **Chave RSA de produção**: fingerprint `0xd09d1d85de64fd85` (no fio `85fd64de851d9dd0`), n começa com `e8bb3305…`.
  Fonte: `telegramdesktop/tdesktop` → `Telegram/SourceFiles/mtproto/mtproto_dc_options.cpp`. As chaves do Telethon v1
  (`telethon/crypto/rsa.py`) **não** incluem essa: não usar como fonte.
- **DCs (tdesktop)**: 1 `149.154.175.50`, 2 `149.154.167.51` (alt `95.161.76.100`), 3 `149.154.175.100`, 4 `149.154.167.91`, 5 `149.154.171.5`; porta 443.
- **Primo DH**: o servidor devolve o primo conhecido `c71caeb9…fcc5b` (conferido ao vivo); o app aborta se vier outro.
- Docs do protocolo: https://core.telegram.org/mtproto (auth_key, RSA_PAD, mensagens 2.0, TL schema).

**Why:** usei primeiro as chaves do Telethon e nenhuma batia com o fingerprint do servidor.

**How to apply:** chave nova ou DC novo, conferir no tdesktop. Código em `roku/source/lib/rsakeys.brs` e `mtproto.brs` ([[project-mtproto-tv]]).
