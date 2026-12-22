#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# prepare-wlan.sh — 以 MiCode 91G 为 base、OnePlus 92C 为 ours、houji 覆盖层为 theirs
# 做三方合并，并去掉 hwid 依赖。
#
# 输入（环境变量）：
#   OP_WLAN_DIR   OnePlusOSS modules 仓库的 vendor/qcom/opensource/wlan 目录（已 checkout）
#   HOUJI_REPO    houji-airdrop 仓库 URL
#   HOUJI_SHA     houji commit（pin）
# 输出：
#   $WORK/wlan           合并后的 qcacld-3.0 / qca-wifi-host-cmn / fw-api 树
#   $WORK/houji/driver/wlan   原始覆盖层（供 build 脚本读取）
#
# 工具：git merge-file（逐文件三方合并）优先；冲突文件写入 $WORK/conflicts.txt，
# 并让 CI 失败（需要人工按 docs/DESIGN.md §2 的清单解决后把结果提交回 kernel-ci/overlay/）。
set -euo pipefail

OP_WLAN_DIR="${OP_WLAN_DIR:?set OP_WLAN_DIR}"
HOUJI_REPO="${HOUJI_REPO:-https://github.com/ha0xin/houji-airdrop.git}"
HOUJI_SHA="${HOUJI_SHA:?set HOUJI_SHA}"
MCODE_REPO="${MCODE_REPO:-https://github.com/MiCode/vendor_qcom_opensource_wlan.git}"
MCODE_SHA="${MCODE_SHA:-a4da9e3b43864da13bc978b8cb6385ba5332a4af}"
WORK="${WORK:-$PWD/build/wlan-merge}"

rm -rf "$WORK"
mkdir -p "$WORK"

echo "== [1/5] fetch MiCode base ($MCODE_SHA) =="
git clone --depth 1 --filter=blob:none --no-checkout "$MCODE_REPO" "$WORK/micode"
git -C "$WORK/micode" fetch --depth 1 origin "$MCODE_SHA"
git -C "$WORK/micode" checkout FETCH_HEAD
git -C "$WORK/micode" sparse-checkout init --cone
git -C "$WORK/micode" sparse-checkout set qcacld-3.0 qca-wifi-host-cmn fw-api
du -sh "$WORK/micode"

echo "== [2/5] fetch houji overlay =="
git clone --depth 1 --filter=blob:none --no-checkout "$HOUJI_REPO" "$WORK/houji"
git -C "$WORK/houji" fetch --depth 1 origin "$HOUJI_SHA"
git -C "$WORK/houji" checkout FETCH_HEAD
git -C "$WORK/houji" sparse-checkout init --cone
git -C "$WORK/houji" sparse-checkout set driver/wlan
test -d "$WORK/houji/driver/wlan"

echo "== [3/5] copy OnePlus 92C as ours =="
mkdir -p "$WORK/wlan"
cp -a "$OP_WLAN_DIR/qcacld-3.0" "$WORK/wlan/"
cp -a "$OP_WLAN_DIR/qca-wifi-host-cmn" "$WORK/wlan/"
cp -a "$OP_WLAN_DIR/fw-api" "$WORK/wlan/"
ln -sfn ../fw-api "$WORK/wlan/qcacld-3.0/api"
ln -sfn ../qca-wifi-host-cmn "$WORK/wlan/qcacld-3.0/cmn"

echo "== [4/5] three-way merge (base=MiCode 91G, ours=OnePlus 92C, theirs=houji) =="
CONFLICTS="$WORK/conflicts.txt"
: > "$CONFLICTS"
NEW_FILES="$WORK/new-files.txt"
: > "$NEW_FILES"

cd "$WORK/houji/driver/wlan"
while IFS= read -r rel; do
    theirs="$WORK/houji/driver/wlan/$rel"
    ours="$WORK/wlan/$rel"
    base="$WORK/micode/$rel"
    mkdir -p "$(dirname "$ours")"
    if [ ! -f "$base" ]; then
        # 纯新增文件：直接拷贝
        cp "$theirs" "$ours"
        echo "$rel" >> "$NEW_FILES"
        continue
    fi
    if [ ! -f "$ours" ]; then
        cp "$theirs" "$ours"
        echo "$rel" >> "$NEW_FILES"
        continue
    fi
    if git merge-file -p --diff3 "$ours" "$base" "$theirs" > "$ours.merged" 2>/dev/null; then
        mv "$ours.merged" "$ours"
    else
        # 保留冲突标记，登记；CI 将失败
        mv "$ours.merged" "$ours"
        echo "$rel" >> "$CONFLICTS"
    fi
done < <(find . -type f -printf '%P\n' | sort)

echo "new files: $(wc -l < "$NEW_FILES"), conflicts: $(wc -l < "$CONFLICTS")"
cat "$CONFLICTS" || true

echo "== [5/5] strip hwid dependency (OnePlus tree has no hwid module) =="
# houji 的 wlan_hdd_main.c 包含 "hwid.h" 并调用 get_hw_version_platform()；
# OnePlus 92C 无该头/模块。删除 include 与调用（该调用仅用于 FTM 模式日志）。
if [ -f "$WORK/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_main.c" ]; then
    python3 - "$WORK/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_main.c" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8", errors="replace").read()
s = re.sub(r'^#include\s+"hwid\.h"\s*$\n', '', s, flags=re.M)
s = re.sub(r'^\s*hw_platform_ver\s*=\s*get_hw_version_platform\(\);\s*$\n', '', s, flags=re.M)
open(p, "w", encoding="utf-8").write(s)
PY
fi
# 防止其他地方残留 hwid 符号
if grep -rn "get_hw_version_platform\|get_hw_id_value\|get_hw_country_version" "$WORK/wlan" >/dev/null 2>&1; then
    echo "::error::仍存在 hwid 引用，请手工移除："
    grep -rn "get_hw_version_platform\|get_hw_id_value\|get_hw_country_version" "$WORK/wlan" | head -20
    exit 1
fi

if [ -s "$CONFLICTS" ]; then
    echo "::error::三方合并有冲突文件（见 $CONFLICTS）；请人工解决后提交 kernel-ci/overlay/ 再重跑。"
    exit 2
fi
echo "MERGE_OK"
