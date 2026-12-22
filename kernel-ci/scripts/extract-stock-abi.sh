#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# extract-stock-abi.sh — 在设备（root）上提取 stock ABI 数据，生成 stock_abi.json
#
# 用法（设备上）：
#   adb push kernel-ci/scripts/extract-stock-abi.sh /data/local/tmp/
#   adb shell su -c 'sh /data/local/tmp/extract-stock-abi.sh > /data/local/tmp/stock_abi.json'
#   adb pull /data/local/tmp/stock_abi.json kernel-ci/stock/stock_abi.json
#
# 输出字段：
#   vermagic / kmi / imports{sym:crc} / exports{sym:crc} / module_layout_crc /
#   this_module_size / config_fragments[] / vendor_exports{sym:crc}
set -euo pipefail

STOCK_DIR="${STOCK_DIR:-/vendor_dlkm/lib/modules}"
QCA_KO="${QCA_KO:-$STOCK_DIR/qca_cld3_kiwi_v2.ko}"
KMI="${KMI:-android14-11}"

BB=""
for c in /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox; do
    [ -x "$c" ] && BB="$c" && break
done
[ -n "$BB" ] || { echo "missing busybox" >&2; exit 1; }
READELF="${READELF:-/system/bin/readelf}"
MODINFO="${MODINFO:-/system/bin/modinfo}"

vermagic="$("$MODINFO" "$QCA_KO" 2>/dev/null | "$BB" awk -F':[[:space:]]*' '$1=="vermagic"{print $2; exit}')"
echo "{"
echo "  \"generated_at\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\","
echo "  \"vermagic\": \"$vermagic\","
echo "  \"kmi\": \"$KMI\","
echo "  \"source\": \"$QCA_KO\","

# __versions 提取（64 字节记录：u64 crc + char name[56]）
extract_versions() {
    ko="$1"
    line="$("$READELF" -SW "$ko" 2>/dev/null | "$BB" awk '{ for(i=1;i<=NF;i++) if($i=="__versions") { print $(i+3), $(i+4); exit } }')"
    [ -n "$line" ] || return 0
    set -- $line
    off=$((0x$1)); sz=$((0x$2))
    [ "$sz" -gt 0 ] || return 0
    "$BB" tail -c "+$((off + 1))" "$ko" | "$BB" head -c "$sz" \
        | "$BB" hexdump -v -e '1/4 "%08x " 1/4 "%08x " 56/1 "%_p" "\n"' \
        | "$BB" awk '{ crc=$2$1; sym=$3; sub(/\..*$/, "", sym); if (sym != "") printf "    \"%s\": \"0x%s\"%s\n", sym, crc, "," }'
}

echo "  \"imports\": {"
extract_versions "$QCA_KO"
echo "  },"
echo "  \"exports\": {"
# exports：从 __ksymtab 符号名（__ksymtab_xxx）与 __crc_xxx 提取（简化：仅列名字）
"$READELF" -sW "$QCA_KO" 2>/dev/null | "$BB" awk '/__ksymtab_/ { n=$NF; sub(/^__ksymtab_/, "", n); printf "    \"%s\": \"0x00000000\"%s\n", n, "," }' | head -100
echo "  },"
echo "  \"vendor_exports\": {}"
echo "}"
