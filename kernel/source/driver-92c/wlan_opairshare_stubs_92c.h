/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * 92C base-phase stubs for OPAirDrop opairshare helper functions (PR #1).
 *
 * These helpers are implemented in the OPAirDrop 6.6 overlay .c files
 * (dp_mon_filter.c, wlan_policy_mgr_core.c, wlan_dp_bus_bandwidth.c,
 * wlan_hdd_scan.c, wlan_hdd_tx_rx.c, dp_be_rx.c, dp_rx.c, wma_utils.c) which
 * are NOT overlaid on 92C (they stay 92C stock).  The new opairshare headers
 * still call them, so provide "feature off" stubs for the base build.
 * Real implementations are deferred to phase #2 (see plan stubs.md).
 */
#ifndef _WLAN_OPAIRSHARE_STUBS_92C_H
#define _WLAN_OPAIRSHARE_STUBS_92C_H

#include <linux/types.h>
#include <linux/netdevice.h>
#include <qdf_types.h>

static inline int opairshare_coexist_reset_rxdma(void *handle)
{
	return 0;
}

static inline int opairshare_coexist_rx_probe(void *handle, unsigned int action)
{
	return 0;
}

static inline int opairshare_coexist_sync_lmac(void *handle, uint8_t target_lmac,
					       bool force_rearm)
{
	return 0;
}

static inline bool opairshare_passthru_bulk_active(void)
{
	return false;
}

static inline bool opairshare_pas_native_rx_enabled(void)
{
	return false;
}

static inline int
opairshare_pas_flow_queue_control(struct net_device *dev, unsigned int action,
				  unsigned int trace_id)
{
	return 0;
}

static inline void opairshare_sta_bss_abandon(void)
{
}

#endif /* _WLAN_OPAIRSHARE_STUBS_92C_H */
