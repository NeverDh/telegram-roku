---
name: ui-layout-telegram
description: "Interface no estilo Telegram (tema escuro) para TV: paleta, layout de 2 painéis, balões, modais de menu (*) e log (Replay), técnicas de círculo/9-patch"
metadata:
  node_type: memory
  type: project
  modified: 2026-12-08
---

Pedido do autor (08/12/2026): layout parecido com o Telegram, log escondido numa modal com botão para abrir/fechar.
No skills.sh **não existe skill de TV/Roku/SceneGraph** (só web/mobile genéricas: `frontend-design`, `ui-ux-pro-max`,
`web-design-guidelines`); não instalei nenhuma (seria baixar/executar código de terceiros para pouco ganho) — apliquei os
princípios delas (escala tipográfica, paleta com papéis) + regras de TV (margens, foco visível, texto grande).

- **Paleta (Telegram escuro)**: fundo `#0E1621`, painéis/cabeçalhos `#17212B`, divisória `#0B121A`, destaque `#5288C1`,
  seleção e balão enviado `#2B5278`, balão recebido `#182533`, texto `#F5F5F5`, secundário `#708499`, claro `#C6D7E8`.
  Avatares: as 7 cores do Telegram por id (`uiAvatarColor`), iniciais (`uiInitials`).
- **Layout 1920x1080**: login = QR num cartão branco (700 px) + 3 passos à direita; principal = conversas à esquerda
  (640 px, `ChatItem` 112 px: avatar 72, nome, prévia, hora `fmtChatTime`, badge de não lidas) e mensagens à direita
  (`MessageItem` 150 px: balão 9-patch, enviadas à direita azul, recebidas à esquerda com remetente; vídeo = cartão com
  play e "Vídeo · duração · 1920x960 (Full HD) · tamanho"); mensagens em ordem cronológica, foco na mais nova.
- **Teclas**: Esquerda/Direita trocam de painel; OK abre conversa / toca vídeo; Voltar volta à lista (ou sai);
  `*` = menu (log, diagnóstico, benchmark, sair da conta, fechar); **Replay = abre/fecha a modal de log** (300 linhas,
  mostra as 34 últimas); no vídeo OK mostra/esconde o painel técnico (escondido por padrão).
- **Técnicas SceneGraph**: não há círculo nem canto arredondado → `images/circle.png` (branco) tingido com `blendColor`;
  `images/bubble.9.png` e `card.9.png` são **9-patch** (borda de guias de 1 px) que esticam sem deformar os cantos;
  fontes por `Font` node (`font:SystemFontFile` / `font:BoldSystemFontFile`, tamanhos 19-46); foco do item via campo
  `focusPercent` (a `MarkupList` com `drawFocusFeedback=false`). Evite glifos especiais (◀ ▶ ↺, emoji) nos textos: a
  fonte do Roku pode não ter. Imagens geradas com PIL (script no histórico desta sessão).
- **Navegação (08/12, à pedido do autor)**: barra de rolagem (trilho 6 px + polegar `chatThumb`/`msgThumb`) e
  posição no cabeçalho ("12 de 50+"); **« » pulam 10**, apertar de novo em < 1 s pula 100 (toast "sobe/desce N");
  **Play = pesquisar** (lupa `images/search.png` no cabeçalho; também `*` > Pesquisar): lista filtra as conversas
  carregadas pelo nome, conversa usa `messages.search`; Voltar limpa a busca. Teclado: `StandardKeyboardDialog`
  (cai para `KeyboardDialog` em firmware antigo) via `m.top.dialog`.
- **Dados dinâmicos**: conversas recarregam a 1ª página a cada 30 s (`refreshTimer`, pausa no vídeo) e mesclam com as
  páginas seguintes; próxima página de conversas ao chegar perto do fim; mensagens antigas ao chegar no topo.
  Tarefas separadas (`refreshTask`, `moreTask`) para não travar o `m.running` da tarefa principal.
- **O OK que abre o vídeo também sobe ao `onKeyEvent`**: OK ignorado por 800 ms após abrir (senão liga o painel técnico).
- **Status atual**: conversas e balões vistos no stick; navegação/pesquisa/legenda no zip de 08/12, ainda sem foto.
  **Medido no aparelho (08/12, via ECP + `query/sgnodes/all`)**: a `MarkupList` às vezes trata « » sozinha (pula
  até a borda da página: 27→18, 18→22) sem repassar a tecla, às vezes repassa ao `onKeyEvent`. Solução:
  `detectNativeJump` (foco mudou > 1 item sem ser o app → refaz como salto 10/100 a partir do item anterior) + o
  caminho da tecla; em listas curtas a lista pula E repassa a tecla (eco, às vezes > 400 ms depois): a 1ª tecla em
  < 1 s após um salto da lista é ignorada. Validado: 31→21→11 na conversa de 32; busca e Voltar OK. Play chega ao `onKeyEvent` e abre o `StandardKeyboardDialog` (confirmado).
  Voltar na lista agora abre `StandardMessageDialog` "Sair do MTProto TV?" (Cancelar = 0, Sair = 1); no ECP o
  foco do botão aparece como `<StdDlgButton ... focused="true" ... index="1">` (atributo focused antes do index).
- **Fotos/áudio (08/12)**: foto validada no stick (588x330, baixada em 756 ms pelo `PhotoTask`, Esq./Dir. entre fotos).
  Áudio ainda não testado (a conta da TV não tinha áudio). 1ª versão do Sair não fechava o app: agora o índice vem
  do evento (`ev.getData()`), `main.brs` observa `exitApp` depois do `Show()` e só retorna (com prints `[sair]`/`[main]`).
  Voz do Telegram = Opus em OGG: o stick toca **só com `streamFormat = "ogg"`** (tabela em
  `conhecimento/brightscript-de-para.md`). **Validado 08/12 20:45**: voz real do Telegram (0:05, conversa de teste)
  tocou até o fim pelo proxy; 1º bloco em ~1,2 s. **Validado 08/12 20:37**: Sair fecha o app. Áudio (antes): a conta de teste da TV não recebeu os envios (3 conversas,
  getDialogs igual há horas).

**Why:** o autor quer o app com cara de Telegram para uso diário, sem o log técnico na frente.

**How to apply:** manter a paleta e os componentes ao criar telas novas; texto de ajuda sem glifos especiais;
foco sempre visível. Ver [[project-mtproto-tv]].
