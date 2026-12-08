' ============================================================
' inflate.brs - descompressão DEFLATE (RFC 1951) e gzip (RFC 1952)
' Estilo puff.c (Mark Adler): decodificação canônica de Huffman.
' gunzip(ba) / inflateRaw(ba, start) -> roByteArray ou invalid
' ============================================================

function gunzip(ba as object) as object
    if ba.Count() < 18 or ba[0] <> &h1F or ba[1] <> &h8B or ba[2] <> 8 then return invalid
    flg = ba[3]
    p = 10
    if (flg and 4) <> 0 then p = p + 2 + ba[p] + ba[p + 1] * 256   ' FEXTRA
    if (flg and 8) <> 0 then                                         ' FNAME
        while ba[p] <> 0
            p = p + 1
        end while
        p = p + 1
    end if
    if (flg and 16) <> 0 then                                        ' FCOMMENT
        while ba[p] <> 0
            p = p + 1
        end while
        p = p + 1
    end if
    if (flg and 2) <> 0 then p = p + 2                               ' FHCRC
    return inflateRaw(ba, p)
end function

function inflateRaw(ba as object, start as integer) as object
    s = { inp: ba, ip: start, bitbuf: 0, bitcnt: 0, out: CreateObject("roByteArray") }
    last = 0
    while last = 0
        last = infBits(s, 1)
        typ = infBits(s, 2)
        if typ = 0 then
            ok = infStored(s)
        else if typ = 1 then
            ok = infCodes(s, infFixed())
        else if typ = 2 then
            ok = infDynamic(s)
        else
            ok = false
        end if
        if not ok then return invalid
    end while
    return s.out
end function

function infBits(s as object, need as integer) as integer
    v = s.bitbuf
    while s.bitcnt < need
        if s.ip >= s.inp.Count() then return 0
        v = v or (s.inp[s.ip] << s.bitcnt)
        s.ip = s.ip + 1
        s.bitcnt = s.bitcnt + 8
    end while
    s.bitbuf = v >> need
    s.bitcnt = s.bitcnt - need
    return v and ((1 << need) - 1)
end function

function infStored(s as object) as boolean
    s.bitbuf = 0
    s.bitcnt = 0
    inp = s.inp
    p = s.ip
    if p + 4 > inp.Count() then return false
    ln = inp[p] + inp[p + 1] * 256
    p = p + 4
    if p + ln > inp.Count() then return false
    if ln > 0 then s.out.Append(baFromHex(Mid(inp.ToHexString(), p * 2 + 1, ln * 2)))
    s.ip = p + ln
    return true
end function

' Tabela canônica: { count[0..15], symbol[] }
function infBuild(lengths as object, n as integer) as object
    count = CreateObject("roArray", 16, false)
    for i = 0 to 15
        count[i] = 0
    end for
    for i = 0 to n - 1
        count[lengths[i]] = count[lengths[i]] + 1
    end for
    offs = CreateObject("roArray", 16, false)
    offs[1] = 0
    for i = 1 to 14
        offs[i + 1] = offs[i] + count[i]
    end for
    symbol = CreateObject("roArray", n, false)
    for i = 0 to n - 1
        if lengths[i] <> 0 then
            symbol[offs[lengths[i]]] = i
            offs[lengths[i]] = offs[lengths[i]] + 1
        end if
    end for
    return { count: count, symbol: symbol }
end function

function infDecode(s as object, h as object) as integer
    code = 0
    first = 0
    index = 0
    count = h.count
    for ln = 1 to 15
        code = code or infBits(s, 1)
        c = count[ln]
        if code - c < first then return h.symbol[index + (code - first)]
        index = index + c
        first = (first + c) * 2
        code = code * 2
    end for
    return -1
end function

function infFixed() as object
    g = GetGlobalAA()
    if g.infFixedTables = invalid then
        lens = CreateObject("roArray", 288, false)
        for i = 0 to 143
            lens[i] = 8
        end for
        for i = 144 to 255
            lens[i] = 9
        end for
        for i = 256 to 279
            lens[i] = 7
        end for
        for i = 280 to 287
            lens[i] = 8
        end for
        dl = CreateObject("roArray", 30, false)
        for i = 0 to 29
            dl[i] = 5
        end for
        g.infFixedTables = { lencode: infBuild(lens, 288), distcode: infBuild(dl, 30) }
    end if
    return g.infFixedTables
end function

function infDynamic(s as object) as boolean
    order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
    nlen = infBits(s, 5) + 257
    ndist = infBits(s, 5) + 1
    ncode = infBits(s, 4) + 4
    lens = CreateObject("roArray", 320, false)
    for i = 0 to 319
        lens[i] = 0
    end for
    for i = 0 to ncode - 1
        lens[order[i]] = infBits(s, 3)
    end for
    lencode = infBuild(lens, 19)
    idx = 0
    total = nlen + ndist
    while idx < total
        sym = infDecode(s, lencode)
        if sym < 0 then return false
        if sym < 16 then
            lens[idx] = sym
            idx = idx + 1
        else
            ln = 0
            if sym = 16 then
                if idx = 0 then return false
                ln = lens[idx - 1]
                rep = 3 + infBits(s, 2)
            else if sym = 17 then
                rep = 3 + infBits(s, 3)
            else
                rep = 11 + infBits(s, 7)
            end if
            if idx + rep > total then return false
            for k = 1 to rep
                lens[idx] = ln
                idx = idx + 1
            end for
        end if
    end while
    litLens = CreateObject("roArray", nlen, false)
    for i = 0 to nlen - 1
        litLens[i] = lens[i]
    end for
    distLens = CreateObject("roArray", ndist, false)
    for i = 0 to ndist - 1
        distLens[i] = lens[nlen + i]
    end for
    return infCodes(s, { lencode: infBuild(litLens, nlen), distcode: infBuild(distLens, ndist) })
end function

function infCodes(s as object, t as object) as boolean
    lbase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    lext = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    dbase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]
    dext = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
    out = s.out
    while true
        sym = infDecode(s, t.lencode)
        if sym < 0 then return false
        if sym < 256 then
            out.Push(sym)
        else if sym = 256 then
            return true
        else
            sym = sym - 257
            if sym >= 29 then return false
            ln = lbase[sym] + infBits(s, lext[sym])
            ds = infDecode(s, t.distcode)
            if ds < 0 or ds >= 30 then return false
            dist = dbase[ds] + infBits(s, dext[ds])
            src = out.Count() - dist
            if src < 0 then return false
            for k = 0 to ln - 1
                out.Push(out[src + k])
            end for
        end if
    end while
    return false
end function
