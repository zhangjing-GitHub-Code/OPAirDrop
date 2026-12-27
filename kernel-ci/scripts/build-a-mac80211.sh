#!/usr/bin/env bash
# build-a-mac80211.sh — 路线 A：自建 mac80211.ko（92C common 树，0012 已由 prepare-a 打入）
#
# 前置：fetch-source 的 common sparse 含 net/mac80211；prepare-a 已应用 patches-92c/0012-*；
#       内核已 olddefconfig + modules_prepare（$KERNEL_OUT）。
# 说明：mac80211 是 in-tree 模块，这里按外置 M= 构建其目录副本；
#       CONFIG_MAC80211* 从 $KERNEL_OUT/.config 取，保证对象集与 stock 配置一致；
#       外置 modpost 会自动读取 $KERNEL_OUT/Module.symvers（设备 stock ABI CRC），
#       该文件已含 vendor_exports（mac80211/cfg80211 导出），因此**不要**把它放进
#       KBUILD_EXTRA_SYMBOLS（会重复导出 → modpost exported twice）。
set -uo pipefail

DEST="${DEST:?set DEST (tree root)}"
KERNEL_SRC="${KERNEL_SRC:-$DEST/kernel_platform/msm-kernel}"
KERNEL_OUT="${KERNEL_OUT:?set KERNEL_OUT}"
CLANG_BIN="${CLANG_BIN:?set CLANG_BIN}"
OUT_DIR="${OUT_DIR:-$PWD/dist/kernel-a}"
WORK="${WORK:-$PWD/build/modules-a}"
REPORT_DIR="${REPORT_DIR:-$PWD/build}"
JOBS="${JOBS:-$(nproc)}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT_DIR" "$WORK" "$REPORT_DIR"

export PATH="$CLANG_BIN:$PATH"
export TMPDIR="${TMPDIR:-$WORK/tmp}"
mkdir -p "$TMPDIR"

COMMON_MAKE=(
    "ARCH=arm64" "LLVM=1" "LLVM_IAS=1"
    "BRANCH=android14-6.1" "KMI_GENERATION=11"
    "PAHOLE=$(command -v pahole || true)"
    "LD=ld.lld"
)
if command -v ccache >/dev/null 2>&1; then
    COMMON_MAKE+=("CC=ccache clang" "HOSTCC=ccache clang")
fi

log() { echo "[build-a-mac80211] $*"; }

SRC="$DEST/kernel_platform/common/net/mac80211"
[ -d "$SRC" ] || { log "ERROR: $SRC 不存在（fetch-source 的 common sparse 需包含 net/mac80211）"; exit 1; }

W="$WORK/mac80211"
rm -rf "$W"
mkdir -p "$W"
cp -a "$SRC"/. "$W"/

# mac80211 的 Makefile 用 obj-$(CONFIG_MAC80211)；外置构建显式传入，避免 .config 未自动载入时变成空对象集
CFG=("CONFIG_MAC80211=m")
for k in CONFIG_MAC80211_MESH CONFIG_MAC80211_LEDS CONFIG_MAC80211_DEBUGFS CONFIG_MAC80211_RC_MINSTREL CONFIG_PM; do
    v=$(grep -m1 "^${k}=" "$KERNEL_OUT/.config" 2>/dev/null | cut -d= -f2-)
    [ -n "$v" ] && CFG+=("${k}=${v}")
done

KCF="-I$W -I$DEST/kernel_platform/common/include"

log "== mac80211 =="
# $KERNEL_OUT/Module.symvers（gen-symvers 生成）已含 stock vendor_exports 里的 mac80211 导出，
# 编译 mac80211 时 modpost 会把它们当作 vmlinux 已导出 → "exported twice"。
# 构建期间临时过滤掉 mac80211 自身的导出符号，结束后恢复（wonder/qca 仍需要这些 CRC）。
KS="$KERNEL_OUT/Module.symvers"
KS_BAK="$W/Module.symvers.kernel-bak"
if [ -f "$KS" ]; then
    cp "$KS" "$KS_BAK"
    python3 - "$KS" "$REPO_ROOT/kernel-ci/stock/mac80211_abi.json" <<'PYF'
import json, sys
ks, abi = sys.argv[1], sys.argv[2]
exports = set(json.load(open(abi)).get('exports') or [])
lines = open(ks, errors='replace').read().splitlines(True)
keep = [l for l in lines if len(l.split()) < 2 or l.split()[1] not in exports]
open(ks, 'w', errors='replace').writelines(keep)
print('[build-a-mac80211] filtered %d kernel-symvers lines (mac80211 exports=%d)' % (len(lines) - len(keep), len(exports)))
PYF
    restore_ks() { [ -f "$KS_BAK" ] && cp "$KS_BAK" "$KS"; }
    trap restore_ks EXIT
fi
if make -C "$KERNEL_SRC" O="$KERNEL_OUT" "${COMMON_MAKE[@]}" \
    M="$W" "${CFG[@]}" \
    KBUILD_MODPOST_WARN=1 \
    KCFLAGS="$KCF" -j"$JOBS" modules >"$REPORT_DIR/build-a-mac80211.log" 2>&1; then
    cp "$W/mac80211.ko" "$OUT_DIR/"
    log "mac80211 OK: $W/mac80211.ko"
else
    log "mac80211 FAIL (see $REPORT_DIR/build-a-mac80211.log)"
    exit 1
fi

# 报告式校验（不阻断构建）
KO="$OUT_DIR/mac80211.ko" \
MAC_ABI="$REPO_ROOT/kernel-ci/stock/mac80211_abi.json" \
STOCK_ABI="$REPO_ROOT/kernel-ci/stock/stock_abi.json" \
MAC_SYMVERS="$W/Module.symvers" \
    bash "$(dirname "$0")/verify-mac80211.sh" 2>&1 | tee "$REPORT_DIR/mac80211-verify.txt" || true

log "BUILD_A_MAC80211_DONE"
