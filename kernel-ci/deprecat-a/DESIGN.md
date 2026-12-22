# DESIGN — A′（houji 底座）CI 设计（trigger / artifact 为主）

> **已弃用**：当前路线 A 见 `kernel-ci/README.md` 与 `.github/workflows/kernel-a-sm8650.yml`。
> 本文件仅作 A′ 参考；A′ workflow 的 build 已改为仅 `workflow_dispatch`。

> 参考：`~/DSH_WK/daff-amalor-workflow-report.md` §2.2（CI 代替本地构建、固定 debug keystore、
> curl+REST 查 CI）、§3.1（ci.yml 模板）、§4.1（内核/APK 都走 CI、artifact 契约、缓存）。
> 构建细节引用 houji 的 `scripts/build-driver.py` 与 `scripts/build-driver.sh`，不重复造轮子。

## 0. 结论摘要

- **trigger**：push `dev`/`sm8650`（paths 过滤）+ PR + `workflow_dispatch`；PR 默认只跑静态校验，
  加 `build-kernel` label 才全量编译；`concurrency` 取消过期运行。
- **artifact**：`if-no-files-found: error`；内核产物名 `kernel-sm8650-<run>-<sha>`，
  APK 产物名 `apk-<versionName>`（versionName 含 run number + 短 sha）；
  APK 用**固定 debug keystore 缓存**（key `android-debug-keystore-v1`，永不轮换），避免签名漂移。
- **release**：`workflow_dispatch` + 版本输入；APK 可用 secrets 做正式签名；
  **CI 不签名 commit**（用户已知 GPG passphrase，本地提交时用 `git -c commit.gpgsign=false`）。
- **下载**：本机无 `gh`，用 `kernel-ci/scripts/fetch-artifacts.sh`（curl + GitHub REST）。

---

## 1. 触发策略（trigger）

### 1.1 事件与 paths

```yaml
on:
  push:
    branches: [dev, sm8650]
    paths: ["kernel/**", "kernel-ci/**", "scripts/**", ".github/workflows/kernel-sm8650.yml"]
  pull_request:
    branches: [dev, sm8650]
    paths: [...同上...]
  workflow_dispatch:
    inputs:
      full_build: {type: boolean, default: true}
      stock_abi_ref: {type: string, default: "kernel-ci/stock/stock_abi.json"}
```

- **为什么 paths 过滤**：避免 README/文档/无关改动触发 300 分钟的内核编译。
- **为什么 push 到 dev/sm8650 才全量**：amalor 经验「先读 workflow 的 branches/paths 过滤再决定推哪」；
  推 `backport/android15` 不触发，改推 `dev` 才触发（seq 1993-2071）。
- **PR 默认只跑静态**：`static` job 每次都跑（YAML 语法、stock ABI 字段、脚本 `bash -n`），
  秒级；`build` job 的 `if:` 要求 `github.event.pull_request.labels.*.name` 含 `build-kernel`
  才跑。这样 PR 不烧 300 分钟，又能在需要时验证编译。
- **workflow_dispatch**：手动触发，可强制 `full_build`（用于发版前验证）。

### 1.2 concurrency

```yaml
concurrency:
  group: kernel-sm8650-${{ github.ref }}-${{ github.event_name }}
  cancel-in-progress: true
```

同一分支/事件只保留最新一次；旧 run 自动取消，避免多个 300 分钟 job 争用缓存与配额。

### 1.3 权限

```yaml
permissions:
  contents: read
```

最小权限。release workflow 单独给 `contents: write`（仅 workflow_dispatch）。

---

## 2. 产物与 artifact（artifact）

### 2.1 命名契约

| 产物 | artifact 名 | 文件 | 保留 |
|---|---|---|---|
| 内核模块 | `kernel-sm8650-<run_number>-<sha>` | `dist/kernel/qca_cld3_kiwi_v2.ko`、`wonder.ko`、`houji_wonder_bridge.ko`、`manifest.json`、`manifest.txt`、`SHA256SUMS` | 90 天 |
| APK | `apk-<versionName>` | `dist/apk/*.apk` | 30 天 |
| 日志 | 随内核 artifact | `build/*.log` | 90 天 |

- `versionName = 0.0.<run_number>-<short sha>`（`0.0` 前缀表示预发布；正式版由 release workflow 覆盖）。
- 内核产物**不压缩进 zip**（`.ko` 直接作为 artifact 文件；GitHub 会整体 zip 下载）；
  需要 `.ko.gz` 时在 `build-modules.sh` 里生成。
- `manifest.json` 字段：`github.sha/ref/run_id/run_number`、`kernelrelease`、
  `device_vermagic`、每个 ko 的 `sha256/size/vermagic/name/depends/versions`。
  **下载后先看 manifest 再装**，避免「装错包」（amalor 教训：按 SHA 过滤 CI 结果，不要拿最新 run 当自己的）。

### 2.2 固定 debug keystore（签名漂移）

amalor 的坑：无 `keystore.properties` 时 release 回退 debug 签名，每个 runner 新生成
`~/.android/debug.keystore` → 每个 artifact 签名不同 → 无法覆盖安装（seq 5482、6292-6297）。
修法（照抄）：

```yaml
- name: 固定 debug keystore（永不轮换的 cache key）
  id: keystore
  uses: actions/cache@v6
  with:
    path: ~/.android/debug.keystore
    key: android-debug-keystore-v1
- name: 首次生成 debug keystore
  if: steps.keystore.outputs.cache-hit != 'true'
  run: |
    mkdir -p ~/.android
    keytool -genkeypair -v \
      -keystore ~/.android/debug.keystore \
      -storepass android -keypass android \
      -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
      -dname "CN=Android Debug,O=Android,C=US"
```

- **key 故意固定不更新**：`android-debug-keystore-v1`；缓存命中后永远复用同一密钥。
- 若将来要正式签名：用 repo secrets（`ANDROID_KEYSTORE_B64`、`KEYSTORE_PASSWORD`、
  `KEY_ALIAS`、`KEY_PASSWORD`）在 `release.yml` 解码；**不要**把密钥写进仓库。
- **CI 不签名 commit**：GPG 签名在本地提交时做（用户有 passphrase）；CI 只构建产物。

### 2.3 下载（本机无 gh）

`kernel-ci/scripts/fetch-artifacts.sh`（curl + REST）：

```sh
export GITHUB_TOKEN=...            # PAT，classic 需 repo/actions:read；fine-grained 需 Actions:Read
REPO=owner/OPAirDrop SHA=abc1234 bash kernel-ci/scripts/fetch-artifacts.sh
```

脚本流程（照 amalor §3.2）：
1. `GET /repos/$REPO/actions/runs?per_page=10` → 按 `head_sha.startswith($SHA)` 过滤（**不要** `per_page=1`）；
2. `GET /actions/runs/$RID/artifacts` → 取名字/大小/id；
3. `GET /actions/artifacts/$AID/zip` → 下载（302 → `-L`）；
4. 失败时 `GET /actions/jobs/$JID/logs` 拉原始日志（grep `error:`/`FAILED`）。
- `$GITHUB_TOKEN` 来自环境变量/secret，**不写进命令历史**（amalor §3.7 第 12 条：历史里出现过明文 PAT）。
- 本机没有 `gh`，全部 curl；轮询默认不做（用户约定：只有明确要求等待时才轮询，amalor §2.2）。

### 2.4 release workflow（草案）

`workflow_dispatch` + 版本输入：

```yaml
on:
  workflow_dispatch:
    inputs:
      version: {type: string, required: true}   # 例如 1.0.0
      prerelease: {type: boolean, default: false}
permissions: {contents: write}
```

- 下载同 commit 的 `kernel-sm8650-*` artifact → 生成 `SHA256SUMS` → `gh release create`
  或 REST `POST /repos/$REPO/releases`（本机无 gh，用 REST）。
- APK 正式签名：`ANDROID_KEYSTORE_B64` 等 secrets；无 secrets 时回退固定 debug keystore 并标注 `debug`。
- 不自动打 tag 之外的 commit 签名。

---

## 3. 构建（最小必要，细节引用 houji）

### 3.1 源码 pin 与 vermagic 对齐

- 三仓库分支 `oneplus/sm8650_v_15.0.0_oneplus_ace5`；当前 head：
  - common `201726d`（860） / `61443e5`（850）
  - msm-kernel `66305c5`（860） / `521bb37`（850）
  - modules `b34aec4`（860） / `71d623e4`（850）
- **本设备 `6.1.118-android14-11-o-gdc1f87dd9a69`**（`OPK_OSS_GUIDE.md`）与 `g883db3a6915f`
  （`scrc-tune-game/work/gen/GEN_VERDICT.md` 记录 `oplus_bsp_sched_ext.ko` 的 vermagic）都不在
  OnePlusOSS 公开提交里（404）。因此：
  - 用 **850**（`61443e5`/`521bb37`/`71d623e4`）或 **860**（`201726d`/`66305c5`/`b34aec4`）作源，
    二者 Makefile 都是 `6.1.118`；`MODVERSIONS=y` 下 `same_magic()` 忽略第一段，只比
    `SMP preempt mod_unload modversions aarch64`，所以 vermagic 不要求逐字符相同。
  - **真正的门槛是 `__versions` CRC**：由 `check-abi.sh` 对照设备 stock ABI。
  - 若 `check-abi.sh` 报 CRC mismatch，说明 850/860 的 GKI 符号与设备 `g883db3a` 有差异：
    优先用设备 `/proc/config.gz` + 设备 `/vendor_dlkm` 的 vendor 符号重建；仍不行则改用
    与设备同 build 的 vendor 树（需用户提供）。
- `DEVICE_VERMAGIC` 默认 `6.1.118-android14-11-o-g883db3a6915f`（可被 repo Variable 覆盖）；
  若用户设备实际是 `gdc1f87dd9a69`，覆盖即可（校验只看 KMI 段 `android14-11`）。

### 3.2 三方合并

- base = MiCode `a4da9e3b`（`flourite-v-oss`，qcacld 5.2.1.91G）；
  ours = OnePlusOSS 92C；theirs = houji `driver/wlan` 覆盖层（138 文件）。
- 工具：`git merge-file -p --diff3 ours base theirs`（逐文件），冲突写 `conflicts.txt` 并 exit 2。
- 需要人工解决的热点（按 diff 行数）：`wma_dev_if.c`、`policy_mgr_tables_*.h`、`dp_main.c`、
  `sme_api.c`、`wlan_hdd_main.c`、`dp_rx.c`、`dp_tx.c`、`wlan_hdd_driver_ops.c`、`dp_rx_err.c`、
  `wmi_unified.h`、`lim_api.c`、`cdp_txrx_cmn.h`。
- 去 `hwid`：删除 `#include "hwid.h"` 与 `get_hw_version_platform()` 调用（`wlan_hdd_main.c`）。
- 启用：`HOUJI_WMI_C3_PROFILE=1`、`DRIVER_PASSTHRU_{SESSION,DP,OWNER,MODE,RUNTIME}=y`
  （在 build 命令里传，见 `build-modules.sh`）。
- 解决冲突后，把合并结果提交到 `kernel-ci/overlay/`（或直接提交到 fork 的 `kernel/` 目录），
  之后 CI 可跳过 `prepare-wlan.sh` 的冲突分支。

### 3.3 symvers

- `gen-symvers.sh`：用 OnePlusOSS 6.1.118 树 + `pineapple_GKI.config` + 设备 fragment 生成
  `Module.symvers`；vendor symvers 优先用仓库 `kernel-ci/stock/Module.symvers`，否则从
  `stock_abi.json` 的 `vendor_exports` 生成。
- 设备侧提取见 `stock/README.md`（`extract-stock-abi.sh`）。
- GitHub 上**没有**现成的 OnePlus 6.1.118 `Module.symvers`（三仓库不提交预编译产物），
  只能自己编或从设备取。

### 3.4 工具链

- clang：`https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/heads/main-kernel-build-2023/clang-r487747c.tar.gz`
  （已验证 HTTP 200，~90MB+；`main-kernel-build-2024` 分支没有 r487747c，返回 400）。
- OnePlus `build.config.constants` 的 `CLANG_VERSION=r487747c`，与 houji 文档一致。
- 不需要 NDK（内核模块用 clang + ld.lld；APK 才需要 NDK/SDK）。
- 其它：`pahole`（Ubuntu 24.04 自带）、`bc/bison/flex/libssl-dev/libelf-dev/libdw-dev`。

### 3.5 构建顺序

`bridge` → `qca`（`KBUILD_EXTRA_SYMBOLS=merged-vendor.symvers`）→ `wonder`；
`build-modules.sh` 已封装。产物 `qca_cld3_kiwi_v2.ko`、`houji_wonder_bridge.ko`、`wonder.ko`。

---

## 4. ABI 校验（CI 侧静态）

`check-abi.sh` 读 `stock_abi.json`，对每个 ko：
1. `vermagic` 含 `android14-11`；
2. `qca` 的 `depends` 不含 `hwid`、含 `houji_wonder_bridge`；
3. `__versions` 每个符号与 `stock.imports` 比较，0 mismatch（不在 stock 的列 warning）；
4. `this_module` 大小与 stock 一致（若提供）；
5. 输出 `ABI_CHECK_OK` / `ABI_CHECK_FAIL`。

需要用户提供（`stock/README.md`）：`stock_abi.json`（vermagic、KMI、qca imports、exports、
this_module_size、module_layout_crc）、可选 `Module.symvers`/`vendor.symvers`。

**CI 不加载模块**，只是静态比对；真机加载仍需用户做（`insmod`/`dmesg`）。

---

## 5. 缓存与配额

| 对象 | 策略 | 备注 |
|---|---|---|
| clang-r487747c | `actions/cache@v6`，key `clang-r487747c-main-kernel-build-2023-v1` | ~1-2GB 解压；固定 key，不随 commit 变 |
| 三仓库源码 | 不缓存（每次 `--depth 1 --filter=blob:none` + sparse） | 全树太大；sparse 后 WLAN 子树 ~300MB |
| kernel out / ccache | 可选缓存 `build/kout`（key 带 config hash） | 首次全量 ~10-20 分钟；缓存可省 `modules_prepare` |
| 固定 debug keystore | `actions/cache@v6`，key `android-debug-keystore-v1` | 永不轮换 |

GitHub 限制：
- 每个仓库 cache 总量 **10GB**；单个 artifact 最大 **2GB**（压缩前 10GB 上限）；artifact 保留 **90 天**；
- 单 job 超时 **6 小时**（workflow 里设 300 分钟）；ubuntu-24.04 runner 磁盘约 **14GB 可用**、
  内存 16GB、4 核。
- **空间估算**：三仓库 sparse（common ~?、msm ~?、modules WLAN ~300MB）+ MiCode WLAN ~300MB +
  clang ~2GB + build out（内核 modules_prepare 约 2-4GB）+ 产物 20-50MB ≈ 6-9GB，**可行但紧**；
  若 msm-kernel 全树过大，改用「只拉 `msm-kernel` 的 `vendor/` + `android/` + `arch/` 等最小子树」
  或自托管 runner（磁盘 50GB+）。workflow 里已先删 Android SDK/dotnet/ghc 等释放空间。

## 6. 运行时长估算

- 首次：fetch ~2-3 分钟 + clang 下载 ~2 分钟 + `modules_prepare` ~8-15 分钟 + 编 qca ~10-20 分钟
  + wonder ~2 分钟 + bridge ~1 分钟 ≈ **25-45 分钟**（4 核）。
- 缓存后：~15-25 分钟。最坏（qca 全量）~60 分钟。workflow timeout 设 300 分钟留余量。

## 7. 阻塞项 / 需要用户提供

1. **fork 仓库**：是否在 `zhangjing-GitHub-Code/OPAirDrop` 或新仓库启用 Actions；是否允许把
   `kernel-ci/` 复制进仓库根（不能改 `~/GITHUB/OPAirDrop`，避免与代码 agent 冲突）。
2. **stock ABI 数据**：`stock_abi.json`（设备提取）—— 没有它 `static` job 会失败（故意，防止
   "装错包"）。可先提交占位 + `SKIP_ABI_CHECK=1` 跑通构建。
3. **GitHub token**：下载 artifact/日志需要 `GITHUB_TOKEN` 或 PAT（Actions:Read）；轮询 CI 需要
   `actions:read`。本机无 gh。
4. **release**：是否需要 `release.yml`、是否用 secrets 做正式 APK 签名、是否允许 `contents:write`。
5. **固件策略**：CI 只编模块，不打包固件；是否接受后续用三星 S928B `amss20.bin`（或先验证原厂）。
6. **合并冲突**：`prepare-wlan.sh` 会因 100 个文件的冲突失败；需要人工解决一次，结果提交回仓库。
   这是最大的未知工作量（见 `docs` 的 diff 规模：12,010 行 vs 2,878 行漂移）。
7. **内核源 pin**：设备 `g883db3a6915f` 不在公开仓库，只能选 850/860 近似；若 CRC 不一致，
   需要用户提供设备同 build 的 vendor 树或 `Module.symvers`。

## 8. 本地复现

```sh
export CLANG_DIR=/path/to/clang-r487747c
bash kernel-ci/deprecat-a/scripts/local-build.sh
```

等价于 CI 的 `build` job（不含 cache）。先跑 `prepare-wlan.sh` 看冲突，再 `gen-symvers.sh`、
`build-modules.sh`、`manifest.sh`、`check-abi.sh`。

## 9. 安全

- 不把 PAT/密钥写进仓库或日志；`fetch-artifacts.sh` 从环境变量读 token。
- 不提交 `stock_abi.json` 之外的大文件（不提交 stock ko、固件、MIShare.apk）。
- CI 不签名 commit；release 只在 workflow_dispatch。
