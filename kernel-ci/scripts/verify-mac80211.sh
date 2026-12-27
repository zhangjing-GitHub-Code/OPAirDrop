#!/usr/bin/env bash
# verify-mac80211.sh — 自建 mac80211.ko 与设备 stock 的 ABI 对照（只读、报告式）
#
# 用法：
#   KO=dist/kernel-a/mac80211.ko \
#   MAC_ABI=kernel-ci/stock/mac80211_abi.json \
#   STOCK_ABI=kernel-ci/stock/stock_abi.json \
#   MAC_SYMVERS=build/modules-a/mac80211/Module.symvers \
#     bash kernel-ci/scripts/verify-mac80211.sh
set -uo pipefail
KO="${KO:?set KO}"
MAC_ABI="${MAC_ABI:?set MAC_ABI}"
STOCK_ABI="${STOCK_ABI:-}"
MAC_SYMVERS="${MAC_SYMVERS:-}"

python3 - "$KO" "$MAC_ABI" "$STOCK_ABI" "$MAC_SYMVERS" <<'PY'
import sys, json, subprocess, re

ko, mac_abi, stock_abi, symvers = sys.argv[1:5]
raw = open(ko, 'rb').read()
out = subprocess.run(['readelf', '-SW', ko], capture_output=True, text=True).stdout
secs = {}
for l in out.splitlines():
    m = re.match(r'\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)', l)
    if m:
        secs[m.group(1)] = (int(m.group(3), 16), int(m.group(4), 16), int(m.group(5), 16))

# imports from __versions
mod = {}
if '__versions' in secs:
    a, o, s = secs['__versions']
    for i in range(0, s, 64):
        e = raw[o + i:o + i + 64]
        if len(e) < 64:
            break
        crc = int.from_bytes(e[:8], 'little')
        name = e[8:64].split(b'\0', 1)[0].decode(errors='replace')
        if name:
            mod[name] = crc

# vermagic from .modinfo
vm = ''
if '.modinfo' in secs:
    a, o, s = secs['.modinfo']
    for part in raw[o:o + s].split(b'\0'):
        if part.startswith(b'vermagic='):
            vm = part.decode(errors='replace')

mac = json.load(open(mac_abi))
stock_imports = mac.get('imports') or {}
missing = sorted(n for n in stock_imports if n not in mod)
mismatch = sorted((n, stock_imports[n], hex(mod[n])) for n in stock_imports
                  if n in mod and int(stock_imports[n], 16) != mod[n])
extra = sorted(n for n in mod if n not in stock_imports)

print('== mac80211 ==')
print('vermagic:', vm)
print('KMI check (6.1.118-android14-11):', 'OK' if '6.1.118-android14-11' in vm else 'FAIL')
print('__versions: %d entries; stock mac80211 imports: %d' % (len(mod), len(stock_imports)))
print('MISSING vs stock imports:', len(missing))
for n in missing[:50]:
    print('  -', n)
print('CRC MISMATCH vs stock:', len(mismatch))
for n, s, g in mismatch[:50]:
    print('  - %s: stock %s vs ours %s' % (n, s, g))
print('EXTRA (not in stock imports):', len(extra))
for n in extra[:50]:
    print('  +', n)
ml_stock = int(mac.get('module_layout_crc', '0x0'), 16)
ml_ours = mod.get('module_layout', None)
print('module_layout ours = %s stock = %s' % (hex(ml_ours) if ml_ours is not None else 'absent',
                                              hex(ml_stock)))

# exports: our Module.symvers CRCs vs stock vendor_exports (device stock)
if symvers:
    try:
        ve = (json.load(open(stock_abi)).get('vendor_exports') or {}) if stock_abi else {}
    except Exception:
        ve = {}
    exports = {}
    for line in open(symvers, errors='replace'):
        p = line.split()
        if len(p) >= 4 and p[1] != 'Module.symvers':
            try:
                exports[p[1]] = int(p[0], 16)
            except ValueError:
                pass
    checked = [(n, c) for n, c in exports.items() if n in ve]
    emis = [(n, ve[n], hex(c)) for n, c in checked if int(ve[n], 16) != c]
    print('exports: %d (checked vs stock vendor_exports: %d)' % (len(exports), len(checked)))
    print('EXPORT CRC MISMATCH vs stock:', len(emis))
    for n, s, g in emis[:50]:
        print('  - %s: stock %s vs ours %s' % (n, s, g))
    no_stock = sorted(n for n in exports if n not in ve)
    print('EXPORT not in stock vendor_exports:', len(no_stock))
    for n in no_stock[:20]:
        print('  +', n)
else:
    print('exports: (no MAC_SYMVERS given; skipped)')

# verdict (report-only; 0 = no mismatch on imports/exports/module_layout)
bad = len(missing) + len(mismatch) + (0 if ml_ours == ml_stock else 1)
if symvers:
    bad += len(emis)
print('VERIFY_MAC80211_BAD_COUNT:', bad)
PY
