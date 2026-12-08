' ============================================================
' crypto.brs - utilitários de bytes, hashes, AES-256-IGE, aleatório
' ============================================================

function baFromHex(h as string) as object
    ba = CreateObject("roByteArray")
    if Len(h) > 0 then ba.FromHexString(h)
    return ba
end function

function baHex(ba as object) as string
    return LCase(ba.ToHexString())
end function

' Concatena qualquer número de roByteArray (lista)
function baConcat(parts as object) as object
    out = CreateObject("roByteArray")
    for each p in parts
        out.Append(p)
    end for
    return out
end function

function baSlice(ba as object, start as integer, length as integer) as object
    return baFromHex(Mid(ba.ToHexString(), start * 2 + 1, length * 2))
end function

function baXor(a as object, b as object) as object
    out = CreateObject("roByteArray")
    n = a.Count()
    out[n - 1] = 0
    for i = 0 to n - 1
        x = a[i] : y = b[i]
        out[i] = (x or y) and not (x and y)   ' BrightScript não tem xor
    end for
    return out
end function

function baReverse(a as object) as object
    out = CreateObject("roByteArray")
    n = a.Count()
    out[n - 1] = 0
    for i = 0 to n - 1
        out[i] = a[n - 1 - i]
    end for
    return out
end function

' compara bytes big-endian de mesmo tamanho: -1, 0, 1
function baCmp(a as object, b as object) as integer
    for i = 0 to a.Count() - 1
        if a[i] > b[i] then return 1
        if a[i] < b[i] then return -1
    end for
    return 0
end function

function sha1(ba as object) as object
    d = CreateObject("roEVPDigest")
    d.Setup("sha1")
    return baFromHex(d.Process(ba))
end function

function sha256(ba as object) as object
    d = CreateObject("roEVPDigest")
    d.Setup("sha256")
    return baFromHex(d.Process(ba))
end function

' ------------------------------------------------------------
' Aleatório: o Roku não expõe CSPRNG; misturamos UUIDs v4 do sistema,
' relógio e Rnd() num pool SHA-256 encadeado.
' ------------------------------------------------------------
function randomBytes(n as integer) as object
    g = GetGlobalAA()
    if g.mtRandPool = invalid then
        g.mtRandPool = baFromHex("")
        g.mtRandCounter = 0
    end if
    di = CreateObject("roDeviceInfo")
    out = CreateObject("roByteArray")
    while out.Count() < n
        g.mtRandCounter = g.mtRandCounter + 1
        dt = CreateObject("roDateTime")
        seed = CreateObject("roByteArray")
        seed.FromAsciiString(di.GetRandomUUID() + di.GetRandomUUID() + Str(g.mtRandCounter) + Str(dt.AsSeconds()) + Str(dt.GetMilliseconds()) + Str(Rnd(0)) + Str(Rnd(0)))
        g.mtRandPool = sha256(baConcat([g.mtRandPool, seed]))
        out.Append(sha256(baConcat([g.mtRandPool, baFromHex("01")])))
    end while
    return baSlice(out, 0, n)
end function

' ------------------------------------------------------------
' AES-256-IGE (montado sobre AES-256-ECB nativo do roEVPCipher)
' key: 32 bytes, iv: 32 bytes (iv1 = primeiros 16, iv2 = últimos 16)
' ------------------------------------------------------------
function aesEcb(encrypt as boolean, key as object) as object
    c = CreateObject("roEVPCipher")
    c.Setup(encrypt, "aes-256-ecb", baHex(key), "", 0)
    return c
end function

function aesBlock(c as object, blk as object) as object
    out = c.Update(blk)
    if out = invalid or out.Count() <> 16 then
        out = c.Process(blk)
        c.Reinit()
    end if
    return out
end function

' Versão sem strings: lê os bytes direto e faz o XOR no mesmo laço (rápido para blocos grandes,
' como os pedaços de vídeo de 512 KB). xorIn/xorOut = os dois vetores de encadeamento do IGE.
function aesIgeEncrypt(data as object, key as object, iv as object) as object
    return aesIge(true, data, key, iv)
end function

function aesIgeDecrypt(data as object, key as object, iv as object) as object
    return aesIge(false, data, key, iv)
end function

' IGE: cifrar   y_i = E(x_i xor y_{i-1}) xor x_{i-1}   (iv = y_0 || x_0)
'      decifrar x_i = D(y_i xor x_{i-1}) xor y_{i-1}
' Nos dois casos: out_i = F(in_i xor A) xor B; depois A = out_i? não:
'   cifrar:   A = y_{i-1} (saída anterior), B = x_{i-1} (entrada anterior)
'   decifrar: A = x_{i-1} (saída anterior), B = y_{i-1} (entrada anterior)
' Ou seja, A é sempre a saída anterior e B a entrada anterior; só muda qual metade do iv começa em cada um.
function aesIge(encrypt as boolean, data as object, key as object, iv as object) as object
    c = aesEcb(encrypt, key)
    A = CreateObject("roByteArray")
    B = CreateObject("roByteArray")
    A[15] = 0 : B[15] = 0
    if encrypt then
        for k = 0 to 15
            A[k] = iv[k] : B[k] = iv[16 + k]
        end for
    else
        for k = 0 to 15
            A[k] = iv[16 + k] : B[k] = iv[k]
        end for
    end if
    n = data.Count()
    out = CreateObject("roByteArray")
    if n > 0 then out[n - 1] = 0
    blk = CreateObject("roByteArray")
    blk[15] = 0
    base = 0
    while base < n
        for k = 0 to 15
            x = data[base + k] : y = A[k]
            blk[k] = (x or y) and not (x and y)
        end for
        f = aesBlock(c, blk)
        for k = 0 to 15
            x = f[k] : y = B[k]
            v = (x or y) and not (x and y)
            out[base + k] = v
            A[k] = v
            B[k] = data[base + k]
        end for
        base = base + 16
    end while
    return out
end function

' ------------------------------------------------------------
' AES-256-IGE decifrar SEM laço por byte (para blocos grandes: vídeo).
'
' x_i = D(z_i) xor y_{i-1}              com  z_i = y_i xor x_{i-1}
' z_{i+1} = D(z_i) xor (y_{i+1} xor y_{i-1})
' "D(z) xor iv" é exatamente um bloco de AES-CBC decifrar com aquele iv: 2 chamadas nativas por bloco.
' Os q_i = y_{i+1} xor y_{i-1} só dependem do cifrado: saem de uma vez por baXorNative.
' Trabalha em fatias de 256 blocos para não fazer Mid em strings enormes.
' ------------------------------------------------------------
function aesIgeDecryptFast(data as object, key as object, iv as object) as object
    n = data.Count() \ 16
    if n < 4 then return aesIge(false, data, key, iv)
    g = GetGlobalAA()
    if g.nativeIge = invalid then g.nativeIge = aesHasNativeIge()
    if g.nativeIge then
        ci = CreateObject("roEVPCipher")
        ci.Setup(false, "aes-256-ige", baHex(key), baHex(iv), 0)
        return ci.Process(data)
    end if
    ' No Roku, Mid() custa proporcional ao tamanho/posição da string (~19 us a 8 KB) e o regex é ainda pior
    ' (MatchAll ~800 us por bloco). Então: corta o texto em pedaços de 16 blocos (512 hex) por divisão ao meio
    ' e faz todo Mid dentro de strings pequenas.
    '
    ' Passo único de 6 blocos (v0.11): Update([y_{i-1}, z_i, q_i, z_i, y_i, E(y_{i+2})]) devolve
    '   [lixo, x_i, lixo, z_{i+1}, lixo, q_{i+1}]   porque D(E(y_{i+2})) xor y_i = y_{i+2} xor y_i = q_{i+1}.
    ' Assim o q do próximo passo sai do próprio passo, sem o entrelaçamento separado de antes.
    keyHex = baHex(key)
    ivHex = iv.ToHexString()
    zero = String(32, "0")
    chunks = hexChunks(data.ToHexString(), 512)
    nc = chunks.Count()
    c = CreateObject("roEVPCipher")          ' passo: CBC decifrar
    c.Setup(false, "aes-256-cbc", keyHex, zero, 0)
    e = CreateObject("roEVPCipher")          ' E(y) em lote: ECB cifrar
    e.Setup(true, "aes-256-ecb", keyHex, "", 0)
    inp = CreateObject("roByteArray")
    outParts = CreateObject("roArray", n, true)
    prev = Left(ivHex, 32)                   ' y_{-1}
    zHex = baHex(baXor(baSlice(data, 0, 16), baSlice(iv, 16, 16)))   ' z_0 = y_0 xor x_{-1}
    ' q_0 = y_1 xor y_{-1}: CBC decifrar de [y_{-1}, E(y_1)]
    ey1 = e.Update(baFromHex(Mid(chunks[0], 33, 32))).ToHexString()
    qHex = Mid(c.Update(baFromHex(prev + ey1)).ToHexString(), 33, 32)
    for ci = 0 to nc - 1
        seg = chunks[ci]
        cnt = Len(seg) \ 32
        ' os 2 blocos depois do pedaço (para E(y_{i+2}) dos dois últimos), com zeros no fim do arquivo
        tail = ""
        if ci + 1 < nc then tail = Left(chunks[ci + 1], 64)
        if Len(tail) < 64 and ci + 2 < nc then tail = tail + Left(chunks[ci + 2], 64 - Len(tail))
        while Len(tail) < 64
            tail = tail + zero
        end while
        win = seg + tail                                     ' [y_{i0}, ..., y_{i0+cnt+1}]
        eu = e.Update(baFromHex(Mid(win, 65, cnt * 32))).ToHexString()   ' E(y_{i0+2}) ... E(y_{i0+cnt+1})
        p = 1
        for k = 0 to cnt - 1
            cur = Mid(win, p, 32)                            ' y_i
            inp.FromHexString(prev + zHex + qHex + zHex + cur + Mid(eu, p, 32))
            o = c.Update(inp).ToHexString()
            outParts.Push(Mid(o, 33, 32))
            zHex = Mid(o, 97, 32)
            qHex = Mid(o, 161, 32)
            prev = cur
            p = p + 32
        end for
    end for
    return baFromHex(outParts.Join(""))
end function

' Divide uma string hex em pedaços de "size" caracteres por divisão ao meio (cada corte é barato
' e o total é O(n log n) em vez de O(n^2) de fatiar sempre a string inteira). Mantém a ordem.
function hexChunks(hex as string, size as integer) as object
    out = []
    hexChunksRec(hex, size, out)
    return out
end function

sub hexChunksRec(s as string, size as integer, out as object)
    L = Len(s)
    if L <= size then
        if L > 0 then out.Push(s)
        return
    end if
    half = ((L \ size + 1) \ 2) * size
    hexChunksRec(Left(s, half), size, out)
    hexChunksRec(Mid(s, half + 1), size, out)
end sub

' Lista o suporte nativo a IGE (se existir, dispensa todos os truques)
function aesHasNativeIge() as boolean
    c = CreateObject("roEVPCipher")
    return c.Setup(false, "aes-256-ige", String(64, "0"), String(64, "0"), 0) = 0
end function

