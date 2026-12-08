sub init()
    m.top.functionName = "runProxy"
end sub

sub runProxy()
    try
        v = m.top.video
        uiSet("phase", "Conectando ao DC" + v.dcId.ToStr() + " do vídeo...")
        s = fileSession(v.dcId)
        if s = invalid then
            uiSet("phase", "Falha ao conectar no DC do vídeo")
            m.top.failed = true
            return
        end if
        ' a 1ª sessão garante a autorização no DC do arquivo antes dos workers abrirem as deles
        tcpClose(s.conn)
        ' 3 workers: com o IGE otimizado (332 KB/s por núcleo) dão ~400 KB/s e deixam 1 núcleo livre para o player
        ' (com 8 o vídeo HD ficava abaixo de 30 fps nas rajadas). Histórico em memoria/player-video-arquitetura.md
        src = parSourceNew(v, 3, 6)    ' 3 normalmente, até 6 quando o player espera (+1 reserva)
        src.cacheMax = 32
        uiSet("phase", "Carregando vídeo...")
        proxyServe(src, 8899)
        parStop(src)
    catch e
        mtLog("ERRO no player: " + e.message)
        m.top.failed = true
    end try
end sub

' Fonte do proxy: um pedaço do arquivo via MTProto (reconecta uma vez se a conexão caiu)
function proxyFilePart(offset as LongInteger) as dynamic
    part = fileGetPart(m.s, m.video, offset)
    if part = invalid and m.s.lastErr = "SEM_RESPOSTA" then
        mtLog("Reconectando ao DC" + m.video.dcId.ToStr() + "...")
        tcpClose(m.s.conn)
        ns = fileSession(m.video.dcId)
        if ns = invalid then return invalid
        m.s = ns
        part = fileGetPart(m.s, m.video, offset)
    end if
    m.lastDecMs = m.s.lastDecMs
    return part
end function
