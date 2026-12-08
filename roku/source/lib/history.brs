' ============================================================
' history.brs - mensagens de uma conversa (messages.getHistory)
' historyLoad(peer, limit) -> roArray de itens ou invalid
'   item: { title, preview, isVideo, video: { id, accessHash, fileRef, dcId, size, mime, w, h, duration } }
' peer: { kind, id, accessHash } vindo de chatsBuild
' ============================================================

function historyInputPeer(peer as object) as object
    k = peer.kind
    ah = peer.accessHash
    if ah = invalid or ah = "" then ah = "0000000000000000"
    if k = "self" then return tlCtor("7da07ec9")
    if k = "user" or k = "bot" then return baConcat([tlCtor("dde8a54c"), baFromHex(peer.id), baFromHex(ah)])
    if k = "group" then return baConcat([tlCtor("35a95cb9"), baFromHex(peer.id)])
    return baConcat([tlCtor("27bcbbfc"), baFromHex(peer.id), baFromHex(ah)])   ' canal / supergrupo
end function

function historyLoad(peer as object, limit as integer) as dynamic
    home = mtHomeDc()
    if home = 0 then mtLog("Não está logado") : return invalid
    s = mtOpen(home)
    if s = invalid then return invalid
    t = CreateObject("roTimespan")
    ' peer.offsetId: carrega mensagens mais antigas que esta (0 = as mais novas)
    ' peer.query: texto de busca dentro da conversa (vazio = histórico normal)
    offsetId = 0
    if peer.offsetId <> invalid then offsetId = peer.offsetId
    query = ""
    if peer.query <> invalid then query = peer.query
    if query = "" then
        ' messages.getHistory#4423e6c5 peer offset_id offset_date add_offset limit max_id min_id hash
        q = baConcat([tlCtor("4423e6c5"), historyInputPeer(peer), tlInt(offsetId), tlInt(0), tlInt(0), tlInt(limit), tlInt(0), tlInt(0), tlLong(0)])
    else
        ' messages.search#29ee847a flags:# peer q filter min_date max_date offset_id add_offset limit max_id min_id hash
        q = baConcat([tlCtor("29ee847a"), tlInt(0), historyInputPeer(peer), tlString(query), tlCtor("57e2f66c"),
                      tlInt(0), tlInt(0), tlInt(offsetId), tlInt(0), tlInt(limit), tlInt(0), tlInt(0), tlLong(0)])
    end if
    r = mtInvoke(s, q)
    tcpClose(s.conn)
    e = mtRpcError(r)
    if e <> invalid then mtLog("getHistory erro " + e.code.ToStr() + ": " + e.message) : return invalid
    netMs = t.TotalMilliseconds()
    t.Mark()
    res = tlParse(r)
    if res = invalid then mtLog("getHistory ilegível: " + r.fail) : return invalid
    mtLog("getHistory: " + r.buf.Count().ToStr() + " bytes; rede " + netMs.ToStr() + " ms, parse " + t.TotalMilliseconds().ToStr() + " ms")
    return historyBuild(res)
end function

' double IEEE 754 (hex LE de 8 bytes, como o tlParse devolve) -> Double
function tlDouble(h as string) as double
    b = baFromHex(h)
    if b.Count() <> 8 then return 0
    ex = (b[7] and 127) * 16 + (b[6] >> 4)
    mant# = (b[6] and 15)
    for i = 5 to 0 step -1
        mant# = mant# * 256# + b[i]
    end for
    if ex = 0 and mant# = 0 then return 0
    v# = 1# + mant# / 4503599627370496#   ' 2^52
    p = ex - 1023
    while p > 0
        v# = v# * 2#
        p = p - 1
    end while
    while p < 0
        v# = v# / 2#
        p = p + 1
    end while
    if b[7] >= 128 then v# = -v#
    return v#
end function

function fmtDuration(secs as integer) as string
    h = secs \ 3600
    mm = (secs mod 3600) \ 60
    ss = secs mod 60
    s2 = ss.ToStr()
    if ss < 10 then s2 = "0" + s2
    if h > 0 then
        m2 = mm.ToStr()
        if mm < 10 then m2 = "0" + m2
        return h.ToStr() + ":" + m2 + ":" + s2
    end if
    return mm.ToStr() + ":" + s2
end function

' "1920x960 (Full HD)": pela maior dimensão, porque vídeo 2:1 de 1920 de largura é Full HD com faixas pretas
function fmtResolution(w as integer, h as integer) as string
    big = w
    if h > big then big = h
    tag = ""
    if big >= 3800 then
        tag = " (4K)"
    else if big >= 1900 then
        tag = " (Full HD)"
    else if big >= 1260 then
        tag = " (HD)"
    end if
    return w.ToStr() + "x" + h.ToStr() + tag
end function

function fmtSize(bytes as LongInteger) as string
    if bytes >= 1073741824& then return Str(Int(bytes / 107374182.4) / 10).Trim() + " GB"
    if bytes >= 1048576& then return Str(Int(bytes / 104857.6) / 10).Trim() + " MB"
    return (bytes \ 1024&).ToStr() + " KB"
end function

function fmtDate(unix as integer) as string
    dt = CreateObject("roDateTime")
    dt.FromSeconds(unix)
    dt.ToLocalTime()
    parts = [dt.GetDayOfMonth(), dt.GetMonth(), dt.GetHours(), dt.GetMinutes()]
    s = []
    for each p in parts
        if p < 10 then s.Push("0" + p.ToStr()) else s.Push(p.ToStr())
    end for
    return s[0] + "/" + s[1] + " " + s[2] + ":" + s[3]
end function

' Dados de vídeo de um Document (ou invalid se não for vídeo)
function historyDocVideo(doc as dynamic) as dynamic
    if doc = invalid or doc["_"] <> "document" then return invalid
    for each a in doc.attributes
        if a["_"] = "documentAttributeVideo" and not tlTrue(a.round_message) then
            dur = Int(tlDouble(a.duration))
            sizeD# = 0
            for i = 7 to 0 step -1
                sizeD# = sizeD# * 256 + Val(Mid(doc.size, i * 2 + 1, 2), 16)
            end for
            need = 0
            if dur > 0 then need = Int(sizeD# / 1024 / dur)
            return {
                id: doc.id, accessHash: doc.access_hash, fileRef: baHex(doc.file_reference),
                dcId: doc.dc_id, size: doc.size, mime: doc.mime_type,
                w: a.w, h: a.h, duration: dur, need: need,
                streaming: tlTrue(a.supports_streaming)
            }
        end if
    end for
    return invalid
end function

' Vazão que o player consegue sustentar hoje (6 workers no stick ~230 KB/s), com margem
function historyKbsBudget() as integer
    return 170
end function

' Escolhe, entre o vídeo original e as versões alternativas do Telegram (alt_documents),
' a de maior resolução que cabe na vazão; se nenhuma couber, a mais leve.
function historyVideoInfo(md as dynamic) as dynamic
    if md = invalid then return invalid
    if md["_"] <> "messageMediaDocument" then return invalid
    cands = []
    mainV = historyDocVideo(md.document)
    if mainV <> invalid then cands.Push(mainV)
    if md.alt_documents <> invalid then
        for each d in md.alt_documents
            v = historyDocVideo(d)
            if v <> invalid and Instr(1, v.mime, "video/") = 1 then cands.Push(v)
        end for
    end if
    if cands.Count() = 0 then return invalid
    best = invalid
    lightest = cands[0]
    opts = []
    for each v in cands
        opts.Push(v.w.ToStr() + "x" + v.h.ToStr() + " " + v.need.ToStr() + "KB/s")
        if v.need < lightest.need then lightest = v
        if v.need <= historyKbsBudget() then
            if best = invalid then
                best = v
            else if v.h > best.h then
                best = v
            end if
        end if
    end for
    if best = invalid then best = lightest
    best.options = opts.Join(", ")
    best.alts = cands.Count()
    return best
end function

'  Foto: escolhe o maior tamanho que cabe na TV (lado <= 1920); se todos forem maiores, o menor deles.
' Devolve { kind: "photo", id, accessHash, fileRef, dcId, thumb, w, h, size } ou invalid.
function historyPhotoInfo(md as dynamic) as dynamic
    if md = invalid or md["_"] <> "messageMediaPhoto" then return invalid
    ph = md.photo
    if ph = invalid or ph["_"] <> "photo" or ph.sizes = invalid then return invalid
    best = invalid
    smallestBig = invalid
    for each sz in ph.sizes
        k = sz["_"]
        if (k = "photoSize" or k = "photoSizeProgressive") and sz.w <> invalid then
            bytes = 0
            if k = "photoSize" then bytes = sz.size
            if k = "photoSizeProgressive" and sz.sizes <> invalid and sz.sizes.Count() > 0 then bytes = sz.sizes[sz.sizes.Count() - 1]
            c = { type: sz.type, w: sz.w, h: sz.h, size: bytes }
            if sz.w <= 1920 and sz.h <= 1920 then
                if best = invalid or c.w * c.h > best.w * best.h then best = c
            else
                if smallestBig = invalid or c.w * c.h < smallestBig.w * smallestBig.h then smallestBig = c
            end if
        end if
    end for
    if best = invalid then best = smallestBig
    if best = invalid then return invalid
    return { kind: "photo", id: ph.id, accessHash: ph.access_hash, fileRef: baHex(ph.file_reference), dcId: ph.dc_id,
             thumb: best.type, w: best.w, h: best.h, size: best.size, mime: "image/jpeg" }
end function

' Áudio (voz ou música): { kind: "audio", id, accessHash, fileRef, dcId, size, mime, duration, title, performer, voice, need }
function historyAudioInfo(md as dynamic) as dynamic
    if md = invalid or md["_"] <> "messageMediaDocument" then return invalid
    doc = md.document
    if doc = invalid or doc["_"] <> "document" or doc.attributes = invalid then return invalid
    au = invalid
    fname = ""
    for each a in doc.attributes
        if a["_"] = "documentAttributeAudio" then au = a
        if a["_"] = "documentAttributeFilename" and a.file_name <> invalid then fname = a.file_name
        if a["_"] = "documentAttributeVideo" then return invalid
    end for
    if au = invalid then return invalid
    dur = 0
    if au.duration <> invalid then dur = au.duration
    title = ""
    if au.title <> invalid then title = au.title
    if title = "" then title = fname
    performer = ""
    if au.performer <> invalid then performer = au.performer
    total# = tlLongVal(doc.size)
    need = 0
    if dur > 0 then need = Int(total# / 1024 / dur)
    return { kind: "audio", id: doc.id, accessHash: doc.access_hash, fileRef: baHex(doc.file_reference), dcId: doc.dc_id,
             size: doc.size, mime: doc.mime_type, duration: dur, title: title, performer: performer,
             voice: tlTrue(au.voice), need: need }
end function

function historyBuild(res as object) as object
    out = []
    users = {}
    for each u in res.users
        if u.id <> invalid then users["u" + u.id] = u
    end for
    chats = {}
    for each c in res.chats
        if c.id <> invalid then chats["c" + c.id] = c
    end for

    for each msg in res.messages
        if msg["_"] = "message" or msg["_"] = "messageService" then
            ' remetente
            sender = ""
            if tlTrue(msg.out) then
                sender = "Você"
            else
                pk = chatsPeerKey(msg.from_id)
                if pk = "" then pk = chatsPeerKey(msg.peer_id)
                if Left(pk, 1) = "u" then
                    sender = userDisplayName(users[pk])
                else if chats[pk] <> invalid and chats[pk].title <> invalid then
                    sender = chats[pk].title
                end if
            end if
            item = { msgId: msg.id, title: sender + "  ·  " + fmtDate(msg.date), preview: "", isVideo: false, video: invalid,
                     out: tlTrue(msg.out), sender: sender, text: "", time: fmtChatTime(msg.date), mediaLabel: "",
                     mediaKind: "", media: invalid }
            if msg["_"] = "messageService" then
                item.preview = "[evento]"
                item.text = "evento da conversa"
            else
                vi = historyVideoInfo(msg.media)
                text = ""
                if msg.message <> invalid then text = msg.message.Replace(Chr(10), " ")
                item.text = text
                pi = invalid
                ai = invalid
                if vi = invalid then pi = historyPhotoInfo(msg.media)
                if vi = invalid and pi = invalid then ai = historyAudioInfo(msg.media)
                if vi <> invalid then
                    item.mediaKind = "video"
                    item.isVideo = true
                    item.video = vi
                    item.mediaLabel = "Vídeo · " + fmtDuration(vi.duration) + " · " + fmtResolution(vi.w, vi.h) + " · " + fmtSize(tlLongVal(vi.size))
                    info = "[Vídeo " + fmtDuration(vi.duration) + " · " + fmtResolution(vi.w, vi.h) + " · " + fmtSize(tlLongVal(vi.size))
                    if vi.alts > 1 then info = info + " · " + vi.alts.ToStr() + " qualidades"
                    info = info + "]"
                    item.preview = (info + " " + text).Trim()
                else if pi <> invalid then
                    item.mediaKind = "photo"
                    item.media = pi
                    item.mediaLabel = "Foto · " + pi.w.ToStr() + "x" + pi.h.ToStr()
                    if pi.size > 0 then item.mediaLabel = item.mediaLabel + " · " + fmtSize(pi.size + 0&)
                    item.preview = ("[Foto] " + text).Trim()
                else if ai <> invalid then
                    item.mediaKind = "audio"
                    item.media = ai
                    if ai.voice then
                        item.mediaLabel = "Áudio · " + fmtDuration(ai.duration)
                    else
                        nm = ai.title
                        if ai.performer <> "" then nm = ai.performer + " - " + nm
                        if nm = "" then nm = "Música"
                        item.mediaLabel = nm + " · " + fmtDuration(ai.duration)
                    end if
                    item.preview = ("[" + item.mediaLabel + "] " + text).Trim()
                else
                    item.mediaLabel = chatsMediaLabel(msg)
                    item.preview = (item.mediaLabel + " " + text).Trim()
                end if
                if Len(item.preview) > 90 then item.preview = Left(item.preview, 90) + "…"
            end if
            out.Push(item)
        end if
    end for
    return out
end function

' Hora no estilo da lista do Telegram: "14:32" se for hoje, "08/12" se não
function fmtChatTime(unix as integer) as string
    dt = CreateObject("roDateTime")
    dt.FromSeconds(unix)
    dt.ToLocalTime()
    now = CreateObject("roDateTime")
    now.ToLocalTime()
    hh = dt.GetHours() : mi = dt.GetMinutes() : dd = dt.GetDayOfMonth() : mo = dt.GetMonth()
    if dd = now.GetDayOfMonth() and mo = now.GetMonth() and dt.GetYear() = now.GetYear() then
        return uiPad2(hh) + ":" + uiPad2(mi)
    end if
    return uiPad2(dd) + "/" + uiPad2(mo)
end function

function uiPad2(v as integer) as string
    if v < 10 then return "0" + v.ToStr()
    return v.ToStr()
end function

' Iniciais do avatar: primeira letra das duas primeiras palavras
function uiInitials(title as string) as string
    words = title.Trim().Split(" ")
    s = ""
    for each w in words
        if Len(w) > 0 and Len(s) < 2 then
            c = Left(w, 1)
            if c <> "(" and c <> "[" and c <> "@" and c <> "*" then s = s + UCase(c)
        end if
    end for
    if s = "" then s = "?"
    return s
end function

' Uma das 7 cores de avatar do Telegram, escolhida pelo id (sempre a mesma para a mesma conversa)
function uiAvatarColor(idHex as string) as string
    colors = ["0xE17076FF", "0xFAA774FF", "0xA695E7FF", "0x7BC862FF", "0x6EC9CBFF", "0x65AADDFF", "0xEE7AAEFF"]
    v = 0
    if Len(idHex) >= 2 then v = Val(Left(idHex, 2), 16)
    return colors[v mod 7]
end function
