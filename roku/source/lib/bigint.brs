' ============================================================
' bigint.brs - inteiros grandes sem sinal para RSA e Diffie-Hellman
'
' Representação: roArray de LongInteger, limbs de 30 bits,
' little-endian (limb 0 = menos significativo).
' Com 30 bits, a soma T + a*b + m*n + carry (< 2^62) cabe em
' LongInteger (63 bits), e 2048 bits viram 69 limbs.
'
' Atenção: gravar LongInteger num roByteArray resulta em 0;
' sempre converta com CInt() antes.
' ============================================================

function bnBase() as LongInteger
    return 1073741824&
end function

' Bytes big-endian (roByteArray) -> limbs
function bnFromBytes(ba as object) as object
    B& = 1073741824&
    limbs = []
    acc& = 0
    mul& = 1
    bits = 0
    for i = ba.Count() - 1 to 0 step -1
        acc& = acc& + ba[i] * mul&
        bits = bits + 8
        mul& = mul& * 256&
        if bits >= 30 then
            q& = acc& \ B&
            limbs.Push(acc& - q& * B&)
            acc& = q&
            bits = bits - 30
            mul& = mul& \ B&
        end if
    end for
    if bits > 0 then limbs.Push(acc&)
    return bnTrim(limbs)
end function

' Limbs -> bytes big-endian com tamanho fixo (zeros à esquerda)
function bnToBytes(a as object, size as integer) as object
    out = CreateObject("roByteArray")
    out[size - 1] = 0
    bp = size - 1
    acc& = 0
    mul& = 1
    bits = 0
    for each limb in a
        acc& = acc& + limb * mul&
        bits = bits + 30
        while bits >= 8 and bp >= 0
            q& = acc& \ 256&
            out[bp] = CInt(acc& - q& * 256&)
            acc& = q&
            bits = bits - 8
            bp = bp - 1
        end while
        mul& = 1
        for z = 1 to bits
            mul& = mul& * 2&
        end for
    end for
    while bits > 0 and bp >= 0
        q& = acc& \ 256&
        out[bp] = CInt(acc& - q& * 256&)
        acc& = q&
        bits = bits - 8
        bp = bp - 1
    end while
    return out
end function

function bnFromInt(v as dynamic) as object
    x& = v
    limbs = []
    if x& = 0 then return [0&]
    while x& > 0
        q& = x& \ 1073741824&
        limbs.Push(x& - q& * 1073741824&)
        x& = q&
    end while
    return limbs
end function

function bnTrim(a as object) as object
    while a.Count() > 1 and a[a.Count() - 1] = 0
        a.Pop()
    end while
    if a.Count() = 0 then a.Push(0&)
    return a
end function

function bnCopy(a as object, size as integer) as object
    r = []
    for i = 0 to size - 1
        if i < a.Count() then r.Push(a[i] + 0&) else r.Push(0&)
    end for
    return r
end function

' -1, 0, 1
function bnCmp(a as object, b as object) as integer
    na = a.Count() : nb = b.Count()
    n = na
    if nb > n then n = nb
    for i = n - 1 to 0 step -1
        x& = 0 : y& = 0
        if i < na then x& = a[i]
        if i < nb then y& = b[i]
        if x& > y& then return 1
        if x& < y& then return -1
    end for
    return 0
end function

' a - b (exige a >= b, ou carryTop compensando o overflow de a)
function bnSubRaw(a as object, b as object, carryTop as LongInteger) as object
    B& = 1073741824&
    r = []
    borrow& = 0
    nb = b.Count()
    for i = 0 to a.Count() - 1
        y& = 0
        if i < nb then y& = b[i]
        t& = a[i] - y& - borrow&
        if t& < 0 then
            r.Push(t& + B&)
            borrow& = 1
        else
            r.Push(t&)
            borrow& = 0
        end if
    end for
    return r
end function

function bnSub(a as object, b as object) as object
    return bnTrim(bnSubRaw(a, b, 0))
end function

' ------------------------------------------------------------
' Montgomery
' ------------------------------------------------------------

' R^2 mod n pré-calculado para módulos fixos (primo DH e chave RSA)
function bnKnownR2(nHex as string) as dynamic
    if Left(nHex, 16) = "c71caeb9c6b1c904" then
        return "6eb515c27f71d44f447e1c78ad784a9058c63dfb8a528109026170c2a6e63c3f0d81d7913b6b88b5b6f67b777d27e0ad7a0c027c8234f619586729cb84e15086070287097406b7d1befe02d71dca1b80e25e6109f709a17c4f9c5986e39cf5bd79231fa46145e7b30ad44e70aa6425a1b362b9ab53ef55d12cb067e1f0c74c5c6fda32a0f897be743c25a38e42efedaaac74f349e399828ce110df6031c3c23926c5091a72bc7e53e7d429adb4993a561d8ba957b0f38b0ecfa6a58fa629cf7af10aa2ea6f5b6963b7e1ef607fe5297e0a83741f371c329ea98adf0ca6cdac597b72559ddfef653c7b7a6eceba5848115c33360271a3c664d29091c0b89ed7fb"
    else if Left(nHex, 16) = "e8bb3305c0b52c6c" then
        return "54d9bc5f57379093e05e869f856f2701574ea534a0235ab93e4f1e734734ae1e6818d9a146660e83268966724bc64420e76bbae741e486cbdd6b894b268e3993d7cade97f6d749781b1900aaeafc43a3c3f1b20c27ce48b4f4b4286bb9efedbc9ee4d24bb1b67eeb71093ae7b0eaa3030c3088592b50a31e5e00d52a38d4d2032ab66d5fc56ff88f4848a85e4ad9b37938d4c9dc43bc9c03c1e0d5cdb912f8fccfb38412a84773aed12b6646fda67722746ffcdacbbce1ace0e62c18fc60b880c4d23ab5560fc3ee28f1a6dcde892d325aa0a044ede533503e307095c467a2f47ae9920ca7c2e71fc0a3ace4765e2c498355ae06fce76ca7544ee3953278f111"
    end if
    return invalid
end function

' Prepara o contexto de Montgomery para o módulo n (ímpar).
' nHex opcional: permite usar R^2 pré-calculado.
function bnMontCtx(n as object, nHex = "" as string) as object
    k = n.Count()
    B& = 1073741824&
    ' inverso de n0 mod 2^30 por Newton: x = x * (2 - n0*x)
    n0& = n[0]
    x& = 1
    for it = 1 to 6
        t& = (n0& * x&) mod B&
        t& = (2& - t& + B&) mod B&
        x& = (x& * t&) mod B&
    end for
    np& = (B& - x&) mod B&   ' -n^-1 mod B

    known = bnKnownR2(nHex)
    if known <> invalid then
        return { n: n, k: k, np: np&, r2: bnCopy(bnFromBytes(baFromHex(known)), k) }
    end if

    ' R^2 mod n, com R = B^k, por duplicações modulares a partir de 1
    r = bnCopy([1&], k)
    total = 2 * k * 30
    for i = 1 to total
        carry& = 0
        for j = 0 to k - 1
            t& = r[j] * 2& + carry&
            if t& >= B& then
                r[j] = t& - B&
                carry& = 1
            else
                r[j] = t&
                carry& = 0
            end if
        end for
        if carry& = 1 or bnCmp(r, n) >= 0 then
            r = bnSubRaw(r, n, carry&)
        end if
    end for

    return { n: n, k: k, np: np&, r2: r }
end function

' Multiplicação de Montgomery (FIOS): a*b*R^-1 mod n
' a, b: arrays com exatamente k limbs, valores < n
function bnMontMul(ctx as object, a as object, b as object) as object
    n = ctx.n
    k = ctx.k
    np& = ctx.np
    B& = 1073741824&
    T = CreateObject("roArray", k + 2, false)
    for j = 0 to k + 1
        T[j] = 0&
    end for
    b0& = b[0]
    n0& = n[0]
    km1 = k - 1

    for i = 0 to km1
        ai& = a[i]
        t& = T[0] + ai& * b0&
        m& = ((t& mod B&) * np&) mod B&
        t& = t& + m& * n0&
        C& = t& \ B&
        for j = 1 to km1
            t& = T[j] + ai& * b[j] + m& * n[j] + C&
            C& = t& \ B&
            T[j - 1] = t& - C& * B&
        end for
        t& = T[k] + C&
        C& = t& \ B&
        T[km1] = t& - C& * B&
        T[k] = C&
    end for

    top& = T[k]
    T.Pop() : T.Pop()
    if top& > 0 or bnCmp(T, n) >= 0 then
        return bnSubRaw(T, n, top&)
    end if
    return T
end function

' base^exp mod n. base, exp e n em bytes big-endian; retorna bytes (outSize).
' Janela fixa de 4 bits.
function bnModPowBytes(baseBytes as object, expBytes as object, modBytes as object, outSize as integer, progress = invalid as dynamic) as object
    n = bnFromBytes(modBytes)
    ctx = bnMontCtx(n, baHex(modBytes))
    k = ctx.k

    b = bnFromBytes(baseBytes)
    if bnCmp(b, n) >= 0 then b = bnModSlow(b, n)
    b = bnCopy(b, k)

    one = bnCopy([1&], k)
    bm = bnMontMul(ctx, b, ctx.r2)          ' base em domínio Montgomery
    xm = bnMontMul(ctx, one, ctx.r2)        ' 1 em domínio Montgomery

    ' tabela: bm^0 .. bm^15
    tbl = [xm, bm]
    for i = 2 to 15
        tbl.Push(bnMontMul(ctx, tbl[i - 1], bm))
    end for

    nbytes = expBytes.Count()
    started = false
    for i = 0 to nbytes - 1
        byte = expBytes[i]
        hi = byte \ 16
        lo = byte - hi * 16
        for each nib in [hi, lo]
            if started then
                for s = 1 to 4
                    xm = bnMontMul(ctx, xm, xm)
                end for
                if nib <> 0 then xm = bnMontMul(ctx, xm, tbl[nib])
            else if nib <> 0 then
                xm = tbl[nib]
                started = true
            end if
        end for
        if progress <> invalid and (i mod 4) = 3 then progress.tick(i + 1, nbytes)
    end for

    r = bnMontMul(ctx, xm, one)             ' sai do domínio Montgomery
    return bnToBytes(r, outSize)
end function

' a mod n por subtrações (só para entradas pouco maiores que n)
function bnModSlow(a as object, n as object) as object
    r = bnCopy(a, a.Count())
    while bnCmp(r, n) >= 0
        r = bnSub(r, n)
    end while
    return r
end function
