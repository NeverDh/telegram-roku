' ============================================================
' qr.brs - gerador de QR code (modo byte, nível M, versões 1-10)
' Baseado no algoritmo de referência de Project Nayuki.
' qrEncode(texto) -> { size, rows } (rows: strings de "0"/"1")
' ============================================================

function qrXor(a as integer, b as integer) as integer
    return (a or b) and not (a and b)
end function

function qrGf() as object
    g = GetGlobalAA()
    if g.qrGfTables = invalid then
        ex = CreateObject("roArray", 512, false)
        lg = CreateObject("roArray", 256, false)
        x = 1
        for i = 0 to 254
            ex[i] = x
            lg[x] = i
            x = x * 2
            if x >= 256 then x = qrXor(x, &h11D)
        end for
        for i = 255 to 511
            ex[i] = ex[i - 255]
        end for
        g.qrGfTables = { ex: ex, lg: lg }
    end if
    return g.qrGfTables
end function

function qrMul(t as object, a as integer, b as integer) as integer
    if a = 0 or b = 0 then return 0
    return t.ex[t.lg[a] + t.lg[b]]
end function

function qrRsDivisor(deg as integer) as object
    t = qrGf()
    res = []
    for i = 1 to deg - 1
        res.Push(0)
    end for
    res.Push(1)
    root = 1
    for i = 0 to deg - 1
        for j = 0 to deg - 1
            res[j] = qrMul(t, res[j], root)
            if j + 1 < deg then res[j] = qrXor(res[j], res[j + 1])
        end for
        root = qrMul(t, root, 2)
    end for
    return res
end function

function qrRsRemainder(data as object, divisor as object) as object
    t = qrGf()
    deg = divisor.Count()
    res = []
    for i = 1 to deg
        res.Push(0)
    end for
    for each b in data
        factor = qrXor(b, res.Shift())
        res.Push(0)
        for i = 0 to deg - 1
            res[i] = qrXor(res[i], qrMul(t, divisor[i], factor))
        end for
    end for
    return res
end function

function qrRawCodewords(ver as integer) as integer
    r = (16 * ver + 128) * ver + 64
    if ver >= 2 then
        na = ver \ 7 + 2
        r = r - ((25 * na - 10) * na - 55)
        if ver >= 7 then r = r - 36
    end if
    return r \ 8
end function

function qrAlignPos(ver as integer) as object
    tbl = [[], [], [6, 18], [6, 22], [6, 26], [6, 30], [6, 34], [6, 22, 38], [6, 24, 42], [6, 26, 46], [6, 28, 50]]
    return tbl[ver]
end function

' --------------------------------------------------------------
function qrEncode(text as string, forceMask = -1 as integer) as object
    eccPerBlock = [0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26]
    numBlocksT = [0, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5]

    bytes = CreateObject("roByteArray")
    bytes.FromAsciiString(text)
    n = bytes.Count()

    ' escolhe a menor versão que cabe
    ver = 0
    for v = 1 to 10
        dataCw = qrRawCodewords(v) - eccPerBlock[v] * numBlocksT[v]
        ccBits = 8
        if v >= 10 then ccBits = 16
        if 4 + ccBits + 8 * n <= dataCw * 8 then
            ver = v
            exit for
        end if
    end for
    if ver = 0 then return invalid
    dataCw = qrRawCodewords(ver) - eccPerBlock[ver] * numBlocksT[ver]
    ccBits = 8
    if ver >= 10 then ccBits = 16

    ' fluxo de bits
    bits = []
    qrPushBits(bits, 4, 4)
    qrPushBits(bits, n, ccBits)
    for i = 0 to n - 1
        qrPushBits(bits, bytes[i], 8)
    end for
    capBits = dataCw * 8
    term = capBits - bits.Count()
    if term > 4 then term = 4
    qrPushBits(bits, 0, term)
    while bits.Count() mod 8 <> 0
        bits.Push(0)
    end while
    pad = [&hEC, &h11]
    pi = 0
    while bits.Count() < capBits
        qrPushBits(bits, pad[pi], 8)
        pi = 1 - pi
    end while
    data = []
    for i = 0 to bits.Count() - 1 step 8
        v = 0
        for k = 0 to 7
            v = v * 2 + bits[i + k]
        end for
        data.Push(v)
    end for

    ' blocos + ECC + intercalação
    nb = numBlocksT[ver]
    ecLen = eccPerBlock[ver]
    raw = qrRawCodewords(ver)
    numShort = nb - (raw mod nb)
    shortLen = raw \ nb
    divisor = qrRsDivisor(ecLen)
    blocksD = []
    blocksE = []
    k = 0
    maxD = 0
    for i = 0 to nb - 1
        dl = shortLen - ecLen
        if i >= numShort then dl = dl + 1
        blk = []
        for j = 0 to dl - 1
            blk.Push(data[k + j])
        end for
        k = k + dl
        if dl > maxD then maxD = dl
        blocksD.Push(blk)
        blocksE.Push(qrRsRemainder(blk, divisor))
    end for
    cw = []
    for i = 0 to maxD - 1
        for each blk in blocksD
            if i < blk.Count() then cw.Push(blk[i])
        end for
    end for
    for i = 0 to ecLen - 1
        for each e in blocksE
            cw.Push(e[i])
        end for
    end for

    ' matriz base com padrões de função
    size = ver * 4 + 17
    q = { size: size, mx: [], fn: [] }
    for y = 0 to size - 1
        r1 = CreateObject("roArray", size, false)
        r2 = CreateObject("roArray", size, false)
        for x = 0 to size - 1
            r1[x] = 0
            r2[x] = false
        end for
        q.mx.Push(r1)
        q.fn.Push(r2)
    end for
    qrDrawFunctionPatterns(q, ver)
    qrDrawCodewords(q, cw)

    ' máscara
    best = forceMask
    if best < 0 then
        bestScore = 999999999
        for msk = 0 to 7
            qrApplyMask(q, msk)
            qrDrawFormatBits(q, msk)
            sc = qrPenalty(q)
            if sc < bestScore then
                bestScore = sc
                best = msk
            end if
            qrApplyMask(q, msk)  ' desfaz (xor)
        end for
    end if
    qrApplyMask(q, best)
    qrDrawFormatBits(q, best)

    rows = []
    for y = 0 to size - 1
        s = ""
        for x = 0 to size - 1
            if q.mx[y][x] = 1 then s = s + "1" else s = s + "0"
        end for
        rows.Push(s)
    end for
    return { size: size, version: ver, mask: best, rows: rows }
end function

sub qrPushBits(bits as object, value as integer, count as integer)
    for i = count - 1 to 0 step -1
        bits.Push((value >> i) and 1)
    end for
end sub

sub qrSetFn(q as object, x as integer, y as integer, dark as boolean)
    if dark then q.mx[y][x] = 1 else q.mx[y][x] = 0
    q.fn[y][x] = true
end sub

sub qrDrawFunctionPatterns(q as object, ver as integer)
    size = q.size
    for i = 0 to size - 1
        qrSetFn(q, 6, i, (i mod 2) = 0)
        qrSetFn(q, i, 6, (i mod 2) = 0)
    end for
    qrDrawFinder(q, 3, 3)
    qrDrawFinder(q, size - 4, 3)
    qrDrawFinder(q, 3, size - 4)
    ap = qrAlignPos(ver)
    na = ap.Count()
    for i = 0 to na - 1
        for j = 0 to na - 1
            corner = (i = 0 and j = 0) or (i = 0 and j = na - 1) or (i = na - 1 and j = 0)
            if not corner then qrDrawAlign(q, ap[i], ap[j])
        end for
    end for
    qrDrawFormatBits(q, 0)  ' reserva (valor real depois)
    if ver >= 7 then
        rr = ver
        for i = 1 to 12
            rr = qrXor(rr * 2, (rr >> 11) * &h1F25)
        end for
        vbits = ver * 4096 + rr
        for i = 0 to 17
            bit = ((vbits >> i) and 1) = 1
            a = size - 11 + (i mod 3)
            b = i \ 3
            qrSetFn(q, a, b, bit)
            qrSetFn(q, b, a, bit)
        end for
    end if
end sub

sub qrDrawFinder(q as object, cx as integer, cy as integer)
    for dy = -4 to 4
        for dx = -4 to 4
            ax = Abs(dx) : ay = Abs(dy)
            dist = ax
            if ay > dist then dist = ay
            x = cx + dx : y = cy + dy
            if x >= 0 and x < q.size and y >= 0 and y < q.size then
                qrSetFn(q, x, y, dist <> 2 and dist <> 4)
            end if
        end for
    end for
end sub

sub qrDrawAlign(q as object, cx as integer, cy as integer)
    for dy = -2 to 2
        for dx = -2 to 2
            ax = Abs(dx) : ay = Abs(dy)
            dist = ax
            if ay > dist then dist = ay
            qrSetFn(q, cx + dx, cy + dy, dist <> 1)
        end for
    end for
end sub

sub qrDrawFormatBits(q as object, msk as integer)
    size = q.size
    dataBits = 0 * 8 + msk   ' nível M = 00
    rr = dataBits
    for i = 1 to 10
        rr = qrXor(rr * 2, (rr >> 9) * &h537)
    end for
    bits = qrXor(dataBits * 1024 + rr, &h5412)
    for i = 0 to 5
        qrSetFn(q, 8, i, ((bits >> i) and 1) = 1)
    end for
    qrSetFn(q, 8, 7, ((bits >> 6) and 1) = 1)
    qrSetFn(q, 8, 8, ((bits >> 7) and 1) = 1)
    qrSetFn(q, 7, 8, ((bits >> 8) and 1) = 1)
    for i = 9 to 14
        qrSetFn(q, 14 - i, 8, ((bits >> i) and 1) = 1)
    end for
    for i = 0 to 7
        qrSetFn(q, size - 1 - i, 8, ((bits >> i) and 1) = 1)
    end for
    for i = 8 to 14
        qrSetFn(q, 8, size - 15 + i, ((bits >> i) and 1) = 1)
    end for
    qrSetFn(q, 8, size - 8, true)
end sub

sub qrDrawCodewords(q as object, cw as object)
    size = q.size
    total = cw.Count() * 8
    i = 0
    rc = size - 1
    while rc >= 1
        if rc = 6 then rc = 5
        for vert = 0 to size - 1
            for j = 0 to 1
                x = rc - j
                upward = ((rc + 1) and 2) = 0
                if upward then y = size - 1 - vert else y = vert
                if not q.fn[y][x] and i < total then
                    q.mx[y][x] = (cw[i >> 3] >> (7 - (i and 7))) and 1
                    i = i + 1
                end if
            end for
        end for
        rc = rc - 2
    end while
end sub

sub qrApplyMask(q as object, msk as integer)
    size = q.size
    for y = 0 to size - 1
        row = q.mx[y]
        fnr = q.fn[y]
        for x = 0 to size - 1
            if not fnr[x] then
                if msk = 0 then
                    inv = ((x + y) mod 2) = 0
                else if msk = 1 then
                    inv = (y mod 2) = 0
                else if msk = 2 then
                    inv = (x mod 3) = 0
                else if msk = 3 then
                    inv = ((x + y) mod 3) = 0
                else if msk = 4 then
                    inv = ((x \ 3 + y \ 2) mod 2) = 0
                else if msk = 5 then
                    inv = ((x * y) mod 2 + (x * y) mod 3) = 0
                else if msk = 6 then
                    inv = (((x * y) mod 2 + (x * y) mod 3) mod 2) = 0
                else
                    inv = (((x + y) mod 2 + (x * y) mod 3) mod 2) = 0
                end if
                if inv then row[x] = 1 - row[x]
            end if
        end for
    end for
end sub

' Penalidade simplificada (regras 1, 2 e 4 da norma); basta para escolher uma boa máscara.
function qrPenalty(q as object) as integer
    size = q.size
    score = 0
    dark = 0
    for y = 0 to size - 1
        runC = q.mx[y][0] : runL = 1
        runC2 = q.mx[0][y] : runL2 = 1
        for x = 0 to size - 1
            c = q.mx[y][x]
            dark = dark + c
            if x > 0 then
                if c = runC then
                    runL = runL + 1
                    if runL = 5 then score = score + 3 else if runL > 5 then score = score + 1
                else
                    runC = c : runL = 1
                end if
                c2 = q.mx[x][y]
                if c2 = runC2 then
                    runL2 = runL2 + 1
                    if runL2 = 5 then score = score + 3 else if runL2 > 5 then score = score + 1
                else
                    runC2 = c2 : runL2 = 1
                end if
            end if
            if x < size - 1 and y < size - 1 then
                if c = q.mx[y][x + 1] and c = q.mx[y + 1][x] and c = q.mx[y + 1][x + 1] then score = score + 3
            end if
        end for
    end for
    total = size * size
    k = (Abs(dark * 20 - total * 10) + total - 1) \ total - 1
    if k < 0 then k = 0
    score = score + k * 10
    return score
end function
