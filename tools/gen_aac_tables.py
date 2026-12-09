#!/usr/bin/env python3
"""Gera roku/schema/aac.json: tabelas Huffman do AAC-LC (fator de escala e espectrais 1-11) e bordas das bandas
(swb) por taxa de amostragem, usadas por roku/source/lib/aac51.brs para PERCORRER o canal central de um quadro 5.1.

As tabelas são as da norma ISO/IEC 14496-3; aqui elas são lidas do libavcodec/aactab.c do FFmpeg:
    curl -sLO https://raw.githubusercontent.com/FFmpeg/FFmpeg/master/libavcodec/aactab.c
    python3 tools/gen_aac_tables.py aactab.c roku/schema/aac.json
"""
import re, json, sys

src = open(sys.argv[1]).read()

def arr(name):
    m = re.search(r'\b' + re.escape(name) + r'\s*\[[^\]]*\]\s*=\s*\{(.*?)\};', src, re.S)
    body = re.sub(r'/\*.*?\*/', '', m.group(1), flags=re.S)
    return [int(x, 0) for x in re.findall(r'0x[0-9a-fA-F]+|\d+', body)]

def ptrs(name):
    m = re.search(re.escape(name) + r'\s*\[\]\s*=\s*\{(.*?)\};', src, re.S)
    return re.findall(r'[A-Za-z_][A-Za-z0-9_]*', re.sub(r'/\*.*?\*/', '', m.group(1), flags=re.S))

t = {'sf': {'codes': arr('ff_aac_scalefactor_code'), 'bits': arr('ff_aac_scalefactor_bits')}, 'cb': []}
for i in range(1, 12):
    t['cb'].append({'codes': arr('codes%d' % i), 'bits': arr('bits%d' % i)})
t['swb1024'] = [arr(n) for n in ptrs('ff_swb_offset_1024')]
t['swb128'] = [arr(n) for n in ptrs('ff_swb_offset_128')]
json.dump(t, open(sys.argv[2], 'w'), separators=(',', ':'))
print('ok:', sys.argv[2], 'sf', len(t['sf']['codes']), 'codebooks', [len(c['codes']) for c in t['cb']])
