' ============================================================
' transport.brs - TCP "intermediate" do MTProto sobre roStreamSocket
' Início da conexão: 0xeeeeeeee; cada pacote: tamanho (4 bytes LE) + dados
' ============================================================

function tcpMakeAddr(host as string, port as integer) as object
    addr = CreateObject("roSocketAddress")
    if not addr.SetAddress(host + ":" + port.ToStr()) then
        mtLog("  SetAddress falhou, usando SetHostName/SetPort")
        addr = CreateObject("roSocketAddress")
        addr.SetHostName(host)
        addr.SetPort(port)
    end if
    return addr
end function

function tcpStatusStr(sock as object) as string
    s = "status=" + sock.Status().ToStr()
    if sock.eOK() then s = s + " eOK"
    if sock.eInProgress() then s = s + " eInProgress"
    if sock.eWouldBlock() then s = s + " eWouldBlock"
    if sock.eAgain() then s = s + " eAgain"
    if sock.eHostUnreach() then s = s + " eHostUnreach"
    if sock.IsConnected() then s = s + " conectado"
    if sock.IsWritable() then s = s + " gravável"
    if sock.IsException() then s = s + " exceção"
    return s
end function

' Tenta conectar de dois jeitos, porque o comportamento do roStreamSocket
' varia entre firmwares:
'   A) assíncrono com message port (espera ficar conectado/gravável)
'   B) bloqueante, sem message port (o Connect() só volta quando conecta)
function tcpConnect(host as string, port as integer, timeoutMs = 8000 as integer) as object
    ' --- A) assíncrono
    mp = CreateObject("roMessagePort")
    sock = CreateObject("roStreamSocket")
    sock.SetMessagePort(mp)
    sock.SetSendToAddress(tcpMakeAddr(host, port))
    sock.NotifyReadable(true)
    sock.NotifyWritable(true)
    sock.NotifyException(true)
    ok = sock.Connect()
    mtLog("  [A] Connect()=" + tcpBool(ok) + " " + tcpStatusStr(sock))
    t = CreateObject("roTimespan")
    connected = false
    while t.TotalMilliseconds() < timeoutMs
        if sock.IsException() then exit while
        ' No Roku, IsConnected() não atualiza no modo assíncrono (fica em
        ' eInProgress), mas o socket fica gravável quando a conexão completa.
        if sock.IsConnected() or sock.IsWritable() then connected = true : exit while
        wait(100, mp)
    end while
    if connected then
        sock.NotifyWritable(false)
        conn = tcpFinishConnect(sock, mp)
        if conn <> invalid then
            mtLog("  [A] conectado em " + t.TotalMilliseconds().ToStr() + " ms")
            return conn
        end if
    end if
    mtLog("  [A] falhou: " + tcpStatusStr(sock))
    sock.Close()

    ' --- B) bloqueante
    sock = CreateObject("roStreamSocket")
    sock.SetSendToAddress(tcpMakeAddr(host, port))
    t.Mark()
    ok = sock.Connect()
    mtLog("  [B] Connect()=" + tcpBool(ok) + " " + tcpStatusStr(sock) + " (" + t.TotalMilliseconds().ToStr() + " ms)")
    if ok or sock.IsConnected() then
        mp = CreateObject("roMessagePort")
        sock.SetMessagePort(mp)
        sock.NotifyReadable(true)
        return tcpFinishConnect(sock, mp)
    end if
    sock.Close()
    return invalid
end function

function tcpFinishConnect(sock as object, mp as object) as object
    conn = { sock: sock, port: mp, rx: CreateObject("roByteArray") }
    if not tcpSendRaw(conn, baFromHex("eeeeeeee")) then
        mtLog("  falha ao enviar cabeçalho do transporte")
        return invalid
    end if
    return conn
end function

sub tcpClose(conn as object)
    if conn <> invalid then conn.sock.Close()
end sub

function tcpSendRaw(conn as object, data as object) as boolean
    sent = 0
    total = data.Count()
    t = CreateObject("roTimespan")
    while sent < total
        n = conn.sock.Send(data, sent, total - sent)
        if n > 0 then
            sent = sent + n
        else
            if t.TotalMilliseconds() > 15000 then return false
            wait(10, conn.port)
        end if
    end while
    return true
end function

function tcpSendPacket(conn as object, payload as object) as boolean
    n = payload.Count()
    pkt = CreateObject("roByteArray")
    pkt.Push(n and 255)
    pkt.Push((n >> 8) and 255)
    pkt.Push((n >> 16) and 255)
    pkt.Push((n >> 24) and 255)
    pkt.Append(payload)
    return tcpSendRaw(conn, pkt)
end function

' lê o que houver no socket para conn.rx
sub tcpPump(conn as object)
    n = conn.sock.GetCountRcvBuf()
    while n > 0
        tmp = CreateObject("roByteArray")
        tmp[n - 1] = 0
        got = conn.sock.Receive(tmp, 0, n)
        if got <= 0 then exit while
        if got < n then tmp = baSlice(tmp, 0, got)
        conn.rx.Append(tmp)
        n = conn.sock.GetCountRcvBuf()
    end while
end sub

' Retorna o próximo pacote completo (roByteArray) ou invalid.
' conn.err = "timeout" (nada chegou a tempo) ou "fechada"/"transporte" (conexão perdida)
function tcpRecvPacket(conn as object, timeoutMs = 20000 as integer) as object
    conn.err = ""
    t = CreateObject("roTimespan")
    while true
        tcpPump(conn)
        rx = conn.rx
        if rx.Count() >= 4 then
            n = rx[0] + rx[1] * 256 + rx[2] * 65536 + rx[3] * 16777216
            if rx.Count() >= 4 + n then
                pkt = baSlice(rx, 4, n)
                rest = rx.Count() - 4 - n
                if rest > 0 then
                    conn.rx = baSlice(rx, 4 + n, rest)
                else
                    conn.rx = CreateObject("roByteArray")
                end if
                ' pacote de 4 bytes = código de erro do transporte (ex.: -404)
                if n = 4 then
                    code = tlrInt(tlReader(pkt))
                    mtLog("Erro de transporte: " + code.ToStr())
                    conn.err = "transporte"
                    return invalid
                end if
                return pkt
            end if
        end if
        if t.TotalMilliseconds() > timeoutMs then
            conn.err = "timeout"
            return invalid
        end if
        ' No Roku, IsConnected() não é confiável em socket assíncrono: usa exceção
        if conn.sock.IsException() then
            mtLog("Conexão fechada pelo servidor")
            conn.err = "fechada"
            return invalid
        end if
        wait(50, conn.port)
    end while
    return invalid
end function

function tcpBool(b as boolean) as string
    if b then return "true"
    return "false"
end function
