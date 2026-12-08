#!/usr/bin/env python3
"""Gera roku/schema/api.json a partir do api.tl oficial (tdesktop).

Formato: { "<ctor hex LE>": ["nome", [[param, tipo, campoFlag, bit], ...]], "_layer": N }
- tipo: int long double string bytes int128 int256 true # Bool, "V:X" (Vector<X> boxed), "v:X" (vector<X> bare),
  ou o nome do tipo boxed (lido pelo construtor). campoFlag/bit = "" / -1 quando não é condicional.
Uso: python3 tools/gen_schema.py tools/api.tl roku/schema/api.json
"""
import json, re, sys

src, dst = sys.argv[1], sys.argv[2]
out = {}
layer = None
section = "types"
for line in open(src, encoding="utf-8"):
    line = line.strip()
    m = re.match(r"^// LAYER (\d+)", line)
    if m:
        layer = int(m.group(1))
    if line == "---functions---":
        section = "functions"; continue
    if line == "---types---":
        section = "types"; continue
    if section != "types" or not line or line.startswith("//"):
        continue
    m = re.match(r"^([\w.]+)#([0-9a-f]+)\s*(.*?)\s*=\s*([\w.<> %]+);$", line)
    if not m:
        continue
    name, cid, params, _ = m.groups()
    cid = cid.rjust(8, "0")
    le = cid[6:8] + cid[4:6] + cid[2:4] + cid[0:2]
    plist = []
    for p in params.split():
        if p.startswith("{") or ":" not in p:   # {X:Type} e o caso especial vector
            continue
        pname, ptype = p.split(":", 1)
        flag, bit = "", -1
        fm = re.match(r"^(\w+)\.(\d+)\?(.+)$", ptype)
        if fm:
            flag, bit, ptype = fm.group(1), int(fm.group(2)), fm.group(3)
        vm = re.match(r"^([Vv])ector<(.+)>$", ptype)
        if vm:
            ptype = ("V:" if vm.group(1) == "V" else "v:") + vm.group(2)
        plist.append([pname, ptype, flag, bit])
    out[le] = [name, plist]
out["_layer"] = layer
json.dump(out, open(dst, "w"), separators=(",", ":"), ensure_ascii=False)
print(f"layer {layer}: {len(out)-1} construtores -> {dst}")
