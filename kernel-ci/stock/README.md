# stock ABI 数据（需用户提供）

CI 的 ABI 静态校验需要设备侧真值。仓库内只放占位说明，实际数据由用户在设备上提取后提交。

## 需要什么

| 文件 | 内容 | 来源 |
|---|---|---|
| `stock_abi.json` | vermagic、KMI、qca 模块的 `__versions`（imports）、导出符号、`this_module` 大小、module_layout CRC | 设备 `/vendor_dlkm/lib/modules/qca_cld3_kiwi_v2.ko` |
| `Module.symvers`（可选） | GKI 导出符号（符号名 + CRC） | 设备 `/system_dlkm/lib/modules/*.ko` 的 `__versions`，或 OnePlusOSS 6.1.118 树构建产物 |
| `vendor.symvers`（可选） | vendor 模块导出符号（cfg80211/mac80211/cnss2/...） | 设备 `/vendor_dlkm/lib/modules/*.ko` 的 `__versions` |

## 提取方法

设备端（root）：

```sh
# 1. 推脚本
adb push kernel-ci/scripts/extract-stock-abi.sh /data/local/tmp/
# 2. 跑（需要 busybox + readelf + modinfo）
adb shell su -c 'sh /data/local/tmp/extract-stock-abi.sh > /data/local/tmp/stock_abi.json'
# 3. 拉回
adb pull /data/local/tmp/stock_abi.json kernel-ci/stock/stock_abi.json
```

`extract-stock-abi.sh` 会用 `readelf -SW` 找到 `__versions` 段并按 64 字节记录解析；设备上若没有 busybox，可用 KernelSU 自带 `/data/adb/ksu/bin/busybox`。

## 注意

- `stock_abi.json` 不含固件/私有数据，只含符号名与 CRC，可提交到仓库。
- 若设备 OTA 后内核/vendor 模块变化，需重新提取。
- 不提交 `/vendor_dlkm/lib/modules/*.ko` 本体（体积大且是厂商文件）。
