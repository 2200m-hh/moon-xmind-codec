# 提交前检查清单

**目标**：发布/提交前冻结代码与材料，只做事实校对，不再扩功能。

**官方验收指南（2026-12-27）**：moonc ≥ `1.0.0-rc3`；验收前无需再提交任何表格；验收依据 2026-12-31 23:59 的 GitHub 仓库快照，2027 年 1 月第一周验收。

## 0. 官方验收 9 条对照

| # | 要求 | 状态 | 依据 |
| --- | --- | --- | --- |
| 1 | MoonBit 为主要实现语言，moonc ≥ `1.0.0-rc3` | 代码满足；已在 `v1.0.0-rc3+59b6157b9` 下通过全部检查；CI 默认安装最新工具链 | `src/*.mbt` 全为 MoonBit；`.github/workflows/ci.yml` 打印 `moon version --all` |
| 2 | GitHub 公开、提交记录清晰 | 通过 | `https://github.com/2200m-hh/moon-xmind-codec`（持续提交记录，最新提交以 GitHub 为准） |
| 3 | 源码结构清晰、能完成声明功能 | 通过 | `src/` 按 zip / archive / model / canonical / markdown / diff 拆分 |
| 4 | README：目标、安装、用法、示例、可复现 | 通过 | `README.md` 的「为什么做 / 安装 / 快速开始 / 已验证事实」 |
| 5 | CI 覆盖检查、构建、测试 | 通过 | `ci.yml`：`check` 三系统矩阵（Ubuntu/macOS/Windows）跑 check/build/test/fmt，`web-demo` job 跑链接、demo 一致性与浏览器 e2e |
| 6 | 至少一个可运行示例或最小样例 | 通过 | `README.md` 快速开始 5 条 `moon run`；`scripts/demo.sh` 离线演示；`web/` 最小 `wasm-gc` 浏览器示例 |
| 7 | 完整测试覆盖核心路径 | 通过 | `moon test --target all --deny-warn` 四个后端 53/53；`--release` 四个后端 53/53；Web 示例另有 `test_web.mjs` 端到端断言 |
| 8 | 发布到 mooncakes.io | 通过（2026-12-14） | `moon search moon-xmind-codec` 返回 `2200m-hh/moon-xmind-codec@0.1.0` |
| 9 | OSI 认可许可证 | 通过 | MIT（`LICENSE`、`moon.mod` 的 `license = "MIT"`） |

## 1. 代码与 CI

- [x] `moon check --deny-warn`
- [x] `moon build --target js --deny-warn`
- [x] `moon fmt --check`
- [x] `moon test --target js --deny-warn`（53/53）
- [x] `moon test --target all --deny-warn`（wasm / wasm-gc / js / native 均 53/53）
- [x] `moon test --target all --release --deny-warn`（四后端均 53/53）
- [x] `git diff --check`
- [x] `python scripts/stats.py`（3,011 / 2,459）
- [x] `python scripts/check_links.py`
- [x] `python3 scripts/make_web_samples.py --check`
- [x] `bash scripts/demo.sh` 可离线跑通且与 `docs/demo-output.txt` 逐字节一致
- [x] `bash scripts/test-web.sh`（Node wasm 直测 + 无头 Chrome/Chromium 端到端测试）
- [x] GitHub Actions 历史 run 通过；最新多系统矩阵 run 以 Actions 页实时结果为准
- [ ] 发布 tag（可选，建议 `v0.1.0`；由本人决定）

## 2. 材料

- [x] `README.md` 有安装、CLI、兼容矩阵入口、限制、许可证
- [x] `docs/COMPATIBILITY.md` 样本级矩阵
- [x] `docs/EVIDENCE.md` 声明→代码→测试→命令
- [x] `docs/DEMO.md` + `docs/demo-output.txt`
- [x] `docs/QA.md`
- [x] `docs/FACTS.md`（事实卡片）
- [x] 一页申报正文（已提交并通过初审，通知截图存档；正文不入仓库）
- [x] 验收前无需再提交表格或录屏（2026-12-27 官方验收指南：只看 2026-12-31 23:59 GitHub 仓库快照）
- [x] 报名表已提交并通过初审

## 3. 提交前最后一遍

```bash
cd moon-xmind-codec
python3 scripts/check_links.py
python3 scripts/stats.py
moon test --target all --deny-warn
bash scripts/demo.sh
git status --porcelain
```

要求：

- `git status` 干净；
- HEAD 与 `origin/main` 一致；
- README/正文/证据索引三处数字一致（53、2,459、3,011）；
- 不出现「首个/唯一/全版本兼容/保证获奖」。

## 4. 明确不做的

- 不扩成渲染器/桌面应用。
- 不为凑行数写空壳。
- 不在截止前改格式模型；只修事实错误与坏链。
- 不代写申报正文，不代报名。
