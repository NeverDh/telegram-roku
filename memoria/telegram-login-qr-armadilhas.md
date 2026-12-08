---
name: telegram-login-qr-armadilhas
description: "EM ABERTO: QR no DC1 dá auth token expired no celular. Tempo no Roku+Telegram: token de migração vence no handshake (AUTH_TOKEN_EXPIRED), relógio defasado, bad_msg 16/17 com reset de lastMsgId; conta no DC1"
metadata:
  node_type: memory
  type: project
  modified: 2026-12-08
---

Primeiro teste real no stick (08/12/2026): o QR foi lido pelo celular da TV sem problema e o Telegram respondeu
`auth.loginTokenMigrateTo` para o **DC1** (a conta do autor mora no DC1). Dois problemas apareceram:

1. **`AUTH_TOKEN_EXPIRED` no `auth.importLoginToken`**: o token de migração vale poucos segundos e o handshake no DC1
   (sem chave ainda) levou 55 s no Roku. Correção: se der `AUTH_TOKEN_EXPIRED`, continuar no DC novo (a chave agora existe)
   e gerar QR lá; o próximo scan devolve `auth.loginTokenSuccess` direto. O DC é salvo em `loginDc` no registro e o QR
   passa a começar por ele (`mtLoginDc()`, padrão 2).
2. **Relógio do Roku defasado** (~30 s): `expires - agora` dava 0 e o app re-exportava o token em laço. Correção: todo
   pacote recebido corrige `s.timeOffset` com a hora do servidor (32 bits altos do `msg_id`, bytes 20-23 do texto claro),
   espera mínima de 5 s, e o QR só é redesenhado quando o token muda.

3. **`bad_msg_notification` 16/17 (msg_id no passado/futuro)** apareceu no stick ao reabrir conversa: o `timeOffset` salvo no
   handshake ficou velho (o Roku acertou o relógio depois). Correção (08/12): em 16/17 reenviar, **zerando `s.lastMsgId`**
   (senão o msg_id novo continua "depois" do que estava no futuro e falha de novo), e gravar o offset corrigido no registro
   quando mudar mais de 5 s. Teste: `./test/run-local.sh clock` (simula relógio errado).

4. **Atualização 08/12 19:53**: depois de reinstalar, o app abriu **já logado** ("Conectado como <nome da conta>", chave do DC1
   reaproveitada); alguma das tentativas seguintes funcionou, sem saber qual. Se voltar a falhar ao logar do zero,
   retomar as hipóteses abaixo. **Antes (08/12, fim do dia)**: o registro do app no Roku foi apagado (sessão e chaves perdidas; provável remoção
   antes de reinstalar) → login do zero: handshake DC2 67 s ("Conectando..." parado na tela: corrigido no zip de
   `dist/`, ainda não instalado, que mostra "Preparando conexão segura" com etapa e %), 1º scan ok, migração para o DC1
   (handshake 50 s), `AUTH_TOKEN_EXPIRED` no import (esperado), QR novo no DC1 renovando a cada 30 s... e **o celular
   respondeu "auth token expired" ao escanear o QR do DC1**; depois de 15 min o app logou "Tempo esgotado".
   O caminho "QR gerado direto no DC1" **nunca tinha sido validado** (o login que funcionou antes foi via import com a
   chave do DC1 já existente). Hipóteses a investigar:
   (a) a conexão do DC1 ficou com `s.inited = true` mesmo com o `invokeWithLayer(initConnection(importLoginToken))`
       tendo voltado erro — talvez o initConnection não tenha valido e o export seguinte rodou sem layer/app;
       teste: reabrir sessão nova no DC1 (`mtOpen`) antes do export, ou só marcar `inited` com resultado sem erro;
   (b) o token exibido estar vencido na hora do scan (QR só troca a cada 30 s; mostrar contagem regressiva/renovar antes);
   (c) cada export novo invalidar o anterior.
   Próximo passo: OK na tela de login reinicia o fluxo (agora começa direto no DC1, `loginDc`=1) — observar pelo console.

**Why:** o handshake lento (~1 min por DC no Roku) transforma qualquer token de vida curta em armadilha; e não dá para
confiar no relógio do aparelho.

**How to apply:** qualquer fluxo que dependa de DC novo deve abrir a chave **antes** de pedir algo que expira (ou refazer
o pedido no DC novo). Hora sempre pela do servidor. Estado em [[project-login-qr-plano]]; projeto em [[project-mtproto-tv]].
