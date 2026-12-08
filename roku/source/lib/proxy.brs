' ============================================================
' proxy.brs - servidor HTTP local (127.0.0.1) que entrega um arquivo ao nó Video,
' respeitando Range (o player pede pedaços ao avançar/voltar e para ler o "moov" no fim do MP4).
'
' proxyServe(src, port): src = { total (LongInteger), mime, partSize, getPart(offset) -> roByteArray }
' Para quando GetGlobalAA().top.stop = true (dentro de Task) ou quando src.stopAfterRequests acabar (testes).
' ============================================================

function proxyServe(src as object, port as integer) as boolean
    mp = CreateObject("roMessagePort")
    srv = CreateObject("roStreamSocket")
    addr = CreateObject("roSocketAddress")
    addr.SetPort(port)
    srv.SetAddress(addr)
    srv.SetMessagePort(mp)
    srv.NotifyReadable(true)
    if not srv.Listen(4) then
        mtLog("Não consegui abrir a porta " + port.ToStr() + ": " + tcpStatusStr(srv))
        return false
    end if
    mtLog("Servidor de vídeo em 127.0.0.1:" + port.ToStr())
    uiSet("proxyReady", true)
    src.cache = {}          ' offset (string) -> roByteArray
    src.cacheOrder = []     ' LRU: mais antigo primeiro
    if src.cacheMax = invalid then src.cacheMax = 8   ' 8 x 512 KB = 4 MB
    mtLog("AES-IGE nativo: " + tcpBool(aesHasNativeIge()))
    src.stats = { parts: 0, bytes: 0&, ms: 0 }
    served = 0
    pending = invalid
    while not proxyStopRequested()
        if pending = invalid then
            wait(200, mp)
            if srv.IsReadable() then
                pending = srv.Accept()
                if pending <> invalid and not (pending.IsConnected() or pending.eOK()) then pending = invalid
            end if
        end if
        if pending <> invalid then
            client = pending
            pending = invalid
            pending = proxyHandle(src, srv, client, mp)
            served = served + 1
            if src.stopAfterRequests <> invalid and served >= src.stopAfterRequests then exit while
        end if
    end while
    srv.Close()
    return true
end function

function proxyStopRequested() as boolean
    g = GetGlobalAA()
    if g.top <> invalid then
        if g.top.hasField("stop") then return g.top.stop
    end if
    return false
end function

' Lê a requisição, responde e transmite. Se chegar uma conexão nova no meio (o player fez seek),
' interrompe e devolve o socket novo para ser atendido em seguida.
function proxyHandle(src as object, srv as object, client as object, mp as object) as dynamic
    client.SetMessagePort(mp)
    client.NotifyReadable(true)
    conn = { sock: client, port: mp, rx: CreateObject("roByteArray") }
    ' cabeçalhos
    req = ""
    t = CreateObject("roTimespan")
    while Instr(1, req, Chr(13) + Chr(10) + Chr(13) + Chr(10)) = 0
        tcpPump(conn)
        req = conn.rx.ToAsciiString()
        if t.TotalMilliseconds() > 5000 or client.IsException() then client.Close() : return invalid
        if Instr(1, req, Chr(13) + Chr(10) + Chr(13) + Chr(10)) = 0 then wait(20, mp)
    end while
    lower = LCase(req)
    isHead = Left(lower, 4) = "head"
    total& = src.total
    startB& = 0
    endB& = total& - 1
    partial = false
    p = Instr(1, lower, "range: bytes=")
    if p > 0 then
        spec = Mid(lower, p + 13)
        spec = Left(spec, Instr(1, spec, Chr(13)) - 1)
        dash = Instr(1, spec, "-")
        if dash > 1 then startB& = parseLong(Left(spec, dash - 1))
        if dash > 0 and dash < Len(spec) then endB& = parseLong(Mid(spec, dash + 1))
        if dash = 1 then        ' "bytes=-N": últimos N bytes
            startB& = total& - parseLong(Mid(spec, 2))
            endB& = total& - 1
        end if
        if endB& > total& - 1 then endB& = total& - 1
        partial = true
    end if
    if startB& < 0 or startB& > endB& then
        tcpSendRaw(conn, proxyAscii("HTTP/1.1 416 Range Not Satisfiable" + proxyCrlf() + "Content-Range: bytes */" + total&.ToStr() + proxyCrlf() + "Content-Length: 0" + proxyCrlf() + "Connection: close" + proxyCrlf() + proxyCrlf()))
        client.Close()
        return invalid
    end if
    length& = endB& - startB& + 1
    h = ""
    if partial then
        h = "HTTP/1.1 206 Partial Content" + proxyCrlf() + "Content-Range: bytes " + startB&.ToStr() + "-" + endB&.ToStr() + "/" + total&.ToStr() + proxyCrlf()
    else
        h = "HTTP/1.1 200 OK" + proxyCrlf()
    end if
    h = h + "Content-Type: " + src.mime + proxyCrlf() + "Accept-Ranges: bytes" + proxyCrlf() + "Content-Length: " + length&.ToStr() + proxyCrlf() + "Connection: close" + proxyCrlf() + proxyCrlf()
    mtLog("HTTP " + Left(req, Instr(1, req, Chr(13)) - 1) + " -> " + startB&.ToStr() + "-" + endB&.ToStr())
    if not tcpSendRaw(conn, proxyAscii(h)) then client.Close() : return invalid
    if isHead then client.Close() : return invalid

    psz& = src.partSize
    pos& = startB&
    while pos& <= endB&
        aligned& = pos& - (pos& mod psz&)
        ck = aligned&.ToStr()
        part = src.cache[ck]
        if part = invalid then
            tp = CreateObject("roTimespan")
            part = src.getPart(aligned&)
            if part = invalid then client.Close() : return invalid
            ms = tp.TotalMilliseconds()
            src.cache[ck] = part
            src.cacheOrder.Push(ck)
            while src.cacheOrder.Count() > src.cacheMax
                src.cache.Delete(src.cacheOrder.Shift())
            end while
            src.stats.parts = src.stats.parts + 1
            src.stats.bytes = src.stats.bytes + part.Count()
            src.stats.ms = src.stats.ms + ms
            if ms > 0 then kbs = Int(part.Count() / ms) else kbs = 0
            info = "bloco " + (aligned& \ psz&).ToStr() + ": " + ms.ToStr() + " ms = " + kbs.ToStr() + " KB/s"
            if src.lastDecMs <> invalid then info = info + " (decifrar " + src.lastDecMs.ToStr() + " ms)"
            mtLog(info)
        end if
        fromOfs = (pos& - aligned&)
        avail& = part.Count() - fromOfs
        if avail& <= 0 then exit while
        want& = endB& - pos& + 1
        if want& < avail& then n = want& else n = avail&
        if fromOfs = 0 and n = part.Count() then chunk = part else chunk = baSlice(part, fromOfs, n)
        if not tcpSendRaw(conn, chunk) then exit while
        pos& = pos& + n
        ' seek do player: nova conexão esperando -> larga esta.
        ' No Roku o IsReadable() do socket de escuta pode ficar "true" sem conexão nova: só larga
        ' a atual se o Accept() devolver um socket de verdade (senão o player era desconectado a cada bloco).
        if srv.IsReadable() then
            nxt = srv.Accept()
            if nxt <> invalid then
                if nxt.IsConnected() or nxt.eOK() then
                    mtLog("(nova conexão do player: seek)")
                    client.Close()
                    return nxt
                end if
            end if
        end if
        if proxyStopRequested() then exit while
    end while
    client.Close()
    return invalid
end function

function proxyCrlf() as string
    return Chr(13) + Chr(10)
end function

function proxyAscii(s as string) as object
    ba = CreateObject("roByteArray")
    ba.FromAsciiString(s)
    return ba
end function
