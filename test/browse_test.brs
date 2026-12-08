' Testa navegação: 2 páginas de conversas (getDialogs com offset), mensagens antigas (offset_id) e busca (messages.search)
' Precisa de uma sessão logada no registro local (./test/run-local.sh login antes).
sub main()
    if mtHomeDc() = 0 then print "não logado: rode ./test/run-local.sh login" : return
    p1 = chatsLoad(10)
    if p1 = invalid then print "FALHA página 1" : return
    print "página 1: "; p1.Count(); " conversas, última: "; p1[p1.Count() - 1].title; " date="; p1[p1.Count() - 1].date
    p2 = chatsLoad(10, p1[p1.Count() - 1])
    if p2 = invalid then print "FALHA página 2" : return
    dup = 0
    ids = {}
    for each it in p1
        ids[it.id] = true
    end for
    for each it in p2
        if ids[it.id] = true then dup = dup + 1
    end for
    print "página 2: "; p2.Count(); " conversas, repetidas: "; dup
    if p2.Count() > 0 then print "  primeira da página 2: "; p2[0].title

    ' maior conversa com mensagens: a primeira de canal/grupo, senão a primeira
    peer = p1[0]
    for each it in p1
        if it.kind = "channel" or it.kind = "supergroup" then peer = it : exit for
    end for
    print "conversa: "; peer.title; " ("; peer.kind; ")"
    h1 = historyLoad(peer, 20)
    if h1 = invalid or h1.Count() = 0 then print "FALHA histórico" : return
    oldest = h1[h1.Count() - 1].msgId
    print "histórico: "; h1.Count(); " msgs, ids "; h1[0].msgId; " .. "; oldest
    peer.offsetId = oldest
    h2 = historyLoad(peer, 20)
    if h2 = invalid then print "FALHA antigas" : return
    if h2.Count() > 0 then print "antigas: "; h2.Count(); " msgs, ids "; h2[0].msgId; " .. "; h2[h2.Count() - 1].msgId; " (todas < "; oldest; ")" else print "antigas: nenhuma"
    ' busca por uma palavra da primeira mensagem com texto
    word = ""
    for each it in h1
        if Len(it.text) > 3 then
            parts = it.text.Split(" ")
            for each w in parts
                if Len(w) >= 4 then word = w : exit for
            end for
        end if
        if word <> "" then exit for
    end for
    if word = "" then word = "a"
    peer.offsetId = 0
    peer.query = word
    sr = historyLoad(peer, 20)
    if sr = invalid then print "FALHA busca" : return
    print "busca '"; word; "': "; sr.Count(); " resultados"
    if sr.Count() > 0 then print "  1º: "; Left(sr[0].text, 60)
    print "OK"
end sub
