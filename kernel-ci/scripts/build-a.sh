#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# build-a.sh — 路线 A：构建 wonder / opairshare_wonder_provider（qca 逐步）
#
# 说明：
#   * 目标树 = OnePlusOSS 6.1.118 92C（$DEST），已由 prepare-a.sh 铺好
#   * 用 Kbuild 外置模块方式编 wonder/provider（不依赖 Bazel）；qca 是 in-tree/Bazel 目标，
#     这里先只编 wonder + provider，qca 留给后续（见 kernel-ci/DESIGN.md）
#   * 需要：已 modules_prepare 的 $KERNEL_OUT、clang、pahole
set -uo pipefail

DEST="${DEST:?set DEST (tree root)}"
KERNEL_SRC="${KERNEL_SRC:-$DEST/kernel_platform/msm-kernel}"
KERNEL_OUT="${KERNEL_OUT:?set KERNEL_OUT}"
CLANG_BIN="${CLANG_BIN:?set CLANG_BIN}"
OUT_DIR="${OUT_DIR:-$PWD/dist/kernel-a}"
WORK="${WORK:-$PWD/build/modules-a}"
JOBS="${JOBS:-$(nproc)}"
REPORT_DIR="${REPORT_DIR:-$PWD/build}"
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
# CI 里用 ccache 包住 clang；本地无 ccache 时自动跳过（不改变行为）
if command -v ccache >/dev/null 2>&1; then
    COMMON_MAKE+=("CC=ccache clang" "HOSTCC=ccache clang")
fi

log() { echo "[build-a] $*"; }

# 0) mac80211（92C common 树，patches-92c/0012 已由 prepare-a 打入；先建，供 wonder/qca 对齐 CRC）
log "== mac80211 =="
if [ -f "$DEST/kernel_platform/common/net/mac80211/tx.c" ]; then
    DEST="$DEST" KERNEL_SRC="$KERNEL_SRC" KERNEL_OUT="$KERNEL_OUT" \
    CLANG_BIN="$CLANG_BIN" OUT_DIR="$OUT_DIR" WORK="$WORK" REPORT_DIR="$REPORT_DIR" JOBS="$JOBS" \
        bash "$(dirname "$0")/build-a-mac80211.sh" || log "mac80211 FAIL (see build-a-mac80211.log)"
else
    log "mac80211 SKIP (net/mac80211 not fetched; check fetch-source sparse)"
fi

# 1) provider（最小：只依赖内核头）
log "== provider =="
rm -rf "$WORK/provider"
mkdir -p "$WORK/provider"
cp "$DEST/kernel_platform/opairshare-route-b-provider"/*.c "$WORK/provider/" 2>/dev/null || true
cp "$DEST/kernel_platform/opairshare-route-b-provider"/*.h "$WORK/provider/" 2>/dev/null || true
cat > "$WORK/provider/Makefile" <<'MK'
obj-m += opairshare_wonder_provider.o
opairshare_wonder_provider-y := provider.o
MK
if make -C "$KERNEL_SRC" O="$KERNEL_OUT" "${COMMON_MAKE[@]}" M="$WORK/provider" KBUILD_MODPOST_WARN=1 -j"$JOBS" modules \
    >"$REPORT_DIR/build-a-provider.log" 2>&1; then
    cp "$WORK/provider/opairshare_wonder_provider.ko" "$OUT_DIR/"
    log "provider OK"
else
    log "provider FAIL (see build-a-provider.log)"
fi

# 2) wonder（需要 mac80211 头；Kconfig.wonder 以 CONFIG_ 形式打开）
log "== wonder =="
rm -rf "$WORK/wonder"
mkdir -p "$WORK/wonder"
cp "$DEST/vendor/oplus/kernel/wifi/wonder"/*.c "$WORK/wonder/" 2>/dev/null || true
cp "$DEST/vendor/oplus/kernel/wifi/wonder"/*.h "$WORK/wonder/" 2>/dev/null || true
mkdir -p "$WORK/wonder/include/wonder"
cp "$DEST/vendor/oplus/kernel/wifi/wonder/include/wonder"/*.h "$WORK/wonder/include/wonder/" 2>/dev/null || true
cat > "$WORK/wonder/Makefile" <<'MK'
obj-m += wonder.o
wonder-y := main.o mac80211.o wondertap.o nl80211_ven_cmd.o mac80211_txs.o ssr.o band_config.o
ifneq ($(CONFIG_DEBUG_FS),)
wonder-y += debugfs.o
endif
ccflags-y += -I$(src)/include -I$(src)
MK
# wonder 的配置（Kconfig.wonder 不参与外置模块构建，用 ccflags 显式打开）
WONDER_CFG="-DCONFIG_WONDER_SUPPORT -DCONFIG_WONDER_SYNA_SUPPORT -DCONFIG_WONDER_RX_FILTER_SUPPORT"
MAC_SYMVERS=""
[ -f "$WORK/mac80211/Module.symvers" ] && MAC_SYMVERS="$WORK/mac80211/Module.symvers"
WONDER_EXTRA_SYMVERS="$KERNEL_OUT/Module.symvers${MAC_SYMVERS:+ $MAC_SYMVERS}"
if make -C "$KERNEL_SRC" O="$KERNEL_OUT" "${COMMON_MAKE[@]}" M="$WORK/wonder" \
    KBUILD_MODPOST_WARN=1 \
    KBUILD_EXTRA_SYMBOLS="$WONDER_EXTRA_SYMVERS" \
    KCFLAGS="$WONDER_CFG" -j"$JOBS" modules >"$REPORT_DIR/build-a-wonder.log" 2>&1; then
    cp "$WORK/wonder/wonder.ko" "$OUT_DIR/"
    log "wonder OK"
else
    log "wonder FAIL (see build-a-wonder.log)"
fi

# 3) qca（Kbuild 外置；requires provider Module.symvers；首跑容忍 undefined 便于盘点）
log "== qca =="
QCA_COPY_TREE="${QCA_COPY_TREE:-1}" QCA_MODPOST_WARN="${QCA_MODPOST_WARN:-1}" \
    bash "$(dirname "$0")/build-a-qca.sh" || log "qca FAIL (see build-a-qca.log)"

# 4) strip
for f in "$OUT_DIR"/*.ko; do
    [ -e "$f" ] || continue
    if [ -x "$CLANG_BIN/llvm-strip" ]; then
        "$CLANG_BIN/llvm-strip" --strip-debug "$f" || true
    fi
    sha256sum "$f"
done
log "BUILD_A_DONE"
