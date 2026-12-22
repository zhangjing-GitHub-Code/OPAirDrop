#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# gen-symvers.sh — 为 6.1.118 生成 Module.symvers 与 vendor symvers
#
# 说明：
#   * GKI 的 vmlinux 导出符号（Module.symvers）由 OnePlusOSS common/msm 树 + 设备 .config 构建得到；
#     CI 上没有设备，因此使用 stock_abi.json 中的 imports（符号->CRC）作为 vendor 侧真值，
#     并优先使用仓库内已提交的 kernel-ci/stock/Module.symvers（若用户提供）。
#   * vendor 模块（cfg80211/mac80211/cnss2/...）的导出符号 CRC 必须来自设备
#     /vendor_dlkm/lib/modules/*.ko 的 __versions；由 scripts/extract-stock-abi.sh 在设备上提取。
set -euo pipefail

KERNEL_SRC="${KERNEL_SRC:?set KERNEL_SRC}"
KERNEL_OUT="${KERNEL_OUT:-$PWD/build/kout}"
CLANG_BIN="${CLANG_BIN:?set CLANG_BIN}"
STOCK_ABI="${STOCK_ABI:?set STOCK_ABI}"

mkdir -p "$KERNEL_OUT"
export PATH="$CLANG_BIN:$PATH"

if [ -f "$KERNEL_OUT/Module.symvers" ]; then
    echo "Module.symvers already exists: $(wc -l < "$KERNEL_OUT/Module.symvers") lines"
else
    # 生成 .config：OnePlus pineapple GKI + 设备 fragment（若有）
    if [ -f "$KERNEL_SRC/arch/arm64/configs/vendor/pineapple_GKI.config" ]; then
        cp "$KERNEL_SRC/arch/arm64/configs/vendor/pineapple_GKI.config" "$KERNEL_OUT/.config"
    else
        cp "$KERNEL_SRC/arch/arm64/configs/gki_defconfig" "$KERNEL_OUT/.config"
    fi
    # 关键：wonder 需要 MAC80211_RC_MINSTREL；SM8750 的 sun_perf.config 曾关掉它
    cat >> "$KERNEL_OUT/.config" <<'CFG'
CONFIG_MAC80211=m
CONFIG_MAC80211_RC_MINSTREL=y
CONFIG_MAC80211_RC_DEFAULT_MINSTREL=y
CONFIG_MAC80211_RC_DEFAULT="minstrel_ht"
CONFIG_CFG80211=m
CONFIG_NL80211_TESTMODE=y
CFG
    # 若有设备 config.gz，合并进来（由用户提供）
    if [ -f "$STOCK_ABI" ]; then
        python3 - "$STOCK_ABI" "$KERNEL_OUT/.config" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for line in d.get("config_fragments", []):
    open(sys.argv[2], "a").write(line.rstrip() + "\n")
PY
    fi
    make -C "$KERNEL_SRC" O="$KERNEL_OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 \
        CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-gnu- \
        olddefconfig
    make -C "$KERNEL_SRC" O="$KERNEL_OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 -j"$(nproc)" \
        modules_prepare
fi

# 合并 vendor symvers：优先使用仓库内 stock/Module.symvers；否则从 stock_abi.json 生成占位
if [ -f kernel-ci/stock/Module.symvers ]; then
    cp kernel-ci/stock/Module.symvers "$KERNEL_OUT/Module.symvers.vendor"
    echo "vendor symvers from kernel-ci/stock/Module.symvers"
else
    python3 - "$STOCK_ABI" "$KERNEL_OUT/Module.symvers.vendor" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
out = []
for sym, crc in (d.get("vendor_exports") or {}).items():
    out.append(f"{crc}\t{sym}\tvendor\tEXPORT_SYMBOL\t")
open(sys.argv[2], "w").write("\n".join(out) + "\n")
print(f"generated {len(out)} vendor symvers from stock_abi.json")
PY
fi
echo "SYMVERS_READY: $(wc -l < "$KERNEL_OUT/Module.symvers.vendor") vendor symbols"
