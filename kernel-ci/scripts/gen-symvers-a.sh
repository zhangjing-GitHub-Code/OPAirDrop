#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# gen-symvers-a.sh — 路线 A：生成 Module.symvers（CRC 以设备 stock 为准）
#
# 输入：kernel-ci/stock/stock_abi.json 的 vendor_imports（设备 /vendor_dlkm 模块的
#       __versions 汇总）与 module_layout_crc。
# 输出：$KERNEL_OUT/Module.symvers
#
# 说明：modules_prepare 不产生 vmlinux 的 Module.symvers；为保证 modpost 用设备同 CRC，
#       这里直接用设备 stock 模块的符号表生成 Module.symvers。
set -euo pipefail

KERNEL_OUT="${KERNEL_OUT:?set KERNEL_OUT}"
STOCK_ABI="${STOCK_ABI:?set STOCK_ABI}"

mkdir -p "$KERNEL_OUT"
python3 - "$STOCK_ABI" "$KERNEL_OUT/Module.symvers" <<'PY'
import json, sys
stock, out = sys.argv[1:3]
d = json.load(open(stock))
syms = dict(d.get("vendor_imports") or {})
syms.update(d.get("system_imports") or {})
syms.update(d.get("vendor_exports") or {})
ml = d.get("module_layout_crc")
if ml:
    syms.setdefault("module_layout", ml)
lines = []
for name, crc in sorted(syms.items()):
    c = crc[2:] if crc.startswith("0x") else crc
    lines.append(f"{c}\t{name}\tvmlinux\tEXPORT_SYMBOL\t")
open(out, "w").write("\n".join(lines) + "\n")
print(f"Module.symvers: {len(lines)} symbols (module_layout={ml})")
PY
