' Microbenchmark: custo de cada operação do laço do AES-IGE no aparelho (µs por operação)
sub init()
    m.top.functionName = "runOps"
end sub

sub opsReport(name as string, ms as integer, n as integer)
    us = Int(ms * 1000 / n)
    mtLog("OPS " + name + ": " + us.ToStr() + " us")
end sub

sub runOps()
    N = 20000
    keyHex = String(64, "a")
    big = String(8192, "b")          ' como a janela de uma fatia
    s32 = String(32, "c")
    h128 = String(128, "d")
    h256 = String(256, "e")
    c = CreateObject("roEVPCipher")
    c.Setup(false, "aes-256-cbc", keyHex, String(32, "0"), 0)
    inp = CreateObject("roByteArray") : inp.FromHexString(h128)
    inp2 = CreateObject("roByteArray") : inp2.FromHexString(h256)
    arr = CreateObject("roArray", N, true)
    t = CreateObject("roTimespan")

    t.Mark() : p = 1
    for k = 1 to N : p = p + 32 : end for
    opsReport("laço vazio", t.TotalMilliseconds(), N)

    t.Mark() : p = 1
    for k = 1 to N : x = Mid(big, (k mod 200) * 32 + 1, 32) : end for
    opsReport("Mid 32 de 8 KB", t.TotalMilliseconds(), N)

    t.Mark()
    for k = 1 to N : x = s32 + s32 + s32 + s32 : end for
    opsReport("concat 4x32", t.TotalMilliseconds(), N)

    t.Mark()
    for k = 1 to N : inp.FromHexString(h128) : end for
    opsReport("FromHexString 64 B", t.TotalMilliseconds(), N)

    t.Mark()
    for k = 1 to N : o = c.Update(inp) : end for
    opsReport("Update 64 B", t.TotalMilliseconds(), N)

    t.Mark()
    for k = 1 to N : o = c.Update(inp2) : end for
    opsReport("Update 128 B", t.TotalMilliseconds(), N)

    t.Mark()
    for k = 1 to N : x = inp.ToHexString() : end for
    opsReport("ToHexString 64 B", t.TotalMilliseconds(), N)

    t.Mark()
    for k = 1 to N : x = inp2.ToHexString() : end for
    opsReport("ToHexString 128 B", t.TotalMilliseconds(), N)

    t.Mark()
    for k = 1 to N : arr.Push(s32) : end for
    opsReport("Push", t.TotalMilliseconds(), N)

    ' passo completo atual (1 bloco)
    zHex = s32
    t.Mark() : p = 1 : outParts = CreateObject("roArray", N, true)
    for k = 1 to N
        inp.FromHexString(Mid(big, (k mod 200) * 32 + 1, 32) + zHex + Mid(big, (k mod 200) * 32 + 1, 32) + zHex)
        o = c.Update(inp).ToHexString()
        outParts.Push(Mid(o, 33, 32))
        zHex = Mid(o, 97, 32)
    end for
    opsReport("PASSO atual (1 bloco)", t.TotalMilliseconds(), N)

    ' fatiar 64 KB (8192 blocos de 32 hex... 4096 de 16 B) numa chamada de regex
    k32 = randomBytes(32) : iv32 = randomBytes(32)
    data = randomBytes(1024)
    while data.Count() < 65536
        data.Append(data)
    end while
    small = String(1024, "f")
    t.Mark()
    for k = 1 to N : x = Mid(small, (k mod 30) * 32 + 1, 32) : end for
    opsReport("Mid 32 de 1 KB", t.TotalMilliseconds(), N)
    hx = data.ToHexString()
    t.Mark()
    for r = 1 to 5
        ch = hexChunks(hx, 512)
    end for
    opsReport("hexChunks (por bloco)", t.TotalMilliseconds(), 5 * 4096)

    ' IGE rápido completo: 64 KB, 3 vezes
    t.Mark()
    for r = 1 to 3
        x = aesIgeDecryptFast(data, k32, iv32)
    end for
    ms = t.TotalMilliseconds()
    opsReport("IGE novo (por bloco)", ms, 3 * 4096)
    mtLog("OPS IGE novo: 64 KB em " + Int(ms / 3).ToStr() + " ms = " + Int(64 * 3 * 1000 / ms).ToStr() + " KB/s por núcleo")
    m.top.done = true
end sub
