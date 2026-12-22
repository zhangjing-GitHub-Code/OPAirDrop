# kernel-ci — SM8650 / kiwi_v2 内核 CI

> 目录约定（用户要求）：
> - **`kernel-ci/` = 路线 A**（当前路线，OPAirDrop 自有驱动栈 + OnePlusOSS 6.1.118 92C）
> - **`kernel-ci/deprecat-a/` = 路线 A′**（houji 底座）参考 / 已弃用，仅手动 workflow

## A 路线（当前）

| 文件 | 作用 |
|---|---|
| `.github/workflows/kernel-a-sm8650.yml` | A workflow：拉 92C 树、铺 `kernel/source`、应用编号补丁、编 wonder/provider；artifact 前缀 `kernel-a-` |
| `kernel-ci/scripts/fetch-source.sh` | 拉 OnePlusOSS 三仓库（partial clone + sparse，支持 retry） |
| `kernel-ci/scripts/prepare-a.sh` | 铺 A 覆盖层 + 应用 11 个生效补丁（容错，输出报告） |
| `kernel-ci/scripts/gen-symvers-a.sh` | 用设备 stock 模块的 CRC 生成 `Module.symvers` |
| `kernel-ci/scripts/build-a.sh` | 编 `wonder.ko` / `opairshare_wonder_provider.ko`（qca 后续） |
| `kernel-ci/scripts/check-abi.sh` | 静态 ABI 校验（对照 `stock_abi.json`） |
| `kernel-ci/stock/stock_abi.json` | 设备 stock 符号表（imports 554 / vendor_imports 4119 / exports 278） |

快速本地验证：

```sh
bash kernel-ci/scripts/fetch-source.sh --dest src/a --branch oneplus/sm8650_v_15.0.0_oneplus_ace5
DEST=$PWD/src/a SRC=$PWD/kernel/source bash kernel-ci/scripts/prepare-a.sh
```

## A′ 路线（已弃用，参考）

见 [`deprecat-a/README.md`](deprecat-a/README.md)。对应 workflow：
`.github/workflows/kernel-sm8650.yml`（build 仅 `workflow_dispatch`）与
`.github/workflows/kernel-release.yml`。

## 通用脚本（共享）

| 文件 | 作用 |
|---|---|
| `kernel-ci/scripts/fetch-artifacts.sh` | 无 gh 时用 curl+REST 拉 artifact / 日志 |
| `kernel-ci/scripts/extract-stock-abi.sh` | 设备端提取 stock ABI |
| `kernel-ci/scripts/check-abi.sh` | 静态 ABI 校验 |

## workflow_dispatch（API）

`POST /repos/{owner}/{repo}/actions/workflows/{workflow_id}/dispatches` 需要 token 有
**Actions: write**（fine-grained）或 `repo`（classic）。用 `~/.config/opairdrop-gh-token`
测过：`GET /actions/workflows` 200，但 dispatch 是否成功取决于 token 的 Actions 权限
（本机未 POST，以免误触发；见本次报告）。
