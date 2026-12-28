# 可核实事实清单（给申报人写正文用）

> 这是**事实卡片**，不是正文。正文请本人用自己的语言写；这里只列可以逐条核对的数字、命令和链接。

## 1. 一句话

`moon-xmind-codec` 用 MoonBit 读取/校验 `.xmind`，并用内容级指纹区分「ZIP 字节变了」和「导图内容变了」。

## 2. 已验证事实

| 事实 | 数字/输出 | 证据 |
|---|---|---|
| 真实现代包可读 | XMind 26.02 应用包；1 sheet / 6 topic / depth 2 | `inspect fixtures/modern/real-app-fixture.xmind` |
| 同内容不同 ZIP 指纹相同 | DEFLATE / STORED / 加成员 / 键序反转 → 同一 `e146142b...64b22` | `scripts/demo.sh` 第 2 段 |
| 改一个标题指纹变化 | `f7039b6f...87123` | `scripts/demo.sh` 第 3 段 |
| 结构差异可定位 | `diff: 5 change(s)`：删除 Payment，新增 Refund/Q3，notes 与 relationship 变化 | `diff_test.mbt`；`scripts/demo.sh` 第 3b 段 |
| 旧版 XML 可结构化解析 | 2 sheet / 15 topic / depth 4 / 1 relationship | `check fixtures/legacy/demo.xmind` |
| ZIP 路径逃逸被拒绝 | `parent-directory segment`，exit 1 | `check fixtures/invalid/traversal.xmind` |
| 原始 ZIP 名绕过被拒绝 | `backslash` / `trailing space or dot` / `control character`，exit 1 | `fixtures/invalid/raw-*.xmind` |
| 旧版深 XML 不栈溢出 | `legacy topic nesting depth exceeds limit 512`，exit 1 | `fixtures/invalid/legacy-deep-2000.xmind` |
| 关系/边界/概要可解析 | 6 topic / 1 relationship / 1 boundary / 1 summary | `modern-relations.xmind` |
| Markdown 往返有明确丢失项 | 4 条 round-trip 测试 + `# LOSS:` 输出 | `markdown_test.mbt` |
| 测试 | 53/53（四后端 debug 与 release 均 53/53） | `moon test --target all --deny-warn` |
| 有效非测试源码 | 2,459 行（原始 3,011） | `python scripts/stats.py` |
| 浏览器示例 | `wasm-gc` 零外部 import，7 个内置样本 + 文件选择/拖拽，端到端测试通过 | `web/`；`bash scripts/test-web.sh` |
| CI | 三系统矩阵 + `web-demo` 浏览器 e2e job；最新 run 以仓库 Actions 页为准 | GitHub Actions |

## 3. 可以安全写的句子

- 「当前覆盖 5 个真实/夹具样本、14 个派生变体与 8 个无效/边界样本。」
- 「内容指纹与 ZIP 压缩方式解耦；旧版 XML 先投影为统一 JSON 树后再计算，不直接哈希 XML 文本。」
- 「Markdown 导出会明确列出未知字段、summary child、嵌套 detached 等丢失项。」
- 「项目不宣称全版本兼容；未验证项写在兼容矩阵里。」

## 4. 不要写的句子

- 「首个 / 唯一 / 填补空白 / 官方支持 / 全版本兼容」。
- 「完全无损往返」——直接看 `# LOSS:`。
- 「有 N 个用户 / 被 N 个项目采用」——没有数据。
- 「保证获奖 / 保证通过验收」。

## 5. 可直接引用的链接

- 仓库：https://github.com/2200m-hh/moon-xmind-codec
- 兼容矩阵：`docs/COMPATIBILITY.md`
- 证据索引：`docs/EVIDENCE.md`
- 演示：`docs/DEMO.md`
- Q&A：`docs/QA.md`

## 6. 官方状态（2026-12-27）

- 报名表已提交并通过初审（通知截图存档）。
- 2026-12-27 官方验收指南：验收前无需再提交任何表格；验收依据 2026-12-31 23:59 的 GitHub 仓库快照，2027 年 1 月第一周验收。
- moonc 最低版本要求：`1.0.0-rc3`；本项目已在 `v1.0.0-rc3+59b6157b9` 下通过全部检查。
- 验收不要求录屏；`scripts/demo.sh` 可离线复现演示。
