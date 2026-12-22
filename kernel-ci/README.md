# kernel-ci — PKG110 / SM8650 (kiwi_v2) 内核模块 CI 方案

> 目标：把「houji 底座 → PKG110」的内核模块构建从本机搬到 GitHub Actions，
> 本机只做只读校验与 artifact 下载。
>
> 结构：**trigger / artifact 为主**（参考 `~/DSH_WK/daff-amalor-workflow-report.md`
> §2.2/§3.1/§4.1 的 amalor 经验），构建细节精简并引用 houji 脚本。

## 文件

| 文件 | 作用 |
|---|---|
| `.github/workflows/kernel-sm8650.yml` | 主 workflow：trigger、静态校验、内核构建、APK、artifact |
| `.github/workflows/kernel-release.yml`（草案，见 DESIGN §5） | 可选：`workflow_dispatch` 打 release |
| `scripts/prepare-wlan.sh` | 拉 MiCode 91G base + houji 覆盖层，三方合并，去 hwid |
| `scripts/gen-symvers.sh` | 生成 6.1.118 的 Module.symvers / vendor symvers |
| `scripts/build-modules.sh` | 构建 bridge → qca → wonder（复用 houji 逻辑） |
| `scripts/manifest.sh` | 生成 vermagic/`__versions`/SHA256 清单 |
| `scripts/check-abi.sh` | CI 侧静态 ABI 校验（对照 stock_abi.json） |
| `scripts/extract-stock-abi.sh` | 设备端提取 stock ABI（用户执行一次） |
| `scripts/local-build.sh` | Linux x86_64 本地复现 CI 构建（调试路径） |
| `scripts/fetch-artifacts.sh` | 设备端无 `gh` 时用 curl+REST 下载 artifact/日志 |
| `stock/README.md` | 需要用户提供的 stock 数据说明 |

## 快速开始

1. 设备上提取 ABI（一次）：
   ```sh
   adb push kernel-ci/scripts/extract-stock-abi.sh /data/local/tmp/
   adb shell su -c 'sh /data/local/tmp/extract-stock-abi.sh > /data/local/tmp/stock_abi.json'
   adb pull /data/local/tmp/stock_abi.json kernel-ci/stock/stock_abi.json
   ```
2. 把 `kernel-ci/` 复制进 fork 仓库根（保持路径），push 到 `dev` 或 `sm8650` 分支。
3. 看 Actions → `kernel-sm8650` → 下载 artifact `kernel-sm8650-<run>-<sha>`。

详见 `DESIGN.md`。
