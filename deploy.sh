#!/usr/bin/env bash
# Empacota o app e (opcionalmente) instala no Roku em modo desenvolvedor.
#
#   ./deploy.sh                  -> só gera dist/mtproto-tv.zip
#   ROKU_IP=192.168.0.50 ./deploy.sh
#                                -> gera e instala (pede a senha do modo dev)
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p dist
rm -f dist/mtproto-tv.zip
(cd roku && zip -qr ../dist/mtproto-tv.zip manifest source components images schema)
echo "Pacote: dist/mtproto-tv.zip ($(du -h dist/mtproto-tv.zip | cut -f1))"

if [ -z "${ROKU_IP:-}" ]; then
  echo "Defina ROKU_IP para instalar direto, ou envie o zip em http://IP_DO_ROKU"
  exit 0
fi

if [ -z "${ROKU_PASS:-}" ]; then
  read -rsp "Senha do modo desenvolvedor do Roku (usuário rokudev): " ROKU_PASS
  echo
fi

echo "Instalando em $ROKU_IP..."
curl -sS --digest -u "rokudev:${ROKU_PASS}" \
  -F "mysubmit=Install" -F "archive=@dist/mtproto-tv.zip" \
  "http://${ROKU_IP}/plugin_install" \
  | grep -oE "Install Success|Identical to previous version|Install Failure[^<]*|Failed[^<]*" | head -1 || true

echo "Log ao vivo:  telnet ${ROKU_IP} 8085"
