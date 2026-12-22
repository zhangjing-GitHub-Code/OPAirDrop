#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# build-modules.sh — 在 6.1.118 OnePlus 树上构建 bridge → qca → wonder
#
# 复用 houji scripts/build-driver.py 的逻辑，但输入换成 OnePlus 树 + 本设备 symvers。
set -euo pipefail

CLANG_BIN="${CLANG_BIN:?set CLANG_BIN}"
KERNEL_SRC="${KERNEL_SRC:?set KERNEL_SRC}"
KERNEL_OUT="${KERNEL_OUT:?set KERNEL_OUT}"
OP_COMMON="${OP_COMMON:?set OP_COMMON}"
OP_MODULES="${OP_MODULES:?set OP_MODULES}"
WLAN_ROOT="${WLAN_ROOT:?set WLAN_ROOT}"
HOUJI_DIR="${HOUJI_DIR:?set HOUJI_DIR}"
OUT_DIR="${OUT_DIR:-$PWD/dist/kernel}"
WORK="${WORK:-$PWD/build/modules}"
JOBS="${JOBS:-$(nproc)}"
KERNELRELEASE="${KERNELRELEASE:-6.1.118}"

export PATH="$CLANG_BIN:$PATH"
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
mkdir -p "$TMPDIR" "$OUT_DIR" "$WORK"

COMMON_MAKE=(
    "ARCH=arm64" "LLVM=1" "LLVM_IAS=1"
    "KERNELRELEASE=$KERNELRELEASE"
    "PAHOLE=$(command -v pahole)"
    "LD=ld.lld"
)

echo "== [1/4] bridge =="
rm -rf "$WORK/bridge"
cp -a "$HOUJI_DIR/driver/bridge" "$WORK/bridge"
make -C "$KERNEL_SRC" O="$KERNEL_OUT" "${COMMON_MAKE[@]}" \
    M="$WORK/bridge" \
    KCFLAGS=-D__ANDROID_COMMON_KERNEL__ \
    modules
cp "$WORK/bridge/houji_wonder_bridge.ko" "$OUT_DIR/"

echo "== [2/4] qca (kiwi_v2) =="
BRIDGE_SYMVERS="$WORK/bridge/Module.symvers"
VENDOR_SYMVERS="$KERNEL_OUT/Module.symvers.vendor"
MERGED="$WORK/merged-vendor.symvers"
cat "$VENDOR_SYMVERS" "$BRIDGE_SYMVERS" > "$MERGED"

make -C "$KERNEL_SRC" O="$KERNEL_OUT" "${COMMON_MAKE[@]}" \
    M="$WLAN_ROOT/qcacld-3.0" \
    WLAN_ROOT="$WLAN_ROOT/qcacld-3.0" \
    WLAN_COMMON_INC="$WLAN_ROOT/qca-wifi-host-cmn" \
    WLAN_FW_API="$WLAN_ROOT/fw-api" \
    WLAN_PLATFORM_INC="$WLAN_ROOT/platform/inc" \
    DATA_IPA_INC="$HOUJI_DIR/driver/include/dataipa" \
    DATA_IPA_UAPI_INC="$HOUJI_DIR/driver/include/dataipa/uapi" \
    KBUILD_EXTRA_SYMBOLS="$MERGED" \
    KCFLAGS="-D__ANDROID_COMMON_KERNEL__ -WLAN_FEATURE_11BE_SUPP_NONWPA3 -WLAN_FEATURE_MULTI_P2P -WLAN_FEATURE_FAST_CONNECT -Wno-format -fstrict-flex-arrays=0 -I$HOUJI_DIR/driver/include/external -DCONFIG_IPA_WDI_UNIFIED_API=1" \
    CONFIG_QCA_CLD_WLAN=m \
    MODNAME=qca_cld3_kiwi_v2 \
    CHIP_NAME=kiwi_v2 \
    WLAN_CTRL_NAME=wlan \
    HOUJI_WMI_C3_PROFILE=1 \
    WLAN_PROFILE=kiwi_v2 \
    WLAN_COMMON_ROOT=cmn \
    CONFIG_ARCH_PINEAPPLE=y \
    CONFIG_IPA_OUT_OF_TREE=y \
    CONFIG_BUS_AUTO_SUSPEND=y \
    CONFIG_CNSS2=m \
    CONFIG_CNSS2_QMI=y \
    CONFIG_CNSS2_SMMU_DB_SUPPORT=y \
    CONFIG_CNSS2_SSR_DRIVER_DUMP=y \
    CONFIG_CNSS_GENL=m \
    CONFIG_CNSS_HW_SECURE_DISABLE=y \
    CONFIG_CNSS_HW_SECURE_SMEM=y \
    CONFIG_CNSS_OUT_OF_TREE=y \
    CONFIG_CNSS_PLAT_IPC_QMI_SVC=m \
    CONFIG_CNSS_QMI_SVC=m \
    CONFIG_CNSS_UTILS=m \
    CONFIG_WCNSS_MEM_PRE_ALLOC=m \
    CONFIG_DRIVER_PASSTHRU_SESSION=y \
    CONFIG_DRIVER_PASSTHRU_DP=y \
    CONFIG_DRIVER_PASSTHRU_OWNER=y \
    CONFIG_DRIVER_PASSTHRU_MODE=y \
    CONFIG_DRIVER_PASSTHRU_RUNTIME=y \
    CONFIG_DEBUG_INFO_BTF_MODULES= \
    -j"$JOBS" modules
cp "$WLAN_ROOT/qcacld-3.0/qca_cld3_kiwi_v2.ko" "$OUT_DIR/"

echo "== [3/4] wonder =="
rm -rf "$WORK/wonder"
cp -a "$HOUJI_DIR/driver/wonder" "$WORK/wonder"
make -C "$KERNEL_SRC" O="$KERNEL_OUT" "${COMMON_MAKE[@]}" \
    KBUILD_KCONFIG="$HOUJI_DIR/driver/configs/Kconfig.wonder" \
    M="$WORK/wonder" \
    KBUILD_EXTRA_SYMBOLS="$MERGED" \
    -j"$JOBS" modules
cp "$WORK/wonder/wonder.ko" "$OUT_DIR/"

echo "== [4/4] strip + gzip =="
STRIP="$CLANG_BIN/llvm-strip"
for f in "$OUT_DIR"/*.ko; do
    "$STRIP" --strip-debug "$f"
    gzip -9 -n -c "$f" > "$f.gz"
    sha256sum "$f" "$f.gz"
done
echo "BUILD_DONE"
