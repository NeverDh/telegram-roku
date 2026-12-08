' ============================================================
' tl.brs - serialização binária TL (Type Language) do Telegram
' Construtores são tratados como hex de 4 bytes já em little-endian,
' ex.: resPQ#05162463 -> "63241605". Use tlId("05162463").
' ============================================================

' "05162463" (como na doc) -> "63241605" (ordem no fio)
function tlId(docHex as string) as string
    h = LCase(docHex)
    return Mid(h, 7, 2) + Mid(h, 5, 2) + Mid(h, 3, 2) + Mid(h, 1, 2)
end function

' ------------------------- escrita -------------------------

function tlCtor(docHex as string) as object
    return baFromHex(tlId(docHex))
end function

function tlInt(v as integer) as object
    ba = CreateObject("roByteArray")
    ba.Push(v and 255)
    ba.Push((v >> 8) and 255)
    ba.Push((v >> 16) and 255)
    ba.Push((v >> 24) and 255)
    return ba
end function

' long positivo (LongInteger) -> 8 bytes LE
function tlLong(v as dynamic) as object
    x& = v
    ba = CreateObject("roByteArray")
    for i = 1 to 8
        q& = x& \ 256&
        ba.Push(CInt(x& - q& * 256&))
        x& = q&
    end for
    return ba
end function

' bytes/string TL: comprimento + dados + padding até múltiplo de 4
function tlBytes(data as object) as object
    n = data.Count()
    out = CreateObject("roByteArray")
    if n < 254 then
        out.Push(n)
        hdr = 1
    else
        out.Push(254)
        out.Push(n and 255)
        out.Push((n >> 8) and 255)
        out.Push((n >> 16) and 255)
        hdr = 4
    end if
    out.Append(data)
    pad = (4 - ((hdr + n) mod 4)) mod 4
    for i = 1 to pad
        out.Push(0)
    end for
    return out
end function

function tlString(s as string) as object
    ba = CreateObject("roByteArray")
    ba.FromAsciiString(s)
    return tlBytes(ba)
end function

' ------------------------- leitura -------------------------

function tlReader(buf as object) as object
    return { buf: buf, ofs: 0 }
end function

function tlrRemaining(r as object) as integer
    return r.buf.Count() - r.ofs
end function

function tlrU32(r as object) as LongInteger
    b = r.buf : p = r.ofs
    v& = b[p] + b[p + 1] * 256& + b[p + 2] * 65536& + b[p + 3] * 16777216&
    r.ofs = p + 4
    return v&
end function

function tlrInt(r as object) as integer
    v& = tlrU32(r)
    if v& >= 2147483648& then v& = v& - 4294967296&
    return v&
end function

' construtor como hex LE ("63241605"); compare com tlId("05162463")
function tlrCtor(r as object) as string
    return baHex(tlrRaw(r, 4))
end function

function tlrRaw(r as object, n as integer) as object
    out = baSlice(r.buf, r.ofs, n)
    r.ofs = r.ofs + n
    return out
end function

' long como hex LE (16 chars) - ids opacos
function tlrLongHex(r as object) as string
    return baHex(tlrRaw(r, 8))
end function

' long como LongInteger (assume valor < 2^63)
function tlrLong(r as object) as LongInteger
    lo& = tlrU32(r)
    hi& = tlrU32(r)
    return hi& * 4294967296& + lo&
end function

function tlrBytes(r as object) as object
    b = r.buf
    n = b[r.ofs]
    if n < 254 then
        r.ofs = r.ofs + 1
        hdr = 1
    else
        n = b[r.ofs + 1] + b[r.ofs + 2] * 256 + b[r.ofs + 3] * 65536
        r.ofs = r.ofs + 4
        hdr = 4
    end if
    out = tlrRaw(r, n)
    r.ofs = r.ofs + ((4 - ((hdr + n) mod 4)) mod 4)
    return out
end function

function tlrString(r as object) as string
    return tlrBytes(r).ToAsciiString()
end function
