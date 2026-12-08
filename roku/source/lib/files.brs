' ============================================================
' files.brs - download de arquivos (upload.getFile) no DC onde o arquivo mora
' ============================================================

function filePartSize() as integer
    ' 128 KB (com o IGE otimizado, ~0,45 s de decifragem): divide 1 MB e é múltiplo de 4096 (regra do upload.getFile). Blocos menores = primeiro byte
    ' bem antes (com 512 KB o player do Roku dava "connection timed out" esperando ~9 s pelo 1º bloco).
    return 131072
end function

' Sessão autorizada no DC do arquivo (exporta a autorização da conta na 1ª vez)
function fileSession(dcId as integer) as dynamic
    home = mtHomeDc()
    if home = 0 then mtLog("Não está logado") : return invalid
    if dcId = home then return mtOpen(home)
    reg = mtReg()
    s = mtOpen(dcId)
    if s = invalid then return invalid
    if reg.Exists("authDc_" + dcId.ToStr()) then return s
    mtLog("Autorizando a conta no DC" + dcId.ToStr() + " (só na 1ª vez)...")
    hs = mtOpen(home)
    if hs = invalid then return invalid
    r = mtInvoke(hs, baConcat([tlCtor("e5bfffcd"), tlInt(dcId)]))      ' auth.exportAuthorization
    tcpClose(hs.conn)
    e = mtRpcError(r)
    if e <> invalid then mtLog("exportAuthorization: " + e.message) : return invalid
    tlrCtor(r)
    expId = tlrRaw(r, 8)
    expBytes = tlrBytes(r)
    r = mtInvoke(s, baConcat([tlCtor("a57a7dad"), expId, tlBytes(expBytes)]))   ' auth.importAuthorization
    e = mtRpcError(r)
    if e <> invalid then mtLog("importAuthorization: " + e.message) : return invalid
    reg.Write("authDc_" + dcId.ToStr(), "1")
    reg.Flush()
    mtLog("DC" + dcId.ToStr() + " autorizado")
    return s
end function

' Um pedaço do arquivo. offset múltiplo de filePartSize(). Devolve roByteArray (vazio = fim) ou invalid.
' s.lastErr guarda o erro da API (ex.: FILE_REFERENCE_EXPIRED).
function fileGetPartQuery(video as object, offset as LongInteger) as object
    if video.kind = "photo" then
        ' inputPhotoFileLocation#40181ffe id access_hash file_reference thumb_size
        return baConcat([
            tlCtor("be5335be"), tlInt(0),
            tlCtor("40181ffe"), baFromHex(video.id), baFromHex(video.accessHash), tlBytes(baFromHex(video.fileRef)), tlString(video.thumb),
            tlLong(offset), tlInt(filePartSize())
        ])
    end if
    return baConcat([
        tlCtor("be5335be"), tlInt(0),
        tlCtor("bad07584"), baFromHex(video.id), baFromHex(video.accessHash), tlBytes(baFromHex(video.fileRef)), tlString(""),
        tlLong(offset), tlInt(filePartSize())
    ])
end function

' Lê a resposta de upload.getFile: roByteArray, ou { error: "..." }
function fileParsePart(r as object) as object
    e = mtRpcError(r)
    if e <> invalid then return { error: e.message }
    if tlrCtor(r) <> tlId("096a18d5") then return { error: "resposta inesperada" }
    tlrCtor(r)            ' storage.FileType
    tlrInt(r)             ' mtime
    return tlrBytes(r)
end function

function fileGetPart(s as object, video as object, offset as LongInteger) as dynamic
    q = fileGetPartQuery(video, offset)
    t = CreateObject("roTimespan")
    r = mtInvoke(s, q, 8000)     ' 8 s: conexão travada é refeita logo (e o bloco vai para outro worker)
    s.lastPartMs = t.TotalMilliseconds()
    e = mtRpcError(r)
    if e <> invalid then
        s.lastErr = e.message
        mtLog("getFile erro " + e.code.ToStr() + ": " + e.message)
        return invalid
    end if
    if tlrCtor(r) <> tlId("096a18d5") then s.lastErr = "resposta inesperada" : return invalid
    tlrCtor(r)            ' storage.FileType
    tlrInt(r)             ' mtime
    return tlrBytes(r)
end function

' Baixa um arquivo pequeno inteiro (foto) em sequência e grava em path. true se deu certo.
function fileDownload(info as object, path as string) as boolean
    s = fileSession(info.dcId)
    if s = invalid then return false
    all = CreateObject("roByteArray")
    offset& = 0
    psz = filePartSize()
    while true
        part = fileGetPart(s, info, offset&)
        if part = invalid then
            tcpClose(s.conn)
            return false
        end if
        all.Append(part)
        if part.Count() < psz then exit while
        offset& = offset& + psz
        if offset& > 20971520 then exit while     ' 20 MB: proteção contra laço sem fim
    end while
    tcpClose(s.conn)
    if all.Count() = 0 then return false
    return all.WriteFile(path)
end function
