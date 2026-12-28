# 真实需求 → 软件

> 官方十二月赛原文：「用 MoonBit 与 AI，把真实需求做成开源软件。」「使用 MoonBit 与 AI 编程工具，把一个真实需求做成可运行、可测试、可维护的软件项目。」（https://moonbitlang.github.io/Hackathon2026/ ，2026-12-08 抓取）
>
> 官方方向明确包含「工具库」「开发者工具」「CLI」；本项目属于这一类，不是渲染器或桌面应用。
>
> 2026-12-27 官方验收指南更新：moonc 不低于 1.0.0-rc3；验收前无需再提交任何表格；验收依据 2026-12-31 23:59 的 GitHub 仓库快照，2027 年 1 月第一周验收。

## 1. 需求是什么

**需求一句话**：开发者需要一个能在 MoonBit 工具链里读取 `.xmind`、判断内容是否真的变化、并能在 CI 里拦住危险/损坏包的工具。

拆成 4 个可验收的用户故事：

| 编号 | 用户故事 | 验收方式 |
|---|---|---|
| R1 | 作为开发者，我想读取 XMind 26.x 的 `content.json`，看到 sheet/topic/备注/标签等结构 | `inspect` 输出 sheet/topic/depth |
| R2 | 作为 CI 维护者，我想判断「重新导出/重新压缩后内容有没有变」，而不是比较文件哈希 | 同内容 5 种 ZIP 打包 → 同一指纹；改标题 → 不同指纹 |
| R3 | 作为旧版用户，我想读 xmap 2.0 的 `content.xml`，不想被「只支持新格式」挡在外面 | `check demo.xmind` → `PASS format=content.xml` |
| R4 | 作为自动化脚本，我想在遇到 `../` 路径逃逸或结构损坏时拿到非零退出码和具体原因 | `check traversal.xmind` → exit 1 + 成员名 |

> 需求来源说明：这些需求来自对真实 `.xmind` 包结构（现代 JSON / 旧版 XML）和开发者工作流（CI/归档/迁移）的观察，不是市场调研或虚构用户数据。

## 2. 「MoonBit 为主」是语言要求，不是平台要求

官方验收原文是：

> **「MoonBit 为主：以 MoonBit 作为项目主要实现语言。」**

它要求的是**项目主体代码用 MoonBit 写**，不是要求必须在 MoonBit365 云平台/IDE 里开发。验收看的是公开 GitHub 仓库里的 MoonBit 代码、README、测试和可复现示例。

MoonBit365 的定位是**赛事 Token / AI API 额度**：

- 初审通过后第二天发放价值 300 元的 MoonBit365 Token；
- 用报名表填写的 GitHub 账号注册 MoonBit365 领取；
- 在 AI 工具的 `Settings → Engine → API endpoint` 选择 `MoonBit 365` 使用赛事额度。

所以：

- 可以本地安装 MoonBit 工具链、在 GitHub 仓库开发；当前项目就是这样做的。
- MoonBit365 是**可选的 AI 额度/工具入口**，不是代码托管或验收平台。
- 不注册 MoonBit365 不影响「MoonBit 为主」的判定；但会影响 300 元 Token 的领取（如果符合领取条件）。

## 3. 软件形态

- **库**：`src/` 下的 MoonBit 包，供其他 MoonBit 程序调用。
- **CLI**：`src/cmd`，五个命令：`inspect` / `fingerprint` / `check` / `markdown` / `diff`。
- **可运行示例**：`fixtures/` 离线样本 + `scripts/demo.sh` + `web/` 最小 `wasm-gc` 浏览器示例（7 个内置样本 + 本地文件选择/拖拽）。
- **可维护性**：53 个库测试（四后端 debug/release）、多系统 CI 与浏览器 e2e job、`scripts/verify.sh`、`scripts/stats.py`、`scripts/check_links.py`、`scripts/test-web.sh`。

## 4. 和官方验收标准的对应（2026-12-27 版 9 条）

| 官方要求 | 本项目证据 |
|---|---|
| 1. MoonBit 为主，moonc ≥ `1.0.0-rc3` | 有效非测试源码 2,459 行（原始 3,011）；核心读写/指纹/模型/CLI/wasm 桥接均为 MoonBit；已在 `moonc v1.0.0-rc3+59b6157b9` 下通过 check/build/fmt/test |
| 2. GitHub 公开、提交记录清晰 | https://github.com/2200m-hh/moon-xmind-codec；持续提交记录 |
| 3. 源码结构清晰、完成声明功能 | `src/` 按 zip / archive / model / canonical / markdown / diff 拆分；5 个 CLI 命令可用 |
| 4. README 说明目标、安装、用法、示例、可复现 | `README.md`；快速开始与离线演示命令可复现 |
| 5. 使用 CI 并覆盖检查、构建、测试 | `.github/workflows/ci.yml`：`check`（Ubuntu/macOS/Windows 三系统矩阵：Check / Build all targets / Build wasm-gc release / Format / Test all targets debug & release / Diff hygiene）+ `web-demo`（链接、样本一致性、CLI demo 逐字节比对、浏览器 e2e） |
| 6. 至少一个可运行示例或最小样例 | `scripts/demo.sh` + `fixtures/` 样本 + README 快速开始 + `web/` 最小 `wasm-gc` 浏览器示例 |
| 7. 完整测试覆盖核心路径 | 53/53（wasm / wasm-gc / js / native 四后端 debug 与 release 均通过）+ `scripts/test-web.sh` 覆盖 Web 示例交互路径 |
| 8. 发布到 mooncakes.io | `2200m-hh/moon-xmind-codec@0.1.0`（`moon add 2200m-hh/moon-xmind-codec`） |
| 9. OSI 认可许可证；参考/移植合规 | 项目 MIT；第三方样本与依赖许可证见 `README.md` 与 `fixtures/README.md`；实现为原创，非移植 |

补充：AI 参与范围与本人负责范围见 `docs/AI-USAGE.md`。

## 5. 不做什么

- 不做脑图渲染器/桌面 GUI；官方方向允许工具库与 CLI，不需要扩成应用。
- 不宣称「全版本兼容」；只覆盖兼容矩阵里的样本。
- 不把 Markdown 往返说成无损；`# LOSS:` 明确列出丢失项。

## 6. 结论

这是一个**边界清晰的开发者工具**：需求（内容漂移检测/跨版本读取/CI 安全）→ 可运行 CLI + 库 → 测试/CI/证据。它符合官方「工具库/开发者工具」方向，而不是靠提示词生成一个演示页面。
