# 兼容矩阵

**快照日期**：2026-12-08
**范围**：只覆盖本仓库 `fixtures/` 中列出的样本与派生变体。未列出的 XMind 版本/工具输出**不等于不支持**，但也没有验证过；本项目不宣称「全版本兼容」。

## 1. 样本级矩阵

| 样本 | 来源/性质 | 格式 | `inspect` | `check` | `markdown` | `fingerprint` | 已验证字段 |
|---|---|---|---|---|---|---|---|
| `real-app-fixture.xmind` | XMind 26.02 真实应用包，`ivan-94/xmind-cli` MIT 夹具 | `content.json` + 占位 `content.xml` + metadata/manifest/thumbnail | PASS：1 sheet / 6 topic / depth 2 | PASS | PASS（有 loss） | PASS | 根主题、5 个子主题、sheet 标题 |
| `metadata.xmind` | 同上，MIT 夹具 | `content.json` | PASS：1 sheet / 3 topic | PASS | PASS | PASS | notes、labels、markers、href |
| `multiple-sheets.xmind` | 同上，MIT 夹具 | `content.json` | PASS：2 sheet / 4 topic | PASS | PASS | PASS | 多 sheet、sheet 标题 |
| `modern-relations.xmind` | 本项目手写合成样本 | `content.json` | PASS：1 sheet / 6 topic / 1 relationship | PASS | PASS（有 loss） | PASS | relationships、boundaries、summaries、summary children |
| `demo.xmind` | xmap 2.0 旧版真实包，`zhuifengshen/xmind` MIT | `content.xml` + `styles.xml` + `comments.xml` | PASS：2 sheet / 15 topic / depth 4 / 1 relationship | PASS | PASS（有 loss） | PASS（JSON 投影规范化指纹） | sheet、topic、attached/detached、labels、notes、markers、relationships |
| `minimal-deflate-9.xmind` 等 | 由 `minimal.xmind` 重新打包 | `content.json` | PASS | PASS | PASS | PASS | ZIP 压缩/成员/键序不影响指纹 |
| `minimal-diff.xmind` | 由 `minimal.xmind` 修改：删 Payment、加 Refund/Q3、加 note/relationship | `content.json` | PASS | PASS | PASS | PASS | `diff` 输出 5 处变化；用于演示「变化在哪」 |
| `invalid/traversal.xmind` | 手工恶意样本 | `content.json` + `../evil.txt` | 拒绝 | **FAIL（设计如此）** | 拒绝 | 拒绝 | 路径逃逸拒绝 |

## 2. 能力边界

### 已支持

- 现代 `content.json`：sheet 数组、`rootTopic`、`children.attached` / `detached` / `summary`、notes、labels、markers、href、boundaries、summaries、sheet-level relationships。
- 旧版 `content.xml`：sheet、topic、attached/detached、labels、notes、markers、relationships；统一投影到同一 `Topic` 模型。
- 格式识别：`content.json` 优先于 `content.xml`；两者并存时不会误判为旧版。
- 内容指纹：RFC 8785 风格 canonical JSON + SHA-256；现代版直接规范化 `content.json`，旧版先投影为统一 JSON 树再规范化，均与 ZIP 字节、成员集合、JSON 键序解耦。
- ZIP 安全：在 `Fpath` 归一化前检查原始成员名，拒绝绝对路径、盘符、反斜杠、冒号、控制字符、`.`/`..` 段、空段和尾随空格/点；限制成员数与解压大小；入库前扫描物理中央目录，要求物理条目数、EOCD 声明数、库解析唯一数三者一致，并校验本地头偏移与 compressed_size 的无符号物理边界，拒绝重复成员名与伪造 EOCD/压缩大小。
- 主题嵌套：现代 JSON 与旧版 XML 共用 512 层上限；超限返回错误，不进入递归转换。
- Markdown 导出/导入：`@id` / `@labels` / `@markers` / `@href` / `@note` / `@boundary` / `@summary` / `@relationship` 元数据行；导出打印 `# LOSS:`。
- `diff`：按 ID 对齐主题/关系，输出 `+` 新增、`-` 删除、`~` 字段变化；无差异退出 0，有差异退出 1。

### 未支持 / 未验证

- `styles.xml`、`comments.xml`、现代 `theme` / `extensions` 的语义保留：模型保留原始 JSON，但 Markdown 导出不保留。
- Markdown 对 summary child topics、嵌套 detached topics 的完整往返：导出以 loss 披露。
- 数字渲染已统一走 ECMAScript `ToString` 兼容路径，`1e21`/整数写法、`-0`/`0`、超 2^53 整数均指纹一致；极端次正规数（如 `5e-324`）未在样本中逐一验证。
- 重复成员名的**逐条定位**：当前会在报错中列出重复的名称（例如 `content.json`），但不给出它们在中央目录中的字节偏移或第几个条目。
- ZIP64、加密 ZIP、非 UTF-8 文件名、超大文件、损坏 ZIP 的系统性模糊测试。
- XMind 2020/2021/2022/2023 等其他版本、其他工具生成的包。

## 3. 复现命令

```bash
moon check --deny-warn
moon test --target js --deny-warn
moon run src/cmd --target js -- inspect fixtures/modern/real-app-fixture.xmind
moon run src/cmd --target js -- check fixtures/legacy/demo.xmind
moon run src/cmd --target js -- markdown fixtures/generated/modern-relations.xmind
moon run src/cmd --target js -- diff fixtures/modern/minimal.xmind fixtures/generated/minimal-diff.xmind
moon run src/cmd --target js -- check fixtures/invalid/traversal.xmind
```

预期关键输出：

```text
format=content.json members=6 sheets=1 topics=6 depth=2
check: PASS format=content.xml sheets=2 topics=15 relationships=1
check: FAIL ... unsafe member ../evil.txt: parent-directory segment
```

## 4. 结论

这是一个**有明确边界的格式工具**，不是「全版本 XMind 兼容层」。评审可以按上表逐项复核；未验证的部分已主动列出，不用「支持 XMind」这种笼统表述。
