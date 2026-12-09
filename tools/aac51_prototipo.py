#!/usr/bin/env python3
# Protótipo de referência da conversão AAC 5.1 -> mono (roku/source/lib/aac51.brs gera os MESMOS bytes).
# Uso: python3 tools/aac51_prototipo.py entrada.mp4 saida.mp4 [roku/schema/aac.json]
# Protótipo: transforma o áudio AAC-LC 5.1 de um MP4 em mono (só o canal central) SEM decodificar o som.
# Em cada quadro, percorre o 1º elemento (SCE = canal central) até o fim e troca o resto por elementos de
# preenchimento (FIL) + END, mantendo o MESMO tamanho em bytes. Assim o MP4 inteiro continua válido; só
# o cabeçalho (mp4a.channelcount e AudioSpecificConfig) muda de 6 para 1 canal.
import sys, json, struct

T = json.load(open(sys.argv[3] if len(sys.argv) > 3 else 'roku/schema/aac.json'))
if 'sf' in T:                       # formato de roku/schema/aac.json -> chaves planas usadas aqui
    T = dict(sf_codes=T['sf']['codes'], sf_bits=T['sf']['bits'], swb_1024=T['swb1024'], swb_128=T['swb128'],
             **{('codes%d' % (i + 1)): c['codes'] for i, c in enumerate(T['cb'])},
             **{('bits%d' % (i + 1)): c['bits'] for i, c in enumerate(T['cb'])})
SF = {(T['sf_bits'][i], T['sf_codes'][i]): i for i in range(121)}
CB = {}
for n in range(1, 12):
    CB[n] = {(T['bits%d' % n][i], T['codes%d' % n][i]): i for i in range(len(T['codes%d' % n]))}
DIM4 = {1, 2, 3, 4}
UNSIGNED = {3, 4, 7, 8, 9, 10, 11}
MOD = {1: 3, 2: 3, 3: 3, 4: 3, 5: 9, 6: 9, 7: 8, 8: 8, 9: 13, 10: 13, 11: 17}

class BR:
    def __init__(s, data): s.d = data; s.p = 0
    def bits(s, n):
        v = 0
        for _ in range(n):
            byte = s.d[s.p >> 3]
            v = (v << 1) | ((byte >> (7 - (s.p & 7))) & 1)
            s.p += 1
        return v
    def huff(s, table, maxlen=20):
        code = 0
        for ln in range(1, maxlen + 1):
            code = (code << 1) | s.bits(1)
            k = (ln, code)
            if k in table: return table[k]
        raise ValueError('código Huffman inválido')

def values(cb, idx):
    m = MOD[cb]
    if cb in DIM4:
        vals = [idx // 27, (idx // 9) % 3, (idx // 3) % 3, idx % 3]
        if cb in (1, 2): vals = [v - 1 for v in vals]
        return vals
    vals = [idx // m, idx % m]
    if cb in (5, 6): vals = [v - 4 for v in vals]
    return vals

def skip_sce(r, sr_idx):
    """r está logo depois do id_syn_ele e do element_instance_tag de um SCE. Avança até o fim do elemento."""
    r.bits(8)                                   # global_gain
    r.bits(1)                                   # ics_reserved_bit
    ws = r.bits(2); r.bits(1)                   # window_sequence, window_shape
    short = ws == 2
    if short:
        max_sfb = r.bits(4); grouping = r.bits(7)
        glen = [1]
        for i in range(6, -1, -1):
            if (grouping >> i) & 1: glen[-1] += 1
            else: glen.append(1)
        swb = T['swb_128'][sr_idx]
    else:
        max_sfb = r.bits(6)
        if r.bits(1): raise ValueError('predictor_data_present (não é AAC-LC puro)')
        glen = [1]
        swb = T['swb_1024'][sr_idx]
    # section_data
    sbits, esc = (3, 7) if short else (5, 31)
    sect = []                                   # (grupo, codebook, sfb_ini, sfb_fim)
    for g in range(len(glen)):
        k = 0
        while k < max_sfb:
            cb = r.bits(4); ln = 0
            while True:
                inc = r.bits(sbits); ln += inc
                if inc != esc: break
            sect.append((g, cb, k, k + ln)); k += ln
    # scale_factor_data
    first_noise = True
    for g, cb, a, b in sect:
        for sfb in range(a, b):
            if cb == 0: continue
            if cb == 13 and first_noise:
                first_noise = False; r.bits(9)
            else:
                r.huff(SF, 19)
    # pulse / tns / gain control
    if r.bits(1):
        n = r.bits(2); r.bits(6)
        for _ in range(n + 1): r.bits(5); r.bits(4)
    if r.bits(1):
        for w in range(8 if short else 1):
            nf = r.bits(1 if short else 2)
            if nf:
                res = r.bits(1)
                for _ in range(nf):
                    r.bits(4 if short else 6)
                    order = r.bits(3 if short else 5)
                    if order:
                        r.bits(1); comp = r.bits(1)
                        r.bits(order * (res + 3 - comp))
    if r.bits(1): raise ValueError('gain_control (não é AAC-LC)')
    # spectral_data
    for g, cb, a, b in sect:
        if cb in (0, 13, 14, 15): continue
        if cb == 12: raise ValueError('codebook reservado')
        dim = 4 if cb in DIM4 else 2
        ncoef = (swb[b] - swb[a]) * glen[g]
        for _ in range(ncoef // dim):
            vals = values(cb, r.huff(CB[cb], 19))
            if cb in UNSIGNED:
                for v in vals:
                    if v: r.bits(1)             # bit de sinal
            if cb == 11:
                for v in vals:
                    if v == 16:                 # escape: N uns, um zero, N+4 bits
                        n = 0
                        while r.bits(1): n += 1
                        r.bits(n + 4)
    return r.p

class BW:
    def __init__(s): s.v = 0; s.n = 0
    def put(s, val, n): s.v = (s.v << n) | (val & ((1 << n) - 1)); s.n += n

def silent_sce():
    w = BW()
    w.put(0, 3); w.put(0, 4); w.put(100, 8)     # SCE, tag 0, global_gain
    w.put(0, 1); w.put(0, 2); w.put(0, 1)       # ics_info: reserved, ONLY_LONG, shape
    w.put(0, 6); w.put(0, 1)                    # max_sfb 0, sem predictor
    w.put(0, 1); w.put(0, 1); w.put(0, 1)       # sem pulse / tns / gain control
    return w

def to_center(frame, sr_idx, stats):
    r = BR(frame)
    try:
        while True:
            el = r.bits(3)
            if el == 0:                         # SCE: o canal central
                r.bits(4)
                skip_sce(r, sr_idx)
                end = r.p
                w = BW()
                w.v = int.from_bytes(frame, 'big') >> (len(frame) * 8 - end); w.n = end
                stats['ok'] += 1
                break
            elif el == 6:                       # FIL antes: pula
                cnt = r.bits(4)
                if cnt == 15: cnt += r.bits(8) - 1
                r.bits(8 * cnt)
            elif el == 4:                       # DSE antes: pula
                r.bits(4); align = r.bits(1); cnt = r.bits(8)
                if cnt == 255: cnt += r.bits(8)
                if align: r.bits((8 - r.p % 8) % 8)
                r.bits(8 * cnt)
            else:
                raise ValueError('elemento %d antes do canal central' % el)
    except (ValueError, IndexError) as e:
        stats['fallback'] += 1
        stats['err'][str(e)] = stats['err'].get(str(e), 0) + 1
        w = silent_sce(); stats['_silent'] = True
    # Só os bits de controle: cabeçalho de cada FIL, 1º byte do payload = 0 (EXT_FILL) e END. O resto do quadro
    # fica como estava (o decodificador pula o payload do FIL pela contagem).
    total = len(frame) * 8
    out = bytearray(frame)
    def setb(q, val, n):
        for k in range(n - 1, -1, -1):
            bit = (val >> k) & 1; i = q >> 3; mk = 0x80 >> (q & 7)
            out[i] = (out[i] | mk) if bit else (out[i] & ~mk & 0xFF); q += 1
    if w.n != 29 or stats.get('_silent'):
        pass
    head = w.n
    if stats.pop('_silent', False):
        out = bytearray(len(frame)); setb(0, w.v, w.n)
    avail = total - head - 3; q = head
    while avail >= 7:
        if avail - 7 < 8 * 15:
            c = (avail - 7) // 8
            setb(q, 6, 3); setb(q + 3, c, 4)
            if c: setb(q + 7, 0, 8)
            q += 7 + 8 * c; avail -= 7 + 8 * c
        else:
            c = min(15 + 255 - 1, (avail - 15) // 8)
            setb(q, 6, 3); setb(q + 3, 15, 4); setb(q + 7, c - 15 + 1, 8); setb(q + 15, 0, 8)
            q += 15 + 8 * c; avail -= 15 + 8 * c
    setb(q, 7, 3)
    return bytes(out)

# ---------------- MP4 ----------------
def boxes(d, a, b):
    while a + 8 <= b:
        sz, t = struct.unpack('>I4s', d[a:a + 8]); h = 8
        if sz == 1: sz = struct.unpack('>Q', d[a + 8:a + 16])[0]; h = 16
        if sz == 0: sz = b - a
        yield t.decode('latin1'), a, a + h, a + sz
        a += sz

def find(d, a, b, path):
    for t, s, c, e in boxes(d, a, b):
        if t == path[0]:
            if len(path) == 1: return s, c, e
            r = find(d, c + (8 if t == 'stsd' else 0), e, path[1:])
            if r: return r
    return None

def main():
    d = bytearray(open(sys.argv[1], 'rb').read())
    moov = find(d, 0, len(d), ['moov'])
    for t, s, c, e in boxes(d, moov[1], moov[2]):
        if t != 'trak': continue
        hd = find(d, c, e, ['mdia', 'hdlr'])
        if d[hd[1] + 8:hd[1] + 12] != b'soun': continue
        stbl = find(d, c, e, ['mdia', 'minf', 'stbl'])
        mp4a = find(d, stbl[1], stbl[2], ['stsd', 'mp4a'])
        cc = mp4a[1] + 6 + 2 + 8
        esds = find(d, mp4a[1] + 28, mp4a[2], ['esds'])
        k = d.index(b'\x05', esds[1] + 4); p = k + 1
        while d[p] & 0x80: p += 1
        p += 1
        asc = (d[p] << 8) | d[p + 1]
        otype, sr_idx, chans = asc >> 11, (asc >> 7) & 15, (asc >> 3) & 15
        print('áudio: tipo', otype, 'taxa idx', sr_idx, 'canais', chans)
        if otype != 2 or chans != 6: print('não é AAC-LC 5.1; nada a fazer'); return
        stsz = find(d, stbl[1], stbl[2], ['stsz'])
        fixed, n = struct.unpack('>II', d[stsz[1] + 4:stsz[1] + 12])
        sizes = [fixed] * n if fixed else list(struct.unpack('>%dI' % n, d[stsz[1] + 12:stsz[1] + 12 + 4 * n]))
        co = find(d, stbl[1], stbl[2], ['stco']); big = False
        if not co: co = find(d, stbl[1], stbl[2], ['co64']); big = True
        nc = struct.unpack('>I', d[co[1] + 4:co[1] + 8])[0]
        offs = struct.unpack('>%d%s' % (nc, 'Q' if big else 'I'), d[co[1] + 8:co[1] + 8 + (8 if big else 4) * nc])
        stsc = find(d, stbl[1], stbl[2], ['stsc'])
        ne = struct.unpack('>I', d[stsc[1] + 4:stsc[1] + 8])[0]
        ents = [struct.unpack('>III', d[stsc[1] + 8 + 12 * i:stsc[1] + 20 + 12 * i]) for i in range(ne)]
        stats = {'ok': 0, 'fallback': 0, 'err': {}, 'fora': 0}
        si = 0
        for ci in range(nc):
            spc = [e2[1] for e2 in ents if e2[0] <= ci + 1][-1]
            o = offs[ci]
            for _ in range(spc):
                if si >= n: break
                sz = sizes[si]
                if o + sz <= len(d):
                    d[o:o + sz] = to_center(bytes(d[o:o + sz]), sr_idx, stats)
                else:
                    stats['fora'] += 1
                o += sz; si += 1
        struct.pack_into('>H', d, cc, 1)
        asc = (asc & ~(15 << 3)) | (1 << 3)
        d[p], d[p + 1] = asc >> 8, asc & 255
        print('quadros:', n, '| centro extraído:', stats['ok'], '| mudos (fallback):', stats['fallback'],
              '| fora do trecho:', stats['fora'], '| erros:', stats['err'])
    open(sys.argv[2], 'wb').write(d)

main()
