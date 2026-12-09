' ============================================================
' MainScene: navegação estilo Telegram (login por QR -> conversas | mensagens -> vídeo)
' Teclas: setas esquerda/direita trocam de painel, OK abre, * abre o menu, Replay abre/fecha o log.
' ============================================================

sub init()
    m.loginView = m.top.findNode("loginView")
    m.mainView = m.top.findNode("mainView")
    m.qrGroup = m.top.findNode("qrGroup")
    m.qrWait = m.top.findNode("qrWait")
    m.loginStatus = m.top.findNode("loginStatus")
    m.leftSub = m.top.findNode("leftSub")
    m.chatList = m.top.findNode("chatList")
    m.chatTitle = m.top.findNode("chatTitle")
    m.chatSub = m.top.findNode("chatSub")
    m.emptyHint = m.top.findNode("emptyHint")
    m.msgList = m.top.findNode("msgList")
    m.video = m.top.findNode("video")
    m.vInfo = m.top.findNode("vInfo")
    m.vInfoBg = m.top.findNode("vInfoBg")
    m.menuModal = m.top.findNode("menuModal")
    m.menuList = m.top.findNode("menuList")
    m.logModal = m.top.findNode("logModal")
    m.logLabel = m.top.findNode("log")

    ' tipografia (escala para leitura a ~3 m)
    m.top.findNode("loginTitle").font = uiFont(46, true)
    for each id in ["step1", "step2", "step3"]
        m.top.findNode(id).font = uiFont(32, false)
    end for
    m.loginStatus.font = uiFont(26, false)
    m.qrWait.font = uiFont(30, false)
    m.top.findNode("leftTitle").font = uiFont(36, true)
    m.leftSub.font = uiFont(22, false)
    m.chatTitle.font = uiFont(32, true)
    m.chatSub.font = uiFont(22, false)
    m.emptyHint.font = uiFont(30, false)
    m.top.findNode("hints").font = uiFont(20, false)
    m.vInfo.font = uiFont(22, false)
    m.top.findNode("menuTitle").font = uiFont(32, true)
    m.menuList.font = uiFont(28, false)
    m.menuList.focusedFont = uiFont(28, true)
    m.top.findNode("logTitle").font = uiFont(32, true)
    m.top.findNode("logHint").font = uiFont(22, false)
    m.logLabel.font = uiFont(19, false)

    m.chatList.observeField("itemSelected", "onChatSelected")
    m.msgList.observeField("itemSelected", "onMsgSelected")
    m.menuList.observeField("itemSelected", "onMenuSelected")
    m.video.observeField("state", "onVideoState")
    m.refreshTimer = m.top.findNode("refreshTimer")
    m.refreshTimer.observeField("fire", "refreshChats")
    m.refreshTask = invalid
    m.lastRefresh = CreateObject("roTimespan")
    m.chatsSig = ""
    m.allChats = []
    m.chatsEnd = true
    m.chatFilter = ""
    m.moreTask = invalid
    m.msgPeer = invalid
    m.msgItems = []
    m.msgQuery = ""
    m.msgsEnd = true
    m.histMode = "fresh"
    m.chatThumb = m.top.findNode("chatThumb")
    m.msgThumb = m.top.findNode("msgThumb")
    m.chatTrackH = 896
    m.msgTrackH = 806
    m.toast = m.top.findNode("toast")
    m.toastTxt = m.top.findNode("toastTxt")
    m.toastTxt.font = uiFont(40, true)
    m.toastTimer = m.top.findNode("toastTimer")
    m.toastTimer.observeField("fire", "hideToast")
    m.jumpClock = CreateObject("roTimespan")
    m.photoView = m.top.findNode("photoView")
    m.photoPoster = m.top.findNode("photoPoster")
    m.photoPoster.observeField("loadStatus", "onPhotoLoad")
    m.photoStatus = m.top.findNode("photoStatus")
    m.photoCap = m.top.findNode("photoCap")
    m.photoHint = m.top.findNode("photoHint")
    m.photoStatus.font = uiFont(30, false)
    m.photoCap.font = uiFont(28, true)
    m.photoHint.font = uiFont(20, false)
    m.photoIdx = invalid
    m.photoReq = ""
    m.audio = m.top.findNode("audio")
    m.audio.notificationInterval = 1
    m.audio.observeField("state", "onAudioState")
    m.audio.observeField("position", "onAudioPos")
    m.audioView = m.top.findNode("audioView")
    m.audioTitle = m.top.findNode("audioTitle")
    m.audioSub = m.top.findNode("audioSub")
    m.audioTime = m.top.findNode("audioTime")
    m.audioProg = m.top.findNode("audioProg")
    m.audioIcon = m.top.findNode("audioIcon")
    m.audioTitle.font = uiFont(34, true)
    m.audioSub.font = uiFont(24, false)
    m.audioTime.font = uiFont(24, false)
    m.top.findNode("audioHint").font = uiFont(20, false)
    m.audioClock = CreateObject("roTimespan")
    m.audioSubBase = ""
    m.audioDur = 0
    m.audioMime = ""
    m.proxyFor = ""
    m.proxySeq = 0
    m.audio51 = false
    m.vNotice = m.top.findNode("vNotice")
    m.vNoticeTxt = m.top.findNode("vNoticeTxt")
    m.vNoticeTxt.font = uiFont(28, false)
    m.vNoticeTimer = m.top.findNode("vNoticeTimer")
    m.vNoticeTimer.observeField("fire", "hideVideoNotice")
    m.proxyPort = 8899
    m.progClock = CreateObject("roTimespan")
    m.navClock = CreateObject("roTimespan")
    m.navOrigin = ""
    m.prevChatFocus = invalid
    m.prevMsgFocus = invalid
    m.jumpKey = ""
    m.jumpTotal = 0
    m.chatList.observeField("itemFocused", "onChatFocus")
    m.msgList.observeField("itemFocused", "onMsgFocus")
    for each id in ["chatSearchTxt", "msgSearchTxt"]
        m.top.findNode(id).font = uiFont(22, false)
    end for

    m.vLines = []
    m.lines = []
    m.userName = ""
    m.openTitle = ""
    m.focusOnMessages = false
    m.hsStep = ""
    m.running = false
    m.top.setFocus(true)
    startTask("login")
end sub

function uiFont(size as integer, bold as boolean) as object
    f = CreateObject("roSGNode", "Font")
    if bold then f.uri = "font:BoldSystemFontFile" else f.uri = "font:SystemFontFile"
    f.size = size
    return f
end function

' ---------------- tarefas de rede ----------------

sub startTask(mode as string, peer = invalid as dynamic)
    if m.running then return
    m.running = true
    if mode = "login" or mode = "logout" then
        m.refreshTimer.control = "stop"
        m.chatFilter = ""
        m.msgQuery = ""
        m.msgPeer = invalid
        m.msgItems = []
        m.loginView.visible = true
        m.mainView.visible = false
        m.chatList.content = invalid
        m.msgList.content = invalid
        m.msgList.visible = false
        m.emptyHint.visible = true
        m.qrWait.text = "Conectando..."
        m.qrWait.visible = true
        showQr("")
        setStatus("")
        m.top.setFocus(true)
    end if
    m.task = CreateObject("roSGNode", "MtprotoTask")
    m.task.mode = mode
    if peer <> invalid then m.task.peer = peer
    m.task.observeField("logLine", "onLogLine")
    m.task.observeField("qr", "onQr")
    m.task.observeField("phase", "onPhase")
    m.task.observeField("userName", "onUser")
    m.task.observeField("chats", "onChats")
    m.task.observeField("messages", "onMessages")
    m.task.observeField("done", "onDone")
    m.task.control = "RUN"
end sub

' Status: na tela de login vai embaixo dos passos; na tela principal, no subtítulo da conversa
sub setStatus(text as string)
    if m.loginView.visible then
        m.loginStatus.text = text
    else if text <> "" then
        m.chatSub.text = text
    end if
end sub

' ---------------- log (modal) ----------------

sub logAdd(line as string)
    n = m.lines.Count()
    if n > 0 and Instr(1, line, "%") > 0 and Instr(1, m.lines[n - 1], "%") > 0 then
        m.lines[n - 1] = line
    else
        m.lines.Push(line)
    end if
    while m.lines.Count() > 300
        m.lines.Shift()
    end while
    if m.logModal.visible then logRender()
end sub

sub logRender()
    n = m.lines.Count()
    first = n - 34
    if first < 0 then first = 0
    shown = []
    for i = first to n - 1
        shown.Push(m.lines[i])
    end for
    m.logLabel.text = shown.Join(Chr(10))
end sub

sub logToggle()
    if m.logModal.visible then
        m.logModal.visible = false
        restoreFocus()
    else
        m.menuModal.visible = false
        logRender()
        m.logModal.visible = true
        m.top.setFocus(true)
    end if
end sub

sub onLogLine()
    line = m.task.logLine
    logAdd(line)
    ' Na tela de login, enquanto não há QR: mostra o progresso do handshake (~1 min, só na 1ª vez por DC)
    if m.loginView.visible and not m.qrGroup.visible then
        stepTxt = ""
        if Instr(1, line, "1/5") > 0 then stepTxt = "etapa 1 de 5"
        if Instr(1, line, "2/5") > 0 then stepTxt = "etapa 2 de 5"
        if Instr(1, line, "3/5") > 0 then stepTxt = "etapa 3 de 5"
        if Instr(1, line, "4/5") > 0 then stepTxt = "etapa 4 de 5"
        if Instr(1, line, "5/5") > 0 then stepTxt = "etapa 5 de 5"
        if stepTxt <> "" then m.hsStep = stepTxt
        p = Instr(1, line, "%")
        pct = ""
        if p > 3 then pct = "  " + Mid(line, Instr(1, line, ": ") + 2, p - Instr(1, line, ": ") - 1)
        if stepTxt <> "" or pct <> "" then
            m.qrWait.text = "Preparando conexão segura" + Chr(10) + "(só na primeira vez, cerca de 1 minuto)" + Chr(10) + Chr(10) + m.hsStep + pct
        else if Instr(1, line, "migrando") > 0 then
            m.qrWait.text = "Conectando ao servidor da sua conta..."
        end if
    end if
end sub

sub onPhase()
    setStatus(m.task.phase)
end sub

' ---------------- login ----------------

sub onQr()
    showQr(m.task.qr)
end sub

' Desenha o QR dentro do cartão branco (um Rectangle por trecho escuro de cada linha)
sub showQr(data as string)
    while m.qrGroup.getChildCount() > 0
        m.qrGroup.removeChildIndex(0)
    end while
    if data = "" then
        m.qrGroup.visible = false
        if m.loginView.visible and m.qrWait.text <> "Conectando..." then m.qrWait.text = "Entrando..."
        m.qrWait.visible = true
        return
    end if
    rows = data.Split(",")
    size = rows.Count()
    px = Int(660 / (size + 4))
    off = Int((660 - size * px) / 2)
    for y = 0 to size - 1
        row = rows[y]
        x = 0
        while x < size
            if Mid(row, x + 1, 1) = "1" then
                x2 = x
                while x2 + 1 < size and Mid(row, x2 + 2, 1) = "1"
                    x2 = x2 + 1
                end while
                r = m.qrGroup.createChild("Rectangle")
                r.translation = [off + x * px, off + y * px]
                r.width = (x2 - x + 1) * px
                r.height = px
                r.color = "0x000000FF"
                x = x2 + 1
            else
                x = x + 1
            end if
        end while
    end for
    m.qrWait.visible = false
    m.qrWait.text = "Entrando..."
    m.qrGroup.visible = true
end sub

sub onUser()
    if m.task.userName <> "" then
        m.userName = m.task.userName
        m.leftSub.text = m.userName
    end if
end sub

' ---------------- conversas ----------------
' m.allChats: tudo que já foi carregado (páginas de 50); m.chatFilter: busca local por nome

sub onChats()
    list = m.task.chats
    if list = invalid then return
    m.allChats = list
    m.chatsEnd = list.Count() < 50
    m.chatFilter = ""
    m.chatsSig = chatsSignature(list)
    m.loginView.visible = false
    m.mainView.visible = true
    renderChats("")
    m.chatTitle.text = ""
    m.chatSub.text = ""
    m.chatList.setFocus(true)
    m.lastRefresh.Mark()
    m.refreshTimer.control = "start"
end sub

' Redesenha a lista (com o filtro de busca) mantendo o foco na conversa focusId
sub renderChats(focusId as string)
    shown = []
    if m.chatFilter = "" then
        shown = m.allChats
        m.top.findNode("leftTitle").text = "Conversas"
    else
        f = LCase(m.chatFilter)
        for each it in m.allChats
            if Instr(1, LCase(it.title), f) > 0 then shown.Push(it)
        end for
        m.top.findNode("leftTitle").text = "Busca: " + Chr(34) + m.chatFilter + Chr(34)
    end if
    root = CreateObject("roSGNode", "ContentNode")
    newIdx = 0
    for i = 0 to shown.Count() - 1
        it = shown[i]
        c = root.createChild("ContentNode")
        c.title = it.title
        c.description = it.preview
        c.addFields({ unread: it.unread, kind: it.kind, pinned: it.pinned, peerId: it.id, accessHash: it.accessHash,
                      time: it.time, initials: it.initials, color: it.color })
        if it.id = focusId then newIdx = i
    end for
    hadFocus = m.chatList.hasFocus()
    progMark()
    m.chatList.content = root
    if root.getChildCount() > 0 then m.chatList.jumpToItem = newIdx
    m.prevChatFocus = newIdx
    if hadFocus then m.chatList.setFocus(true)
    updateChatScroll()
end sub

function focusedChatId() as string
    cont = m.chatList.content
    i = m.chatList.itemFocused
    if cont = invalid or i < 0 or i >= cont.getChildCount() then return ""
    return cont.getChild(i).peerId
end function

' Resumo do que aparece na lista: só redesenha quando algo mudou (evita piscar e pular o foco)
function chatsSignature(list as object) as string
    parts = []
    for each it in list
        u = it.unread
        if u = invalid then u = 0
        parts.Push(it.id + "|" + it.time + "|" + u.ToStr() + "|" + it.preview + "|" + it.title)
    end for
    return parts.Join(Chr(10))
end function

' Barra de rolagem + "12 de 50" no cabeçalho
sub updateChatScroll()
    cont = m.chatList.content
    n = 0
    if cont <> invalid then n = cont.getChildCount()
    i = m.chatList.itemFocused
    if i < 0 then i = 0
    total = n.ToStr()
    if m.chatFilter = "" and not m.chatsEnd then total = total + "+"
    if n = 0 then
        if m.chatFilter <> "" then posTxt = "nenhuma conversa carregada com esse nome" else posTxt = "nenhuma conversa"
    else
        posTxt = (i + 1).ToStr() + " de " + total + " conversas"
    end if
    if m.userName <> "" then m.leftSub.text = m.userName + "  ·  " + posTxt else m.leftSub.text = posTxt
    setScroll(m.chatThumb, m.chatTrackH, i, n, 8)
end sub

sub setScroll(thumb as object, trackH as integer, i as integer, n as integer, rows as integer)
    if n <= rows then
        thumb.visible = false
        return
    end if
    th = Int(trackH * rows / n)
    if th < 40 then th = 40
    thumb.height = th
    thumb.translation = [0, Int((trackH - th) * i / (n - 1))]
    thumb.visible = true
end sub

sub onChatFocus()
    i = m.chatList.itemFocused
    prev = m.prevChatFocus
    m.prevChatFocus = i
    if detectNativeJump(m.chatList, prev, i) then return
    updateChatScroll()
    ' perto do fim: busca a próxima página
    cont = m.chatList.content
    if cont <> invalid and m.chatFilter = "" and m.chatList.itemFocused >= cont.getChildCount() - 3 then loadMoreChats()
end sub

sub loadMoreChats()
    if m.chatsEnd or m.moreTask <> invalid or m.allChats.Count() = 0 then return
    last = m.allChats[m.allChats.Count() - 1]
    m.moreTask = CreateObject("roSGNode", "MtprotoTask")
    m.moreTask.mode = "chats"
    m.moreTask.peer = { kind: last.kind, id: last.id, accessHash: last.accessHash, date: last.date, topMsg: last.topMsg, title: "" }
    m.moreTask.observeField("chats", "onMoreChats")
    m.moreTask.observeField("done", "onMoreDone")
    m.moreTask.observeField("logLine", "onMoreLog")
    m.moreTask.control = "RUN"
    m.leftSub.text = "carregando mais conversas..."
end sub

sub onMoreLog()
    if m.moreTask <> invalid then logAdd(m.moreTask.logLine)
end sub

sub onMoreDone()
    if m.moreTask <> invalid and not m.moreTask.result then logAdd("Falha ao carregar mais conversas")
    m.moreTask = invalid
    updateChatScroll()
end sub

sub onMoreChats()
    if m.moreTask = invalid then return
    list = m.moreTask.chats
    if list = invalid then return
    have = {}
    for each it in m.allChats
        have[it.id] = true
    end for
    added = 0
    for each it in list
        if have[it.id] = invalid then
            m.allChats.Push(it)
            added = added + 1
        end if
    end for
    if list.Count() < 50 or added = 0 then m.chatsEnd = true
    m.chatsSig = chatsSignature(m.allChats)
    renderChats(focusedChatId())
end sub

' Recarrega a primeira página em segundo plano (timer de 30 s ou ao voltar para a lista).
' Não roda durante o vídeo, que precisa dos núcleos para descriptografar.
sub refreshChats()
    if m.refreshTask <> invalid then return
    if not m.mainView.visible or m.video.visible then return
    m.lastRefresh.Mark()
    m.refreshTask = CreateObject("roSGNode", "MtprotoTask")
    m.refreshTask.mode = "chats"
    m.refreshTask.observeField("chats", "onRefreshChats")
    m.refreshTask.observeField("done", "onRefreshDone")
    m.refreshTask.observeField("logLine", "onRefreshLog")
    m.refreshTask.control = "RUN"
end sub

sub onRefreshLog()
    if m.refreshTask <> invalid then logAdd(m.refreshTask.logLine)
end sub

sub onRefreshDone()
    if m.refreshTask <> invalid and not m.refreshTask.result then logAdd("Atualização das conversas falhou")
    m.refreshTask = invalid
end sub

sub onRefreshChats()
    if m.refreshTask = invalid then return
    list = m.refreshTask.chats
    if list = invalid or not m.mainView.visible then return
    ' primeira página nova + o resto que já estava carregado (páginas seguintes)
    merged = []
    have = {}
    for each it in list
        merged.Push(it)
        have[it.id] = true
    end for
    for each it in m.allChats
        if have[it.id] = invalid then merged.Push(it)
    end for
    sig = chatsSignature(merged)
    if sig = m.chatsSig then return
    m.chatsSig = sig
    m.allChats = merged
    renderChats(focusedChatId())
    logAdd("Conversas atualizadas")
end sub

' ---------------- mensagens ----------------
' m.msgItems: mensagens carregadas em ordem cronológica (mais nova no fim)
' m.msgQuery: busca dentro da conversa ("" = histórico normal)

sub onChatSelected()
    c = m.chatList.content.getChild(m.chatList.itemSelected)
    m.openTitle = c.title
    m.chatTitle.text = c.title
    m.msgPeer = { kind: c.kind, id: c.peerId, accessHash: c.accessHash, title: c.title }
    m.msgQuery = ""
    m.msgItems = []
    loadHistory("fresh")
end sub

sub loadHistory(mode as string)
    if m.running or m.msgPeer = invalid then return
    peer = {}
    peer.Append(m.msgPeer)
    peer.query = m.msgQuery
    peer.offsetId = 0
    if mode = "older" then
        if m.msgItems.Count() = 0 then return
        peer.offsetId = m.msgItems[0].msgId
        m.chatSub.text = "carregando mensagens mais antigas..."
    else if m.msgQuery <> "" then
        m.chatSub.text = "pesquisando " + Chr(34) + m.msgQuery + Chr(34) + "..."
    else
        m.chatSub.text = "carregando mensagens..."
    end if
    m.histMode = mode
    startTask("history", peer)
end sub

sub onMessages()
    list = m.task.messages
    if list = invalid then return
    chrono = []
    for i = list.Count() - 1 to 0 step -1
        chrono.Push(list[i])
    end for
    m.msgsEnd = list.Count() < 50
    if m.histMode = "older" then
        keep = m.msgList.itemFocused
        if keep < 0 then keep = 0
        chrono.Append(m.msgItems)
        m.msgItems = chrono
        renderMessages(keep + list.Count())
    else
        m.msgItems = chrono
        renderMessages(chrono.Count() - 1)
        m.msgList.setFocus(true)
        m.focusOnMessages = true
    end if
end sub

sub renderMessages(focusIdx as integer)
    root = CreateObject("roSGNode", "ContentNode")
    for each it in m.msgItems
        c = root.createChild("ContentNode")
        c.title = it.title
        c.description = it.preview
        c.addFields({ out: it.out, sender: it.sender, text: it.text, time: it.time, mediaLabel: it.mediaLabel, isVideo: it.isVideo })
        if it.isVideo then c.addFields({ video: it.video })
        mk = ""
        if it.mediaKind <> invalid then mk = it.mediaKind
        c.addFields({ mediaKind: mk })
        if it.media <> invalid then c.addFields({ media: it.media })
    end for
    hadFocus = m.msgList.hasFocus()
    progMark()
    m.msgList.content = root
    n = root.getChildCount()
    if n > 0 then
        m.emptyHint.visible = false
        m.msgList.visible = true
        if focusIdx >= n then focusIdx = n - 1
        if focusIdx < 0 then focusIdx = 0
        m.msgList.jumpToItem = focusIdx
        m.prevMsgFocus = focusIdx
        if hadFocus then m.msgList.setFocus(true)
    else
        m.msgList.visible = false
        m.emptyHint.visible = true
        if m.msgQuery <> "" then m.emptyHint.text = "Nada encontrado para " + Chr(34) + m.msgQuery + Chr(34) + Chr(10) + "Voltar limpa a busca" else m.emptyHint.text = "Nenhuma mensagem"
        m.focusOnMessages = false
        m.chatList.setFocus(true)
    end if
    updateMsgScroll()
end sub

sub updateMsgScroll()
    n = 0
    if m.msgItems <> invalid then n = m.msgItems.Count()
    i = m.msgList.itemFocused
    if i < 0 then i = 0
    videos = 0
    if m.msgItems <> invalid then
        for each it in m.msgItems
            if it.isVideo then videos = videos + 1
        end for
    end if
    total = n.ToStr()
    if not m.msgsEnd then total = total + "+"
    if m.msgQuery <> "" then
        t = "Busca " + Chr(34) + m.msgQuery + Chr(34) + ": " + (i + 1).ToStr() + " de " + total + " resultados  ·  Voltar limpa"
    else
        t = (i + 1).ToStr() + " de " + total + " mensagens"
    end if
    if videos > 0 then t = t + "  ·  " + videos.ToStr() + " vídeos"
    if n > 0 then m.chatSub.text = t
    setScroll(m.msgThumb, m.msgTrackH, i, n, 5)
end sub

sub onMsgFocus()
    i = m.msgList.itemFocused
    prev = m.prevMsgFocus
    m.prevMsgFocus = i
    if detectNativeJump(m.msgList, prev, i) then return
    updateMsgScroll()
    ' chegou no topo: busca mensagens mais antigas
    if m.msgList.itemFocused <= 1 and not m.msgsEnd and not m.running and m.msgItems <> invalid and m.msgItems.Count() > 0 then loadHistory("older")
end sub

' ---------------- saltos (« ») e pesquisa ----------------

' « sobe e » desce 10 itens; apertar de novo em menos de 1 s salta 100 de cada vez.
' A MarkupList às vezes trata « » sozinha (pula até a borda da página, 4-9 itens) e não repassa a tecla; outras vezes
' repassa ao onKeyEvent. Os dois caminhos chegam aqui; o eco da tecla depois de um salto da lista é ignorado.
sub progMark()
    m.progClock.Mark()
end sub

' Foco mudou mais de 1 item sem ter sido o app: foi o « » da própria lista. Refaz como salto de 10/100 a partir de prev.
function detectNativeJump(lst as object, prev as dynamic, i as integer) as boolean
    if prev = invalid or m.progClock.TotalMilliseconds() < 400 then return false
    d = i - prev
    if d >= -1 and d <= 1 then return false
    if d < 0 then key = "rewind" else key = "fastforward"
    print "[salto nativo] "; prev; " -> "; i
    jumpFrom(lst, key, prev, "lista")
    return true
end function

sub jumpList(key as string)
    if m.msgList.hasFocus() then lst = m.msgList else lst = m.chatList
    jumpFrom(lst, key, lst.itemFocused, "tecla")
end sub

sub jumpFrom(lst as object, key as string, base as integer, origin as string)
    cont = lst.content
    if cont = invalid or cont.getChildCount() = 0 then return
    ' Em listas curtas a lista pula sozinha E ainda repassa a mesma tecla ao onKeyEvent (medido: às vezes > 400 ms
    ' depois). A primeira tecla que chega logo após um salto da lista é esse eco: ignora uma vez.
    if origin = "tecla" and m.navOrigin = "lista" and m.navClock.TotalMilliseconds() < 1000 then
        m.navOrigin = ""
        return
    end if
    m.navOrigin = origin
    m.navClock.Mark()
    if m.jumpKey = key and m.jumpClock.TotalMilliseconds() < 1000 then
        stepN = 90
        if m.jumpTotal >= 100 then stepN = 100
    else
        stepN = 10
        m.jumpTotal = 0
    end if
    m.jumpKey = key
    m.jumpClock.Mark()
    m.jumpTotal = m.jumpTotal + stepN
    i = base
    if key = "rewind" then i = i - stepN else i = i + stepN
    if i < 0 then i = 0
    if i > cont.getChildCount() - 1 then i = cont.getChildCount() - 1
    progMark()
    lst.jumpToItem = i
    if lst.isSameNode(m.chatList) then
        m.prevChatFocus = i
        updateChatScroll()
    else
        m.prevMsgFocus = i
        updateMsgScroll()
        if i <= 1 and not m.msgsEnd and not m.running and m.msgItems.Count() > 0 then loadHistory("older")
    end if
    print "[salto] "; key; " ("; origin; ") "; base; " -> "; i
    if key = "rewind" then arrow = "sobe " else arrow = "desce "
    showToast(arrow + m.jumpTotal.ToStr())
end sub

sub showToast(text as string)
    m.toastTxt.text = text
    m.toast.visible = true
    m.toastTimer.control = "stop"
    m.toastTimer.control = "start"
end sub

sub hideToast()
    m.toast.visible = false
end sub

' Pesquisa: na lista filtra as conversas carregadas pelo nome; numa conversa usa messages.search
sub openSearch(target as string)
    if target = "messages" and m.msgPeer = invalid then target = "chats"
    m.searchTarget = target
    kb = CreateObject("roSGNode", "StandardKeyboardDialog")
    if kb = invalid then kb = CreateObject("roSGNode", "KeyboardDialog")
    if target = "messages" then
        kb.title = "Pesquisar em " + m.msgPeer.title
        kb.text = m.msgQuery
    else
        kb.title = "Pesquisar conversas"
        kb.text = m.chatFilter
    end if
    kb.buttons = ["Pesquisar", "Limpar busca", "Cancelar"]
    kb.observeField("buttonSelected", "onSearchButton")
    kb.observeField("wasClosed", "onSearchClosed")
    m.kb = kb
    m.top.dialog = kb
end sub

sub onSearchButton()
    if m.kb = invalid then return
    btn = m.kb.buttonSelected
    txt = m.kb.text.Trim()
    m.kb.close = true
    m.kb = invalid
    if btn = 2 then
        restoreFocus()
        return
    end if
    if btn = 1 then txt = ""
    if m.searchTarget = "messages" then
        m.msgQuery = txt
        m.focusOnMessages = true
        loadHistory("fresh")
    else
        m.chatFilter = txt
        renderChats("")
        m.focusOnMessages = false
        m.chatList.setFocus(true)
    end if
end sub

sub onSearchClosed()
    m.kb = invalid
    restoreFocus()
end sub

' ---------------- player ----------------

sub onMsgSelected()
    idx = m.msgList.itemSelected
    c = m.msgList.content.getChild(idx)
    if c.mediaKind = "photo" then
        openPhoto(idx)
        return
    else if c.mediaKind = "audio" then
        openAudio(c.media, c.text)
        return
    end if
    if not c.isVideo then return
    v = c.video
    stopVideo()
    stopAudio()
    m.audio.control = "stop"        ' o Roku só aceita um player tocando: áudio preso = "only one playing instance"
    m.testing = false
    m.audio51 = false
    m.proxyFor = "video"
    m.vLines = ["Vídeo " + v.w.ToStr() + "x" + v.h.ToStr() + ", DC" + v.dcId.ToStr() + ", precisa ~" + v.need.ToStr() + " KB/s", "Qualidades: " + v.options]
    print m.vLines[0] + " | " + m.vLines[1]
    logAdd(m.vLines[0])
    m.vInfo.text = m.vLines.Join(Chr(10))
    m.vInfoBg.visible = false             ' painel técnico só com OK
    ' o mesmo aperto de OK que abriu o vídeo também chega no onKeyEvent: ignora OK logo após abrir
    m.videoOpenClock = CreateObject("roTimespan")
    m.videoCaption = c.text
    m.video.visible = true
    m.video.setFocus(true)
    startProxy(v)
    m.videoMime = v.mime
end sub

'  Servidor HTTP local + workers de um vídeo/áudio. Cada reprodução usa uma porta nova (8899..8908): o proxy anterior
' pode levar até ~1 s para largar a porta, e o próximo episódio não pode depender disso.
sub startProxy(info as object)
    m.proxyPort = 8899 + (m.proxySeq mod 10)
    m.proxySeq = m.proxySeq + 1
    p = CreateObject("roSGNode", "VideoProxyTask")
    p.video = info
    p.port = m.proxyPort
    p.observeField("proxyReady", "onProxyReady")
    p.observeField("logLine", "onProxyLog")
    p.observeField("phase", "onProxyPhase")
    p.observeField("failed", "onProxyFailed")
    p.control = "RUN"
    m.proxy = p
end sub

' Para o proxy e desliga os observadores ANTES de soltar a referência: eventos que já estavam na fila
' (ex.: a última linha de log) chegavam depois com m.proxy = invalid e derrubavam o app (tela travada no debugger).
sub stopProxy()
    p = m.proxy
    m.proxy = invalid
    if p = invalid then return
    for each f in ["proxyReady", "logLine", "phase", "failed"]
        p.unobserveField(f)
    end for
    p.stop = true
end sub

function isCurrentProxy(ev as object) as boolean
    if m.proxy = invalid then return false
    return m.proxy.isSameNode(ev.getRoSGNode())
end function

sub onProxyReady(ev as object)
    if not isCurrentProxy(ev) then return
    if m.proxyFor = "audio" then
        audioProxyReady()
        return
    end if
    content = CreateObject("roSGNode", "ContentNode")
    content.url = "http://127.0.0.1:" + m.proxyPort.ToStr() + "/video"
    if m.videoCaption <> invalid and m.videoCaption <> "" then content.title = m.videoCaption else content.title = m.openTitle
    if Instr(1, m.videoMime, "matroska") > 0 then content.streamFormat = "mkv" else content.streamFormat = "mp4"
    m.video.content = content
    m.video.control = "play"
    m.video.setFocus(true)
end sub

sub onProxyLog(ev as object)
    if not isCurrentProxy(ev) then return
    line = ev.getData()
    if Left(line, 9) = "Áudio 5.1" then
        m.audio51 = true
        showVideoNotice("Som 5.1 convertido para mono (canal central, com os diálogos)" + Chr(10) + "Trilha e efeitos dos lados podem ficar mais baixos")
    end if
    m.vLines.Push(line)
    while m.vLines.Count() > 5
        m.vLines.Shift()
    end while
    m.vInfo.text = m.vLines.Join(Chr(10))
    logAdd(line)
end sub

sub onProxyPhase(ev as object)
    if not isCurrentProxy(ev) then return
    m.vLines.Push(ev.getData())
    m.vInfo.text = m.vLines.Join(Chr(10))
end sub

sub onProxyFailed(ev as object)
    if not isCurrentProxy(ev) then return
    if m.proxyFor = "audio" then
        m.audioSub.text = "Não foi possível baixar o áudio (Replay mostra o log)"
        return
    end if
    stopVideo()
    m.chatSub.text = "Não foi possível tocar o vídeo (Replay mostra o log)"
    restoreFocus()
end sub

sub onVideoState()
    st = m.video.state
    if st = "playing" then checkVideoAudio()
    if st = "error" then
        msg = "Erro do player: " + m.video.errorMsg + " (código " + m.video.errorCode.ToStr() + ")"
        logAdd(msg)
        print msg
        m.vLines.Push(msg)
        m.vInfo.text = m.vLines.Join(Chr(10))
        m.vInfoBg.visible = true
    end if
end sub

'  Diagnóstico de "vídeo sem áudio": registra as faixas que o player achou e qual está tocando; se há faixa e nenhuma
' foi escolhida, escolhe a primeira. Aparece no log (Replay), no painel do OK e no console.
sub checkVideoAudio()
    tracks = m.video.availableAudioTracks
    n = 0
    if tracks <> invalid then n = tracks.Count()
    fmtA = m.video.audioFormat
    if fmtA = invalid then fmtA = ""
    fmtV = m.video.videoFormat
    if fmtV = invalid then fmtV = ""
    cur = m.video.audioTrack
    if cur = invalid then cur = ""
    desc = []
    if tracks <> invalid then
        for each tr in tracks
            d = ""
            if tr.Format <> invalid then d = tr.Format
            if tr.Language <> invalid and tr.Language <> "" then d = d + "/" + tr.Language
            desc.Push(d)
        end for
    end if
    line = "Áudio: " + fmtA + " | faixas " + n.ToStr() + " [" + desc.Join(", ") + "] | atual '" + cur + "' | vídeo " + fmtV
    print line
    logAdd(line)
    m.vLines.Push(line)
    m.vInfo.text = m.vLines.Join(Chr(10))
    ' availableAudioTracks vem vazio também em vídeos COM som (MP4 via HTTP): o sinal certo é audioFormat "none"
    ' (medido 09/12: ep. 5.1 = "none", ep. estéreo = "aac")
    if (fmtA = "none" or fmtA = "") and m.audio51 <> true then
        logAdd("Sem áudio que o Roku consiga tocar neste vídeo")
        showVideoNotice("Este vídeo vai tocar sem som:" + Chr(10) + "o formato do áudio dele não é suportado por este Roku")
    end if
    if n > 0 and cur = "" and tracks[0].Track <> invalid then
        m.video.audioTrack = tracks[0].Track
        logAdd("Nenhuma faixa de áudio escolhida: selecionei a 1ª (" + tracks[0].Track + ")")
    end if
end sub

sub showVideoNotice(text as string)
    m.vNoticeTxt.text = text
    m.vNotice.visible = true
    m.vNoticeTimer.control = "stop"
    m.vNoticeTimer.control = "start"
end sub

sub hideVideoNotice()
    m.vNotice.visible = false
end sub

sub stopVideo()
    m.vNotice.visible = false
    if m.video.visible then
        m.video.control = "stop"
        m.video.visible = false
    end if
    m.vInfoBg.visible = false
    if m.proxy <> invalid then
        stopProxy()
    end if
end sub

' ---------------- fotos ----------------
' Tela cheia; Esq./Dir. passam para a foto anterior/próxima da conversa; Voltar fecha.

sub openPhoto(idx as integer)
    m.photoIdx = idx
    it = m.msgItems[idx]
    m.photoView.visible = true
    m.photoView.setFocus(true)
    m.photoPoster.uri = ""
    m.photoStatus.text = "Carregando foto..."
    cap = it.text
    if cap = "" then cap = it.sender
    m.photoCap.text = cap
    ' posição entre as fotos carregadas
    n = 0
    k = 0
    for i = 0 to m.msgItems.Count() - 1
        if m.msgItems[i].mediaKind = "photo" then
            n = n + 1
            if i = idx then k = n
        end if
    end for
    m.photoHint.text = "Foto " + k.ToStr() + " de " + n.ToStr() + "  ·  " + it.time + "  ·  " + it.mediaLabel + "      Esq./Dir.: anterior / próxima      Voltar: fechar"
    m.photoReq = it.media.id + "_" + it.media.thumb
    t = CreateObject("roSGNode", "PhotoTask")
    t.photo = it.media
    t.observeField("path", "onPhotoPath")
    t.observeField("failed", "onPhotoFailed")
    t.observeField("logLine", "onPhotoLog")
    t.control = "RUN"
    m.photoTask = t
end sub

sub onPhotoLog(ev as object)
    logAdd(ev.getData())
end sub

sub onPhotoPath(ev as object)
    path = ev.getData()
    ' ignora uma foto antiga que terminou depois de o usuário já ter passado para outra
    if Instr(1, path, m.photoReq) = 0 or not m.photoView.visible then return
    m.photoPoster.uri = path
end sub

sub onPhotoFailed()
    if m.photoView.visible then m.photoStatus.text = "Não foi possível baixar a foto (Replay mostra o log)"
end sub

sub onPhotoLoad()
    st = m.photoPoster.loadStatus
    if st = "ready" then
        m.photoStatus.text = ""
    else if st = "failed" and m.photoPoster.uri <> "" then
        m.photoStatus.text = "O Roku não conseguiu abrir esta foto"
    end if
end sub

sub photoStep(dir as integer)
    i = m.photoIdx + dir
    while i >= 0 and i < m.msgItems.Count()
        if m.msgItems[i].mediaKind = "photo" then
            openPhoto(i)
            return
        end if
        i = i + dir
    end while
    if dir < 0 then showToast("primeira foto") else showToast("última foto")
end sub

sub closePhoto()
    m.photoView.visible = false
    m.photoPoster.uri = ""
    if m.photoIdx <> invalid and m.msgItems.Count() > m.photoIdx then
        progMark()
        m.msgList.jumpToItem = m.photoIdx
        m.prevMsgFocus = m.photoIdx
    end if
    restoreFocus()
end sub

' ---------------- áudio ----------------
' Mesmo proxy HTTP local dos vídeos (workers MTProto + Range); toca no nó Audio com um painel por cima.

sub openAudio(info as object, caption as string)
    stopVideo()
    stopAudio()
    title = info.title
    if info.voice or title = "" then title = "Áudio"
    m.audioTitle.text = title
    sub2 = info.performer
    if caption <> "" then
        if sub2 <> "" then sub2 = sub2 + "  ·  "
        sub2 = sub2 + caption
    end if
    m.audioSubBase = sub2
    m.audioSub.text = "Carregando..."
    m.audioTime.text = "0:00 / " + fmtTime(info.duration)
    m.audioDur = info.duration
    m.audioProg.width = 0
    m.audioIcon.uri = "pkg:/images/play.png"
    m.audioView.visible = true
    m.audioView.setFocus(true)
    m.audioClock.Mark()       ' o OK que abriu também chega no onKeyEvent: não pausar logo de cara
    m.audioMime = info.mime
    logAdd("Áudio " + info.mime + ", " + fmtTime(info.duration) + ", DC" + info.dcId.ToStr())
    m.proxyFor = "audio"
    m.vLines = []
    startProxy(info)
end sub

sub audioProxyReady()
    content = CreateObject("roSGNode", "ContentNode")
    content.url = "http://127.0.0.1:" + m.proxyPort.ToStr() + "/video"
    content.title = m.audioTitle.text
    mime = LCase(m.audioMime)
    if Instr(1, mime, "mpeg") > 0 or Instr(1, mime, "mp3") > 0 then
        content.streamFormat = "mp3"
    else if Instr(1, mime, "mp4") > 0 or Instr(1, mime, "m4a") > 0 or Instr(1, mime, "aac") > 0 then
        content.streamFormat = "mp4"
    else if Instr(1, mime, "flac") > 0 then
        content.streamFormat = "flac"
    else if Instr(1, mime, "wav") > 0 then
        content.streamFormat = "wav"
    else if Instr(1, mime, "ogg") > 0 or Instr(1, mime, "opus") > 0 then
        ' mensagens de voz (Opus em OGG): tocam no stick, mas só com streamFormat "ogg" explícito;
        ' sem ele o player tenta adivinhar e dá "malformed data" (medido 08/12 com o teste via ECP)
        content.streamFormat = "ogg"
    else if Instr(1, mime, "matroska") > 0 or Instr(1, mime, "webm") > 0 then
        content.streamFormat = "mka"
    end if
    m.audio.content = content
    m.audio.control = "play"
end sub

sub onAudioState()
    st = m.audio.state
    if m.testing = true then
        print "[teste] estado="; st; " erro="; m.audio.errorMsg; " código="; m.audio.errorCode
        if st = "playing" or st = "error" or st = "finished" then m.testing = (st = "playing")
        if not m.audioView.visible then return
    end if
    if st = "playing" then
        m.audioSub.text = m.audioSubBase
        m.audioIcon.uri = "pkg:/images/pause.png"
    else if st = "paused" then
        m.audioSub.text = "Pausado" + audioSep() + m.audioSubBase
        m.audioIcon.uri = "pkg:/images/play.png"
    else if st = "buffering" then
        m.audioSub.text = "Carregando..."
    else if st = "finished" then
        m.audioSub.text = "Fim" + audioSep() + m.audioSubBase
        m.audioIcon.uri = "pkg:/images/play.png"
    else if st = "error" then
        msg = "Erro do player: " + m.audio.errorMsg + " (" + m.audioMime + ")"
        logAdd(msg)
        print msg
        m.audioSub.text = "O Roku não toca este formato (" + m.audioMime + ")"
    end if
end sub

function audioSep() as string
    if m.audioSubBase = "" then return ""
    return "  ·  "
end function

sub onAudioPos()
    p = Int(m.audio.position)
    d = m.audioDur
    if m.audio.duration > 0 then d = Int(m.audio.duration)
    m.audioTime.text = fmtTime(p) + " / " + fmtTime(d)
    if d > 0 then
        w = Int(900 * p / d)
        if w > 900 then w = 900
        m.audioProg.width = w
    end if
end sub

function fmtTime(secs as integer) as string
    mm = Int(secs / 60)
    ss = secs - mm * 60
    if ss < 10 then return mm.ToStr() + ":0" + ss.ToStr()
    return mm.ToStr() + ":" + ss.ToStr()
end function

sub stopAudio()
    if m.audioView.visible or m.proxyFor = "audio" then
        m.audio.control = "stop"
        m.audio.content = invalid
        m.audioView.visible = false
        if m.proxyFor = "audio" and m.proxy <> invalid then stopProxy()
        m.proxyFor = ""
    end if
end sub

'  Teste de formato: toca a URL (ou baixa para tmp:/ antes, local=1) e escreve o estado no console
sub onTestAudio()
    t = m.top.testAudio
    if t = invalid or t.url = invalid then return
    fmt = ""
    if t.fmt <> invalid then fmt = t.fmt
    m.testFmt = fmt
    print "[teste] url="; t.url; " fmt="; fmt; " local="; t.local
    if t.local = "1" then
        ft = CreateObject("roSGNode", "FetchTask")
        ft.url = t.url
        ext = "bin"
        parts = t.url.Split(".")
        if parts.Count() > 1 then ext = parts[parts.Count() - 1]
        ft.path = "tmp:/teste." + ext
        ft.observeField("done", "onTestFetched")
        ft.control = "RUN"
        m.testFetch = ft
    else
        testPlay(t.url)
    end if
end sub

sub onTestFetched()
    print "[teste] baixado: "; m.testFetch.ok; " "; m.testFetch.path
    testPlay(m.testFetch.path)
end sub

sub testPlay(url as string)
    m.testing = true
    m.audio.control = "stop"
    c = CreateObject("roSGNode", "ContentNode")
    c.url = url
    if m.testFmt <> "" then c.streamFormat = m.testFmt
    m.audio.content = c
    m.audio.control = "play"
end sub

' ---------------- sair do app (Voltar na lista) ----------------

sub confirmExit()
    dlg = CreateObject("roSGNode", "StandardMessageDialog")
    if dlg <> invalid then
        dlg.message = ["As conversas continuam no Telegram; na próxima vez o app já abre logado."]
    else
        dlg = CreateObject("roSGNode", "Dialog")
        dlg.message = "As conversas continuam no Telegram; na próxima vez o app já abre logado."
    end if
    dlg.title = "Sair do MTProto TV?"
    dlg.buttons = ["Cancelar", "Sair"]
    dlg.observeField("buttonSelected", "onExitButton")
    dlg.observeField("wasClosed", "onExitClosed")
    m.exitDlg = dlg
    m.top.dialog = dlg
end sub

sub onExitButton(ev as object)
    ' índice vem no próprio evento (não depende de m.exitDlg, que o wasClosed pode limpar antes)
    b = ev.getData()
    dlg = ev.getRoSGNode()
    print "[sair] botão "; b
    if b = 1 then
        m.exiting = true
        stopVideo()
        stopAudio()
        m.top.exitApp = true
        print "[sair] exitApp = true"
    end if
    dlg.close = true
end sub

sub onExitClosed()
    m.exitDlg = invalid
    if m.exiting <> true then restoreFocus()
end sub

sub onDone()
    m.running = false
    mode = m.task.mode
    if m.task.result then
        if mode = "poc" then logAdd("Diagnóstico OK")
    else
        if mode = "login" or mode = "logout" then
            if m.loginStatus.text = "" then setStatus("Não foi possível entrar. OK tenta de novo; Replay mostra o log.")
            m.qrWait.text = "Falhou"
        else if mode = "history" then
            m.chatSub.text = "Falha ao abrir a conversa (Replay mostra o log)"
        end if
    end if
end sub

' ---------------- menu (*) ----------------

sub menuOpen()
    m.menuFromMessages = m.msgList.hasFocus()
    items = []
    if m.mainView.visible then
        if m.menuFromMessages then items.Push("Pesquisar nesta conversa") else items.Push("Pesquisar conversas")
    end if
    items.Append(["Mostrar log técnico", "Diagnóstico de conexão", "Benchmark de descriptografia", "Sair da conta", "Fechar"])
    m.menuItems = items
    root = CreateObject("roSGNode", "ContentNode")
    for each t in items
        root.createChild("ContentNode").title = t
    end for
    m.menuList.content = root
    m.logModal.visible = false
    m.menuModal.visible = true
    m.menuList.setFocus(true)
end sub

sub menuClose()
    m.menuModal.visible = false
    restoreFocus()
end sub

sub onMenuSelected()
    choice = m.menuItems[m.menuList.itemSelected]
    m.menuModal.visible = false
    if choice = "Pesquisar nesta conversa" then
        openSearch("messages")
    else if choice = "Pesquisar conversas" then
        openSearch("chats")
    else if choice = "Mostrar log técnico" then
        logToggle()
    else if choice = "Diagnóstico de conexão" then
        logAdd("--- diagnóstico ---")
        startTask("poc")
        logToggle()
    else if choice = "Benchmark de descriptografia" then
        logAdd("--- benchmark ---")
        m.ops = CreateObject("roSGNode", "OpsBenchTask")
        m.ops.observeField("logLine", "onBenchLog")
        m.ops.control = "RUN"
        logToggle()
    else if choice = "Sair da conta" then
        startTask("logout")
    else
        restoreFocus()
    end if
end sub

' Devolve o foco para onde o usuário estava
sub restoreFocus()
    if m.photoView.visible then
        m.photoView.setFocus(true)
    else if m.audioView.visible then
        m.audioView.setFocus(true)
    else if m.video.visible then
        m.video.setFocus(true)
    else if m.mainView.visible then
        if m.msgList.visible and m.focusOnMessages = true then m.msgList.setFocus(true) else m.chatList.setFocus(true)
    else
        m.top.setFocus(true)
    end if
end sub

' ---------------- teclas ----------------

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false

    ' modais primeiro
    if m.logModal.visible then
        if key = "back" or key = "replay" then logToggle()
        return true
    end if
    if m.menuModal.visible then
        if key = "back" or key = "options" then
            menuClose()
            return true
        end if
        return false
    end if

    ' foto em tela cheia
    if m.photoView.visible then
        if key = "back" then
            closePhoto()
        else if key = "left" or key = "rewind" or key = "up" then
            photoStep(-1)
        else if key = "right" or key = "fastforward" or key = "down" then
            photoStep(1)
        end if
        return true
    end if

    ' áudio
    if m.audioView.visible then
        if key = "back" then
            stopAudio()
            restoreFocus()
        else if key = "OK" or key = "play" then
            if m.audioClock.TotalMilliseconds() > 800 then
                if m.audio.state = "playing" then
                    m.audio.control = "pause"
                else if m.audio.state = "paused" then
                    m.audio.control = "resume"
                else if m.audio.state = "finished" or m.audio.state = "stopped" then
                    m.audio.control = "play"
                end if
            end if
        else if key = "rewind" or key = "fastforward" then
            pos2 = m.audio.position
            if key = "rewind" then pos2 = pos2 - 15 else pos2 = pos2 + 15
            if pos2 < 0 then pos2 = 0
            m.audio.seek = pos2
        end if
        return true
    end if

    ' vídeo
    if m.video.visible then
        if key = "back" then
            stopVideo()
            restoreFocus()
            return true
        else if key = "OK" then
            if m.videoOpenClock = invalid or m.videoOpenClock.TotalMilliseconds() > 800 then m.vInfoBg.visible = not m.vInfoBg.visible
            return true
        else if key = "replay" then
            logToggle()
            return true
        end if
        return false
    end if

    if key = "replay" then
        logToggle()
        return true
    else if key = "options" then
        menuOpen()
        return true
    end if

    ' tela principal: setas trocam de painel, Voltar volta para a lista
    if m.mainView.visible then
        if key = "rewind" or key = "fastforward" then
            jumpList(key)
            return true
        else if key = "play" then
            if m.msgList.hasFocus() then openSearch("messages") else openSearch("chats")
            return true
        else if key = "back" and m.chatList.hasFocus() and m.chatFilter <> "" then
            m.chatFilter = ""
            renderChats(focusedChatId())
            return true
        else if key = "back" and m.msgQuery <> "" and (m.msgList.hasFocus() or not m.msgList.visible) then
            ' sai da busca na conversa (também quando a busca não achou nada e a lista sumiu)
            m.msgQuery = ""
            loadHistory("fresh")
            return true
        else if key = "right" and m.msgList.visible then
            m.focusOnMessages = true
            m.msgList.setFocus(true)
            return true
        else if key = "left" or (key = "back" and m.focusOnMessages = true) then
            m.focusOnMessages = false
            m.chatList.setFocus(true)
            if m.lastRefresh.TotalMilliseconds() > 10000 then refreshChats()
            return true
        else if key = "back" then
            confirmExit()
            return true
        end if
        return false
    end if

    ' tela de login: OK tenta de novo
    if m.loginView.visible and key = "OK" then
        startTask("login")
        return true
    end if
    if key = "back" then
        confirmExit()
        return true
    end if
    return false
end function

' ---------------- benchmarks (pelo menu) ----------------

sub onBenchLog(ev as object)
    logAdd(ev.getData())
end sub
