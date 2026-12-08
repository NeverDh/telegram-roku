' ============================================================
' auth.brs - login por QR code (auth.exportLoginToken)
' https://core.telegram.org/api/qr-login
' ============================================================

function authBit(v as dynamic, bit as integer) as boolean
    x& = v
    for i = 1 to bit
        x& = x& \ 2&
    end for
    return (x& mod 2&) = 1
end function

function authB64Url(ba as object) as string
    s = ba.ToBase64String()
    s = s.Replace("+", "-")
    s = s.Replace("/", "_")
    s = s.Replace("=", "")
    return s
end function

' User (AA do tlParse) -> "Nome Sobrenome (@usuario)"
function userDisplayName(u as dynamic) as string
    if u = invalid then return "?"
    if u["_"] = "userEmpty" then return "(usuário vazio)"
    if tlTrue(u.deleted) then return "Conta excluída"
    name = ""
    if u.first_name <> invalid then name = u.first_name
    if u.last_name <> invalid then name = (name + " " + u.last_name).Trim()
    if u.username <> invalid then name = name + " (@" + u.username + ")"
    if name = "" then name = "(sem nome)"
    return name
end function

' auth.authorization -> nome do usuário (ou invalid)
function authParseAuthorization(r as object) as dynamic
    obj = tlParse(r)
    if obj = invalid then mtLog("auth.authorization ilegível: " + r.fail) : return invalid
    if obj["_"] <> "auth.authorization" then mtLog("auth.authorization inesperado: " + obj["_"]) : return invalid
    return userDisplayName(obj.user)
end function

function authExportQuery() as object
    return baConcat([tlCtor("b7e085fe"), tlInt(mtApiId()), tlString(mtApiHash()), tlCtor("1cb5c415"), tlInt(0)])
end function

function authLogErr(e as object) as boolean
    mtLog("Erro " + e.code.ToStr() + ": " + e.message)
    if e.message = "SESSION_PASSWORD_NEEDED" then
        mtLog("Sua conta tem verificação em duas etapas (senha); isso ainda não é suportado.")
        uiSet("phase", "Conta com senha (2FA): ainda não suportado")
    else if Instr(1, e.message, "API_ID") > 0 then
        mtLog("Configure api_id e api_hash em roku/source/lib/config.brs")
        uiSet("phase", "Falta configurar api_id / api_hash")
    end if
    return false
end function

' Fluxo completo. logout=true: sai da conta antes de mostrar o QR.
function authMain(logout as boolean) as boolean
    if mtApiId() = 0 or mtApiHash() = "" then
        mtLog("api_id/api_hash não configurados (roku/source/lib/config.brs)")
        uiSet("phase", "Falta configurar api_id / api_hash")
        return false
    end if

    ' --- já logado?
    home = mtHomeDc()
    if home > 0 then
        s = mtOpen(home)
        if s = invalid then return false
        if logout then
            mtLog("Saindo da conta...")
            mtInvoke(s, tlCtor("3e72ba19"))     ' auth.logOut
            mtSetHomeDc(0)
            mtForgetKey(home)                    ' a chave autorizada deixa de valer
            tcpClose(s.conn)
        else
            uiSet("phase", "Verificando sessão...")
            r = mtInvoke(s, baConcat([tlCtor("0d91a548"), tlCtor("1cb5c415"), tlInt(1), tlCtor("f7c1b13f")]))
            e = mtRpcError(r)
            if e = invalid then
                users = tlParseType(r, "V:User")
                if users = invalid then mtLog("users.getUsers ilegível: " + r.fail) : tcpClose(s.conn) : return false
                name = userDisplayName(users[0])
                mtLog("Conectado como " + name)
                uiSet("userName", name)
                tcpClose(s.conn)
                return true
            end if
            tcpClose(s.conn)
            if e.code <> 401 then return authLogErr(e)
            mtLog("Sessão expirada; novo login")
            mtSetHomeDc(0)
        end if
    end if

    ' --- login por QR
    dc = mtLoginDc()
    s = mtOpen(dc)
    if s = invalid then return false
    total = CreateObject("roTimespan")
    lastUrl = ""
    while total.TotalSeconds() < 900
        r = mtInvoke(s, authExportQuery())
        e = mtRpcError(r)
        if e <> invalid then
            if e.message = "SEM_RESPOSTA" then
                mtLog("Sem resposta; reconectando...")
                tcpClose(s.conn)
                s = mtOpen(dc)
                if s = invalid then return false
            else
                return authLogErr(e)
            end if
        else
        ctor = tlrCtor(r)

        if ctor = tlId("629f1980") then              ' auth.loginToken
            expires& = tlrU32(r)
            token = tlrBytes(r)
            url = "tg://login?token=" + authB64Url(token)
            ' segundos até expirar pela hora do servidor; mínimo de 5 s para não martelar a API
            remaining& = expires& - (mtNowSeconds() + s.timeOffset)
            if remaining& < 5 then remaining& = 5
            if url <> lastUrl then
                q = qrEncode(url)
                uiSet("qr", q.rows.Join(","))
                uiSet("phase", "Escaneie o QR com o Telegram do celular")
                mtLog("QR pronto (versão " + q.version.ToStr() + "); expira em " + remaining&.ToStr() + " s")
                lastUrl = url
            end if
            lastPing = CreateObject("roTimespan")
            waitT = CreateObject("roTimespan")
            s.loginTokenUpdated = false
            while not s.loginTokenUpdated and waitT.TotalSeconds() < remaining&
                if not mtPoll(s, 1000) then
                    mtLog("Conexão caiu; reconectando...")
                    tcpClose(s.conn)
                    s = mtOpen(dc)
                    if s = invalid then return false
                    exit while
                end if
                if lastPing.TotalSeconds() >= 30 then
                    mtPingAsync(s)
                    lastPing.Mark()
                end if
            end while
            if s.loginTokenUpdated then
                mtLog("QR escaneado! Confirmando...")
                uiSet("phase", "QR escaneado, entrando...")
                uiSet("qr", "")
            end if
            ' volta ao topo: exportLoginToken de novo (novo QR ou sucesso)

        else if ctor = tlId("068e9916") then         ' auth.loginTokenMigrateTo
            newDc = tlrInt(r)
            token = tlrBytes(r)
            mtLog("Sua conta está no DC" + newDc.ToStr() + "; migrando...")
            uiSet("phase", "Conectando ao DC" + newDc.ToStr() + " da sua conta (a primeira vez demora ~1 min)")
            tcpClose(s.conn)
            dc = newDc
            mtSetLoginDc(dc)
            s = mtOpen(dc)
            if s = invalid then return false
            r = mtInvoke(s, baConcat([tlCtor("95ac5ce4"), tlBytes(token)]))
            e = mtRpcError(r)
            if e = invalid then
                if tlrCtor(r) <> tlId("390d5c5e") then
                    mtLog("Resposta inesperada ao importLoginToken")
                    return false
                end if
                return authFinish(s, r)
            end if
            if e.message <> "AUTH_TOKEN_EXPIRED" then return authLogErr(e)
            ' o token venceu durante o handshake no DC novo: agora a chave do DC existe,
            ' então gera um QR aqui mesmo e o próximo scan entra direto
            mtLog("O token venceu durante o handshake. Escaneie o novo QR (agora é direto).")
            uiSet("phase", "Escaneie o QR de novo (agora entra direto)")
            lastUrl = ""

        else if ctor = tlId("390d5c5e") then         ' auth.loginTokenSuccess
            return authFinish(s, r)
        else
            mtLog("Resposta inesperada: " + ctor)
            return false
        end if
        end if
    end while
    mtLog("Tempo esgotado")
    return false
end function

function authFinish(s as object, r as object) as boolean
    name = authParseAuthorization(r)
    if name = invalid then return false
    mtSetHomeDc(s.dc)
    uiSet("qr", "")
    uiSet("userName", name)
    mtLog("Login feito! Conectado como " + name + " (DC" + s.dc.ToStr() + ")")
    tcpClose(s.conn)
    return true
end function
