' Worker de download COM PIPELINING: mantém até 2 pedidos upload.getFile em andamento na sua conexão
' MTProto. Enquanto decifra o bloco que chegou, o próximo já está viajando pela rede (antes o worker ficava
' ~metade do tempo parado esperando a rede).
' Recebe offsets em "job" (pode receber vários: fila), grava cada bloco em tmp:/vp_<id>_<offset>.bin e avisa em
' "done" = "offset|ms|decifrarMs"; erro em "failed" = "offset|erro".
sub init()
    m.top.functionName = "runWorker"
end sub

function wkMaxInflight() as integer
    return 2
end function

sub runWorker()
    port = CreateObject("roMessagePort")
    m.top.observeField("job", port)
    m.top.observeField("stop", port)
    v = m.top.video
    ' aquece a sessão (relógio e salt se acertam no ping)
    s = fileSession(v.dcId)
    if s <> invalid then mtCall(s, baConcat([tlCtor("7abe77ec"), randomBytes(8)]))
    queue = []
    inflight = {}       ' msgIdHex -> { job, t }
    while not m.top.stop
        ' recolhe novos jobs sem bloquear
        ev = port.GetMessage()
        while ev <> invalid
            if type(ev) = "roSGNodeEvent" and ev.getField() = "job" then queue.Push(ev.getData())
            ev = port.GetMessage()
        end while
        if m.top.stop then exit while

        if s = invalid and queue.Count() > 0 then
            s = fileSession(v.dcId)
            if s = invalid then
                for each job in queue
                    m.top.failed = job + "|sem sessão"
                end for
                queue = []
            end if
        end if

        ' enche o pipeline
        while s <> invalid and inflight.Count() < wkMaxInflight() and queue.Count() > 0
            job = queue.Shift()
            wkSend(s, v, job, inflight)
        end while

        if inflight.Count() = 0 then
            ev = wait(0, port)       ' nada em andamento: dorme até chegar job ou stop
            if type(ev) = "roSGNodeEvent" and ev.getField() = "job" then queue.Push(ev.getData())
        else
            msg = mtRecvEncrypted(s, 8000)
            if msg = invalid then
                ' conexão travada/caiu: reconecta e reenvia o que estava em andamento
                mtLog("worker " + m.top.id + ": reconectando (" + s.conn.err + ")")
                tcpClose(s.conn)
                for each id in inflight
                    queue.Unshift(inflight[id].job)
                end for
                inflight = {}
                s = fileSession(v.dcId)
            else
                ctx = { results: {}, resend: {}, failed: {} }
                mtHandleObject(s, msg.body, ctx)
                mtFlushAcks(s)
                for each id in ctx.results
                    it = inflight[id]
                    if it <> invalid then
                        inflight.Delete(id)
                        res = fileParsePart(ctx.results[id])
                        if type(res) = "roByteArray" then
                            res.WriteFile("tmp:/vp_" + m.top.id + "_" + it.job + ".bin")
                            m.top.done = it.job + "|" + it.t.TotalMilliseconds().ToStr() + "|" + s.lastDecMs.ToStr()
                        else
                            m.top.failed = it.job + "|" + res.error
                        end if
                    end if
                end for
                for each id in ctx.resend
                    it = inflight[id]
                    if it <> invalid then
                        inflight.Delete(id)
                        wkSend(s, v, it.job, inflight)
                    end if
                end for
                for each id in ctx.failed
                    it = inflight[id]
                    if it <> invalid then
                        inflight.Delete(id)
                        m.top.failed = it.job + "|bad_msg " + ctx.failed[id].ToStr()
                    end if
                end for
            end if
        end if
    end while
    if s <> invalid then tcpClose(s.conn)
end sub

sub wkSend(s as object, v as object, job as string, inflight as object)
    q = mtWrapQuery(s, fileGetPartQuery(v, parseLong(job)))
    id = mtSendEncrypted(s, q, true)
    inflight[msgIdHexOf(id)] = { job: job, t: CreateObject("roTimespan") }
end sub
