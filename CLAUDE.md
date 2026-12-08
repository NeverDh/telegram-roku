# roku-navegadir (MTProto TV)

Cliente Telegram nativo em BrightScript para Roku. Este arquivo é carregado em toda sessão: ele diz onde está tudo,
para o autor não precisar explicar de novo.

## Onde procurar
- **`INDICE.md`**: mapa por assunto (memórias, conhecimento, código, scripts). **Comece por ele.**
- **`memoria/MEMORY.md`**: índice das memórias, uma linha cada. Leia no início da sessão e abra as que tocam o pedido.
  Estado atual em `memoria/project-mtproto-tv.md`; trabalho em andamento em `memoria/project-login-qr-plano.md`.
- **`conhecimento/brightscript-de-para.md`**: leia antes de escrever qualquer BrightScript novo.
- **`README.md`**: visão geral, instalação no Roku e números de desempenho.

## Como gravar conhecimento (formato de memória por arquivo + índice)
- Memória = um arquivo em `memoria/<slug>.md` com frontmatter (`name`, `description`, `metadata.type`:
  project | feedback | reference | user, `modified`) + o fato + **Why:** + **How to apply:** + links `[[slug]]`.
- Toda memória nova ganha uma linha em `memoria/MEMORY.md` (~150 caracteres) e, se abrir assunto novo, entra no `INDICE.md`.
- Referência longa (de-para, algoritmo, runbook) vai em `conhecimento/`, não em memória.
- Grave quando: o autor decidir algo, uma hipótese se mostrar errada, surgir padrão que vai se repetir, ou algo
  ficar desatualizado. Mostre o que vai gravar; pedido explícito do autor para gravar já é a autorização.

## Como trabalhar aqui
- Tudo nativo no Roku, sem servidor intermediário; foco em desempenho.
- Testar no PC antes do stick: `./test/run-local.sh` (usa o Node 24 do nvm; o Node 18 do sistema não roda o brs-node) e
  `.tools/node_modules/.bin/bsc --rootDir roku --createPackage false`.
- Empacotar: `./deploy.sh` (gera `dist/mtproto-tv.zip`). O autor instala e manda foto da tela: diagnóstico tem que aparecer **na tela**.
- Conversa em português.
