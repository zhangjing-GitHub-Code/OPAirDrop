#!/usr/bin/env bash
# verify-qca.sh — 对构建出的 qca_cld3_kiwi_v2.ko 做 stock ABI 一致性检查（只读校验）
# 用法：KO=dist/kernel-a/qca_cld3_kiwi_v2.ko STOCK_ABI=kernel-ci/stock/stock_abi.json \
#       PROVIDER_SYMVERS=build/modules-a/provider/Module.symvers bash verify-qca.sh
set -euo pipefail
KO="${KO:?set KO}"
STOCK_ABI="${STOCK_ABI:?set STOCK_ABI}"
PROVIDER_SYMVERS="${PROVIDER_SYMVERS:-}"

echo "== modinfo =="
if command -v modinfo >/dev/null 2>&1; then
    modinfo "$KO" | grep -E '^(filename|name|vermagic|depends|license):' || true
else
    echo "(modinfo not available)"
fi

python3 - "$KO" "$STOCK_ABI" "$PROVIDER_SYMVERS" <<'PY'
import sys, json, subprocess, re
ko, abi_path, prov = sys.argv[1], sys.argv[2], sys.argv[3]
abi = json.load(open(abi_path))
stock = dict(abi.get('imports', {}))          # name -> crc string
# __versions section: struct modversion_info { unsigned long crc; char name[56]; }
out = subprocess.run(['readelf','-SW',ko],capture_output=True,text=True).stdout
off=size=None
for l in out.splitlines():
    if '__versions' in l:
        p=l.split(); i=p.index('__versions')
        off=int(p[i+3],16); size=int(p[i+4],16); break
if off is None:
    print('ERROR: __versions not found'); sys.exit(2)
raw=open(ko,'rb').read()
mod={}
for i in range(0,size,64):
    ent=raw[off+i:off+i+64]
    if len(ent)<64: break
    crc=int.from_bytes(ent[:8],'little')
    name=ent[8:64].split(b'\0',1)[0].decode(errors='replace')
    if name: mod[name]=crc
print(f'== qca __versions: {len(mod)} entries; stock ABI imports: {len(stock)}')
# allowed extra symbols: provider export
prov_crc={}
if prov:
    for line in open(prov,errors='replace'):
        p=line.split()
        if len(p)>=2 and p[1]=='cnss_set_vendor_wonder_priv_data':
            prov_crc[p[1]]=int(p[0],16)
missing=[]; mismatch=[]; extra=[]
for name,crc in stock.items():
    if name not in mod:
        missing.append(name)
    elif int(crc,16)!=mod[name]:
        mismatch.append((name,crc,hex(mod[name])))
for name,crc in mod.items():
    if name not in stock and name not in prov_crc:
        extra.append((name,hex(crc)))
print('MISSING vs stock imports:', len(missing))
for n in missing[:50]: print('  -',n)
print('CRC MISMATCH vs stock:', len(mismatch))
for n,s,g in mismatch[:50]: print(f'  - {n}: stock {s} vs ours {g}')
print('EXTRA (not in stock, not provider):', len(extra))
for n,c in extra[:80]: print(f'  + {n} {c}')
# module_layout
if 'module_layout' in mod:
    print('module_layout ours =', hex(mod['module_layout']), 'stock =', abi.get('module_layout_crc','?'))
PY
