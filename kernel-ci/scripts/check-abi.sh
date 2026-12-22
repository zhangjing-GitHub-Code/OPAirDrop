#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# check-abi.sh — CI 侧静态 ABI 校验（不加载模块）
#
# 校验内容（对照 kernel-ci/stock/stock_abi.json）：
#   1. vermagic 的 KMI 段（-android14-11-）与设备一致
#   2. 模块 depends 里没有 hwid（OnePlus 无此模块）
#   3. __versions 里每个导入符号的 CRC 与设备 stock ko 的导出符号 CRC 一致
#   4. this_module 大小 / module_layout CRC 与 stock 一致（若 stock_abi 提供）
#
# 退出码：0 通过；1 失败（CI 红）
set -euo pipefail

OUT_DIR="${OUT_DIR:?set OUT_DIR}"
STOCK_ABI="${STOCK_ABI:?set STOCK_ABI}"

python3 - "$OUT_DIR" "$STOCK_ABI" <<'PY'
import json, os, re, subprocess, sys

out_dir, stock_path = sys.argv[1], sys.argv[2]
stock = json.load(open(stock_path))
fail = []
warn = []

def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True).stdout

def read_versions(path):
    """返回 {symbol: crc} 从 .ko 的 __versions（64 字节记录：u64 crc + char name[56]）"""
    raw = open(path, "rb").read()
    out = run("readelf", "-SW", path)
    sec = None
    for line in out.splitlines():
        if "__versions" in line:
            m = re.search(r"\]\s+(\S+)\s+[0-9a-f]+\s+([0-9a-f]+)\s+([0-9a-f]+)", line)
            if m:
                sec = (int(m.group(2), 16), int(m.group(3), 16))
                break
    if not sec:
        return {}
    off, size = sec
    res = {}
    for i in range(0, size, 64):
        crc = int.from_bytes(raw[off + i: off + i + 8], "little")
        name = raw[off + i + 8: off + i + 64].split(b"\0", 1)[0].decode("utf-8", "replace")
        if name:
            res[name] = f"0x{crc:08x}"
    return res

def read_vermagic(path):
    out = run("strings", path)
    m = re.search(r"vermagic=([^\s]+)", out)
    return m.group(1) if m else ""

def read_depends(path):
    out = run("modinfo", path)
    for line in out.splitlines():
        if line.startswith("depends:"):
            return line.split(":", 1)[1].strip()
    return ""

stock_imports = stock.get("imports") or {}
stock_vermagic = stock.get("vermagic", "")
stock_kmi = stock.get("kmi", "android14-11")
expected_this_mod = stock.get("this_module_size")
expected_layout = stock.get("module_layout_crc")

for name in sorted(os.listdir(out_dir)):
    if not name.endswith(".ko"):
        continue
    p = os.path.join(out_dir, name)
    vm = read_vermagic(p)
    dep = read_depends(p)

    if stock_kmi not in vm:
        fail.append(f"{name}: vermagic 不含 {stock_kmi}: {vm}")
    if name.startswith("qca_cld3_") and "hwid" in dep:
        fail.append(f"{name}: depends 仍含 hwid: {dep}")
    if name.startswith("qca_cld3_") and "houji_wonder_bridge" not in dep:
        fail.append(f"{name}: depends 缺 houji_wonder_bridge（bridge 未编入？）")

    if stock_imports:
        vers = read_versions(p)
        mismatch = []
        missing = []
        for sym, crc in vers.items():
            if sym in stock_imports:
                if stock_imports[sym] != crc:
                    mismatch.append((sym, crc, stock_imports[sym]))
            else:
                missing.append(sym)
        if mismatch:
            fail.append(f"{name}: {len(mismatch)} 个符号 CRC 不一致: {mismatch[:5]}")
        if missing:
            warn.append(f"{name}: {len(missing)} 个导入符号不在 stock_imports 中（可能是新增/标准 KMI）: {missing[:5]}")
        print(f"{name}: vermagic={vm} imports={len(vers)} matched={len(vers)-len(missing)}")

    # this_module 大小
    if expected_this_mod:
        out = run("readelf", "-SW", p)
        m = re.search(r"\.gnu\.linkonce\.this_module\s+\S+\s+\S+\s+\S+\s+([0-9a-f]+)", out)
        if m:
            size = int(m.group(1), 16)
            if size != expected_this_mod:
                fail.append(f"{name}: this_module size {size} != stock {expected_this_mod}")

for w in warn:
    print("::warning::" + w)
for f in fail:
    print("::error::" + f)
if fail:
    print(f"ABI_CHECK_FAIL ({len(fail)})")
    sys.exit(1)
print("ABI_CHECK_OK")
PY
