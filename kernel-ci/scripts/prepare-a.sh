#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# prepare-a.sh — 路线 A（OPAirDrop 自有驱动栈，SM8650 / 6.1.118 92C）
#
# 输入：OPAirDrop 仓库的 kernel/source（driver/ + wonder/ + provider/ + patches/）
# 目标：OnePlusOSS 6.1.118 92C 树（vendor/qcom/opensource/wlan + vendor/oplus/kernel/wifi）
#
# 步骤：
#   1. 按 source-map.json 铺 driver/ 覆盖层到 92C 路径（缺目录/缺文件只告警）
#   2. 铺 wonder/ -> vendor/oplus/kernel/wifi/wonder，provider/ -> kernel_platform/opairshare-route-b-provider
#   3. 铺 wondertap.h（单源三处）
#   4. 应用编号补丁（容错）：记录 ok/skip/fail 到 build/a-prepare-report.txt
#      - 0001 被 0003 包含 → skip；0007-candidate → skip
#      - 0004/0012 根为 kernel_platform/msm-kernel；其余根为树根
#      - 0011 目标是 sun_gki_peach-v2_defconfig，92C 没有 → 预期 fail（记录）
#   5. 不删除任何文件；不因补丁失败中止（qca 后续步骤会依赖，但先记录）
set -uo pipefail

DEST="${DEST:?set DEST (tree root)}"
SRC="${SRC:-$PWD/kernel/source}"
REPORT_DIR="${REPORT_DIR:-$PWD/build}"
mkdir -p "$REPORT_DIR"
REPORT="$REPORT_DIR/a-prepare-report.txt"
: > "$REPORT"

log() { echo "[prepare-a] $*"; }
record() { echo "$*" | tee -a "$REPORT"; }

# 1. overlay driver via source-map.json
python3 - "$SRC" "$DEST" "$REPORT" <<'PY'
import json, os, shutil, sys
src, tree, report = sys.argv[1:4]
mapping = json.load(open(os.path.join(src, 'source-map.json')))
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
        # 92C 可能没有这个子目录（如 wifi3.0/monitor/1.0）
        lines.append(f'MISS_DIR {kp} (src {rel})')
        missing += 1
        continue
    shutil.copyfile(origin, target)
    copied += 1
lines.append(f'driver overlay: copied={copied} skipped={skipped} missing={missing}')
open(report, 'a').write('\n'.join(lines) + '\n')
print('\n'.join(lines))
PY

# 2. wonder + provider
WONDER_DST="$DEST/vendor/oplus/kernel/wifi/wonder"
PROVIDER_DST="$DEST/kernel_platform/opairshare-route-b-provider"
rm -rf "$WONDER_DST" "$PROVIDER_DST"
mkdir -p "$WONDER_DST" "$PROVIDER_DST"
cp -a "$SRC/wonder/." "$WONDER_DST/"
cp -a "$SRC/provider/." "$PROVIDER_DST/"
record "wonder -> $WONDER_DST"
record "provider -> $PROVIDER_DST"

# 3. single-source wondertap.h
for extra in \
    "vendor/oplus/kernel/wifi/wonder/include/wonder/wondertap.h" \
    "kernel_platform/opairshare-route-b-provider/wondertap.h" \
    "vendor/qcom/opensource/wlan/qca-wifi-host-cmn/qdf/inc/wondertap_base.h"; do
    mkdir -p "$(dirname "$DEST/$extra")"
    cp "$SRC/wonder/include/wonder/wondertap.h" "$DEST/$extra"
done
record "wondertap.h materialized"

# 4. patches (tolerant)
PATCH_DIR="$SRC/patches"
applied=0; failed=0; skipped=0
for patch in "$PATCH_DIR"/[0-9][0-9][0-9][0-9]-*.patch; do
    [ -e "$patch" ] || continue
    base=$(basename "$patch")
    case "$base" in
        0007-session-dp-candidate.patch)
            record "skip  $base (candidate)"
            skipped=$((skipped + 1)); continue ;;
        0001-wonder-sun-bazel.patch)
            if [ -e "$PATCH_DIR/0003-stage2a-qdf-enums-policy-buildchain.patch" ]; then
                record "skip  $base (contained in 0003)"
                skipped=$((skipped + 1)); continue
            fi ;;
    esac
    case "$base" in
        0004-*|0012-*) root="$DEST/kernel_platform/msm-kernel" ;;
        *)             root="$DEST" ;;
    esac
    # 0011 目标配置在 92C 不存在：直接记录为 N/A，不尝试
    if [ "$base" = "0011-passthru-defconfig.patch" ]; then
        if [ -e "$root/vendor/qcom/opensource/wlan/qcacld-3.0/configs/sun_gki_peach-v2_defconfig" ]; then
            : # fallthrough
        else
            record "skip  $base (92C has no sun_gki_peach-v2_defconfig)"
            skipped=$((skipped + 1)); continue
        fi
    fi
    if ( cd "$root" && git apply --whitespace=nowarn "$patch" ) >>"$REPORT_DIR/a-patch-apply.log" 2>&1; then
        record "ok    $base  (root=${root#$DEST/})"
        applied=$((applied + 1))
    else
        record "FAIL  $base  (root=${root#$DEST/})"
        failed=$((failed + 1))
    fi
done
record "patches: applied=$applied failed=$failed skipped=$skipped"

# 5. 验证关键 marker（仅告警）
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

record "PREPARE_A_DONE applied=$applied failed=$failed skipped=$skipped"
exit 0
