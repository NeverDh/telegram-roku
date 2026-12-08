sub init()
    m.top.functionName = "runTask"
end sub

sub runTask()
    ok = false
    try
        mode = m.top.mode
        if mode = "poc" then
            ok = mtRunPoc(false)
        else if mode = "chats" then
            ' atualização da lista em segundo plano (sessão já logada)
            ' peer preenchido = próxima página (conversas mais antigas que o último item)
            after = invalid
            if m.top.peer <> invalid and m.top.peer.kind <> invalid then after = m.top.peer
            list = chatsLoad(50, after)
            ok = list <> invalid
            if ok then m.top.chats = list
        else if mode = "history" then
            uiSet("phase", "Abrindo " + m.top.peer.title + "...")
            list = historyLoad(m.top.peer, 50)
            ok = list <> invalid
            if ok then m.top.messages = list else uiSet("phase", "Falha ao abrir a conversa")
        else
            ok = authMain(mode = "logout")
            if ok then
                uiSet("phase", "Carregando conversas...")
                list = chatsLoad(50)
                if list = invalid then
                    ok = false
                    uiSet("phase", "Falha ao carregar conversas")
                else
                    m.top.chats = list
                end if
            end if
        end if
    catch e
        mtLog("ERRO: " + e.message)
    end try
    m.top.result = ok
    m.top.done = true
end sub
