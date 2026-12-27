#!/usr/bin/env bash
# build-a-qca.sh — 路线 A：Kbuild 外置构建 qcacld-3.0 -> qca_cld3_kiwi_v2.ko
# 前置：prepare-a.sh 已铺补丁/overlay；step10 已 modules_prepare；provider 已构建
#       （$WORK/provider/Module.symvers 存在，含 cnss_set_vendor_wonder_priv_data）
# 可选环境变量：
#   QCA_COPY_TREE=1        把 vendor/qcom/opensource/wlan 复制到 $WORK/qca/wlan 再构建（默认 1，避免污染源树）
#   QCA_MODPOST_WARN=1     首跑容忍 undefined（默认 1；改为 0 则 modpost 严格）
#   QCA_NO_WERROR=1        给 qca 构建加 -Wno-error（默认 1：base 阶段先拿 ko，再逐步消 warning）
#   QCA_KCFLAGS="..."      额外 KCFLAGS
set -uo pipefail

DEST="${DEST:?set DEST (tree root)}"
KERNEL_SRC="${KERNEL_SRC:-$DEST/kernel_platform/msm-kernel}"
KERNEL_OUT="${KERNEL_OUT:?set KERNEL_OUT}"
CLANG_BIN="${CLANG_BIN:?set CLANG_BIN}"
OUT_DIR="${OUT_DIR:-$PWD/dist/kernel-a}"
WORK="${WORK:-$PWD/build/modules-a}"
REPORT_DIR="${REPORT_DIR:-$PWD/build}"
JOBS="${JOBS:-$(nproc)}"
QCA_COPY_TREE="${QCA_COPY_TREE:-1}"
QCA_MODPOST_WARN="${QCA_MODPOST_WARN:-1}"
QCA_NO_WERROR="${QCA_NO_WERROR:-1}"
QCA_KCFLAGS="${QCA_KCFLAGS:-}"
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

log() { echo "[build-a-qca] $*"; }

if [ ! -f "$WORK/provider/Module.symvers" ]; then
    log "ERROR: $WORK/provider/Module.symvers 不存在；请先构建 provider（build-a.sh 的 provider 步骤）"
    exit 1
fi
EXTRA=""
if [ "$QCA_MODPOST_WARN" = "1" ]; then EXTRA="KBUILD_MODPOST_WARN=1"; fi

if [ "$QCA_COPY_TREE" = "1" ]; then
    log "copy vendor/qcom/opensource/wlan -> $WORK/qca/wlan（保留 api/cmn symlink）"
    rm -rf "$WORK/qca/wlan"
    mkdir -p "$WORK/qca"
    cp -a "$DEST/vendor/qcom/opensource/wlan" "$WORK/qca/wlan"
    QROOT="$WORK/qca/wlan"
else
    QROOT="$DEST/vendor/qcom/opensource/wlan"
fi

W="$QROOT/qcacld-3.0"
# 92C stock/Bazel 构建等价的外部模块构建配置：
# * -D__ANDROID_COMMON_KERNEL__：92C qdf/linux/src/i_qdf_mem.h 只有在
#   __ANDROID_COMMON_KERNEL__ + MSM_PLATFORM 同时成立时才 include
#   <linux/qcom-iommu-util.h>（QCOM_IOMMU_MAPPING_CONF_* / qcom_iommu_* 声明）
# * -DCFG80211_SINGLE_NETDEV_MULTI_LINK_SUPPORT：92C 的 wlan_cfg80211.h 用该宏
#   选择 4 参 cfg80211_ch_switch_notify(dev, chandef, link_id, punct_bitmap)，
#   该宏在 Bazel 构建里由 config_to_feature.h 提供
# * -I$W：wma.h 用 "api/fw/wmi.h" 引用 qcacld-3.0/api -> ../fw-api 符号链接
KCFLAGS_OPT="-D__ANDROID_COMMON_KERNEL__ -DCFG80211_SINGLE_NETDEV_MULTI_LINK_SUPPORT -DCFG80211_RU_PUNCT_NOTIFY -I$W"
[ "$QCA_NO_WERROR" = "1" ] && KCFLAGS_OPT="$KCFLAGS_OPT -Wno-error"
[ -n "$QCA_KCFLAGS" ] && KCFLAGS_OPT="$KCFLAGS_OPT $QCA_KCFLAGS"

# 92C qcacld-3.0/Kbuild 的外部模块契约：
#   WLAN_ROOT            = qcacld-3.0 目录（configs/ 与 Kbuild 都在这里）
#   WLAN_COMMON_INC      = qca-wifi-host-cmn（cmn -> ../qca-wifi-host-cmn 符号链接）
#   WLAN_FW_API          = wlan/fw-api（api -> ../fw-api 符号链接）
#   WLAN_PLATFORM_INC    = wlan/platform/inc（CONFIG_CNSS_OUT_OF_TREE 需要）
#   DATA_IPA_INC/UAPI    = dataipa 的 msm include（CONFIG_IPA_OUT_OF_TREE 需要）
IPA_INC="$DEST/vendor/qcom/opensource/dataipa/drivers/platform/msm/include"
if [ ! -d "$IPA_INC" ]; then
    log "ERROR: dataipa include 不存在：$IPA_INC（fetch-source.sh 需要 sparse vendor/qcom/opensource/dataipa）"
    exit 1
fi

QCA_EXTRA_SYMVERS="$WORK/provider/Module.symvers"
# 自建 mac80211 的导出符号 CRC 必须与 stock 对齐；把其 Module.symvers 一并交给 qca，避免与 wonder 的 CRC 视图不一致
if [ -f "$WORK/mac80211/Module.symvers" ]; then
    QCA_EXTRA_SYMVERS="$QCA_EXTRA_SYMVERS $WORK/mac80211/Module.symvers"
fi

log "== qca (qcacld-3.0) =="
# 注意：92C Kbuild 的 FTM 对象条件用裸变量 QCA_WIFI_FTM_NL80211（非 CONFIG_），
# 故下面同时传裸变量；注释不得写在 make 的反斜杠续行参数之间（会截断调用）。
# shellcheck disable=SC2086
if make -C "$KERNEL_SRC" O="$KERNEL_OUT" "${COMMON_MAKE[@]}" \
    M="$W" \
    WLAN_ROOT="$W" \
    WLAN_COMMON_ROOT=cmn \
    WLAN_COMMON_INC="$W/cmn" \
    WLAN_FW_API="$QROOT/fw-api" \
    WLAN_PLATFORM_INC="$QROOT/platform/inc" \
    WLAN_PROFILE=pineapple_gki_kiwi-v2 \
    MODNAME=qca_cld3_kiwi_v2 \
    DEVNAME=kiwi_v2 \
    CHIP_NAME=kiwi_v2 \
    DYNAMIC_SINGLE_CHIP=kiwi_v2 \
    MULTI_IF_NAME=kiwi_v2 \
    WLAN_CTRL_NAME=wlan \
    DATA_IPA_INC="$IPA_INC" \
    DATA_IPA_UAPI_INC="$IPA_INC/uapi" \
    CONFIG_QCA_CLD_WLAN=m \
    CONFIG_ARCH_PINEAPPLE=y \
    CONFIG_IPA_OUT_OF_TREE=y \
    CONFIG_BUS_AUTO_SUSPEND=y \
    CONFIG_CNSS_OUT_OF_TREE=y \
    CONFIG_CNSS2=m \
    CONFIG_CNSS2_QMI=y \
    CONFIG_CNSS_GENL=m \
    CONFIG_CNSS_UTILS=m \
    CONFIG_WCNSS_MEM_PRE_ALLOC=m \
    CONFIG_DRIVER_PASSTHRU_MODE=y \
    CONFIG_WONDER_SUPPORT=y \
    CONFIG_WIFI_MONITOR_SUPPORT=y \
    CONFIG_WLAN_TX_MON_2_0=y \
    CONFIG_WIFI_MONITOR_SUPPORT_2_0=y \
    CONFIG_WLAN_TX_MON_2_0_Y_WLAN_DP_LOCAL_PKT_CAPTURE=y \
    CONFIG_WIFI_MONITOR_SUPPORT_Y_WLAN_TX_MON_2_0=y \
    CONFIG_WLAN_DP_LOCAL_PKT_CAPTURE=y \
    CONFIG_QCA_WIFI_FTM=y \
    CONFIG_QCA_WIFI_FTM_NL80211=y \
    QCA_WIFI_FTM_NL80211=y \
    KBUILD_EXTRA_SYMBOLS="$QCA_EXTRA_SYMVERS" \
    $EXTRA \
    KCFLAGS="$KCFLAGS_OPT" \
    -j"$JOBS" modules >"$REPORT_DIR/build-a-qca.log" 2>&1; then
    cp "$W/qca_cld3_kiwi_v2.ko" "$OUT_DIR/"
    log "qca OK: $W/qca_cld3_kiwi_v2.ko"
else
    log "qca FAIL (see $REPORT_DIR/build-a-qca.log)"
    exit 1
fi

log "BUILD_A_QCA_DONE"
