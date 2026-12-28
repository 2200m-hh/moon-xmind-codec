# 一页申报正文骨架

> **这不是申报正文，也不是代写稿。** 下面只是「段落顺序 + 必须出现的事实 + 证据链接」的骨架。请用你本人的语言改写、删减、核对；不要直接复制成正文。赛事若要求「非 AI 撰写」，以当次说明为准。

## 建议结构（一页以内）

### 1. 项目名与一句话（2 行）

- 项目名：`moon-xmind-codec`
- 一句话：**用 MoonBit 读取/校验 `.xmind`，并用内容级指纹区分「字节变了」和「内容变了」。**

### 2. 问题（2–3 句）

- `.xmind` 是 ZIP：现代版 `content.json`，旧版 `content.xml`；重打包/换工具会改变字节。
- 普通文件哈希无法判断内容是否真的变了；CI、同步、归档场景需要一个稳定的内容指纹。
- 现有工具多为 JS/Rust；截至 2026-12-08 的公开检索（Mooncakes + GitHub）未发现 MoonBit 原生的 `.xmind` 读写与校验库。

### 3. 做了什么（3 条，动词开头）

- 解析现代 `content.json` 与旧版 `content.xml`，统一到 Sheet/Topic 模型；保留未知 JSON 字段。
- 对逻辑文档做 RFC 8785 风格规范化 + SHA-256；与 ZIP 压缩、成员集合、JSON 键序解耦。
- 提供 `inspect` / `fingerprint` / `check` / `markdown` / `diff` CLI，以及 ZIP 路径安全拒绝策略。
- `diff` 补上「检测到变化之后，具体哪里变了」：新增/删除主题、标题/备注/标签/标记/关系变化。

### 4. 差异点（3 条，每条带证据）

| 差异 | 证据 |
|---|---|
| 内容指纹不是文件哈希：同内容 5 种 ZIP 打包指纹相同 | `docs/EVIDENCE.md` 指纹不变量 |
| 跨版本：现代 JSON + 旧版 XML 同一模型 | `fixtures/legacy/demo.xmind`，`check: PASS format=content.xml` |
| 往返有边界：Markdown 导出明确列 `# LOSS:` | `docs/DEMO.md` 第 6 步 |
| ZIP 安全：拒绝 `../` 逃逸，可接 CI 退出码 | `check: FAIL ... parent-directory segment` |

### 5. 验证（数字统一从这里取）

- 有效非测试源码：**2,459 行**（`scripts/stats.py`，去空行/注释，不含测试；原始 3,011 行）。
- 测试：**53/53**（wasm / wasm-gc / js / native 四后端 debug 与 release 均通过）。
- 示例：5 个 CLI 命令 + `scripts/demo.sh` 离线演示 + `web/` 最小 `wasm-gc` 浏览器示例。
- CI：GitHub Actions 三系统矩阵（Ubuntu/macOS/Windows）+ `web-demo` 浏览器端到端 job；最新 run 以仓库 Actions 页为准。
- 样本：5 个真实/夹具 + 14 个派生变体 + 8 个无效/边界样本；来源/许可证/SHA-256 见 `fixtures/README.md`。

### 6. 边界（主动写，不藏）

- 旧版 `content.xml` 先统一投影为 JSON 树再做内容指纹；样式、主题与评论不在指纹范围内。
- `styles.xml`、`comments.xml`、theme/extensions 不做语义保留；Markdown 会丢未知字段、summary child、嵌套 detached。
- 不宣称全版本兼容；只覆盖列出的样本。

### 7. AI 使用（如报名表要求）

- AI 用于代码草稿、测试补齐、文档整理；项目边界、样本选择、测试断言、发布决定由本人负责。
- 提交含 `Assisted-by: LLM` trailer；可逐条解释关键取舍。

### 8. 链接

- 仓库：https://github.com/2200m-hh/moon-xmind-codec
- 需求→软件：`docs/REQUIREMENTS.md`
- AI 使用说明：`docs/AI-USAGE.md`
- 兼容矩阵：`docs/COMPATIBILITY.md`
- 证据索引：`docs/EVIDENCE.md`
- 演示：`docs/DEMO.md`

## 写作检查

- [ ] 没有「首个/唯一/填补空白/官方支持/保证获奖」。
- [ ] 每个数字都能在 `docs/EVIDENCE.md` 找到生成方式。
- [ ] 没有虚构用户、下载量、商业客户。
- [ ] 主动写出至少 2 条限制。
- [ ] 一页以内；链接可点击；本人语言改写。
