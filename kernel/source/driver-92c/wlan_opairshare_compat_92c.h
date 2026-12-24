/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * 92C base-phase compat shim for the OPAirDrop wonder/opairshare files (PR #1).
 *
 * The OPAirDrop wondertap/opairshare sources were written against the 6.6
 * tree.  In the 92C base phase we only need them to *compile* with the wonder
 * passthru data path; the opairshare coexistence policy enhancements are off
 * and their real implementation is deferred to phase #2 (see stubs.md).
 *
 * - policy_mgr_opairshare_* : 6.6 policy-mgr APIs absent from 92C stock;
 *   provide static-inline stubs returning "coexistence disabled".
 * - struct hdd_monitor_ctx / WLAN_HDD_GET_MONITOR_CTX_PTR: 6.6 HDD monitor
 *   context; map to 92C struct hdd_station_ctx.ch_info (hdd_mon_set_ch_info).
 */
#ifndef _WLAN_OPAIRSHARE_COMPAT_92C_H
#define _WLAN_OPAIRSHARE_COMPAT_92C_H

#include <qdf_types.h>
#include <qdf_status.h>
#include <linux/moduleparam.h>
#include <wlan_objmgr_psoc_obj.h>
#include "wlan_hdd_main.h"
#include "wlan_policy_mgr_public_struct.h"

/* 6.6 struct hdd_monitor_ctx is layout-compatible enough with 92C
 * struct hdd_mon_set_ch_info (freq/cb_mode/width/phy_mode); map the tag.
 */
#define hdd_monitor_ctx hdd_mon_set_ch_info
#ifndef WLAN_HDD_GET_MONITOR_CTX_PTR
#define WLAN_HDD_GET_MONITOR_CTX_PTR(link_info) \
	(&(WLAN_HDD_GET_STATION_CTX_PTR(link_info)->ch_info))
#endif

/* base phase: opairshare coexistence disabled (real impl in #2) */
static inline bool policy_mgr_opairshare_sta_coexist_enabled(void)
{
	return false;
}

static inline bool policy_mgr_opairshare_is_full_coexist(void)
{
	return false;
}

static inline uint8_t
policy_mgr_opairshare_pas_mac(struct wlan_objmgr_psoc *psoc)
{
	return 0xff;
}

static inline bool
policy_mgr_opairshare_sta_pcl_override(struct wlan_objmgr_psoc *psoc,
				       enum policy_mgr_con_mode mode)
{
	return false;
}

static inline bool
policy_mgr_opairshare_sta_freq_allowed(struct wlan_objmgr_psoc *psoc,
				       enum policy_mgr_con_mode mode,
				       uint32_t freq)
{
	return true;
}

static inline bool
policy_mgr_opairshare_sta_scan_freq_allowed(struct wlan_objmgr_psoc *psoc,
					    enum policy_mgr_con_mode mode,
					    uint32_t freq)
{
	return true;
}

/* ---- 6.6-only HDD/helper APIs used by wlan_hdd_wondertap.c (base stubs) ---- */
#include "wlan_cm_roam_public_struct.h"

#ifndef WIFI_POWER_EVENT_WAKELOCK_PASSTHRU
#define WIFI_POWER_EVENT_WAKELOCK_PASSTHRU 0
#endif
#ifndef RSO_PASSTHRU_SET_CHANNEL
#define RSO_PASSTHRU_SET_CHANNEL RSO_CHANNEL_SWITCH
#endif
#ifndef hdd_hold_rtnl_lock
#define hdd_hold_rtnl_lock() rtnl_lock()
#endif
#ifndef hdd_release_rtnl_lock
#define hdd_release_rtnl_lock() rtnl_unlock()
#endif

static inline QDF_STATUS
wlan_vdev_mgr_set_param_bssid(void *vdev, const void *bssid)
{
	return QDF_STATUS_SUCCESS;
}

static inline QDF_STATUS
sme_create_pe_session(void *mac, void *mac_addr, uint8_t vdev_id, uint8_t mode)
{
	return QDF_STATUS_SUCCESS;
}

static inline QDF_STATUS
sme_delete_pe_session(void *mac, uint8_t vdev_id, uint8_t mode)
{
	return QDF_STATUS_SUCCESS;
}

static inline bool
policy_mgr_is_chan_change_allowed_for_passthru(void *psoc, uint8_t vdev_id,
					       uint32_t freq, uint32_t bw)
{
	return true;
}



/*
 * param_get_bool() is not exported by the 92C kernel (absent from stock
 * imports / __versions). Provide an equivalent getter for kernel_param_ops.
 */
static inline int opairshare_param_get_bool(char *buffer,
					    const struct kernel_param *kp)
{
	return snprintf(buffer, PAGE_SIZE, "%d\n", *(bool *)kp->arg);
}

#endif /* _WLAN_OPAIRSHARE_COMPAT_92C_H */
