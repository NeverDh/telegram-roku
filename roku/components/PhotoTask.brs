sub init()
    m.top.functionName = "runPhoto"
end sub

sub runPhoto()
    ok = false
    p = m.top.photo
    path = "tmp:/foto_" + p.id + "_" + p.thumb + ".jpg"
    try
        fs = CreateObject("roFileSystem")
        if fs.Exists(path) then
            ok = true
        else
            t = CreateObject("roTimespan")
            ok = fileDownload(p, path)
            if ok then mtLog("Foto " + p.w.ToStr() + "x" + p.h.ToStr() + " baixada em " + t.TotalMilliseconds().ToStr() + " ms")
        end if
    catch e
        mtLog("ERRO na foto: " + e.message)
    end try
    if ok then m.top.path = path else m.top.failed = true
end sub
