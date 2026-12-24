#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# prepare-a.sh — 路线 A（OPAirDrop 自有驱动栈，SM8650 / 6.1.118 92C）
#
# 输入：OPAirDrop 仓库的 kernel/source（driver/ + wonder/ + provider/ + patches/）
# 目标：OnePlusOSS 6.1.118 92C 树（vendor/qcom/opensource/wlan + vendor/oplus/kernel/wifi）
#
# 顺序（与 tools/kernel/apply-source.sh 一致，不可颠倒）：
#   1. 先打编号补丁（上下文是上游原文）
#   2. 再铺 overlay（driver/ 最终全文 + wonder/ + provider/ + wondertap.h）
#
# 92C 重基线补丁（kernel/source/patches-92c/）：
#   上游 patches/ 的上下文是 6.6（sun）树；92C（6.1.118）结构不同，逐 hunk rebase 后
#   放在 patches-92c/。本脚本按编号前缀自动替换：patches/NNNN-*.patch 若存在
#   patches-92c/NNNN-*.patch，则跳过上游版、改打 92C 版（一个编号一个替换文件）。
#   这样 G0-G5 可以按组逐段推进，不需要在脚本里硬编码补丁级跳过表。
#
# 92C 跳过项（按用户拍板，不 rebase）：
#   0001  被 0003 包含
#   0002  92C 的 build_with_bazel.py 查询格式已不同；暂不改 Bazel 目标
#   0004  目标是 sun_perf.config；92C 无此文件，MAC80211_RC 由 config fragment 提供
#   0009  92C 的 oplus_modules_variant.bzl 已是 pineapple/gki
#   0011  目标是 sun_gki_peach-v2_defconfig；92C 用 pineapple_gki_kiwi-v2_defconfig，
#         PASSTHRU/WONDER 由 config fragment 提供
#   0012  保留 stock mac80211，0012 留作备选（待真机验证）
#   0007-session-dp-candidate  废弃候选
#
# 容错：补丁失败只记录、不中止（后续 qca 编译会依赖，先记录）。
set -uo pipefail

DEST="${DEST:?set DEST (tree root)}"
SRC="${SRC:-$PWD/kernel/source}"
REPORT_DIR="${REPORT_DIR:-$PWD/build}"
mkdir -p "$REPORT_DIR"
REPORT="$REPORT_DIR/a-prepare-report.txt"
: > "$REPORT"

log() { echo "[prepare-a] $*"; }
record() { echo "$*" | tee -a "$REPORT"; }

# 1. patches first
PATCH_DIR="$SRC/patches"
PATCH92_DIR="$SRC/patches-92c"
applied=0; failed=0; skipped=0
for patch in "$PATCH_DIR"/[0-9][0-9][0-9][0-9]-*.patch; do
    [ -e "$patch" ] || continue
    base=$(basename "$patch")
    num=${base%%-*}
    case "$base" in
        0007-session-dp-candidate.patch)
            record "skip  $base (candidate)"
            skipped=$((skipped + 1)); continue ;;
        0001-wonder-sun-bazel.patch)
            if [ -e "$PATCH_DIR/0003-stage2a-qdf-enums-policy-buildchain.patch" ]; then
                record "skip  $base (contained in 0003)"
                skipped=$((skipped + 1)); continue
            fi ;;
        0002-*)
            record "skip  $base (92C build_with_bazel.py query differs; Bazel target changes deferred)"
            skipped=$((skipped + 1)); continue ;;
        0004-*)
            record "skip  $base (92C has no sun_perf.config; MAC80211_RC set by config fragment)"
            skipped=$((skipped + 1)); continue ;;
        0009-*)
            record "skip  $base (92C oplus_modules_variant.bzl is already pineapple/gki)"
            skipped=$((skipped + 1)); continue ;;
        0011-*)
            record "skip  $base (92C target is pineapple_gki_kiwi-v2_defconfig; PASSTHRU/WONDER set by config fragment)"
            skipped=$((skipped + 1)); continue ;;
        0012-*)
            record "skip  $base (keep stock mac80211; 0012 kept as fallback)"
            skipped=$((skipped + 1)); continue ;;
    esac
    # 92C rebased replacement: one file per number, same numbering.
    rebased=""
    for cand in "$PATCH92_DIR/$num"-*.patch; do
        [ -e "$cand" ] && rebased="$cand"
    done
    if [ -n "$rebased" ]; then
        record "repl  $base -> patches-92c/$(basename "$rebased")"
        patch="$rebased"
        base=$(basename "$patch")
    fi
    case "$base" in
        0004-*|0012-*) root="$DEST/kernel_platform/msm-kernel" ;;
        *)             root="$DEST" ;;
    esac
    if ( cd "$root" && git apply --whitespace=nowarn "$patch" ) >>"$REPORT_DIR/a-patch-apply.log" 2>&1; then
        record "ok    $base  (root=${root#$DEST/})"
        applied=$((applied + 1))
    else
        record "FAIL  $base  (root=${root#$DEST/})"
        failed=$((failed + 1))
    fi
done
record "patches: applied=$applied failed=$failed skipped=$skipped"

# 2. overlay driver via source-map.json
python3 - "$SRC" "$DEST" "$REPORT" <<'PY'
import json, os, shutil, sys
src, tree, report = sys.argv[1:4]
mapping = json.load(open(os.path.join(src, 'source-map.json')))
# A 线（92C）使用显式清单：只铺 92C 不存在的新文件；92C 已有的文件全部走
# patches-92c 补丁，不再整文件覆盖（避免 6.6 头/源覆盖 92C）。
mp92 = os.path.join(src, 'source-map-92c.json')
if os.path.exists(mp92):
    mapping = json.load(open(mp92))
copied = skipped = missing = 0
lines = []
for key, entry in mapping.items():
    kp = entry.get('kernel_path')
    if not kp:
        skipped += 1
        continue
    rel = key[len('kernel/'):] if key.startswith('kernel/') else key
    origin = os.path.join(src, rel)
    target = os.path.join(tree, kp)
    if not os.path.exists(origin):
        lines.append(f'MISS_SRC {rel}')
        missing += 1
        continue
    parent = os.path.dirname(target)
    if not os.path.isdir(parent):
        lines.append(f'MISS_DIR {kp} (src {rel})')
        missing += 1
        continue
    shutil.copyfile(origin, target)
    copied += 1
lines.append(f'driver overlay: copied={copied} skipped={skipped} missing={missing}')
open(report, 'a').write('\n'.join(lines) + '\n')
print('\n'.join(lines))
PY

# 3. wonder + provider
WONDER_DST="$DEST/vendor/oplus/kernel/wifi/wonder"
PROVIDER_DST="$DEST/kernel_platform/opairshare-route-b-provider"
rm -rf "$WONDER_DST" "$PROVIDER_DST"
mkdir -p "$WONDER_DST" "$PROVIDER_DST"
cp -a "$SRC/wonder/." "$WONDER_DST/"
cp -a "$SRC/provider/." "$PROVIDER_DST/"
record "wonder -> $WONDER_DST"
record "provider -> $PROVIDER_DST"

# 4. single-source wondertap.h
for extra in \
    "vendor/oplus/kernel/wifi/wonder/include/wonder/wondertap.h" \
    "kernel_platform/opairshare-route-b-provider/wondertap.h" \
    "vendor/qcom/opensource/wlan/qca-wifi-host-cmn/qdf/inc/wondertap_base.h"; do
    mkdir -p "$(dirname "$DEST/$extra")"
    cp "$SRC/wonder/include/wonder/wondertap.h" "$DEST/$extra"
done
record "wondertap.h materialized"

# 5. verify markers (warn only)
for pair in \
    "vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_data.c:wma_opairshare_pas_mgmt.h" \
    "vendor/qcom/opensource/wlan/qca-wifi-host-cmn/qdf/linux/src/qdf_nbuf.c:qdf_nbuf_get_radiotap_len" \
    "vendor/oplus/kernel/wifi/wonder/main.c:WONDER_PROVIDER_DEV_NAME"; do
    f=${pair%%:*}; pat=${pair#*:}
    if grep -q "$pat" "$DEST/$f" 2>/dev/null; then
        record "mark  $f has $pat"
    else
        record "MISS  $f lacks $pat"
    fi
done

record "PREPARE_A_DONE applied=$applied failed=$failed skipped=$skipped (patches-first, overlay-second)"
exit 0
