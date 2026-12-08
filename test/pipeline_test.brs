' Testa o pipelining: 3 pedidos em andamento na mesma conexão, respostas casadas pelo msg_id
sub main()
    s = mtOpen(2)
    inflight = {}
    names = ["getConfig", "getNearestDc", "getCountries"]
    queries = [tlCtor("c4f9186b"), tlCtor("1fb33026"), baConcat([tlCtor("735787a8"), tlString("pt"), tlInt(0)])]
    t = CreateObject("roTimespan")
    for i = 0 to 2
        id = mtSendEncrypted(s, mtWrapQuery(s, queries[i]), true)
        inflight[msgIdHexOf(id)] = names[i]
    end for
    print "3 pedidos enviados sem esperar em "; t.TotalMilliseconds(); " ms"
    got = 0
    while inflight.Count() > 0 and t.TotalMilliseconds() < 30000
        msg = mtRecvEncrypted(s, 8000)
        if msg = invalid then exit while
        ctx = { results: {}, resend: {}, failed: {} }
        mtHandleObject(s, msg.body, ctx)
        mtFlushAcks(s)
        for each id in ctx.results
            if inflight[id] <> invalid then
                e = mtRpcError(ctx.results[id])
                if e = invalid then
                    o = tlParse(ctx.results[id])
                    print "  resposta de "; inflight[id]; " -> "; o["_"]; " ("; t.TotalMilliseconds(); " ms)"
                else
                    print "  resposta de "; inflight[id]; " -> erro "; e.message
                end if
                inflight.Delete(id)
                got = got + 1
            end if
        end for
        for each id in ctx.resend
            if inflight[id] <> invalid then
                nm = inflight[id] : inflight.Delete(id)
                for i = 0 to 2
                    if names[i] = nm then nid = mtSendEncrypted(s, queries[i], true) : inflight[msgIdHexOf(nid)] = nm
                end for
                print "  reenviado "; nm
            end if
        end for
    end while
    print "PIPELINE: "; got; " de 3 respostas"
    tcpClose(s.conn)
end sub
