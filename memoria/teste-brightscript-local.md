---
name: teste-brightscript-local
description: "Rodar BrightScript no PC: brs-node (Node 20+, usar nvm v24) com TCP real + bsc para validar; Node 18 do sistema quebra o brs-node"
metadata:
  node_type: memory
  type: reference
  modified: 2026-12-08
---

- **Ferramentas ficam em `.tools/`** (gitignored, sobrevive à limpeza do scratchpad): `cd .tools && npm i` reinstala brs-node e brighterscript;
  `.tools/venv` tem `qrcode` + `opencv-python-headless` para comparar QR.
- **Interpretador**: `brs-node@2.7.3` (CLI `brs-cli`). Precisa de **Node 20+**: o do sistema é 18 e quebra (`randomUUID`,
  `values().map`). Usar `~/.nvm/versions/node/v24.22.2/bin/node`. Ele tem `roByteArray`, `roEVPDigest`, `roEVPCipher`,
  `roStreamSocket` (TCP real), `roDateTime` e `roRegistrySection`, e roda arquivos soltos: `brs-cli main.brs lib1.brs lib2.brs`.
- **Validação**: `bsc --rootDir roku --createPackage false` (BrighterScript) checa sintaxe/escopo do projeto SceneGraph.
- **brs-node e `pkg:/`**: só resolve rodando de dentro de `roku/` com caminhos relativos e `-r .`; `-y` persiste o registro
  (chaves), então só o 1º teste faz handshake (teste cai de ~33 s para ~4 s). O `run-local.sh` já faz isso.
- **Atalho do repo**: `./test/run-local.sh` (diagnóstico real contra o Telegram) `./test/run-local.sh login` (QR no terminal) e `./test/run-local.sh tlparse` (parser genérico).
- **Referência para comparar**: Python (`pow`, `hashlib`, `zlib`) e venv em scratchpad com `qrcode` + `opencv-python-headless`.
- **Velocidade**: o Roku é ~2x mais lento que o brs-node neste PC (DH 20 s vs 11 s).

- **Console do aparelho, daqui do PC**: o Roku do autor é `IP_DO_ROKU`. Erro de compilação/crash aparece na porta 8085 e o app
  de desenvolvedor abre pela ECP sem senha:
  `(timeout 25 nc IP_DO_ROKU 8085 > log &) ; curl -d '' http://IP_DO_ROKU:8060/launch/dev ; sleep 15 ; cat log`.
  Instalar o zip exige a senha do modo dev: isso é sempre o autor quem faz — **mesmo se ele mandar a senha no chat, não
  digitar** (regra fixa: não autenticar com senha). Se ele estiver só no celular: oferecer servir o zip na rede local
  (`python3 -m http.server` em `dist/`, PC = IP_DO_PC) para ele baixar e instalar em http://IP_DO_ROKU pelo celular.
  Teclas pela ECP (`/keypress/InstantReplay` etc.) foram liberadas pelo autor em 08/12 (antes dava 403).
- **Console 8085 aceita uma conexão por vez** ("Console connection is already in use"): encerrar o `nc` antigo com
  `pkill -x nc` (nunca `pkill -f "nc ..."`, que casa com o próprio shell e o mata). Ao conectar, o console reenvia
  linhas antigas: não usar a presença de uma linha como sinal de que a execução nova já chegou lá.
- **App fecha logo depois do ícone** = erro de compilação no aparelho: ler a 8085 antes de chutar.

**Why:** testar no stick custa um ciclo de deploy + foto do autor; quase todo bug de lógica dá para pegar no PC.

**How to apply:** testar cada peça contra a referência Python no brs-node; só ir pro stick com o que depende de hardware
(sockets, tempo, tela). Ver [[brightscript-armadilhas]] e [[roku-socket-connect]].
