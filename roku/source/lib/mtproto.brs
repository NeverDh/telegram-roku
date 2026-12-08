' ============================================================
' mtproto.brs - MTProto 2.0 em BrightScript puro
'   * criação da chave de autorização (handshake DH)
'   * mensagens criptografadas (AES-256-IGE + SHA-256)
'   * ping e chamadas RPC simples
' Referência: https://core.telegram.org/mtproto
' ============================================================

function mtDcList() as object
    return {
        "1": "149.154.175.50",
        "2": "149.154.167.51",
        "3": "149.154.175.100",
        "4": "149.154.167.91",
        "5": "149.154.171.5"
    }
end function

' Primo DH 2048 bits usado pelos servidores do Telegram
function mtKnownDhPrime() as string
    return "c71caeb9c6b1c9048e6c522f70f13f73980d40238e3e21c14934d037563d930f48198a0aa7c14058229493d22530f4dbfa336f6e0ac925139543aed44cce7c3720fd51f69458705ac68cd4fe6b6b13abdc9746512969328454f18faf8c595f642477fe96bb2a941d5bcd1d4ac8cc49880708fa9b378e3c4f3a9060bee67cf9a4a4a695811051907e162753b56b0f6b410dba74d8a84b2a14b3144e0ef1284754fd17ed950d5965b4b9dd46582db1178d169c6bc465b0d6ff9ca3928fef5b9ae4e418fc15e83ebea0f87fa9ff5eed70050ded2849f47bf959d956850ce929851f0d8115f635b105ee2e4e15d04b2454bf6f4fadf034b10403119cd8e3b92fcc5b"
end function

function mtNewState(dc as integer) as object
    return {
        dc: dc,
        host: mtDcList()[dc.ToStr()],
        port: 443,
        conn: invalid,
        authKey: invalid,
        authKeyId: invalid,
        salt: invalid,
        sessionId: invalid,
        timeOffset: 0&,
        lastMsgId: 0&,
        seq: 0
    }
end function

' ------------------------------------------------------------
' msg_id: (unixtime << 32) + fração, múltiplo de 4, crescente
' ------------------------------------------------------------
function mtMsgId(s as object) as LongInteger
    dt = CreateObject("roDateTime")
    secs& = dt.AsSeconds() + s.timeOffset
    ms& = dt.GetMilliseconds()
    id& = secs& * 4294967296& + (ms& * 4294967296&) \ 1000&
    id& = id& - (id& mod 4&)
    if id& <= s.lastMsgId then id& = s.lastMsgId + 4&
    s.lastMsgId = id&
    return id&
end function

' ------------------------------------------------------------
' Mensagens não criptografadas (só no handshake)
' ------------------------------------------------------------
function mtSendPlain(s as object, body as object) as boolean
    pkt = baConcat([baFromHex("0000000000000000"), tlLong(mtMsgId(s)), tlInt(body.Count()), body])
    return tcpSendPacket(s.conn, pkt)
end function

function mtRecvPlain(s as object) as object
    pkt = tcpRecvPacket(s.conn, 30000)
    if pkt = invalid then return invalid
    r = tlReader(pkt)
    r.ofs = 16
    n = tlrU32(r)
    return tlReader(baSlice(pkt, 20, n))
end function

' ------------------------------------------------------------
' Fatoração de pq (~63 bits) por Pollard-Brent com Montgomery em 3 limbs
' ------------------------------------------------------------
function mtLongFromLimbs(a as object) as LongInteger
    v& = 0
    for i = a.Count() - 1 to 0 step -1
        v& = v& * 1073741824& + a[i]
    end for
    return v&
end function

function mtGcd(a as LongInteger, b as LongInteger) as LongInteger
    while b <> 0
        t& = a mod b
        a = b
        b = t&
    end while
    return a
end function

' Montgomery escalar para n < 2^63 (3 limbs de 30 bits, desenrolado).
' a, b, n: LongInteger < n. Retorna a*b*R^-1 mod n, R = 2^90.
function mtMont3(a as LongInteger, b as LongInteger, c as object) as LongInteger
    B& = 1073741824&
    q& = b \ B&
    b0& = b - q& * B&
    b2& = q& \ B&
    b1& = q& - b2& * B&
    n0& = c.n0 : n1& = c.n1 : n2& = c.n2 : np& = c.np
    T0& = 0 : T1& = 0 : T2& = 0 : T3& = 0
    x& = a
    for i = 1 to 3
        q& = x& \ B&
        ai& = x& - q& * B&
        x& = q&
        t& = T0& + ai& * b0&
        m& = ((t& mod B&) * np&) mod B&
        C& = (t& + m& * n0&) \ B&
        t& = T1& + ai& * b1& + m& * n1& + C&
        C& = t& \ B&
        T0& = t& - C& * B&
        t& = T2& + ai& * b2& + m& * n2& + C&
        C& = t& \ B&
        T1& = t& - C& * B&
        t& = T3& + C&
        C& = t& \ B&
        T2& = t& - C& * B&
        T3& = C&
    end for
    ' resultado < 2n < 2^64: subtrai n por limbs se T3 > 0
    if T3& > 0 then
        T0& = T0& - n0&
        if T0& < 0 then T0& = T0& + B& : T1& = T1& - 1
        T1& = T1& - n1&
        if T1& < 0 then T1& = T1& + B& : T2& = T2& - 1
        T2& = T2& - n2& + T3& * B&
    end if
    r& = (T2& * B& + T1&) * B& + T0&
    if r& >= c.nL then r& = r& - c.nL
    return r&
end function

' retorna [p, q] como LongInteger, p < q
function mtFactorPQ(pqBytes as object) as object
    n = bnCopy(bnFromBytes(pqBytes), 3)
    nL& = mtLongFromLimbs(n)
    if nL& mod 2 = 0 then return [2&, nL& \ 2&]
    mc = bnMontCtx(n)
    c = { n0: n[0], n1: n[1], n2: n[2], np: mc.np, nL: nL& }
    for ci = 1 to 50
        add& = ci
        y& = (ci * 7 + 2) mod nL&
        q& = 1
        g& = 1
        r = 1
        x& = y& : ys& = y&
        while g& = 1
            x& = y&
            for i = 1 to r
                y& = mtMont3(y&, y&, c) + add&
                if y& >= nL& then y& = y& - nL&
            end for
            kk = 0
            while kk < r and g& = 1
                ys& = y&
                lim = r - kk
                if lim > 128 then lim = 128
                for i = 1 to lim
                    y& = mtMont3(y&, y&, c) + add&
                    if y& >= nL& then y& = y& - nL&
                    d& = x& - y&
                    if d& < 0 then d& = -d&
                    q& = mtMont3(q&, d&, c)
                end for
                g& = mtGcd(q&, nL&)
                kk = kk + 128
            end while
            r = r * 2
        end while
        if g& = nL& or g& = 0 then
            g& = 1
            while g& = 1
                ys& = mtMont3(ys&, ys&, c) + add&
                if ys& >= nL& then ys& = ys& - nL&
                d& = x& - ys&
                if d& < 0 then d& = -d&
                g& = mtGcd(d&, nL&)
            end while
        end if
        if g& <> nL& and g& > 1 then
            other& = nL& \ g&
            if g& * other& = nL& then
                if g& < other& then return [g&, other&]
                return [other&, g&]
            end if
        end if
    end for
    return invalid
end function

' LongInteger positivo -> bytes big-endian mínimos
function mtLongToBytesBE(v as LongInteger) as object
    out = CreateObject("roByteArray")
    tmp = []
    x& = v
    while x& > 0
        q& = x& \ 256&
        tmp.Push(CInt(x& - q& * 256&))
        x& = q&
    end while
    for i = tmp.Count() - 1 to 0 step -1
        out.Push(tmp[i])
    end for
    return out
end function

' ------------------------------------------------------------
' RSA_PAD (esquema atual de criptografia de p_q_inner_data)
' ------------------------------------------------------------
function mtRsaPad(data as object, key as object) as object
    nBytes = baFromHex(key.n)
    eBytes = baFromHex(key.e)
    dataPadded = baConcat([data, randomBytes(192 - data.Count())])
    reversed = baReverse(dataPadded)
    for attempt = 1 to 20
        tempKey = randomBytes(32)
        dataWithHash = baConcat([reversed, sha256(baConcat([tempKey, dataPadded]))])
        aesEnc = aesIgeEncrypt(dataWithHash, tempKey, baFromHex(String(64, "0")))
        tempKeyXor = baXor(tempKey, sha256(aesEnc))
        keyAesEnc = baConcat([tempKeyXor, aesEnc])  ' 256 bytes
        if baCmp(keyAesEnc, nBytes) < 0 then
            return bnModPowBytes(keyAesEnc, eBytes, nBytes, 256)
        end if
    end for
    return invalid
end function

' ------------------------------------------------------------
' Checagem de intervalo DH: 2^(2048-64) < x < p - 2^(2048-64)
' ------------------------------------------------------------
function mtDhRangeOk(x as object, p as object) as boolean
    ' x e p: 256 bytes BE. Os 8 bytes do topo de x e de (p - x) não podem ser todos zero.
    if x.Count() <> 256 then return false
    if baHex(baSlice(x, 0, 8)) = "0000000000000000" then return false
    pb = bnFromBytes(p) : xb = bnFromBytes(x)
    if bnCmp(xb, pb) >= 0 then return false
    diff = bnToBytes(bnSub(pb, xb), 256)
    if baHex(baSlice(diff, 0, 8)) = "0000000000000000" then return false
    return true
end function

' ------------------------------------------------------------
' Criação da chave de autorização
' ------------------------------------------------------------
function mtCreateAuthKey(s as object) as boolean
    ' 1) req_pq_multi
    nonce = randomBytes(16)
    mtLog("1/5 req_pq_multi")
    mtSendPlain(s, baConcat([tlCtor("be7e8ef1"), nonce]))
    r = mtRecvPlain(s)
    if r = invalid then mtLog("Sem resposta ao req_pq") : return false
    if tlrCtor(r) <> tlId("05162463") then mtLog("Resposta inesperada ao req_pq") : return false
    if baHex(tlrRaw(r, 16)) <> baHex(nonce) then mtLog("nonce não confere") : return false
    serverNonce = tlrRaw(r, 16)
    pq = tlrBytes(r)
    tlrCtor(r) ' vector
    count = tlrU32(r)
    fps = []
    for i = 1 to count
        fps.Push(tlrLongHex(r))
    end for

    key = invalid
    for each candidate in mtRsaKeys()
        for each fp in fps
            if fp = candidate.fp then key = candidate
        end for
    end for
    if key = invalid then mtLog("Nenhuma chave RSA conhecida: " + fps.Join(",")) : return false

    ' 2) fatoração de pq
    mtLog("2/5 fatorando pq = " + baHex(pq))
    t = CreateObject("roTimespan")
    pqf = mtFactorPQ(pq)
    if pqf = invalid then mtLog("Falha ao fatorar pq") : return false
    mtLog("  p=" + pqf[0].ToStr() + " q=" + pqf[1].ToStr() + " (" + t.TotalMilliseconds().ToStr() + " ms)")
    pBytes = mtLongToBytesBE(pqf[0])
    qBytes = mtLongToBytesBE(pqf[1])

    ' 3) req_DH_params com p_q_inner_data_dc criptografado (RSA_PAD)
    newNonce = randomBytes(32)
    inner = baConcat([tlCtor("a9f55f95"), tlBytes(pq), tlBytes(pBytes), tlBytes(qBytes), nonce, serverNonce, newNonce, tlInt(s.dc)])
    mtLog("3/5 req_DH_params (RSA)")
    t.Mark()
    encrypted = mtRsaPad(inner, key)
    if encrypted = invalid then mtLog("Falha no RSA_PAD") : return false
    mtLog("  RSA ok (" + t.TotalMilliseconds().ToStr() + " ms)")
    mtSendPlain(s, baConcat([tlCtor("d712e4be"), nonce, serverNonce, tlBytes(pBytes), tlBytes(qBytes), baFromHex(key.fp), tlBytes(encrypted)]))

    r = mtRecvPlain(s)
    if r = invalid then mtLog("Sem resposta ao req_DH_params") : return false
    ctor = tlrCtor(r)
    if ctor <> tlId("d0e8075c") then mtLog("server_DH_params falhou: " + ctor) : return false
    if baHex(tlrRaw(r, 16)) <> baHex(nonce) then mtLog("nonce não confere (DH)") : return false
    if baHex(tlrRaw(r, 16)) <> baHex(serverNonce) then mtLog("server_nonce não confere (DH)") : return false
    encAnswer = tlrBytes(r)

    ' chaves temporárias
    h1 = sha1(baConcat([newNonce, serverNonce]))
    h2 = sha1(baConcat([serverNonce, newNonce]))
    h3 = sha1(baConcat([newNonce, newNonce]))
    tmpKey = baConcat([h1, baSlice(h2, 0, 12)])
    tmpIv = baConcat([baSlice(h2, 12, 8), h3, baSlice(newNonce, 0, 4)])

    answerWithHash = aesIgeDecrypt(encAnswer, tmpKey, tmpIv)
    ar = tlReader(answerWithHash)
    ar.ofs = 20
    if tlrCtor(ar) <> tlId("b5890dba") then mtLog("server_DH_inner_data inválido") : return false
    if baHex(tlrRaw(ar, 16)) <> baHex(nonce) then mtLog("nonce não confere (inner)") : return false
    if baHex(tlrRaw(ar, 16)) <> baHex(serverNonce) then mtLog("server_nonce não confere (inner)") : return false
    g = tlrInt(ar)
    dhPrime = tlrBytes(ar)
    gA = tlrBytes(ar)
    serverTime& = tlrU32(ar)
    answerLen = ar.ofs - 20
    if baHex(sha1(baSlice(answerWithHash, 20, answerLen))) <> baHex(baSlice(answerWithHash, 0, 20)) then
        mtLog("SHA1 da resposta DH não confere") : return false
    end if
    s.timeOffset = serverTime& - mtNowSeconds()

    if baHex(dhPrime) <> mtKnownDhPrime() then mtLog("dh_prime desconhecido, abortando por segurança") : return false
    if g < 2 or g > 7 then mtLog("g inválido") : return false
    if not mtDhRangeOk(gA, dhPrime) then mtLog("g_a fora do intervalo") : return false

    ' 4) Diffie-Hellman: g_b = g^b mod p
    mtLog("4/5 Diffie-Hellman 2048 bits (pode demorar)")
    t.Mark()
    b = randomBytes(mtDhExponentBytes())
    gBytes = mtLongToBytesBE(g)
    gB = bnModPowBytes(gBytes, b, dhPrime, 256, mtProgress("g^b"))
    mtLog("  g_b ok (" + t.TotalMilliseconds().ToStr() + " ms)")
    if not mtDhRangeOk(gB, dhPrime) then mtLog("g_b fora do intervalo") : return false

    clientInner = baConcat([tlCtor("6643b654"), nonce, serverNonce, tlLong(0), tlBytes(gB)])
    withHash = baConcat([sha1(clientInner), clientInner])
    padLen = (16 - (withHash.Count() mod 16)) mod 16
    if padLen > 0 then withHash.Append(randomBytes(padLen))
    encData = aesIgeEncrypt(withHash, tmpKey, tmpIv)
    mtSendPlain(s, baConcat([tlCtor("f5045f1f"), nonce, serverNonce, tlBytes(encData)]))

    ' 5) auth_key = g_a^b mod p (enquanto o servidor responde)
    mtLog("5/5 calculando auth_key")
    t.Mark()
    authKey = bnModPowBytes(gA, b, dhPrime, 256, mtProgress("auth_key"))
    mtLog("  auth_key ok (" + t.TotalMilliseconds().ToStr() + " ms)")

    r = mtRecvPlain(s)
    if r = invalid then mtLog("Sem resposta ao set_client_DH_params") : return false
    ctor = tlrCtor(r)
    if ctor <> tlId("3bcbf734") then mtLog("dh_gen falhou/retry: " + ctor) : return false
    tlrRaw(r, 32) ' nonce + server_nonce
    hash1 = baHex(tlrRaw(r, 16))

    authHash = sha1(authKey)
    expected = baHex(baSlice(sha1(baConcat([newNonce, baFromHex("01"), baSlice(authHash, 0, 8)])), 4, 16))
    if hash1 <> expected then mtLog("new_nonce_hash1 não confere") : return false

    s.authKey = authKey
    s.authKeyId = baSlice(authHash, 12, 8)
    s.salt = baXor(baSlice(newNonce, 0, 8), baSlice(serverNonce, 0, 8))
    mtLog("Chave de autorização criada! id=" + baHex(s.authKeyId))
    return true
end function

' ------------------------------------------------------------
' MTProto 2.0: criptografia de mensagens
' ------------------------------------------------------------
function mtKdf(authKey as object, msgKey as object, x as integer) as object
    a = sha256(baConcat([msgKey, baSlice(authKey, x, 36)]))
    b = sha256(baConcat([baSlice(authKey, 40 + x, 36), msgKey]))
    key = baConcat([baSlice(a, 0, 8), baSlice(b, 8, 16), baSlice(a, 24, 8)])
    iv = baConcat([baSlice(b, 0, 8), baSlice(a, 8, 16), baSlice(b, 24, 8)])
    return { key: key, iv: iv }
end function

' envia body; retorna msg_id (LongInteger)
function mtSendEncrypted(s as object, body as object, contentRelated as boolean) as LongInteger
    msgId& = mtMsgId(s)
    if contentRelated then
        seq = s.seq * 2 + 1
        s.seq = s.seq + 1
    else
        seq = s.seq * 2
    end if
    plain = baConcat([s.salt, s.sessionId, tlLong(msgId&), tlInt(seq), tlInt(body.Count()), body])
    padLen = 12 + ((16 - ((plain.Count() + 12) mod 16)) mod 16)
    plain.Append(randomBytes(padLen))
    msgKey = baSlice(sha256(baConcat([baSlice(s.authKey, 88, 32), plain])), 8, 16)
    kd = mtKdf(s.authKey, msgKey, 0)
    enc = aesIgeEncrypt(plain, kd.key, kd.iv)
    tcpSendPacket(s.conn, baConcat([s.authKeyId, msgKey, enc]))
    return msgId&
end function

' recebe e descriptografa uma mensagem; retorna { msgId, seq, body } ou invalid
function mtRecvEncrypted(s as object, timeoutMs = 20000 as integer) as object
    pkt = tcpRecvPacket(s.conn, timeoutMs)
    if pkt = invalid then return invalid
    if pkt.Count() < 24 then mtLog("Pacote curto") : return invalid
    if baHex(baSlice(pkt, 0, 8)) <> baHex(s.authKeyId) then mtLog("auth_key_id inesperado") : return invalid
    msgKey = baSlice(pkt, 8, 16)
    kd = mtKdf(s.authKey, msgKey, 8)
    tDec = CreateObject("roTimespan")
    if pkt.Count() > 4096 then
        plain = aesIgeDecryptFast(baSlice(pkt, 24, pkt.Count() - 24), kd.key, kd.iv)
    else
        plain = aesIgeDecrypt(baSlice(pkt, 24, pkt.Count() - 24), kd.key, kd.iv)
    end if
    s.lastDecMs = tDec.TotalMilliseconds()
    check = baSlice(sha256(baConcat([baSlice(s.authKey, 96, 32), plain])), 8, 16)
    if baHex(check) <> baHex(msgKey) then mtLog("msg_key não confere (descriptografia)") : return invalid
    r = tlReader(plain)
    r.ofs = 8
    if baHex(tlrRaw(r, 8)) <> baHex(s.sessionId) then mtLog("session_id diferente") : return invalid
    msgIdHex = tlrLongHex(r)
    seq = tlrU32(r)
    n = tlrU32(r)
    if (seq mod 2) = 1 then s.toAck.Push(msgIdHex)
    ' o msg_id do servidor carrega a hora dele (32 bits altos): corrige o relógio do Roku
    hi = baSlice(plain, 20, 4)
    serverTime& = hi[0] + hi[1] * 256& + hi[2] * 65536& + hi[3] * 16777216&
    if serverTime& > 1600000000& then
        newOffset& = serverTime& - mtNowSeconds()
        diff& = newOffset& - s.timeOffset
        s.timeOffset = newOffset&
        if diff& > 5 or diff& < -5 then mtSaveTimeOffset(newOffset&)
    end if
    return { msgIdHex: msgIdHex, seq: seq, body: baSlice(plain, 32, n) }
end function

' Desembrulha gzip_packed#3072cfa1 se for o caso
function mtUnpack(body as object) as object
    if body.Count() >= 8 and baHex(baSlice(body, 0, 4)) = tlId("3072cfa1") then
        r = tlReader(body)
        r.ofs = 4
        packed = tlrBytes(r)
        t = CreateObject("roTimespan")
        out = gunzip(packed)
        if out = invalid then mtLog("  gzip_packed inválido") : return body
        mtLog("  (gzip: " + packed.Count().ToStr() + " -> " + out.Count().ToStr() + " bytes em " + t.TotalMilliseconds().ToStr() + " ms)")
        return out
    end if
    return body
end function

' Procura um construtor (hex LE) alinhado a 4 bytes no corpo
function mtBodyHasCtor(body as object, ctorLe as string) as boolean
    h = LCase(body.ToHexString())
    p = 1
    while true
        p = Instr(p, h, ctorLe)
        if p = 0 then return false
        if ((p - 1) mod 8) = 0 then return true
        p = p + 1
    end while
    return false
end function

' Processa um objeto recebido; preenche ctx.results[msgIdHex] = reader
sub mtHandleObject(s as object, rawBody as object, ctx as object)
    body = mtUnpack(rawBody)
    r = tlReader(body)
    ctor = tlrCtor(r)
    if ctor = tlId("73f1f8dc") then           ' msg_container
        count = tlrU32(r)
        for i = 1 to count
            idHex = tlrLongHex(r)
            seq = tlrU32(r)
            n = tlrU32(r)
            if (seq mod 2) = 1 then s.toAck.Push(idHex)
            mtHandleObject(s, tlrRaw(r, n), ctx)
        end for
    else if ctor = tlId("f35c6d01") then      ' rpc_result
        req = tlrLongHex(r)
        ctx.results[req] = tlReader(mtUnpack(baSlice(body, 12, body.Count() - 12)))
    else if ctor = tlId("347773c5") then      ' pong
        req = tlrLongHex(r)
        ctx.results[req] = tlReader(body)
    else if ctor = tlId("edab447b") then      ' bad_server_salt
        bad = tlrLongHex(r) : tlrU32(r) : tlrU32(r)
        s.salt = tlrRaw(r, 8)
        ctx.resend[bad] = true
        mtLog("  (servidor trocou o salt, reenviando)")
    else if ctor = tlId("9ec20908") then      ' new_session_created
        tlrRaw(r, 16)
        s.salt = tlrRaw(r, 8)
    else if ctor = tlId("a7eff811") then      ' bad_msg_notification
        bad = tlrLongHex(r) : tlrU32(r)
        code = tlrInt(r)
        if code = 16 or code = 17 then
            ' msg_id muito antigo/no futuro: o relógio já foi corrigido pelo msg_id desta notificação,
            ' então basta reenviar com um msg_id novo
            mtLog("  (relógio ajustado pelo servidor, reenviando)")
            s.lastMsgId = 0&     ' senão o próximo msg_id continua "depois" do que estava no futuro
            ctx.resend[bad] = true
        else
            mtLog("  bad_msg_notification código " + code.ToStr())
            ctx.failed[bad] = code
        end if
    else if ctor = tlId("62d6b459") or ctor = tlId("276d3ec6") then   ' msgs_ack, msg_detailed_info
        ' nada
    else
        ' updates e afins: guarda; marca updateLoginToken#564fe691
        if mtBodyHasCtor(body, tlId("564fe691")) then s.loginTokenUpdated = true
        s.updates.Push(body)
    end if
end sub

function msgIdHexOf(id as LongInteger) as string
    return baHex(tlLong(id))
end function

' Confirma o recebimento das mensagens com seq ímpar (msgs_ack, não é content-related)
sub mtFlushAcks(s as object)
    if s.toAck.Count() = 0 then return
    body = baConcat([tlCtor("62d6b459"), tlCtor("1cb5c415"), tlInt(s.toAck.Count())])
    for each idHex in s.toAck
        body.Append(baFromHex(idHex))
    end for
    s.toAck = []
    mtSendEncrypted(s, body, false)
end sub

' Chamada RPC: envia body e espera o resultado. Retorna tlReader ou invalid.
function mtCall(s as object, body as object, timeoutMs = 20000 as integer) as object
    for attempt = 1 to 3
        idHex = msgIdHexOf(mtSendEncrypted(s, body, true))
        ctx = { results: {}, resend: {}, failed: {} }
        for i = 1 to 30
            msg = mtRecvEncrypted(s, timeoutMs)
            if msg = invalid then return invalid
            mtHandleObject(s, msg.body, ctx)
            mtFlushAcks(s)
            if ctx.results.DoesExist(idHex) then return ctx.results[idHex]
            if ctx.resend.DoesExist(idHex) then exit for
            if ctx.failed.DoesExist(idHex) then return invalid
        end for
    end for
    return invalid
end function

' Chamada de API: a primeira da conexão vai dentro de invokeWithLayer(initConnection(...))
function mtInvoke(s as object, query as object, timeoutMs = 20000 as integer) as object
    if s.inited then return mtCall(s, query, timeoutMs)
    di = CreateObject("roDeviceInfo")
    osv = di.GetOSVersion()
    wrapped = baConcat([
        tlCtor("da9b0d0d"), tlInt(mtLayer()),
        tlCtor("c1cd5ea9"), tlInt(0), tlInt(mtApiId()),
        tlString("Roku " + di.GetModel()),
        tlString("Roku OS " + osv.major + "." + osv.minor),
        tlString("0.2"),
        tlString("pt"), tlString(""), tlString("pt"),
        query
    ])
    r = mtCall(s, wrapped, timeoutMs)
    if r <> invalid then s.inited = true
    return r
end function

' Embrulha a query em invokeWithLayer(initConnection(...)) se for a 1ª da conexão (para envio sem esperar resposta)
function mtWrapQuery(s as object, query as object) as object
    if s.inited then return query
    s.inited = true
    di = CreateObject("roDeviceInfo")
    osv = di.GetOSVersion()
    return baConcat([
        tlCtor("da9b0d0d"), tlInt(mtLayer()),
        tlCtor("c1cd5ea9"), tlInt(0), tlInt(mtApiId()),
        tlString("Roku " + di.GetModel()),
        tlString("Roku OS " + osv.major + "." + osv.minor),
        tlString("0.2"),
        tlString("pt"), tlString(""), tlString("pt"),
        query
    ])
end function

function mtLayer() as integer
    return 237   ' tem que bater com roku/schema/api.json (tools/gen_schema.py)
end function

' Se o reader for rpc_error, devolve { code, message }; senão invalid (sem consumir)
function mtRpcError(r as object) as object
    if r = invalid then return { code: -1, message: "SEM_RESPOSTA" }
    if baHex(baSlice(r.buf, r.ofs, 4)) <> tlId("2144ca19") then return invalid
    r.ofs = r.ofs + 4
    code = tlrInt(r)
    return { code: code, message: tlrString(r) }
end function

' Espera mensagens do servidor por até timeoutMs (updates). false = conexão caiu.
function mtPoll(s as object, timeoutMs as integer) as boolean
    msg = mtRecvEncrypted(s, timeoutMs)
    if msg = invalid then return s.conn.err = "timeout"
    mtHandleObject(s, msg.body, { results: {}, resend: {}, failed: {} })
    mtFlushAcks(s)
    return true
end function

' Ping sem esperar resposta (mantém a conexão viva)
sub mtPingAsync(s as object)
    mtSendEncrypted(s, baConcat([tlCtor("7abe77ec"), randomBytes(8)]), true)
end sub

function mtStartSession(s as object) as boolean
    ' mesmo DC, endereços e portas alternativos (alguns provedores bloqueiam uma porta)
    hosts = [s.host]
    if s.dc = 2 then hosts.Push("95.161.76.100")
    s.conn = invalid
    for each h in hosts
        for each p in [443, 80, 5222]
            mtLog("Tentando " + h + ":" + p.ToStr())
            s.conn = tcpConnect(h, p)
            if s.conn <> invalid then
                s.host = h
                s.port = p
                exit for
            end if
        end for
        if s.conn <> invalid then exit for
    end for
    if s.conn = invalid then mtLog("Falha ao conectar no DC" + s.dc.ToStr() + " (todas as tentativas)") : return false
    s.sessionId = randomBytes(8)
    s.seq = 0
    s.inited = false
    s.toAck = []
    s.updates = []
    s.loginTokenUpdated = false
    return true
end function

' Abre uma sessão pronta num DC: carrega a chave salva ou faz o handshake
function mtOpen(dc as integer, forceNew = false as boolean) as object
    s = mtNewState(dc)
    if forceNew then mtForgetKey(dc)
    haveKey = mtLoadKey(s)
    mtLog("Conectando ao DC" + dc.ToStr() + "...")
    if not mtStartSession(s) then return invalid
    if haveKey then
        mtLog("Chave salva do DC" + dc.ToStr() + " (id " + baHex(s.authKeyId) + ")")
    else
        t = CreateObject("roTimespan")
        if not mtCreateAuthKey(s) then tcpClose(s.conn) : return invalid
        mtSaveKey(s)
        mtLog("Handshake do DC" + dc.ToStr() + " em " + (t.TotalMilliseconds() / 1000).ToStr() + " s")
    end if
    return s
end function

' ------------------------------------------------------------
' Persistência (registro do Roku): uma chave por DC
' ------------------------------------------------------------
function mtReg() as object
    reg = CreateObject("roRegistrySection", "mtproto")
    ' migra o formato antigo (authKey + dc) para authKey_<dc>
    if reg.Exists("authKey") and reg.Exists("dc") then
        d = reg.Read("dc")
        reg.Write("authKey_" + d, reg.Read("authKey"))
        reg.Write("salt_" + d, reg.Read("salt"))
        reg.Delete("authKey") : reg.Delete("salt") : reg.Delete("dc")
        reg.Flush()
    end if
    return reg
end function

sub mtSaveKey(s as object)
    reg = mtReg()
    d = s.dc.ToStr()
    reg.Write("authKey_" + d, baHex(s.authKey))
    reg.Write("salt_" + d, baHex(s.salt))
    reg.Write("timeOffset", s.timeOffset.ToStr())
    reg.Flush()
end sub

function mtLoadKey(s as object) as boolean
    reg = mtReg()
    d = s.dc.ToStr()
    if not reg.Exists("authKey_" + d) then return false
    s.authKey = baFromHex(reg.Read("authKey_" + d))
    s.authKeyId = baSlice(sha1(s.authKey), 12, 8)
    s.salt = baFromHex(reg.Read("salt_" + d))
    if reg.Exists("timeOffset") then s.timeOffset = Val(reg.Read("timeOffset")) + 0&
    return true
end function

sub mtSaveTimeOffset(offset as LongInteger)
    reg = mtReg()
    reg.Write("timeOffset", offset.ToStr())
    reg.Flush()
end sub

sub mtForgetKey(dc as integer)
    reg = mtReg()
    reg.Delete("authKey_" + dc.ToStr())
    reg.Delete("salt_" + dc.ToStr())
    if reg.Read("homeDc") = dc.ToStr() then reg.Delete("homeDc")
    reg.Flush()
end sub

' DC da conta logada (0 = não logado)
function mtHomeDc() as integer
    reg = mtReg()
    if not reg.Exists("homeDc") then return 0
    return Val(reg.Read("homeDc"))
end function

' DC onde a conta mora (descoberto na migração); o QR começa por ele
function mtLoginDc() as integer
    reg = mtReg()
    if not reg.Exists("loginDc") then return 2
    return Val(reg.Read("loginDc"))
end function

sub mtSetLoginDc(dc as integer)
    reg = mtReg()
    reg.Write("loginDc", dc.ToStr())
    reg.Flush()
end sub

sub mtSetHomeDc(dc as integer)
    reg = mtReg()
    if dc = 0 then reg.Delete("homeDc") else reg.Write("homeDc", dc.ToStr())
    reg.Flush()
end sub

' Tamanho do expoente secreto b do Diffie-Hellman, em bytes.
' 32 bytes (256 bits) dá ~128 bits de segurança, o mesmo nível do
' próprio grupo de 2048 bits, e é ~8x mais rápido que 256 bytes.
function mtDhExponentBytes() as integer
    return 32
end function
