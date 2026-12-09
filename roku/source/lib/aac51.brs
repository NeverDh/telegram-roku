' ============================================================
' aac51.brs - áudio AAC 5.1 que o Roku não toca -> mono com o canal central (diálogos), sem decodificar o som.
'
' O Roku stick não decodifica AAC multicanal: o vídeo toca mudo. Em cada quadro AAC-LC 5.1 o 1º elemento é o
' canal central (SCE). Aqui ele é percorrido até o fim (Huffman só para achar o tamanho) e o resto do quadro vira
' elementos de preenchimento (FIL, payload zero) + END, com o MESMO tamanho em bytes. Assim os índices do MP4
' continuam válidos; só mp4a.channelcount e o AudioSpecificConfig passam de 6 para 1 canal.
' Validado no PC contra um protótipo em Python (saída idêntica) e ouvido no stick. Ver memoria/audio-51-mono.md.
'
' Uso no proxy: aacPrepare(src) lê o moov; proxyBlock(src, off) chama aacFixBlock para cada bloco entregue.
' ============================================================

' ---------------- tabelas Huffman (pkg:/schema/aac.json, gerado por tools/gen_aac_tables.py) ----------------

function aacTables() as object
    g = GetGlobalAA()
    if g.aacT <> invalid then return g.aacT
    j = ParseJson(ReadAsciiFile("pkg:/schema/aac.json"))
    t = { sf: aacHuffBuild(j.sf.codes, j.sf.bits, 0), cb: [invalid], swb1024: j.swb1024, swb128: j.swb128 }
    for i = 1 to 11
        t.cb.Push(aacHuffBuild(j.cb[i - 1].codes, j.cb[i - 1].bits, i))
    end for
    g.aacT = t
    return t
end function

' Tabela de 2 níveis: 8 bits no 1º; códigos maiores apontam para uma subtabela. Entrada = símbolo*32 + tamanho;
' -9999 = código inválido; < 0 = -(índice da subtabela + 1). Para livros espectrais guarda também, por símbolo,
' quantos bits de sinal vêm depois (livros sem sinal) e quantos escapes (livro 11, valor 16).
function aacHuffBuild(codes as object, lens as object, cb as integer) as object
    maxLen = 0
    for each ln in lens
        if ln > maxLen then maxLen = ln
    end for
    subBits = maxLen - 8
    if subBits < 1 then subBits = 1
    top = CreateObject("roArray", 256, false)
    for i = 0 to 255
        top[i] = -9999
    end for
    subs = []
    for s = 0 to codes.Count() - 1
        code = codes[s]
        ln = lens[s]
        e = s * 32 + ln
        if ln <= 8 then
            base = code << (8 - ln)
            for k = 0 to (1 << (8 - ln)) - 1
                top[base + k] = e
            end for
        else
            pre = code >> (ln - 8)
            if top[pre] >= 0 or top[pre] = -9999 then
                st = CreateObject("roArray", 1 << subBits, false)
                for k = 0 to (1 << subBits) - 1
                    st[k] = -9999
                end for
                subs.Push(st)
                top[pre] = -subs.Count()
            end if
            st = subs[-top[pre] - 1]
            rest = code and ((1 << (ln - 8)) - 1)
            base = rest << (subBits - (ln - 8))
            for k = 0 to (1 << (subBits - (ln - 8))) - 1
                st[base + k] = e
            end for
        end if
    end for
    h = { top: top, subs: subs, subBits: subBits, nz: [], esc: [], uns: false }
    if cb > 0 then
        h.uns = (cb = 3 or cb = 4 or cb >= 7)
        for s = 0 to codes.Count() - 1
            v = aacCbValues(cb, s)
            nz = 0
            es = 0
            for each x in v
                if x <> 0 then nz = nz + 1
                if cb = 11 and x = 16 then es = es + 1
            end for
            h.nz.Push(nz)
            h.esc.Push(es)
        end for
    end if
    return h
end function

function aacCbValues(cb as integer, idx as integer) as object
    if cb <= 4 then
        v = [idx \ 27, (idx \ 9) mod 3, (idx \ 3) mod 3, idx mod 3]
        if cb <= 2 then v = [v[0] - 1, v[1] - 1, v[2] - 1, v[3] - 1]
        return v
    end if
    md = 17
    if cb <= 6 then md = 9
    if cb = 7 or cb = 8 then md = 8
    if cb = 9 or cb = 10 then md = 13
    v = [idx \ md, idx mod md]
    if cb <= 6 then v = [v[0] - 4, v[1] - 4]
    return v
end function

' ---------------- leitura de bits (o buffer tem 4 bytes zero de folga no fim) ----------------

' n bits (n <= 16) a partir do bit p
function aacBits(b as object, p as integer, n as integer) as integer
    i = p >> 3
    v = (b[i] << 16) + (b[i + 1] << 8) + b[i + 2]
    return (v >> (24 - (p and 7) - n)) and ((1 << n) - 1)
end function

' símbolo*32 + tamanho do próximo código, ou -1 se inválido
function aacHuff(b as object, p as integer, h as object) as integer
    e = h.top[aacBits(b, p, 8)]
    if e < 0 then
        if e = -9999 then return -1
        e = h.subs[-e - 1][aacBits(b, p + 8, h.subBits)]
        if e < 0 then return -1
    end if
    return e
end function

' ---------------- canal central: percorre um SCE (individual_channel_stream sem common_window) ----------------

' p = bit logo depois de id_syn_ele + element_instance_tag. Devolve o bit onde o elemento termina, ou -1.
function aacSkipSce(b as object, p as integer, t as object, srIdx as integer) as integer
    p = p + 9                                   ' global_gain (8) + ics_reserved_bit (1)
    ws = aacBits(b, p, 2)
    p = p + 3                                   ' window_sequence (2) + window_shape (1)
    isShort = (ws = 2)
    glen = [1]
    if isShort then
        maxSfb = aacBits(b, p, 4)
        grp = aacBits(b, p + 4, 7)
        p = p + 11
        for i = 6 to 0 step -1
            if ((grp >> i) and 1) = 1 then glen[glen.Count() - 1] = glen[glen.Count() - 1] + 1 else glen.Push(1)
        end for
        swb = t.swb128[srIdx]
        sbits = 3
        sesc = 7
    else
        maxSfb = aacBits(b, p, 6)
        if aacBits(b, p + 6, 1) = 1 then return -1      ' predictor_data_present: não é AAC-LC
        p = p + 7
        swb = t.swb1024[srIdx]
        sbits = 5
        sesc = 31
    end if
    if maxSfb >= swb.Count() then return -1
    ' section_data: [grupo, codebook, sfb inicial, sfb final]
    secs = []
    for g = 0 to glen.Count() - 1
        k = 0
        while k < maxSfb
            cb = aacBits(b, p, 4)
            p = p + 4
            ln = 0
            while true
                inc = aacBits(b, p, sbits)
                p = p + sbits
                ln = ln + inc
                if inc <> sesc then exit while
            end while
            if ln = 0 or k + ln > maxSfb or cb = 12 then return -1
            secs.Push([g, cb, k, k + ln])
            k = k + ln
        end while
    end for
    ' scale_factor_data
    firstNoise = true
    sfTop = t.sf.top
    sfSubs = t.sf.subs
    sfSb = t.sf.subBits
    sfMask = (1 << sfSb) - 1
    for each s in secs
        cb = s[1]
        if cb <> 0 then
            for sfb = s[2] to s[3] - 1
                if cb = 13 and firstNoise then
                    firstNoise = false
                    p = p + 9
                else
                    ' Huffman inline (chamada de função custa caro no Roku)
                    i = p >> 3
                    e = sfTop[(((b[i] << 8) + b[i + 1]) >> (8 - (p and 7))) and 255]
                    if e < 0 then
                        if e = -9999 then return -1
                        q = p + 8
                        i = q >> 3
                        e = sfSubs[-e - 1][(((b[i] << 16) + (b[i + 1] << 8) + b[i + 2]) >> (24 - (q and 7) - sfSb)) and sfMask]
                        if e < 0 then return -1
                    end if
                    p = p + (e and 31)
                end if
            end for
        end if
    end for
    ' pulse_data
    if aacBits(b, p, 1) = 1 then
        n = aacBits(b, p + 1, 2)
        p = p + 1 + 2 + 6 + (n + 1) * 9
    else
        p = p + 1
    end if
    ' tns_data
    if aacBits(b, p, 1) = 1 then
        p = p + 1
        nw = 1
        if isShort then nw = 8
        for w = 1 to nw
            if isShort then
                nf = aacBits(b, p, 1)
                p = p + 1
            else
                nf = aacBits(b, p, 2)
                p = p + 2
            end if
            if nf > 0 then
                res = aacBits(b, p, 1)
                p = p + 1
                for f = 1 to nf
                    if isShort then
                        p = p + 4
                        order = aacBits(b, p, 3)
                        p = p + 3
                    else
                        p = p + 6
                        order = aacBits(b, p, 5)
                        p = p + 5
                    end if
                    if order > 0 then
                        comp = aacBits(b, p + 1, 1)
                        p = p + 2 + order * (res + 3 - comp)
                    end if
                end for
            end if
        end for
    else
        p = p + 1
    end if
    ' gain_control_data_present: não existe em AAC-LC
    if aacBits(b, p, 1) = 1 then return -1
    p = p + 1
    ' spectral_data
    for each s in secs
        cb = s[1]
        if cb >= 1 and cb <= 11 then
            h = t.cb[cb]
            dimN = 2
            if cb <= 4 then dimN = 4
            ncw = ((swb[s[3]] - swb[s[2]]) * glen[s[0]]) \ dimN
            uns = h.uns
            top = h.top
            subs = h.subs
            sb = h.subBits
            sbMask = (1 << sb) - 1
            nzA = h.nz
            escA = h.esc
            for k = 1 to ncw
                i = p >> 3
                e = top[(((b[i] << 8) + b[i + 1]) >> (8 - (p and 7))) and 255]
                if e < 0 then
                    if e = -9999 then return -1
                    q = p + 8
                    i = q >> 3
                    e = subs[-e - 1][(((b[i] << 16) + (b[i + 1] << 8) + b[i + 2]) >> (24 - (q and 7) - sb)) and sbMask]
                    if e < 0 then return -1
                end if
                p = p + (e and 31)
                sym = e >> 5
                if uns then p = p + nzA[sym]
                if cb = 11 then
                    for z = 1 to escA[sym]
                        n = 0
                        while ((b[p >> 3] >> (7 - (p and 7))) and 1) = 1
                            n = n + 1
                            p = p + 1
                            if n > 16 then return -1
                        end while
                        p = p + 1 + n + 4
                    end for
                end if
            end for
        end if
    end for
    return p
end function

'  grava n bits de val a partir do bit q (zera os bits 0 e liga os 1)
sub aacSet(o as object, q as integer, val as integer, n as integer)
    for k = n - 1 to 0 step -1
        i = q >> 3
        mk = 128 >> (q and 7)
        if ((val >> k) and 1) = 1 then o[i] = o[i] or mk else o[i] = o[i] and (255 - mk)
        q = q + 1
    end for
end sub

' escreve n bits de val a partir do bit q (o destino já está zerado)
sub aacPut(o as object, q as integer, val as integer, n as integer)
    for k = n - 1 to 0 step -1
        if ((val >> k) and 1) = 1 then o[q >> 3] = o[q >> 3] or (128 >> (q and 7))
        q = q + 1
    end for
end sub

' Converte NO LUGAR o quadro AAC 5.1 que ocupa b[s0 .. s0+nB-1] num quadro mono (só o canal central) do mesmo
' tamanho. b precisa de 4 bytes de folga depois do quadro (só leitura). Se não der para percorrer, quadro mudo.
sub aacCenterInPlace(b as object, s0 as integer, nB as integer, t as object, srIdx as integer)
    p = s0 * 8
    lim = p + nB * 8
    endP = -1
    try
        while p + 3 <= lim
            el = aacBits(b, p, 3)
            p = p + 3
            if el = 0 then
                endP = aacSkipSce(b, p + 4, t, srIdx)
                exit while
            else if el = 6 then                     ' FIL antes do central: pula
                cnt = aacBits(b, p, 4)
                p = p + 4
                if cnt = 15 then
                    cnt = cnt + aacBits(b, p, 8) - 1
                    p = p + 8
                end if
                p = p + 8 * cnt
            else if el = 4 then                     ' DSE antes do central: pula
                al = aacBits(b, p + 4, 1)
                cnt = aacBits(b, p + 5, 8)
                p = p + 13
                if cnt = 255 then
                    cnt = cnt + aacBits(b, p, 8)
                    p = p + 8
                end if
                if al = 1 then p = p + ((8 - (p and 7)) and 7)
                p = p + 8 * cnt
            else
                exit while
            end if
        end while
    catch e
        endP = -1
    end try
    if endP < 0 or endP + 3 > lim then
        ' quadro mudo: SCE com max_sfb 0 (29 bits)
        for i = s0 to s0 + nB - 1
            b[i] = 0
        end for
        aacPut(b, s0 * 8 + 7, 100, 8)               ' id 0 + tag 0, global_gain 100; o resto do SCE é zero
        endP = s0 * 8 + 29
        GetGlobalAA().aacBad = GetGlobalAA().aacBad + 1
    end if
    ' FIL até sobrar só o END + alinhamento. Só os bits de controle são escritos (cabeçalho do FIL, 1º byte do
    ' payload = 0 = EXT_FILL, END): o resto do payload fica como estava, o decodificador pula pela contagem.
    ' Zerar o quadro inteiro custava 2/3 do tempo.
    q = endP
    avail = lim - endP - 3
    while avail >= 7
        if avail - 7 < 120 then
            c = (avail - 7) \ 8
            aacSet(b, q, (6 << 4) + c, 7)
            if c > 0 then aacSet(b, q + 7, 0, 8)
            q = q + 7 + 8 * c
            avail = avail - 7 - 8 * c
        else
            c = (avail - 15) \ 8
            if c > 269 then c = 269
            aacSet(b, q, (6 << 4) + 15, 7)
            aacSet(b, q + 7, c - 14, 8)
            aacSet(b, q + 15, 0, 8)
            q = q + 15 + 8 * c
            avail = avail - 15 - 8 * c
        end if
    end while
    aacSet(b, q, 7, 3)                              ' END
end sub

' Versão para um quadro avulso (roByteArray só com o quadro): devolve uma cópia convertida
function aacCenterFrame(frame as object, t as object, srIdx as integer) as object
    b = CreateObject("roByteArray")
    b.Append(frame)
    for i = 1 to 4
        b.Push(0)
    end for
    aacCenterInPlace(b, 0, frame.Count(), t, srIdx)
    return b
end function

' ---------------- MP4: acha a faixa de áudio AAC 5.1 e o índice dos quadros ----------------

function aacU32(b as object, i as integer) as integer
    return (b[i] << 24) + (b[i + 1] << 16) + (b[i + 2] << 8) + b[i + 3]
end function

function aacTyp(b as object, i as integer) as string
    return Chr(b[i + 4]) + Chr(b[i + 5]) + Chr(b[i + 6]) + Chr(b[i + 7])
end function

' caixa filha de [a, e) com o tipo dado: [início, conteúdo, fim] ou invalid
function aacBox(b as object, a as integer, e as integer, typ as string) as dynamic
    while a + 8 <= e
        sz = aacU32(b, a)
        if sz < 8 then return invalid
        if aacTyp(b, a) = typ then return [a, a + 8, a + sz]
        a = a + sz
    end while
    return invalid
end function

function aacPath(b as object, a as integer, e as integer, path as object) as dynamic
    bx = invalid
    for each typ in path
        bx = aacBox(b, a, e, typ)
        if bx = invalid then return invalid
        a = bx[1]
        e = bx[2]
    end for
    return bx
end function

' tamanho de descritor MPEG-4 (1 a 4 bytes, 7 bits cada): [valor, próximo índice]
function aacDescLen(b as object, i as integer) as object
    n = 0
    for k = 1 to 4
        x = b[i]
        i = i + 1
        n = (n << 7) + (x and 127)
        if (x and 128) = 0 then exit for
    end for
    return [n, i]
end function

' moov = bytes da caixa moov inteira; moovOff = posição dela no arquivo.
' Devolve o índice da faixa de áudio se ela for AAC-LC 5.1; senão invalid.
function aacMp4Info(moov as object, moovOff as integer) as dynamic
    e = moov.Count()
    a = 8
    while a + 8 <= e
        sz = aacU32(moov, a)
        if sz < 8 then exit while
        if aacTyp(moov, a) = "trak" then
            info = aacTrakInfo(moov, a + 8, a + sz, moovOff)
            if info <> invalid then return info
        end if
        a = a + sz
    end while
    return invalid
end function

function aacTrakInfo(b as object, a as integer, e as integer, moovOff as integer) as dynamic
    hd = aacPath(b, a, e, ["mdia", "hdlr"])
    if hd = invalid then return invalid
    if Chr(b[hd[1] + 8]) + Chr(b[hd[1] + 9]) + Chr(b[hd[1] + 10]) + Chr(b[hd[1] + 11]) <> "soun" then return invalid
    stbl = aacPath(b, a, e, ["mdia", "minf", "stbl"])
    if stbl = invalid then return invalid
    stsd = aacBox(b, stbl[1], stbl[2], "stsd")
    if stsd = invalid then return invalid
    mp4a = aacBox(b, stsd[1] + 8, stsd[2], "mp4a")
    if mp4a = invalid then return invalid
    esds = aacBox(b, mp4a[1] + 28, mp4a[2], "esds")
    if esds = invalid then return invalid
    ' ES_Descriptor (3) -> DecoderConfigDescriptor (4) -> DecoderSpecificInfo (5) = AudioSpecificConfig
    i = esds[1] + 4
    if b[i] <> 3 then return invalid
    dl = aacDescLen(b, i + 1)
    i = dl[1] + 2
    fl = b[i]
    i = i + 1
    if (fl and 128) <> 0 then i = i + 2
    if (fl and 64) <> 0 then i = i + 1 + b[i]
    if (fl and 32) <> 0 then i = i + 2
    if b[i] <> 4 then return invalid
    dl = aacDescLen(b, i + 1)
    i = dl[1] + 13
    if b[i] <> 5 then return invalid
    dl = aacDescLen(b, i + 1)
    i = dl[1]
    ascV = (b[i] << 8) + b[i + 1]
    otype = ascV >> 11
    srIdx = (ascV >> 7) and 15
    chans = (ascV >> 3) and 15
    if otype <> 2 or chans <> 6 or srIdx > 12 then
        mtLog("Áudio AAC tipo " + otype.ToStr() + ", " + chans.ToStr() + " canais: sem conversão")
        return invalid
    end if
    ascNew = (ascV and &hFF87) or 8          ' channelConfiguration (bits 3-6) = 1
    ' índice dos quadros
    stsz = aacBox(b, stbl[1], stbl[2], "stsz")
    stsc = aacBox(b, stbl[1], stbl[2], "stsc")
    stco = aacBox(b, stbl[1], stbl[2], "stco")
    if stsz = invalid or stsc = invalid or stco = invalid then return invalid     ' co64 (> 4 GB): sem conversão
    fixed = aacU32(b, stsz[1] + 4)
    nSamp = aacU32(b, stsz[1] + 8)
    nCh = aacU32(b, stco[1] + 4)
    offs = CreateObject("roArray", nCh, false)
    for c = 0 to nCh - 1
        offs[c] = aacU32(b, stco[1] + 8 + 4 * c)
        if c > 0 and offs[c] < offs[c - 1] then return invalid      ' blocos fora de ordem: sem conversão
    end for
    nE = aacU32(b, stsc[1] + 4)
    spc = CreateObject("roArray", nCh, false)
    first = CreateObject("roArray", nCh, false)
    ei = 0
    si = 0
    for c = 0 to nCh - 1
        while ei + 1 < nE and aacU32(b, stsc[1] + 8 + 12 * (ei + 1)) <= c + 1
            ei = ei + 1
        end while
        spc[c] = aacU32(b, stsc[1] + 8 + 12 * ei + 4)
        first[c] = si
        si = si + spc[c]
    end for
    return {
        srIdx: srIdx, nSamp: nSamp, fixed: fixed, sizes: b, szOff: stsz[1] + 12,
        offs: offs, spc: spc, first: first, nCh: nCh,
        ' mp4a.channelcount (2 bytes) e AudioSpecificConfig (2 bytes): posições no arquivo e valores novos
        patches: [
            { at: moovOff + mp4a[0] + 24, v: 0 }, { at: moovOff + mp4a[0] + 25, v: 1 },
            { at: moovOff + i, v: ascNew >> 8 }, { at: moovOff + i + 1, v: ascNew and 255 }
        ]
    }
end function

function aacSampleSize(info as object, si as integer) as integer
    if info.fixed > 0 then return info.fixed
    return aacU32(info.sizes, info.szOff + 4 * si)
end function

' maior índice de bloco (chunk) com offset <= x; -1 se nenhum
function aacFindChunk(info as object, x as LongInteger) as integer
    lo = 0
    hi = info.nCh - 1
    r = -1
    while lo <= hi
        md2 = (lo + hi) \ 2
        if info.offs[md2] <= x then
            r = md2
            lo = md2 + 1
        else
            hi = md2 - 1
        end if
    end while
    return r
end function

' ---------------- no proxy ----------------

' Acha o moov e, dentro dele, só a faixa de áudio; liga a conversão se ela for AAC-LC 5.1.
' Lê pouco: os cabeçalhos das caixas e os primeiros 64 KB de cada trak (hdlr + stsd); a faixa de áudio inteira só
' se for 5.1. Ler o moov todo antes de liberar o vídeo atrasava episódios estéreo (2,5 MB: 22 s para começar).
sub aacPrepare(src as object)
    total& = src.total
    off& = 0
    for guard = 1 to 32
        if off& + 8 > total& then exit for
        hdr = proxyRange(src, off&, 16)
        if hdr = invalid or hdr.Count() < 8 then exit for
        sz& = aacSize64(hdr, total& - off&)
        if sz& < 8 then exit for
        if aacTyp(hdr, 0) = "moov" then
            aacPrepareMoov(src, off&, off& + sz&)
            exit for
        end if
        off& = off& + sz&
    end for
end sub

' tamanho de uma caixa a partir do cabeçalho (32 bits, 64 bits se = 1, até o fim se = 0)
function aacSize64(hdr as object, rest& as LongInteger) as LongInteger
    sz& = 0& + aacU32(hdr, 0)
    if sz& < 0 then sz& = sz& + 4294967296&
    if sz& = 1 and hdr.Count() >= 16 then
        sz& = 0&
        for k = 8 to 15
            sz& = sz& * 256& + hdr[k]
        end for
    else if sz& = 0 then
        sz& = rest&
    end if
    return sz&
end function

sub aacPrepareMoov(src as object, moov& as LongInteger, moovEnd& as LongInteger)
    t0 = CreateObject("roTimespan")
    c& = moov& + 8
    for guard = 1 to 64
        if c& + 8 > moovEnd& then exit for
        hdr = proxyRange(src, c&, 8)
        if hdr = invalid or hdr.Count() < 8 then exit for
        sz& = 0& + aacU32(hdr, 0)
        if sz& < 8 then exit for
        if aacTyp(hdr, 0) = "trak" then
            n& = sz&
            if n& > 65536 then n& = 65536
            head = proxyRange(src, c&, n&)
            kind = aacTrakKind(head)
            if kind = "aac51" then
                if sz& > 16777216 then exit for     ' faixa de áudio > 16 MB: não mexe
                trak = proxyRange(src, c&, sz&)
                cI% = c&
                info = invalid
                if trak <> invalid then info = aacTrakInfo(trak, 8, trak.Count(), cI%)
                if info <> invalid then
                    aacTables()
                    GetGlobalAA().aacBad = 0
                    src.aac = info
                    src.aacX = {}
                    src.aacMs = 0
                    src.aacFrames = 0
                    src.aacBlocks = 0
                    mtLog("Áudio 5.1 (AAC): convertendo para mono com o canal central (" + info.nSamp.ToStr() + " quadros, índice em " + t0.TotalMilliseconds().ToStr() + " ms)")
                end if
                exit for
            else if kind <> "" then
                mtLog(kind + " (índice lido em " + t0.TotalMilliseconds().ToStr() + " ms)")
                exit for
            end if
        end if
        c& = c& + sz&
    end for
end sub

' Olha só o começo de um trak: "" se não for áudio; "aac51" se for AAC-LC 5.1; senão a descrição do áudio.
function aacTrakKind(b as object) as string
    e = b.Count()
    hd = aacPathIn(b, 8, e, ["mdia", "hdlr"])
    if hd = invalid then return ""
    if hd[1] + 12 > e then return ""
    if Chr(b[hd[1] + 8]) + Chr(b[hd[1] + 9]) + Chr(b[hd[1] + 10]) + Chr(b[hd[1] + 11]) <> "soun" then return ""
    stsd = aacPathIn(b, 8, e, ["mdia", "minf", "stbl", "stsd"])
    if stsd = invalid then return "Áudio: índice longo demais para olhar"
    ent = aacBoxIn(b, stsd[1] + 8, stsd[2])
    if ent = invalid then return "Áudio: sem descrição"
    if ent[0] + 26 > e then return "Áudio: descrição cortada"
    typ = aacTyp(b, ent[0])
    if typ <> "mp4a" then return "Áudio " + typ + ": sem conversão"
    cc = (b[ent[0] + 24] << 8) + b[ent[0] + 25]
    if cc <> 6 then return "Áudio AAC, " + cc.ToStr() + " canais: sem conversão"
    return "aac51"
end function

' como aacBox, mas só aceita caixas que cabem inteiras em [a, e) (o buffer pode ser só o começo do trak)
function aacBoxIn(b as object, a as integer, e as integer, typ = "" as string) as dynamic
    while a + 8 <= e
        sz = aacU32(b, a)
        if sz < 8 then return invalid
        if typ = "" or aacTyp(b, a) = typ then
            ' o buffer pode ser só o começo do trak: caixa que passa do fim volta cortada em e (dá para descer nela)
            fim = a + sz
            if fim > e then fim = e
            return [a, a + 8, fim]
        end if
        a = a + sz
    end while
    return invalid
end function

function aacPathIn(b as object, a as integer, e as integer, path as object) as dynamic
    bx = invalid
    for each typ in path
        bx = aacBoxIn(b, a, e, typ)
        if bx = invalid then return invalid
        a = bx[1]
        e = bx[2]
    end for
    return bx
end function

' Bloco já decifrado -> bloco com o áudio convertido (e o cabeçalho do mp4a/ASC trocado).
function aacFixBlock(src as object, off& as LongInteger, raw as object) as object
    info = src.aac
    t = aacTables()
    t0 = CreateObject("roTimespan")
    offI% = off&                                ' arquivos < 2 GB: índices em Integer (roByteArray não gosta de LongInteger)
    L% = raw.Count()
    endI% = offI% + L%
    o = CreateObject("roByteArray")
    o.Append(raw)
    for i = 1 to 4                              ' folga para a leitura de bits passar do fim do último quadro
        o.Push(0)
    end for
    for each pt in info.patches
        if pt.at >= offI% and pt.at < endI% then o[pt.at - offI%] = pt.v
    end for
    ci = aacFindChunk(info, off&)
    if ci < 0 then ci = 0
    nf = 0
    while ci < info.nCh
        so% = info.offs[ci]
        if so% >= endI% then exit while
        si = info.first[ci]
        for k = 0 to info.spc[ci] - 1
            if si + k >= info.nSamp then exit for
            sz% = aacSampleSize(info, si + k)
            if so% + sz% > offI% then
                if so% >= endI% then exit for
                if so% >= offI% and so% + sz% <= endI% then
                    aacCenterInPlace(o, so% - offI%, sz%, t, info.srIdx)
                else
                    ' quadro dividido entre dois blocos: monta inteiro com o bloco vizinho (guardado para o outro lado)
                    key = so%.ToStr()
                    fr = src.aacX[key]
                    if fr = invalid then
                        whole = proxyRange(src, 0& + so%, 0& + sz%)
                        if whole <> invalid and whole.Count() = sz% then
                            fr = aacCenterFrame(whole, t, info.srIdx)
                            if src.aacX.Count() > 64 then src.aacX = {}
                            src.aacX[key] = fr
                        end if
                    end if
                    if fr <> invalid then
                        for z = 0 to sz% - 1
                            x% = so% + z
                            if x% >= offI% and x% < endI% then o[x% - offI%] = fr[z]
                        end for
                    end if
                end if
                nf = nf + 1
            end if
            so% = so% + sz%
        end for
        ci = ci + 1
    end while
    src.aacMs = src.aacMs + t0.TotalMilliseconds()
    src.aacFrames = src.aacFrames + nf
    src.aacBlocks = src.aacBlocks + 1
    if src.aacBlocks mod 20 = 0 and src.aacFrames > 0 then
        mtLog("áudio 5.1->mono: " + src.aacFrames.ToStr() + " quadros, " + (src.aacMs * 1000 \ src.aacFrames).ToStr() + " us/quadro, " + (src.aacMs \ src.aacBlocks).ToStr() + " ms/bloco, mudos " + GetGlobalAA().aacBad.ToStr())
    end if
    for i = 1 to 4
        o.Pop()
    end for
    return o
end function
