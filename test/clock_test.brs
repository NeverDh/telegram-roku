' Simula relógio adiantado 60 s (bad_msg_notification 17) e confere que o app reenvia e se recupera
sub main()
    s = mtOpen(2)
    s.timeOffset = s.timeOffset - 400
    r = mtInvoke(s, tlCtor("c4f9186b"))   ' help.getConfig
    if mtRpcError(r) = invalid then
        obj = tlParse(r)
        print "RECUPEROU: "; obj["_"]
    else
        print "FALHOU: "; mtRpcError(r).message
    end if
    tcpClose(s.conn)
end sub
