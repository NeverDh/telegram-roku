sub Main(args as dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)
    scene = screen.CreateScene("MainScene")
    screen.Show()
    ' Voltar na lista pede confirmação; a cena não fecha o app sozinha, avisa por este campo
    ' (observeField depois do Show, com a cena já criada no render thread)
    scene.observeField("exitApp", port)
    ' Teste de formatos de mídia pela rede (ECP): POST IP:8060/input?testAudio=1&url=...&fmt=...&local=0|1
    inp = CreateObject("roInput")
    inp.SetMessagePort(port)
    while true
        msg = wait(0, port)
        t = type(msg)
        if t = "roSGScreenEvent" then
            if msg.IsScreenClosed() then return
        else if t = "roSGNodeEvent" then
            print "[main] evento "; msg.GetField()
            if msg.GetField() = "exitApp" and scene.exitApp = true then
                print "[main] saindo"
                return
            end if
        else if t = "roInputEvent" then
            info = msg.GetInfo()
            if info.testAudio <> invalid then scene.testAudio = info
        end if
    end while
end sub
