# Memory Index

- [project-mtproto-tv](project-mtproto-tv.md) — Telegram nativo em BrightScript: login QR, chats, conversa e vídeo funcionando no stick (08/12); teclas e próximos passos
- [player-video-arquitetura](player-video-arquitetura.md) — Player: 8 workers x 64 KB → HTTP local 127.0.0.1:8899 → Video; IGE 332 KB/s/núcleo; HD 960p liso sem travar (3 workers x 128 KB + reserva, buffer ~10 s); HD liso; IGE 371 KB/s/núcleo; workers adaptativos 3↔6 (teto ~580 KB/s)
- [ui-layout-telegram](ui-layout-telegram.md) — Interface estilo Telegram p/ TV: paleta, balões 9-patch, menu/log, rolagem, « » 10/100, busca (Play), refresh 30 s
- [project-login-qr-plano](project-login-qr-plano.md) — Login QR funcionando (conta no DC1): TL ids, tabelas QR nível M, inflate, acks, chaves por DC
- [telegram-login-qr-armadilhas](telegram-login-qr-armadilhas.md) — **EM ABERTO: QR direto no DC1 dá "auth token expired" no celular**; tempo: token de migração vence no handshake; relógio defasado; bad_msg 16/17 → reenviar zerando lastMsgId
- [tl-parser-generico](tl-parser-generico.md) — Parser TL guiado pelo api.tl (layer 237): regenerar schema, mtLayer igual, tlTrue, r.fail
- [brightscript-armadilhas](brightscript-armadilhas.md) — `m` reservado, sem xor, LongInteger em roByteArray vira 0, Mid caro em string grande, regex lento, Val impreciso…
- [roku-socket-connect](roku-socket-connect.md) — Connect assíncrono fica em eInProgress (gravável = conectado); IsReadable do listen socket mente
- [teste-brightscript-local](teste-brightscript-local.md) — brs-node (Node 24) + bsc no PC; console 8085 e ECP do Roku IP_DO_ROKU; o autor instala o zip
- [ref telegram-rsa-dc](reference-telegram-rsa-dc.md) — RSA de produção fp d09d1d85de64fd85 (tdesktop, não Telethon); IPs dos DCs; primo DH
- [fb tudo-nativo-roku](feedback-tudo-nativo-roku.md) — o autor quer tudo nativo no Roku, sem servidor; foco em desempenho; feedback por foto/console
- [fb base-no-repo](feedback-base-no-repo.md) — Gravar todo aprendizado no repo (memoria/, conhecimento/, INDICE.md) na hora e antes de compactar
- [audio-51-mono](audio-51-mono.md) — Roku não toca AAC 5.1 (mudo); proxy converte para mono (canal central) sem decodificar; ~1,5 ms/quadro
