' ============================================================
' chats.brs - lista de conversas (messages.getDialogs)
' chatsLoad(limit) -> roArray de { title, preview, unread, kind, id, accessHash, pinned } ou invalid
' ============================================================

' after: invalid = primeira página; senão o último item já carregado (date, topMsg, kind, id, accessHash)
function chatsLoad(limit as integer, after = invalid as dynamic) as dynamic
    home = mtHomeDc()
    if home = 0 then mtLog("Não está logado") : return invalid
    s = mtOpen(home)
    if s = invalid then return invalid

    t = CreateObject("roTimespan")
    ' messages.getDialogs#a0f4cb4f flags:# offset_date offset_id offset_peer limit hash
    if after = invalid then
        q = baConcat([tlCtor("a0f4cb4f"), tlInt(0), tlInt(0), tlInt(0), tlCtor("7f3b18ea"), tlInt(limit), tlLong(0)])
    else
        q = baConcat([tlCtor("a0f4cb4f"), tlInt(0), tlInt(after.date), tlInt(after.topMsg), historyInputPeer(after), tlInt(limit), tlLong(0)])
    end if
    r = mtInvoke(s, q)
    tcpClose(s.conn)
    e = mtRpcError(r)
    if e <> invalid then
        mtLog("getDialogs erro " + e.code.ToStr() + ": " + e.message)
        return invalid
    end if
    netMs = t.TotalMilliseconds()
    t.Mark()
    res = tlParse(r)
    if res = invalid then mtLog("getDialogs ilegível: " + r.fail) : return invalid
    mtLog("getDialogs: " + r.buf.Count().ToStr() + " bytes; rede " + netMs.ToStr() + " ms, parse " + t.TotalMilliseconds().ToStr() + " ms")
    return chatsBuild(res)
end function

function chatsPeerKey(p as object) as string
    if p = invalid then return ""
    k = p["_"]
    if k = "peerUser" then return "u" + p.user_id
    if k = "peerChat" then return "c" + p.chat_id
    if k = "peerChannel" then return "c" + p.channel_id
    return ""
end function

function chatsMediaLabel(msg as object) as string
    md = msg.media
    if md = invalid then return ""
    k = md["_"]
    if k = "messageMediaPhoto" then return "[Foto]"
    if k = "messageMediaDocument" then
        doc = md.document
        if doc <> invalid and doc.attributes <> invalid then
            for each a in doc.attributes
                if a["_"] = "documentAttributeVideo" then
                    if tlTrue(a.round_message) then return "[Vídeo redondo]"
                    return "[Vídeo]"
                end if
                if a["_"] = "documentAttributeAudio" then
                    if tlTrue(a.voice) then return "[Áudio]"
                    return "[Música]"
                end if
                if a["_"] = "documentAttributeSticker" then return "[Figurinha]"
                if a["_"] = "documentAttributeAnimated" then return "[GIF]"
            end for
        end if
        return "[Arquivo]"
    end if
    if k = "messageMediaWebPage" then return ""
    if k = "messageMediaPoll" then return "[Enquete]"
    if k = "messageMediaGeo" or k = "messageMediaGeoLive" or k = "messageMediaVenue" then return "[Localização]"
    if k = "messageMediaContact" then return "[Contato]"
    return "[Mídia]"
end function

function chatsBuild(res as object) as object
    out = []
    kind = res["_"]
    if kind = "messages.dialogsNotModified" then return out

    users = {}
    for each u in res.users
        if u.id <> invalid then users["u" + u.id] = u
    end for
    chats = {}
    for each c in res.chats
        if c.id <> invalid then chats["c" + c.id] = c
    end for
    msgs = {}
    for each msg in res.messages
        if msg.id <> invalid then msgs[chatsPeerKey(msg.peer_id) + "_" + msg.id.ToStr()] = msg
    end for

    for each d in res.dialogs
        if d["_"] = "dialog" then
            pk = chatsPeerKey(d.peer)
            item = { id: "", accessHash: "", kind: "", title: "?", preview: "", unread: d.unread_count, pinned: tlTrue(d.pinned),
                     topMsg: d.top_message, date: 0 }
            if Left(pk, 1) = "u" then
                u = users[pk]
                item.kind = "user"
                item.id = Mid(pk, 2)
                if u <> invalid then
                    if tlTrue(u.self) then item.title = "Mensagens salvas" : item.kind = "self" else item.title = userDisplayName(u)
                    if u.access_hash <> invalid then item.accessHash = u.access_hash
                    if tlTrue(u.bot) and item.kind = "user" then item.kind = "bot"
                end if
            else
                c = chats[pk]
                item.id = Mid(pk, 2)
                if c <> invalid then
                    if c.title <> invalid then item.title = c.title
                    if c["_"] = "channel" then
                        if tlTrue(c.broadcast) then item.kind = "channel" else item.kind = "supergroup"
                        if c.access_hash <> invalid then item.accessHash = c.access_hash
                    else
                        item.kind = "group"
                    end if
                end if
            end if
            msg = msgs[pk + "_" + d.top_message.ToStr()]
            if msg <> invalid and msg.date <> invalid then item.time = fmtChatTime(msg.date) else item.time = ""
            if msg <> invalid and msg.date <> invalid then item.date = msg.date
            if msg <> invalid then
                if msg["_"] = "messageService" then
                    item.preview = "[evento]"
                else
                    label = chatsMediaLabel(msg)
                    text = ""
                    if msg.message <> invalid then text = msg.message
                    item.preview = (label + " " + text).Trim()
                end if
                item.preview = item.preview.Replace(Chr(10), " ")
                if Len(item.preview) > 80 then item.preview = Left(item.preview, 80) + "…"
            end if
            item.initials = uiInitials(item.title)
            item.color = uiAvatarColor(item.id)
            out.Push(item)
        end if
    end for
    return out
end function
