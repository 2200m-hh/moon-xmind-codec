# AI 使用说明（可解释性）

> 官方验收要求原文：「AI 可解释：可以使用 AI 辅助，但目标、路径与质量必须由参赛者掌握。」
> 本文说明 AI 做了什么、本人负责什么、出过哪些错、如何修正。

## 1. AI 参与范围

- 代码草稿：ZIP/JSON 读取、主题树模型、旧版 XML 适配、Markdown 导出/导入、CLI 结构，以及验收展示补强的 `report_json` JSON 报告、`src/cmd/wasm` 零 import 桥接与 `web/` 最小演示页。
- 测试草稿：规范化指纹、ZIP 不变量、路径逃逸、旧版解析、Markdown 往返。
- 文档整理：README、兼容矩阵、证据索引、演示脚本、Q&A 草稿。

## 2. 本人负责范围

- 目标与边界：选 `.xmind` 而不是渲染器；只做开发者工具，不扩 GUI。
- 样本筛选：选用 MIT 的 `ivan-94/xmind-cli` 与 `zhuifengshen/xmind` 样本；拒绝许可证不明的样本。
- 关键取舍：放弃 `json-jcs` 依赖、改为自写 JCS；决定内容指纹而非文件哈希；决定路径安全拒绝策略；决定「Markdown 必须报告丢失」。
- 质量门：测试断言、CI、错误处理、限制披露；不接受「看起来能跑」但无证据的声明。
- 提交与发布：commit、推送、CI 修复、材料定稿。

## 3. AI 出错与修正记录

| 问题 | 怎么发现 | 怎么修正 |
|---|---|---|
| `json-jcs@0.1.0` 与当前编译器不兼容 | P0 实际编译失败，不是文档判断 | 移除依赖，改为 core JSON + 自写 JCS + `gmlewis/sha256@0.18.3` |
| CI 三次失败：runner 找不到依赖 | 看 GitHub Actions 日志，`moon check` 报 registry 依赖不存在 | 在 CI 加 `moon update`；run 47994649564 起全绿 |
| 文档行数写成 1,535/1,843 | `moon fmt` 后重算发现漂移 | 改为 1,929 有效 / 2,283 原始；新增 `scripts/stats.py` 单一来源 |
| 早期 Markdown 导出空 `@href:` 行 | 实际运行 `markdown` 看到 | 模型把空字符串视为 `None`，去掉噪声 |
| 早期 Markdown 导入不识别缩进子节点 | 4 个 round-trip 测试失败 | 解析前 `trim_start`，区分缩进与内容；29/29 通过 |

## 4. 如何证明「理解并负责」

答辩时能不看稿解释：

1. 为什么指纹要对 canonical JSON 而不是 ZIP 字节；`canonical.mbt` 的键排序/转义/数字规范化分别解决什么。
2. 为什么现代包可能同时有 `content.xml`，识别顺序为什么必须 JSON 优先。
3. 为什么 ZIP 路径安全要拒绝 `..`/绝对路径/盘符/反斜杠，而不是只靠解压库。
4. 为什么 Markdown 往返要输出 `# LOSS:`，哪些字段确实不可逆。
5. 为什么旧版 XML 指纹走统一 JSON 投影而非直接哈希 XML 文本（避免格式/属性顺序噪声）。

## 5. 不能说的话

- 不说「AI 全自动生成，所以很快」；官方明确「不是提示词比赛」。
- 不说「AI 写的，我不清楚」；关键模块必须能解释。
- 不把 AI 生成的测试数量当质量；测试断言和失败用例必须能说明。

## 6. 相关证据

- 提交 trailer：`Assisted-by: LLM`、`Signed-off-by: 王子豪`。
- 证据索引：`docs/EVIDENCE.md`。
- 需求映射：`docs/REQUIREMENTS.md`。
- 失败与修正：`docs/EVIDENCE.md` 第 5 节、本文件第 3 节。
