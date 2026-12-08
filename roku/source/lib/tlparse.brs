' ============================================================
' tlparse.brs - leitor TL genérico guiado pelo schema (pkg:/schema/api.json)
'
' tlParse(r)  -> AA com "_" = nome do construtor e um campo por parâmetro,
'                ou invalid (r.fail = motivo) se achar construtor desconhecido.
' Tipos: int -> Integer; long -> hex LE (16 chars, id opaco); string -> String;
'        bytes/int128/int256 -> roByteArray; double -> hex; Bool/true -> Boolean;
'        Vector -> roArray; o resto -> AA recursivo.
' Gerar o schema: python3 tools/gen_schema.py tools/api.tl roku/schema/api.json
' ============================================================

function tlSchema() as object
    g = GetGlobalAA()
    if g.tlSchemaCache = invalid then
        path = "pkg:/schema/api.json"
        if g.tlSchemaPath <> invalid then path = g.tlSchemaPath
        t = CreateObject("roTimespan")
        g.tlSchemaCache = ParseJson(ReadAsciiFile(path))
        if g.tlSchemaCache = invalid then
            mtLog("schema TL não encontrado em " + path)
            g.tlSchemaCache = {}
        else
            mtLog("schema TL layer " + g.tlSchemaCache["_layer"].ToStr() + " carregado em " + t.TotalMilliseconds().ToStr() + " ms")
        end if
        p = CreateObject("roArray", 32, false)
        v& = 1
        for i = 0 to 31
            p[i] = v&
            v& = v& * 2&
        end for
        g.tlPow2 = p
    end if
    return g.tlSchemaCache
end function

function tlFlagSet(v as dynamic, bit as integer) as boolean
    x& = v
    return ((x& \ GetGlobalAA().tlPow2[bit]) mod 2&) = 1
end function

' Objeto boxed (começa com o construtor)
function tlParse(r as object) as dynamic
    if r.fail <> invalid then return invalid
    if r.ofs + 4 > r.buf.Count() then r.fail = "fim do buffer" : return invalid
    ctor = tlrCtor(r)
    if ctor = "b5757299" then return true          ' boolTrue
    if ctor = "379779bc" then return false         ' boolFalse
    if ctor = "a1cf7230" then                      ' gzip_packed
        inner = gunzip(tlrBytes(r))
        if inner = invalid then r.fail = "gzip inválido" : return invalid
        ir = tlReader(inner)
        obj = tlParse(ir)
        if ir.fail <> invalid then r.fail = ir.fail
        return obj
    end if
    def = tlSchema()[ctor]
    if def = invalid then
        r.fail = "construtor desconhecido " + ctor + " (offset " + (r.ofs - 4).ToStr() + ")"
        return invalid
    end if
    obj = { "_": def[0] }
    for each p in def[1]
        fl = p[2]
        present = true
        if fl <> "" then present = tlFlagSet(obj[fl], p[3])
        if present then
            if p[1] = "true" then
                obj[p[0]] = true
            else
                obj[p[0]] = tlParseType(r, p[1])
                if r.fail <> invalid then return invalid
            end if
        end if
    end for
    return obj
end function

function tlParseType(r as object, t as string) as dynamic
    if t = "int" then return tlrInt(r)
    if t = "long" then return tlrLongHex(r)
    if t = "string" then return tlrString(r)
    if t = "#" then return tlrU32(r)
    if t = "bytes" then return tlrBytes(r)
    if t = "Bool" then return tlParse(r)
    if t = "double" then return tlrLongHex(r)
    if t = "int128" then return tlrRaw(r, 16)
    if t = "int256" then return tlrRaw(r, 32)
    if t = "true" then return true
    prefix = Left(t, 2)
    if prefix = "V:" or prefix = "v:" then
        if prefix = "V:" then
            c = tlrCtor(r)
            if c <> "15c4b51c" then r.fail = "esperava Vector, veio " + c : return invalid
        end if
        n = tlrU32(r)
        item = Mid(t, 3)
        arr = CreateObject("roArray", n, true)
        for i = 1 to n
            arr.Push(tlParseType(r, item))
            if r.fail <> invalid then return invalid
        end for
        return arr
    end if
    return tlParse(r)
end function

' long (hex LE de 16 chars) -> LongInteger (ids positivos < 2^63)
function tlLongVal(h as string) as LongInteger
    v& = 0
    for i = 7 to 0 step -1
        v& = v& * 256& + Val(Mid(h, i * 2 + 1, 2), 16)
    end for
    return v&
end function

' Flag "true" do TL: ausente vem invalid, e "invalid = true" dá Type Mismatch em BrightScript
function tlTrue(v as dynamic) as boolean
    if v = invalid then return false
    if type(v) = "roBoolean" or type(v) = "Boolean" then return v
    return false
end function
