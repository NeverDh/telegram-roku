#!/usr/bin/env bash
# Executa o código BrightScript do app no PC, contra os servidores reais do Telegram.
#   ./test/run-local.sh          -> diagnóstico (handshake + ping + getNearestDc)
#   ./test/run-local.sh login    -> login por QR (o QR sai no terminal)
#   ./test/run-local.sh tlparse  -> parser TL genérico com help.getConfig / getCountriesList
#   ./test/run-local.sh browse   -> páginas de conversas, mensagens antigas e busca (precisa estar logado)
#   AAC51_IN=x.mp4 ./test/run-local.sh aac51 -> conversão de áudio 5.1 -> mono (compara MD5 com o protótipo)
# Requer Node 20+ (o brs-node não roda no Node 18). Ferramentas em .tools/ (npm i lá dentro).
# O brs-node só resolve pkg:/ rodando de dentro de roku/ com caminhos relativos; -y guarda o registro
# entre execuções (chaves de autorização), então só o primeiro teste faz o handshake.
set -euo pipefail
cd "$(dirname "$0")/.."
NODE="${NODE:-$HOME/.nvm/versions/node/v24.22.2/bin/node}"
CLI="$PWD/.tools/node_modules/brs-node/bin/brs.cli.js"
MAIN=live.brs
[ "${1:-}" = "login" ] && MAIN=login.brs
[ "${1:-}" = "tlparse" ] && MAIN=tlparse_test.brs
[ "${1:-}" = "clock" ] && MAIN=clock_test.brs
[ "${1:-}" = "pipeline" ] && MAIN=pipeline_test.brs
[ "${1:-}" = "browse" ] && MAIN=browse_test.brs
[ "${1:-}" = "aac51" ] && MAIN=aac51_test.brs   # AAC51_IN=arquivo.mp4 (AAC 5.1)
cd roku
mkdir -p .localtest
cp "../test/$MAIN" .localtest/main.brs
[ -n "${AAC51_IN:-}" ] && cp "$AAC51_IN" .localtest/in.mp4
trap 'rm -rf .localtest' EXIT
L=source/lib
"$NODE" "$CLI" -r . -y .localtest/main.brs \
  $L/util.brs $L/config.brs $L/crypto.brs $L/bigint.brs $L/inflate.brs $L/tl.brs \
  $L/transport.brs $L/rsakeys.brs $L/mtproto.brs $L/qr.brs $L/tlparse.brs $L/auth.brs $L/poc.brs $L/files.brs $L/proxy.brs \
  $L/chats.brs $L/history.brs $L/aac51.brs
