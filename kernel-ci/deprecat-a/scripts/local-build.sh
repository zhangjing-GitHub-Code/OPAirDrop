#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# local-build.sh — Linux x86_64 上复现 CI 内核构建（调试用）
#
# 前置：Linux x86_64；Python 3.12+；make/bc/bison/flex/libssl-dev/libelf-dev/
#       libdw-dev/pahole/git/curl；~15GB 空闲磁盘。
#
# 用法：
#   export CLANG_DIR=/path/to/clang-r487747c
#   bash kernel-ci/deprecat-a/scripts/local-build.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
WORK="${WORK:-$ROOT/build}"
CLANG_DIR="${CLANG_DIR:?set CLANG_DIR to Android clang r487747c directory}"
KERNEL_BRANCH="${KERNEL_BRANCH:-oneplus/sm8650_v_15.0.0_oneplus_ace5}"
OP_COMMON_SHA="${OP_COMMON_SHA:-61443e5e}"
OP_MSM_SHA="${OP_MSM_SHA:-521bb37}"
OP_MOD_SHA="${OP_MOD_SHA:-71d623e4}"
MCODE_WLAN_SHA="${MCODE_WLAN_SHA:-a4da9e3b43864da13bc978b8cb6385ba5332a4af}"
HOUJI_SHA="${HOUJI_SHA:-a38ae10da0d2ca306aaaabcca62f5a93c99d03a8}"

mkdir -p "$WORK/src/op" "$WORK/kout" "$ROOT/dist/kernel"
cd "$ROOT"

echo "== [1/6] fetch OnePlusOSS trees =="
for spec in \
  "android_kernel_common_oneplus_sm8650:common:$OP_COMMON_SHA" \
  "android_kernel_oneplus_sm8650:msm-kernel:$OP_MSM_SHA" \
  "android_kernel_modules_and_devicetree_oneplus_sm8650:modules:$OP_MOD_SHA"; do
  repo="${spec%%:*}"; rest="${spec#*:}"; dst="${rest%%:*}"; sha="${rest##*:}"
  if [ ! -d "$WORK/src/op/$dst/.git" ]; then
    git clone --depth 1 --filter=blob:none --no-checkout "https://github.com/OnePlusOSS/${repo}.git" "$WORK/src/op/$dst"
  fi
  git -C "$WORK/src/op/$dst" fetch --depth 1 origin "$sha"
  git -C "$WORK/src/op/$dst" checkout FETCH_HEAD
done
git -C "$WORK/src/op/modules" sparse-checkout init --cone
git -C "$WORK/src/op/modules" sparse-checkout set vendor/qcom/opensource/wlan vendor/qcom/proprietary/wlan-devicetree

echo "== [2/6] fetch houji overlay =="
if [ ! -d "$WORK/src/houji/.git" ]; then
  git clone --depth 1 --filter=blob:none --no-checkout https://github.com/ha0xin/houji-airdrop.git "$WORK/src/houji"
fi
git -C "$WORK/src/houji" fetch --depth 1 origin "$HOUJI_SHA"
git -C "$WORK/src/houji" checkout FETCH_HEAD
git -C "$WORK/src/houji" sparse-checkout init --cone
git -C "$WORK/src/houji" sparse-checkout set driver/wlan driver/bridge driver/wonder driver/configs driver/include scripts

echo "== [3/6] prepare WLAN (three-way merge) =="
OP_WLAN_DIR="$WORK/src/op/modules/vendor/qcom/opensource/wlan" \
HOUJI_SHA="$HOUJI_SHA" \
WORK="$WORK/wlan-merge" \
  bash kernel-ci/deprecat-a/scripts/prepare-wlan.sh

echo "== [4/6] generate symvers =="
CLANG_BIN="$CLANG_DIR/bin" KERNEL_SRC="$WORK/src/op/msm-kernel" KERNEL_OUT="$WORK/kout" \
STOCK_ABI="$ROOT/kernel-ci/stock/stock_abi.json" \
  bash kernel-ci/deprecat-a/scripts/gen-symvers.sh

echo "== [5/6] build bridge -> qca -> wonder =="
CLANG_BIN="$CLANG_DIR/bin" KERNEL_SRC="$WORK/src/op/msm-kernel" KERNEL_OUT="$WORK/kout" \
OP_COMMON="$WORK/src/op/common" OP_MODULES="$WORK/src/op/modules" \
WLAN_ROOT="$WORK/wlan-merge/wlan" HOUJI_DIR="$WORK/src/houji" \
OUT_DIR="$ROOT/dist/kernel" WORK="$WORK/modules" \
  bash kernel-ci/deprecat-a/scripts/build-modules.sh

echo "== [6/6] manifest + ABI check =="
OUT_DIR="$ROOT/dist/kernel" bash kernel-ci/deprecat-a/scripts/manifest.sh
OUT_DIR="$ROOT/dist/kernel" STOCK_ABI="$ROOT/kernel-ci/stock/stock_abi.json" \
  bash kernel-ci/scripts/check-abi.sh

echo "LOCAL_BUILD_DONE: $ROOT/dist/kernel"
