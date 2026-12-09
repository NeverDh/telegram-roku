' Testa a conversão de áudio 5.1 -> mono (aac51.brs) pelo mesmo caminho do proxy (blocos de 128 KB, quadros na
' borda). Entrada: pkg:/.localtest/in.mp4 (copiado pelo run-local.sh). Imprime o MD5 da saída para comparar com o
' protótipo em Python e o tempo gasto.
sub main()
    f = CreateObject("roByteArray")
    if not f.ReadFile("pkg:/.localtest/in.mp4") then print "sem pkg:/.localtest/in.mp4" : return
    src = { total: 0& + f.Count(), partSize: 131072&, file: f, getPart: testGetPart }
    t = CreateObject("roTimespan")
    aacPrepare(src)
    if src.aac = invalid then print "não é AAC 5.1" : return
    print "preparo: "; t.TotalMilliseconds(); " ms"
    t.Mark()
    outAll = CreateObject("roByteArray")
    off& = 0
    while off& < src.total
        b = proxyBlock(src, off&)
        outAll.Append(b)
        off& = off& + 131072&
    end while
    ms = t.TotalMilliseconds()
    d = CreateObject("roEVPDigest")
    d.Setup("md5")
    print "saída "; outAll.Count(); " bytes, md5 "; d.Process(outAll)
    print "quadros "; src.aacFrames; ", mudos "; GetGlobalAA().aacBad; ", "; ms; " ms ("; Int(ms * 1000 / src.aacFrames); " us por quadro)"
end sub

function testGetPart(off as LongInteger) as object
    n& = m.partSize
    if off + n& > m.total then n& = m.total - off
    return baSlice(m.file, off, n&)
end function
