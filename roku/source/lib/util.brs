' Log: imprime no console (telnet porta 8085) e, dentro de uma Task,
' publica no campo logLine para a tela mostrar.
sub mtLog(msg as string)
    print "[mtproto] "; msg
    g = GetGlobalAA()
    if g.top <> invalid then
        if g.top.hasField("logLine") then g.top.logLine = msg
    end if
end sub

function mtNowSeconds() as LongInteger
    dt = CreateObject("roDateTime")
    return dt.AsSeconds() + 0&
end function

function mtProgress(label as string) as object
    return { label: label, last: -1, tick: mtProgressTick }
end function

sub mtProgressTick(done as integer, total as integer)
    pct = Int(done * 100 / total)
    step10 = pct \ 10
    if step10 <> m.last then
        m.last = step10
        mtLog("  " + m.label + ": " + pct.ToStr() + "%")
    end if
end sub

' Publica um campo na tela (quando rodando dentro da Task)
sub uiSet(field as string, value as dynamic)
    g = GetGlobalAA()
    if g.top <> invalid then
        if g.top.hasField(field) then g.top.setField(field, value)
    else if field = "qr" then
        ' fora do Roku (brs-node): desenha o QR no terminal
        if value = "" then return
        for each row in value.Split(",")
            line = "        "
            for i = 1 to Len(row)
                if Mid(row, i, 1) = "1" then line = line + "  " else line = line + "##"
            end for
            print line + "        "
        end for
    end if
end sub

' Texto com dígitos -> LongInteger exato (Val() devolve float de precisão simples: erra acima de ~16 MB)
function parseLong(s as string) as LongInteger
    v& = 0
    for i = 1 to Len(s)
        c = Asc(Mid(s, i, 1)) - 48
        if c >= 0 and c <= 9 then
            v& = v& * 10& + c
        else if v& > 0 or c <> -16 then   ' ignora espaços à esquerda; para no primeiro não-dígito
            exit for
        end if
    end for
    return v&
end function
