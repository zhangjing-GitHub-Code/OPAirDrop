package com.oshare.airdrop.net;

import org.junit.Test;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

/** 纯 JVM 单元测试：验证开机自动加载的 SM8750/sun + 6.6.x-android15 + WCN7861 与 SM8650/pineapple + 6.1.x-android14 + WCN7850/7851 严格校验规则。 */
public class BootModuleManagerTest {

    @Test
    public void platformCheckAcceptsSunAndPineapple() {
        assertTrue(BootModuleManager.isSupportedPlatform("sun", "", ""));
        assertTrue(BootModuleManager.isSupportedPlatform("", "sun", ""));
        assertTrue(BootModuleManager.isSupportedPlatform("qcom", "", "SM8750"));
        assertTrue(BootModuleManager.isSupportedPlatform("", "", "sm8750-ab"));
        assertTrue(BootModuleManager.isSupportedPlatform("pineapple", "", ""));
        assertTrue(BootModuleManager.isSupportedPlatform("", "pineapple", ""));
        assertTrue(BootModuleManager.isSupportedPlatform("qcom", "", "SM8650"));
        assertTrue(BootModuleManager.isSupportedPlatform("", "", "sm8650-ab"));
        assertFalse(BootModuleManager.isSupportedPlatform("", "", ""));
        assertFalse(BootModuleManager.isSupportedPlatform("kalama", "", "SM8550"));
    }

    @Test
    public void kernelCheckAcceptsBothSupportedKmis() {
        assertTrue(BootModuleManager.isSupportedKernel("6.6.118-android15-8-gb1422e39c313-abogki552867473-4k"));
        assertTrue(BootModuleManager.isSupportedKernel("6.6.30-android15-8"));
        assertTrue(BootModuleManager.isSupportedKernel("6.1.118-android14-11-o-g883db3a6915f"));
        assertTrue(BootModuleManager.isSupportedKernel("6.1.75-android14-11"));
        assertFalse(BootModuleManager.isSupportedKernel("6.12.1-android16-0"));
        assertFalse(BootModuleManager.isSupportedKernel("6.1.118-android15-8"));
        assertFalse(BootModuleManager.isSupportedKernel("6.6.118-android16-1"));
        assertFalse(BootModuleManager.isSupportedKernel(""));
    }

    @Test
    public void kernelMustMatchPlatformPair() {
        assertTrue(BootModuleManager.isKernelForPlatform(false, "6.6.118-android15-8-o-4k"));
        assertFalse(BootModuleManager.isKernelForPlatform(false, "6.1.118-android14-11"));
        assertTrue(BootModuleManager.isKernelForPlatform(true, "6.1.118-android14-11-o-g883db3a6915f"));
        assertFalse(BootModuleManager.isKernelForPlatform(true, "6.6.118-android15-8-o-4k"));
        assertFalse(BootModuleManager.isKernelForPlatform(true, null));
    }

    @Test
    public void wifiChipCheckAcceptsPciOrPeachNodeWithStockKo() {
        assertTrue(BootModuleManager.isSupportedWifiChip(true, false, false));
        assertTrue(BootModuleManager.isSupportedWifiChip(false, true, true));
        assertFalse(BootModuleManager.isSupportedWifiChip(false, true, false));
        assertFalse(BootModuleManager.isSupportedWifiChip(false, false, true));
        assertFalse(BootModuleManager.isSupportedWifiChip(false, false, false));
    }

    @Test
    public void wifiChipCheckAcceptsKiwiPciOrNodeWithStockKo() {
        assertTrue(BootModuleManager.isSupportedKiwiWifiChip(true, false, false));
        assertTrue(BootModuleManager.isSupportedKiwiWifiChip(false, true, true));
        assertFalse(BootModuleManager.isSupportedKiwiWifiChip(false, true, false));
        assertFalse(BootModuleManager.isSupportedKiwiWifiChip(false, false, true));
        assertFalse(BootModuleManager.isSupportedKiwiWifiChip(false, false, false));
    }

    @Test
    public void sm8650PayloadIsNotReadyInPhase1() {
        // The branch ships only the SM8750 peach payload; SM8650 must fail closed.
        assertFalse(BootModuleManager.SM8650_PAYLOAD_READY);
        BootModuleManager.CheckResult check = new BootModuleManager.CheckResult(
                true, BootModuleManager.Mode.MODULE, "Magisk", "pineapple", "SM8650",
                "6.1.118-android14-11-o-g883db3a6915f", "WCN7850/7851 (0x17cb:0x1107)",
                true, true, true, false);
        assertFalse("SM8650 must not be eligible while payload is not ready", check.eligible());
        assertTrue("failure message must explain payload is not ready",
                check.failureMessage().contains("kiwi_v2"));
    }

    @Test
    public void sm8750EligibilityRemainsUnchanged() {
        BootModuleManager.CheckResult check = new BootModuleManager.CheckResult(
                true, BootModuleManager.Mode.MODULE, "Magisk", "sun", "SM8750",
                "6.6.118-android15-8-o-4k", "WCN7861 (0x17cb:0x110e)",
                true, true, true, true);
        assertTrue(check.eligible());
    }

    @Test
    public void serviceScriptSleepsAfterBootToReleaseWakelocks() {
        String script = BootModuleManager.buildServiceScript("com.oshare.airdrop");
        int bootIdx = script.indexOf("awdl-stack.sh\" boot");
        int sleepIdx = script.indexOf("awdl-stack.sh\" sleep");
        assertTrue("service.sh must invoke awdl-stack.sh boot", bootIdx > 0);
        assertTrue("service.sh must invoke awdl-stack.sh sleep after boot", sleepIdx > bootIdx);
        assertTrue("service.sh must log sleep rc marker for sync detection", script.contains("sleep rc="));
        assertTrue("service.sh must recognize pineapple/SM8650", script.contains("pineapple:*|*:SM8650*|*:sm8650*"));
        assertTrue("service.sh must recognize 6.1-android14", script.contains("6.1.*-android14*"));
        assertTrue("service.sh must fail closed when kiwi payload is absent",
                script.contains("qca_cld3_kiwi_v2.ko") && script.contains("PAYLOAD_OK"));
    }

    @Test
    public void needsSyncCommandComparesBundledManifestSha256() {
        String sha = "deadbeef0123456789abcdef";
        String cmd = BootModuleManager.buildNeedsSyncCommand(10022, sha);
        assertTrue(cmd.contains("sha256sum \"$MOD/payload/SHA256SUMS\""));
        assertTrue(cmd.contains("'" + sha + "'"));
        assertTrue(cmd.contains("wonder.ko"));
        assertTrue(cmd.contains("qca_cld3_peach_v2.ko"));
    }
}
