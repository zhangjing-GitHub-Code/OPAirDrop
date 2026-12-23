# patches-92c：92C（SM8650 / 6.1.118）重基线补丁

`../patches/` 的上下文是 6.6（sun）上游树；92C 的 qcacld/wlan 结构与 6.6 不同，部分
hunk 无法直接应用。本目录存放**按 92C 重写后**的补丁，按编号与上游补丁一一对应。

## 规则

- 文件名必须以 `NNNN-` 开头，NNNN 与 `../patches/NNNN-*.patch` 相同。
- `kernel-ci/scripts/prepare-a.sh` 应用上游补丁时，若本目录存在同编号文件，则**跳过上游版、
  改打 92C 版**（替换，不是叠加）。一个编号只应有一个 92C 文件。
- 92C 版是完整替换件：该编号下所有仍需生效的 hunk 都要在里面。尚未 rebase 的分组
  （G5）先不放入，等对应组完成后再追加。
- 只放「92C 与 6.6 的差异导致的改写」；92C 不需要的补丁（0002/0004/0009/0011/0012）不放这里，
  由 `prepare-a.sh` 明确跳过并记录原因。

## 当前内容

| 文件 | 覆盖分组 | 说明 |
|---|---|---|
| `0003-stage2a-qdf-enums-policy-buildchain-92c.patch` | G0 + G1 | 8 文件：Kbuild/Kconfig/config_to_feature（92C 结构重写）、WMI/QDF/CDP/DP 枚举（原样可应用）、policy 枚举（偏移） |
| `0005-stage2b-pld-cnss2-wonder-92c.patch` | G2 | 4 文件：`pld_common.h`/`pld_common.c` 的 pld 桥（原 hunk 内容，92C 偏移）、`pld_pcie.h` 两分支 `pld_pcie_set_vendor_wonder_priv_data`（按 92C 结构重写）、`platform/inc/cnss2.h` 仅加 `cnss_set_vendor_wonder_priv_data` 声明。**provider 方案**：跳过 cnss2/main.c、cnss_common.h、wonder/main.c 的 hunk |
| `0006-stage3-hdd-ops-lifecycle-ddk-92c.patch` | G3 | 8 文件：HDD passthru ops / 生命周期 / `wlan_hdd_wondertap.c` 新文件（1062 行）/ `wlan_hdd_wondertap.h` 新文件（94 行）/ `wlan_qcacld3_modules.bzl` 的 `_conditional_srcs`；`wlan_hdd_main.c`、`wlan_hdd_power.c` 的 include hunk 按 92C include 区改写（`wlan_crypto_obj_mgr_i.h` / `wlan_dp_ucfg_api.h` 后），其余 hunk 原样偏移 |
| `0007-session-dp-and-hardware-guards-92c.patch` | G1 + G3 + G4 | G1：cdp 字段/枚举注释、dp_types `passthru_freq`、policy 注释。G3 追加：`wlan_hdd_wondertap.h` 加 `vdev_id`/`vdev_is_up`（依赖 0006 新建的头）、`wlan_hdd_main.c` 的 `sme_delete_pe_session`/`sme_set_op_mode_cb` 两处按 92C 上下文改写。G4 追加：`dp_main.c`（passthru tx handler / tx_encap_type / `dp_set_passthru_vdev_freq` + `CDP_VDEV_SET_PASSTHRU_FREQ`，4 hunk 92C 偏移）、`hal_internal.h`（`hal_rx_tlv_get_rssi` op）、`hal_rx.h`（`hal_rx_tlv_get_user_rssi`）、`hal_kiwi.c`（attach `hal_rx_tlv_get_rssi = hal_rx_tlv_get_rssi_be`；92C 无 peach，peach hunk 跳过）、`qdf_nbuf.h`/`i_qdf_nbuf.h`（`qdf_nbuf_set_mac_header`/`qdf_nbuf_get_radiotap_len` 声明）、`wlan_dp_txrx.h`/`wlan_dp_ucfg_api.h`/`wlan_dp_ucfg_api.c`（passthru txrx-ops 注册与 `ucfg_dp_start_xmit` 分派）、`dp_stats.c`/`dp_types.h`（92C 无 QCA_DP_PROTOCOL_STATS，补 `dp_tx_update_proto_stats()` 空 fallback 与声明，供 overlay dp_tx.c/dp_be_tx.c 无条件调用）。0007 对 overlay 文件（dp_tx.c/dp_tx.h/dp_rx.c/dp_peer.c/dp_be_tx.c/wlan_dp_txrx.c/wlan_dp_bus_bandwidth.c）的 hunk 跳过（overlay 已是最终形态） |

## 注意

- `0003` 的上游版本含 `oplus_local_modules.bzl` 的 Bazel 改动（92C 无 wonder 段，路线 A 不用 Bazel）；
  92C 版去掉了该文件，不新增 Bazel 目标。
- 0003 的 `Kconfig` 两个 config 插在 `endif # QCA_CLD_WLAN` 前；`config_to_feature.h` 的宏
  插在 `#endif /* CONFIG_TO_FEATURE_H */` 前。
- 0007 的 G1 部分（cdp/dp_types/policy 注释）在 92C 上原 hunk 因上下文不同失败，已按 92C 结构重写。
- 0006 的 `wlan_hdd_wondertap.c` new-file 与 overlay 同名：prepare-a 先补丁后 overlay，补丁先建 6.6 版
  （1062 行），随后 overlay 用最终版（1803 行）覆盖，无冲突。`wlan_hdd_wondertap.h` 只在 0006 里
  创建（overlay 没有）；0007 追加的 `vdev_id`/`vdev_is_up` 依赖它，所以 0007 的 92C 版必须在 0006 之后
  apply（prepare-a 按编号顺序，自然满足）。
- 0005 走 provider 方案（用户拍板）：`opairshare_wonder_provider.ko` 自己创建
  `qcom,cnss-vendor-wlan-wonder` 平台设备并导出 `cnss_set_vendor_wonder_priv_data`；
  92C 版 0005 只保留 pld 桥和 `cnss2.h` 的**声明**（不定义），cnss2/main.c、
  cnss_common.h、wonder/main.c 的 hunk 全部跳过（wonder/main.c 是 overlay 文件，已是
  0005 应用后的最终形态）。
