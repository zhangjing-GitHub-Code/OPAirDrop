# deprecat-a — A′（houji 底座）参考 / 已弃用

> **当前路线是 A**，见 `kernel-ci/README.md` 与 `.github/workflows/kernel-a-sm8650.yml`。
> 本目录保留 A′ 设计、脚本与产物定义作为参考，**不用于 A**；A′ 的 build 已改为仅
> `workflow_dispatch` 手动触发（`.github/workflows/kernel-sm8650.yml`）。

## 内容

| 文件 | 说明 |
|---|---|
| `DESIGN.md` | A′ 设计（houji 底座 → PKG110；trigger/artifact 为主） |
| `scripts/prepare-wlan.sh` | MiCode 91G base + houji 覆盖层三方合并、去 hwid |
| `scripts/build-modules.sh` | bridge → qca → wonder（houji 逻辑） |
| `scripts/gen-symvers.sh` | A′ 的 6.1.118 Module.symvers / vendor symvers |
| `scripts/manifest.sh` | A′ 产物清单（qca_cld3_kiwi_v2/wonder/bridge） |
| `scripts/local-build.sh` | A′ 本地复现 |

共享脚本（不在此目录）：`kernel-ci/scripts/fetch-artifacts.sh`、`extract-stock-abi.sh`、
`check-abi.sh`、`stock/stock_abi.json`。

## 触发

`.github/workflows/kernel-sm8650.yml` 的 build job 现在只在 `workflow_dispatch` 时运行；
static job 仍随 push/PR 跑。A′ 的 artifact 前缀仍是 `kernel-sm8650-`。
