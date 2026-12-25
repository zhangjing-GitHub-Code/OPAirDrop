# A 线（92C）文件映射表（功能契约最小移植，PR #1）

规则：overlay 只放 92C **不存在**的新文件；92C 已有的文件一律用 `patches-92c` 补丁（不整文件覆盖）。
A 线清单：`kernel/source/source-map-92c.json`（prepare-a.sh 只按它铺新文件）。`kernel/source/driver/` 原样保留给 main(SM8750) 与参考。

## A. overlay 新文件（92C 无，19 个）

| 源(overlay) | 92C 目标路径 |
|---|---|
| `kernel/driver/dp_opairshare_rx_audit.h` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/monitor/1.0/dp_opairshare_rx_audit.h` |
| `kernel/driver/qdf_wondertap.h` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/qdf/inc/qdf_wondertap.h` |
| `kernel/driver/wlan_hdd_opairshare_aux_rx.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_opairshare_aux_rx.h` |
| `kernel/driver/wlan_hdd_opairshare_awdl_rx_dedup.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_opairshare_awdl_rx_dedup.h` |
| `kernel/driver/wlan_hdd_opairshare_pas_pause.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/inc/wlan_hdd_opairshare_pas_pause.h` |
| `kernel/driver/wlan_hdd_opairshare_rx_order.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_opairshare_rx_order.h` |
| `kernel/driver/wlan_hdd_opairshare_rx_ring_switch.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_opairshare_rx_ring_switch.h` |
| `kernel/driver/wlan_hdd_wondertap.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_wondertap.c` |
| `kernel/driver/wlan_policy_mgr_opairshare_sta_coexist.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/cmn_services/policy_mgr/src/wlan_policy_mgr_opairshare_sta_coexist.h` |
| `kernel/driver/wma_opairshare_awdl_ba.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_awdl_ba.h` |
| `kernel/driver/wma_opairshare_awdl_rx_mac_filter.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_awdl_rx_mac_filter.h` |
| `kernel/driver/wma_opairshare_awdl_sequence.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_awdl_sequence.h` |
| `kernel/driver/wma_opairshare_awdl_target.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_awdl_target.h` |
| `kernel/driver/wma_opairshare_awdl_trace.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_awdl_trace.h` |
| `kernel/driver/wma_opairshare_channel_state.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_channel_state.h` |
| `kernel/driver/wma_opairshare_flow_control.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_flow_control.h` |
| `kernel/driver/wma_opairshare_metrics.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_metrics.h` |
| `kernel/driver/wma_opairshare_native_rx_work.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_native_rx_work.h` |
| `kernel/driver/wma_opairshare_pas_mgmt.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_opairshare_pas_mgmt.h` |

## B. 92C 已存在文件 → 改由 patches-92c 补丁（33 个）

| 源(overlay，仅供参考) | 92C 目标路径 | 处理 | 上游参考 |
|---|---|---|---|
| `kernel/driver/cdp_txrx_mob_def.h` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/inc/cdp_txrx_mob_def.h` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/dp_be_rx.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/be/dp_be_rx.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/dp_be_tx.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/be/dp_be_tx.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/dp_mon_filter.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/monitor/dp_mon_filter.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/dp_peer.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/dp_peer.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/dp_rx.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/dp_rx.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/dp_rx_err.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/dp_rx_err.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/dp_rx_mon_dest_1.0.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/monitor/1.0/dp_rx_mon_dest_1.0.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/dp_tx.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/dp_tx.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/dp_tx.h` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/dp/wifi3.0/dp_tx.h` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/hal_be_api_mon.h` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/hal/wifi3.0/be/hal_be_api_mon.h` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/target_if_p2p.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/target_if/p2p/src/target_if_p2p.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/target_if_p2p_mcc_quota.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/target_if/p2p/src/target_if_p2p_mcc_quota.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/target_if_psoc_timer_tx_ops.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/target_if/mlme/psoc/src/target_if_psoc_timer_tx_ops.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/target_if_vdev_mgr_rx_ops.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/target_if/mlme/vdev_mgr/src/target_if_vdev_mgr_rx_ops.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/target_if_vdev_mgr_tx_ops.c` | `vendor/qcom/opensource/wlan/qca-wifi-host-cmn/target_if/mlme/vdev_mgr/src/target_if_vdev_mgr_tx_ops.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_cm_vdev_connect.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/umac/mlme/connection_mgr/core/src/wlan_cm_vdev_connect.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_dp_bus_bandwidth.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/dp/core/src/wlan_dp_bus_bandwidth.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_dp_txrx.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/dp/core/src/wlan_dp_txrx.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_hdd_main.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/inc/wlan_hdd_main.h` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_hdd_scan.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_scan.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_hdd_tx_rx.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_tx_rx.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_hdd_wmm.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_wmm.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_mlme_vdev_mgr_interface.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/mlme/core/src/wlan_mlme_vdev_mgr_interface.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_policy_mgr_action.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/cmn_services/policy_mgr/src/wlan_policy_mgr_action.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_policy_mgr_api.h` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/cmn_services/policy_mgr/inc/wlan_policy_mgr_api.h` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_policy_mgr_core.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/cmn_services/policy_mgr/src/wlan_policy_mgr_core.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_policy_mgr_get_set_utils.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/cmn_services/policy_mgr/src/wlan_policy_mgr_get_set_utils.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wlan_policy_mgr_pcl.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/components/cmn_services/policy_mgr/src/wlan_policy_mgr_pcl.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wma_coex.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_coex.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wma_dev_if.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_dev_if.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wma_mgmt.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_mgmt.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |
| `kernel/driver/wma_utils.c` | `vendor/qcom/opensource/wlan/qcacld-3.0/core/wma/src/wma_utils.c` | patches-92c（契约最小 hunk，TBD 编号） | 0007/PR#6 |

## C. helper/跳过
- `kernel/driver/agg-core.h`、`collect-core.h`：host-test helper，已内联进 bridge，跳过。

## D. PR #6 吸收
- 核对（2026-12-26）：92C stock `dp_mon_filter.c` 唯一的 `TARGET_TYPE_PEACH` 在 `dp_mon_filter_adjust()` 的 switch 中，且与 `TARGET_TYPE_KIWI` 同组（stock 已含 KIWI）；PR #6 的 PEACH→PEACH||KIWI 改的是 6.6 overlay 的 opairshare 专属门（overlay `dp_mon_filter.c` L458/L512），92C stock 无该代码，base 阶段 opairshare aux-monitor 也未移植（stub 关闭）。
- 结论：#1 无可落 hunk；若 #2 移植该段 opairshare 门，按 `PEACH||KIWI` 落补丁。
