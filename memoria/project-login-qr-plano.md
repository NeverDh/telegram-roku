---
name: project-login-qr-plano
description: "Login por QR FUNCIONANDO no stick em 08/12/2026: TL ids, tabelas QR versão 1-10 nível M, inflate, chaves por DC, armadilhas previstas"
metadata:
  node_type: memory
  type: project
  modified: 2026-12-08
---

Plano decidido em 08/12/2026 para o passo seguinte de [[project-mtproto-tv]]:

**1. Gerador de QR (`roku/source/lib/qr.brs`)**: modo byte, nível M, versões 1-10, algoritmo do Nayuki
(drawFormatBits, drawVersion, drawCodewords, addEccAndInterleave, RS sobre GF(256) com polinômio 0x11D).
ECC M por bloco v1..10 = `10,16,26,18,24,16,18,22,22,26`; nº de blocos = `1,1,1,2,2,4,4,4,5,5`;
codewords brutos = `((16v+128)v+64 − alinhamento − versão)/8`. Formato: ECL M = 0, BCH 0x537, XOR 0x5412; versão (v≥7) BCH 0x1F25.
Conteúdo: `tg://login?token=` + base64url(token) sem `=`. Validar contra a lib Python `qrcode` (mesma máscara) e decodificar com OpenCV
(venv em scratchpad: `qrcode` + `opencv-python-headless`, já instalados em 08/12). Desenhar na Scene com `Rectangle` por módulo.

**2. Inflate (`inflate.brs`)**: RFC 1951 estilo puff.c (stored/fixed/dynamic), cabeçalho gzip (FLG extra/nome/comentário/crc),
sem checar CRC. Testar contra `zlib` do Python. Usado em `gzip_packed#3072cfa1` (dentro de rpc_result ou no topo).

**3. Robustez do MTProto**: `msgs_ack#62d6b459` para mensagens com seq ímpar; updates guardados em vez de ignorados
(detectar `updateLoginToken#564fe691`, hex LE `91e64f56`, em offset par); ping a cada ~30 s enquanto espera o scan;
`tcpRecvPacket` sem `IsConnected()` ([[roku-socket-connect]]); registro por DC (`authKey_<dc>`, `salt_<dc>`, `homeDc`, `authorized`),
migrando a chave antiga `authKey`+`dc`; toda chamada embrulhada em `invokeWithLayer(195, initConnection(...))`.

**4. Fluxo**: `auth.exportLoginToken#b7e085fe` (api_id, api_hash, except_ids vazio) →
`auth.loginToken#629f1980` (expires, token) → mostra QR e espera update/expiração → chama de novo →
`auth.loginTokenSuccess#390d5c5e` ou `auth.loginTokenMigrateTo#068e9916` (dc_id, token) → conecta no DC (handshake ~74 s se novo) →
`auth.importLoginToken#95ac5ce4`. `auth.authorization#2ea2c0d4`: flags; flags.1 → int; flags.0 → int; flags.2 → bytes; depois User
(ctor, flags, flags2, id long, flags.0 → access_hash, flags.1 → first_name). Já logado: `users.getUsers#0d91a548` com `inputUserSelf#f7c1b13f`.
Sair: `auth.logOut#3e72ba19`. `SESSION_PASSWORD_NEEDED` (2FA) → mostrar aviso; SRP fica para depois (PBKDF2 100k iterações é o risco).

**5. Credenciais**: `api_id`/`api_hash` do autor ficam em `roku/source/lib/config.brs` (segredo: não publicar o zip nem commitar sem cuidado).

**Estado em 08/12/2026**: 1-4 implementados. QR validado bit a bit contra a lib `qrcode` do Python (27 casos, v1/v4/v8, 8 máscaras);
inflate validado contra `zlib` (stored/fixo/dinâmico; 75 KB em 2,6 s no brs-node); diagnóstico com o núcleo novo OK contra o Telegram.
Credenciais configuradas em 08/12; no PC o `exportLoginToken` devolve token, o QR (v5) decodifica para `tg://login?token=…` e renova a cada 30 s.
**Stick, 08/12**: o QR lê do celular; a conta está no DC1; o 1º teste falhou com `AUTH_TOKEN_EXPIRED` na migração e QR
em laço por relógio defasado, ambos corrigidos (ver [[telegram-login-qr-armadilhas]]); zip novo aguardando teste.
**Login confirmado no stick em 08/12/2026**: QR no DC2 → migração para o DC1 (chave já salva, `importLoginToken` na hora)
→ "Conectado como <nome da conta> (DC1)"; o parse de `auth.authorization`/User (layer 195) funcionou. `homeDc`=1 e `loginDc`=1 no registro.
**Reabrir já logado funcionou (08/12).** Ainda não testado: logout (*), conta com 2FA, o parse de `auth.authorization`/User e a migração de DC.
Teclas na TV: OK = login/tentar de novo, * = sair da conta, Play = diagnóstico. No PC: `./test/run-local.sh login` desenha o QR no terminal.

**Why:** o trabalho foi interrompido para gravar a memória com o contexto cheio; isto evita redesenhar o plano.

**How to apply:** seguir a ordem 1→5, testando cada peça no PC ([[teste-brightscript-local]]) antes do stick.
