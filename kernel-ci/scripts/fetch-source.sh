#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# fetch-source.sh — 拉取 OnePlusOSS 三仓库（指定分支/commit，partial clone + sparse）
#
# 供 CI 与本地/agent 共用，避免每次手写 git 命令。只读网络，不改任何既有树。
#
# 用法：
#   bash kernel-ci/scripts/fetch-source.sh \
#       --dest src/a --branch oneplus/sm8650_v_15.0.0_oneplus_ace5 \
#       [--common-sha SHA] [--msm-sha SHA] [--mod-sha SHA] \
#       [--only common,msm,modules] [--retries 3]
#
# 布局（tree，默认）：
#   $DEST/                         = modules 仓库（vendor/ + kernel_platform/）
#   $DEST/kernel_platform/common   = android_kernel_common_oneplus_sm8650
#   $DEST/kernel_platform/msm-kernel = android_kernel_oneplus_sm8650
#
# 说明：
#   * 用 --filter=blob:none + sparse-checkout 控制体积；msm-kernel 需要完整检出
#     （内核头/Kconfig/scripts），common 只取 arch/arm64/configs、include、scripts。
#   * 每次 git 操作重试 --retries 次；失败时打印 FETCH_FAILED 与已下载体积并返回非 0。
#   * 不打印 token / 凭据；只走公开 HTTPS。
set -uo pipefail

DEST="${DEST:-src/a}"
BRANCH="${BRANCH:-oneplus/sm8650_v_15.0.0_oneplus_ace5}"
COMMON_SHA="${COMMON_SHA:-}"
MSM_SHA="${MSM_SHA:-}"
MOD_SHA="${MOD_SHA:-}"
ONLY="${ONLY:-common,msm,modules}"
RETRIES="${RETRIES:-3}"

while [ $# -gt 0 ]; do
    case "$1" in
        --dest) DEST=$2; shift 2 ;;
        --branch) BRANCH=$2; shift 2 ;;
        --common-sha) COMMON_SHA=$2; shift 2 ;;
        --msm-sha) MSM_SHA=$2; shift 2 ;;
        --mod-sha) MOD_SHA=$2; shift 2 ;;
        --only) ONLY=$2; shift 2 ;;
        --retries) RETRIES=$2; shift 2 ;;
        -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
        *) echo "unknown argument: $1" >&2; exit 2 ;;
    esac
done

log() { echo "[fetch-source] $*"; }
size_of() { [ -e "$1" ] && du -sh "$1" 2>/dev/null | awk '{print $1}' || echo "0"; }

run_retry() {
    local what=$1; shift
    local n=0 rc=1
    while [ "$n" -lt "$RETRIES" ]; do
        n=$((n + 1))
        if "$@"; then
            return 0
        fi
        rc=$?
        log "retry $n/$RETRIES failed ($what, rc=$rc)"
        sleep $((n * 3))
    done
    return "$rc"
}

fetch_one() {
    local repo=$1 dest=$2 sha=$3
    local url="https://github.com/OnePlusOSS/${repo}.git"
    local size
    size=$(size_of "$dest")
    log "fetch $repo -> $dest (sha=${sha:-$BRANCH}, existing=${size})"

    if [ ! -d "$dest/.git" ]; then
        mkdir -p "$(dirname "$dest")"
        run_retry "clone $repo" git clone --depth 1 --filter=blob:none --no-checkout "$url" "$dest" || {
            log "FETCH_FAILED repo=$repo step=clone rc=$? dest=$dest size=$(size_of "$dest")"
            return 1
        }
    fi

    local rev="$BRANCH"
    [ -n "$sha" ] && rev="$sha"
    run_retry "fetch $repo $rev" git -C "$dest" fetch --depth 1 origin "$rev" || {
        # fallback: branch head
        if [ -n "$sha" ]; then
            log "commit $sha not found, fallback to branch $BRANCH"
            run_retry "fetch $repo $BRANCH" git -C "$dest" fetch --depth 1 origin "$BRANCH" || {
                log "FETCH_FAILED repo=$repo step=fetch rc=$? dest=$dest size=$(size_of "$dest")"
                return 1
            }
        else
            log "FETCH_FAILED repo=$repo step=fetch rc=$? dest=$dest size=$(size_of "$dest")"
            return 1
        fi
    }
    return 0
}

checkout_one() {
    local repo=$1 dest=$2
    run_retry "checkout $repo" git -C "$dest" checkout -q FETCH_HEAD || {
        log "FETCH_FAILED repo=$repo step=checkout rc=$? dest=$dest size=$(size_of "$dest")"
        return 1
    }
    git -C "$dest" log -1 --format='  %H %s'
    log "ok $repo size=$(size_of "$dest")"
}

has() { echo ",$ONLY," | grep -q ",$1,"; }

mkdir -p "$DEST"
case "$DEST" in /*) ;; *) DEST="$(pwd)/$DEST" ;; esac

MOD_DEST="$DEST"
MSM_DEST="$DEST/kernel_platform/msm-kernel"
COMMON_DEST="$DEST/kernel_platform/common"

if has modules; then
    fetch_one android_kernel_modules_and_devicetree_oneplus_sm8650 "$MOD_DEST" "$MOD_SHA" || exit 1
    git -C "$MOD_DEST" sparse-checkout init --cone 2>/dev/null || true
    git -C "$MOD_DEST" sparse-checkout set \
        vendor/qcom/opensource/wlan \
        vendor/qcom/opensource/dataipa \
        vendor/qcom/opensource/display-drivers \
        vendor/oplus/kernel \
        vendor/oplus/secure \
        vendor/oplus/hardware \
        kernel_platform/oplus \
        kernel_platform/build \
        kernel_platform/tools \
        kernel_platform/qcom 2>/dev/null || true
    checkout_one android_kernel_modules_and_devicetree_oneplus_sm8650 "$MOD_DEST" || exit 1
    # 让 msm-kernel 的 kernel/oplus_cpu 符号链接可解析（manifest 布局）
    ln -sfn ../vendor "$MOD_DEST/kernel_platform/vendor" 2>/dev/null || true
fi

if has msm; then
    fetch_one android_kernel_oneplus_sm8650 "$MSM_DEST" "$MSM_SHA" || exit 1
    checkout_one android_kernel_oneplus_sm8650 "$MSM_DEST" || exit 1
fi

if has common; then
    fetch_one android_kernel_common_oneplus_sm8650 "$COMMON_DEST" "$COMMON_SHA" || exit 1
    git -C "$COMMON_DEST" sparse-checkout init --cone 2>/dev/null || true
    git -C "$COMMON_DEST" sparse-checkout set arch/arm64/configs include scripts net/mac80211 2>/dev/null || true
    checkout_one android_kernel_common_oneplus_sm8650 "$COMMON_DEST" || exit 1
fi

log "done: $DEST (modules=$(size_of "$MOD_DEST") msm=$(size_of "$MSM_DEST") common=$(size_of "$COMMON_DEST"))"
