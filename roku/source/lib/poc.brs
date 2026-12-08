' ============================================================
' poc.brs - diagnóstico: handshake + ping + help.getNearestDc
' ============================================================
function mtRunPoc(forceNew as boolean) as boolean
    total = CreateObject("roTimespan")
    s = mtOpen(2, forceNew)
    if s = invalid then return false
    t = CreateObject("roTimespan")
    pingId = randomBytes(8)
    r = mtCall(s, baConcat([tlCtor("7abe77ec"), pingId]))
    if r = invalid then mtLog("Ping falhou") : tcpClose(s.conn) : return false
    tlrCtor(r) : tlrRaw(r, 8)
    if baHex(tlrRaw(r, 8)) = baHex(pingId) then mtLog("PONG em " + t.TotalMilliseconds().ToStr() + " ms")
    r = mtInvoke(s, tlCtor("1fb33026"))      ' help.getNearestDc
    tcpClose(s.conn)
    e = mtRpcError(r)
    if e <> invalid then
        mtLog("rpc_error " + e.code.ToStr() + ": " + e.message)
    else if tlrCtor(r) = tlId("8e1a1775") then
        country = tlrString(r)
        thisDc = tlrInt(r)
        mtLog("nearestDc: país=" + country + " dc=" + thisDc.ToStr() + " mais_próximo=" + tlrInt(r).ToStr())
    end if
    mtLog("Diagnóstico concluído em " + (total.TotalMilliseconds() / 1000).ToStr() + " s")
    return true
end function
