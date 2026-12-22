# patches-92c：92C（SM8650 / 6.1.118）重基线补丁

`../patches/` 的上下文是 6.6（sun）上游树；92C 的 qcacld/wlan 结构与 6.6 不同，部分
hunk 无法直接应用。本目录存放**按 92C 重写后**的补丁，按编号与上游补丁一一对应。

## 规则

- 文件名必须以 `NNNN-` 开头，NNNN 与 `../patches/NNNN-*.patch` 相同。
- `kernel-ci/scripts/prepare-a.sh` 应用上游补丁时，若本目录存在同编号文件，则**跳过上游版、
  改打 92C 版**（替换，不是叠加）。一个编号只应有一个 92C 文件。
- 92C 版是完整替换件：该编号下所有仍需生效的 hunk 都要在里面。尚未 rebase 的分组
  （G3-G5）先不放入，等对应组完成后再追加。
- 只放「92C 与 6.6 的差异导致的改写」；92C 不需要的补丁（0002/0004/0009/0011/0012）不放这里，
  由 `prepare-a.sh` 明确跳过并记录原因。

## 当前内容

| 文件 | 覆盖分组 | 说明 |
|---|---|---|
| `0003-stage2a-qdf-enums-policy-buildchain-92c.patch` | G0 + G1 | 8 文件：Kbuild/Kconfig/config_to_feature（92C 结构重写）、WMI/QDF/CDP/DP 枚举（原样可应用）、policy 枚举（偏移） |
| `0005-stage2b-pld-cnss2-wonder-92c.patch` | G2 | 4 文件：`pld_common.h`/`pld_common.c` 的 pld 桥（原 hunk 内容，92C 偏移）、`pld_pcie.h` 两分支 `pld_pcie_set_vendor_wonder_priv_data`（按 92C 结构重写）、`platform/inc/cnss2.h` 仅加 `cnss_set_vendor_wonder_priv_data` 声明。**provider 方案**：跳过 cnss2/main.c、cnss_common.h、wonder/main.c 的 hunk |
| `0007-session-dp-and-hardware-guards-92c.patch` | G1（部分） | 3 文件：cdp 字段/枚举注释（G1）、dp_types `passthru_freq`（G1）、policy 注释（G1）。G3-G5 的 0007 hunk 待后续组追加 |

## 注意

- `0003` 的上游版本含 `oplus_local_modules.bzl` 的 Bazel 改动（92C 无 wonder 段，路线 A 不用 Bazel）；
  92C 版去掉了该文件，不新增 Bazel 目标。
- 0003 的 `Kconfig` 两个 config 插在 `endif # QCA_CLD_WLAN` 前；`config_to_feature.h` 的宏
  插在 `#endif /* CONFIG_TO_FEATURE_H */` 前。
- 0007 的 G1 部分（cdp/dp_types/policy 注释）在 92C 上原 hunk 因上下文不同失败，已按 92C 结构重写。
- 0005 走 provider 方案（用户拍板）：`opairshare_wonder_provider.ko` 自己创建
  `qcom,cnss-vendor-wlan-wonder` 平台设备并导出 `cnss_set_vendor_wonder_priv_data`；
  92C 版 0005 只保留 pld 桥和 `cnss2.h` 的**声明**（不定义），cnss2/main.c、
  cnss_common.h、wonder/main.c 的 hunk 全部跳过（wonder/main.c 是 overlay 文件，已是
  0005 应用后的最终形态）。
