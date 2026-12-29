# 兼容矩阵

**更新日期**：2026-12-29
**范围**：只覆盖本仓库 `fixtures/` 中列出的样本、派生变体，以及 `fixtures/external-corpus.json` 中固定的 19 个外部真实语料。未列出的 XMind 版本/工具输出**不等于不支持**，但也没有验证过；本项目不宣称「全版本兼容」。

## 1. 仓库样本级矩阵

| 样本 | 来源/性质 | 格式 | `check` | `export`（写回） | `markdown` | `fingerprint` | 已验证字段 |
|---|---|---|---|---|---|---|---|
| `modern/real-app-fixture.xmind` | XMind 26.02 真实应用包，`ivan-94/xmind-cli` MIT 夹具 | `content.json` + 占位 `content.xml` + metadata/manifest/thumbnail | PASS（1 sheet / 6 topic / depth 2） | PASS（1 sheet / 6 topic，4 成员：3 核心 + `Thumbnails/thumbnail.png`；剔除占位 `content.xml`） | PASS | PASS | 根主题、5 个子主题、sheet 标题、未知字段保留、缩略图资源保留 |
| `modern/metadata.xmind` | 同上 | `content.json` | PASS（1 sheet / 3 topic） | PASS（3 topic，指纹不变） | PASS | PASS | notes、labels、markers、href、image 字段（raw 保留） |
| `modern/multiple-sheets.xmind` | 同上 | `content.json`（2 sheet） | PASS | PASS（2 sheet） | PASS | PASS | 多 sheet、sheet 标题 |
| `generated/modern-relations.xmind` | 本项目手写合成 | `content.json` | PASS（1 sheet / 6 topic / 1 relationship）；`lint` PASS 0E/0W | PASS（1 sheet / 6 topic，指纹不变） | PASS（summary 子主题经 `@role: summary` 无损往返，无 LOSS） | PASS | relationships、boundaries、summaries、summary children |
| `generated/modern-lint-issues.xmind` | 本项目手写合成：重复标签、重复主题 id、越界边界、空标题、悬空关系 | `content.json` | PASS（1 sheet / 6 topic / 2 relationship）；`lint` **FAIL 3E/2W/5 条** | PASS（结构合法即可写回） | PASS（空标题占位，关系仅保留有效项） | PASS | Lint 规则 `duplicate-label` / `invalid-boundary-range` / `duplicate-topic-id` / `empty-title` / `dangling-relationship` |
| `legacy/demo.xmind` | xmap 2.0 旧版真实包，`zhuifengshen/xmind` MIT | `content.xml` + `styles.xml` + `comments.xml` | PASS（2 sheet / 15 topic / depth 4 / 1 relationship） | PASS（转为现代 `content.json`，2 sheet / 15 topic / 1 relationship） | PASS | PASS（JSON 投影规范化指纹） | sheet、topic、attached/detached/summary、缺省 type `<topics>`、callout（`children.callout` raw 保留写回）、`<position>` 坐标（demo.xmind 导出字节数由 1160 变为 1177，因写入了 detached 主题 position）、labels、纯文本 notes、markers、relationships（demo.xmind 不含上述新增字段，content.json digest 不变；导出 ZIP 为 1177 B（`0.7.3` 曾因 metadata 版本号压缩差异为 1176 B，`0.7.4` 下回到 1177 B，content.json 不变）） |
| `generated/minimal-*.xmind` 等 | 由 `minimal.xmind` 重新打包 | `content.json` | PASS | PASS（指纹不变） | PASS | PASS | ZIP 压缩/成员/键序不影响指纹 |
| `generated/minimal-diff.xmind` | 由 `minimal.xmind` 修改：删 Payment、加 Refund/Q3、加 note/relationship | `content.json` | PASS | PASS | PASS | PASS | `diff` 输出 5 处变化 |
| `generated/duplicate-*.xmind`（6 个） | 手写 JSON：同 id 主题/画布/关系的对齐样本 | `content.json` | PASS | PASS | PASS | PASS | 重复 id 按出现顺序对齐，只报告真实变化 |
| `invalid/traversal.xmind` 等 8 个 | 手工恶意/边界样本 | 见 `fixtures/README.md` | **FAIL（设计如此）** | **FAIL（干净错误，无输出）** | 拒绝 | 拒绝 | 路径逃逸、重复成员、伪造 EOCD/压缩大小、反斜杠、尾随空格、NUL、2000 层旧版 XML |

## 2. 固定外部真实语料（19 个）

来源与固定 commit、SHA-256、许可证见 [`fixtures/external-corpus.json`](../fixtures/external-corpus.json) 与 [`fixtures/README.md`](../fixtures/README.md)；`scripts/fetch_corpus.py` 按 SHA-256 校验下载到 `fixtures/corpus/`（不入库），`scripts/test_corpus.py` 对每个样本执行下列链路：

| 类别 | 数量 | 字节数 | 验证内容 |
|---|---:|---:|---|
| 现代 `content.json` | 8 | 489,632 | `check` PASS → `lint` → `export` → Python `zipfile` 校验成员/CRC/解压与源资源成员保留 → 与原始 `content.json` 逻辑 `diff: identical` → 二次导出字节一致 |
| 旧版 `content.xml` | 10 | 593,914 | 同上；旧版先统一投影再写回现代包，`diff: identical`；另用 Python `ElementTree` 独立直读源 `content.xml` 做全字段对账（标题、四类子桶顺序、labels、markers、href、position、notes.plain、notes.realHTML 文本与顺序、structureClass、branch、width、extensions、boundary、summary、relationship、sheet id/title 与 topic id 多重集），11 个纯旧版包全部 0 差异 |
| 恶意包（`xmind-cli-malformed`，18 B） | 1 | 18 | `check` 与 `export` 均返回退出码 1、干净 `error: ` 前缀、不产生半成品输出 |
| 合计 | 19 | 1,083,564 | SHA-256 全部校验通过；18 个有效样本往返零差异 |

语料来自 9 个公开仓库（`tobyqin/xmindparser`、`tobyqin/xmind2testlink`、`zhuifengshen/xmind`、`zhuifengshen/xmind2testcase`、`ivan-94/xmind-cli`、`sky-y/xmindoc`、`skyjjgw/xmind-to-html`、`libai4hao/xmind2obsidian`、`ryusui-hiro/document-svg`），许可证 18 个 MIT、1 个 MIT OR Apache-2.0；涵盖命名上对应 XMind Zen / Pro / 2026 时期的公开夹具、原生元素与文件结构样本、多画布/重复标题边界等。语料只证明上述样本可读写，不构成对所有版本的兼容承诺。

## 3. 能力边界

### 已支持

- **现代 `content.json`**：sheet 数组、`rootTopic`、`children.attached` / `detached` / `summary`、notes、labels、markers、href、boundaries、summaries、sheet-level relationships；未知 JSON 字段随 `raw` 保留。
- **旧版 `content.xml`**：sheet、topic、attached/detached/summary、缺省 `type` 的 `<topics>`（视为 attached）、callout（映射为现代 `children.callout` 随 `raw` 原样写回并参与 `diff`；`Topic::children()`/`topic_count()` 仍只统计 attached/detached/summary，与现代 `content.json` 行为一致）、`<position>` 坐标（`svg:x`/`svg:y` 数值映射为现代 `{"x": 数, "y": 数}`）、labels、`notes.plain` 纯文本备注、富文本 `<notes><html>`→`notes.realHTML.content`（`0.7.3` 起保留内层标签结构与文本顺序）、markers、relationships、`structure-class`→`structureClass`、`branch`→`branch`、数值 `<title width>`→`width`、`<extensions>`→`extensions`（topic 与 sheet）；统一投影到同一 `Topic` 模型。11 个纯旧版样本由 Python `ElementTree` 独立全字段对账（非自比 `diff`）零差异。未投影项：`<relationship><control-points>`（不猜形状，依据见下）、`style-id` 样式表解析、`styles.xml`/`comments.xml` 文件本体。`<control-points>` 深入核查结论（`0.7.4` 查证官方源码）：旧版 XML 属性为 `amount`/`angle`/`index`（极坐标语义），而 XMind 官方模型库 `xmindltd/xmind-model` 的 `src/models/relationship.ts` 注释明确写“control point type has two pattern `{x,y}` or `{amount,angle}`, we only use the first pattern now”，官方测试 `test/models/relationship.test.js` 实际值亦为像素偏移 `{x, y}`（如 `{"x":-42.55,"y":-287.12}`）；同时该库 `schemas/relationship.json` 却仍写 `angle`/`amount`，说明官方 Schema 与运行时代码本身不同步，且 `xmind-sdk-js` `model.ts` 中的 `Notes.html.paragraphs` 同样滞后于真实包的 `realHTML` 字符串。极坐标 `(amount, angle)` 到像素偏移 `(x, y)` 依赖关系两端点几何位置而非字段改名，因此在无真实转换规则与样本对照时保持不投影。参考（固定 commit）：`https://github.com/xmindltd/xmind-model/blob/0dc7482d5279715f77ac14cbe2771c44b0c8010b/test/models/relationship.test.js`、`https://github.com/xmindltd/xmind-model/blob/02d6a7f47f559a88e91acd0f75050aec43e67f22/src/models/relationship.ts`、`https://github.com/xmindltd/xmind-model/blob/0eea0a107e3b100c0285a7758481fc149ba1dca0/schemas/relationship.json`。
- **格式识别**：`content.json` 优先于 `content.xml`；两者并存时不会误判为旧版。
- **内容指纹**：RFC 8785 风格 canonical JSON + SHA-256；现代版直接规范化 `content.json`，旧版先投影为统一 JSON 树再规范化，均与 ZIP 字节、成员集合、JSON 键序解耦。
- **ZIP 安全**：在 `Fpath` 归一化前检查原始成员名，拒绝绝对路径、盘符、反斜杠、冒号、控制字符、`.`/`..` 段、空段和尾随空格/点；限制成员数（4,096）与解压大小（单成员 16 MiB、总计 64 MiB）；入库前扫描物理中央目录，要求物理条目数、EOCD 声明数、库解析唯一数三者一致，并校验本地头偏移与 `compressed_size` 的无符号物理边界，拒绝重复成员名与伪造 EOCD/压缩大小。
- **解压安全**：使用 core `compress/flate` 带输出预算的 `inflate_exact`，超过 16 MiB 在流式解码过程中中止（不先完整膨胀）；损坏的 Huffman/Deflate 流返回可读错误而不是 panic；随后校验 CRC-32。
- **主题嵌套**：现代 JSON、旧版 XML 与 Markdown 导入共用 512 层上限；超限返回错误，不进入递归转换。
- **Markdown 导出/导入**：`@id` / `@labels` / `@markers` / `@href` / `@note` / `@boundary` / `@summary` / `@relationship` 元数据行；支持 summary 子主题（`@role: summary`）、嵌套 detached（`@role: detached`）、根级 detached（`## Detached`）、多行/反斜杠备注转义；导出只对未知 JSON 字段等真正未表示的键打印 `# LOSS:`。
- **语义 Linter**：`lint_document` / `lint_bytes` / `lint_json` 与 CLI `lint`；Error 规则为 `duplicate-sheet-id` / `duplicate-topic-id` / `duplicate-relationship-id` / `dangling-relationship` / `dangling-summary-topic` / `invalid-boundary-range` / `invalid-summary-range`，Warning 规则为 `empty-title` / `duplicate-label`；`is_clean()` 只看 Error；报告含 sheet、topicId、path 与可读 message。
- **原生写回**：`to_xmind_bytes` / `Document::to_xmind_bytes` / `convert_xmind_bytes` / `Document::to_xmind_bytes_preserving` / `markdown_to_xmind_bytes`；输出现代 `.xmind`（ZIP 核心成员为 DEFLATE `content.json` + `metadata.json` + `manifest.json`，固定时间戳，跨后端字节确定；同一文档再导出为字节固定点）。`raw` 中的未知 JSON 字段保留；缺失的 topic/sheet id 生成确定性 SHA-256 派生 id。富文本备注 `notes.realHTML` / `html` / `ops` 在纯文本 `plain.content` 未变时原样保留（纯文本编辑后写 plain-only）；marker 对象按 `markerId` 复用，重排/删除 marker 不泄漏旧属性。
- **资源保留写回**：`convert_xmind_bytes` 与 `Document::to_xmind_bytes_preserving(original)` 从原包保留 `resources/`、`Thumbnails/`、`attachments/` 二进制资源成员（坏资产跳过），并以固定时间戳 DEFLATE 写入，同时登记在 `manifest.json` 的 `file-entries`；`to_xmind_bytes` 只写 3 个核心成员。
- **不可变 Builder**：`new_topic` / `with_*` / `add_child` / `add_detached` / `add_summary_child` / `add_boundary` / `add_summary` / `new_sheet` / `Sheet::add_relationship` / `new_document`，不修改原值并同步 `raw`。
- **`diff`（序列化完整性）**：按 ID 对齐主题/关系，输出 `+` 新增、`-` 删除、`~` 字段变化；检测子主题兄弟顺序、画布顺序、关系顺序、边界/概要字段（`title` / `range` / `topicId`）、未知 `raw` JSON 字段（含 `theme` / `style` 递归字段）、富文本备注 payload（`notes.realHTML` / `html` / `ops`）与 marker 额外属性；人类可读输出兼容旧行格式，`DiffReport::entries()` / `to_json_string()` 与 CLI `diff --json` 提供结构化条目（`kind/entity/sheet/topicId/path/field/before/after`）；无差异退出 0，有差异退出 1。`lint --json` 输出 `{ok,errors,warnings,issues:[...]}`。
- **`report_json`**：返回 `ok` / `check` / `format` / `members` / `sheets` / `topics` / `depth` / `relationships` / `digest` / `markdown` / `losses` / `lint` / `tree`（`lint` 结构 `{ok,errors,warnings,issues:[...]}`，坏包为 `{ok:false,error}`；`tree` 每画布 `id`、`title`、`root`、`relationships`；主题树含 `id/title/notes?/labels?/markers?/href?/boundaries?/summaries?/children/detached?/summaryChildren?`）。
- **浏览器演示**：`wasm-gc` 零外部 import，12 个导出（读入/分析/报告 + 当前文档导出 + Markdown 导出 + 语义修复 + 导出/错误字节读取）；均衡思维导图工作台（左右分支、折叠/展开、搜索高亮、缩放/适应、边界框、关系弧线/标签）、Lint 面板、节点详情、画布切换、关系列表、浏览器内 `.xmind`（保留资源）与独立 SVG 下载。

### 未支持 / 未验证

- **写回资源成员**：`to_xmind_bytes` / `markdown_to_xmind_bytes` 只输出 `content.json` / `metadata.json` / `manifest.json` 三个核心成员；需要保留图片与缩略图时用 `convert_xmind_bytes` 或 `Document::to_xmind_bytes_preserving(original)`。两者只保留 `resources/`、`Thumbnails/`、`attachments/` 下的文件成员，坏资产跳过；旧版 `styles.xml` / `comments.xml` / `Revisions/` 快照与占位旧 `content.xml` 仍不保留。
- **旧版格式升级的指纹变化**：`content.xml` 投影写回为现代 `content.json` 时结构发生格式升级，规范化指纹随之改变；`diff_documents` 比较逻辑内容为 0 差异，但指纹不跨格式相同。
- Markdown 对未知 JSON 字段（样式/主题/extensions 等）不做往返，导出以 `# LOSS:` 披露；多行备注、主题/画布标题（转义规则：换行写为 `\n`、回车写为 `\r`、反斜杠写为 `\\`）与标签/边界/概要/关系/href 均支持换行与分隔符转义往返（普通无转义标题字节不变）；注意旧版 `.md` 标题里若原本含字面 `\n` 两字符，重导入会被当作换行转义解码。
- 数字渲染统一走 ECMAScript `ToString` 兼容路径，`1e21`/整数写法、`-0`/`0`、超 2^53 整数均指纹一致；11,979 个边界与随机双精度样本（含 `5e-324` 次正规数）在 JS 与 native 后端对照 V8 `JSON.stringify` 差分 0 不一致，关键边界已固化为永久测试（不宣称 2^64 全位模式穷举）；孤立代理转义被解析器拒绝，无静默替换碰撞。
- 重复成员名不给出中央目录字节偏移（报错会列出重复的名称）。
- ZIP64、加密 ZIP、超大文件（> 64 MiB 解压）未覆盖；非 UTF-8（如 CP437 高位字节）成员文件名会被干净拒绝（exit 1，stderr 空、无 panic，不回退猜测 CP437 解码，因底层 `bobzhang/zip` 同样按 UTF-8 解码文件名），合法 UTF-8 非 ASCII 成员名（中文/重音字符）已实测通过。ZIP 头部一致性除既有校验外，`0.7.3` 起强制局部头文件名与中央目录一致、局部区间互不重叠且避开中央目录，并新增 2,000 例结构化变异 fuzz（1,800 畸形样本全拒、200 仅局部 method 差异样本按中央目录优先语义放行，与 Python `zipfile` 一致；0 panic、0 stderr、0 源码路径泄露）及 XXE 外部实体/超预算实体膨胀永久回归用例。
- 浏览器演示需要支持 Wasm-GC 的现代浏览器且经本地 HTTP 服务访问（非 `file://`）；`mooncakes.io` 上的 `0.2.0` 已包含语义 Linter、资源保留写回与均衡思维导图工作台能力（`0.1.0` 不含）；`fix` 自动修复为 `0.3.0` 新增能力、Markdown 完整往返与 Web 自动修复为 `0.4.0` 新增能力、序列化完整性 diff / `--json` 与富文本备注/marker 保真写回为 `0.5.0` 新增能力，富文本-only 备注保留与 `with_notes("")` 显式清除、同一主题重复 boundary/summary id 的 Lint/修复与预留全部原始 ID 的无碰撞改名（如已存在 `p~2` 时改为 `p~3`）为 `0.6.0` 新增能力，Markdown 元数据字段对 ` | ` / `, ` / 反斜杠 / 换行的转义与无损往返为 `0.7.0` 新增能力；`0.7.1` 发布可执行 README 与 Pages 在线工作台；`0.7.2` 补齐旧版 position/callout/缺省 type `<topics>`、Markdown 标题多行转义并将 canonical JSON 改为单一 `StringBuilder` 流式写出（大规模 `fingerprint`/`export` 恢复线性复杂度，可用 `python3 scripts/benchmark.py` 复现）；`0.7.3` 补齐旧版 `structureClass`/`branch`/`width`/`extensions`/`realHTML` 富文本备注投影与独立 ElementTree 全字段对账，并强化 ZIP 局部头文件名一致性/区间重叠校验、XXE 与实体展开预算安全回归；`0.7.4` 新增 `js`/`native`/`wasm-gc` 三端导出字节一致性 CI 门禁；`fix` 只做确定性保守修复（不自动补空标题，不改写无法无歧义修复的结构损坏）。
- 富文本备注仅在纯文本 `plain.content` 未变时原样保留；通过 `with_notes` 修改纯文本或从非纯文本摘要重建主题时写回 plain-only（清除旧 `realHTML` / `html` / `ops`），避免富文本与纯文本内容不一致。
- 自动修复 `fix` 在本仓库 lint 夹具与干净夹具上验证：lint fixture 3 Error + 2 Warning → `fix` 应用 4 项修复 → 0 Error + 1 Warning（仅 `empty-title`），修复后包用独立 Python `zipfile` 校验成员/内容/资源保留，二次 `fix` 字节不变。

## 4. 复现命令

```bash
moon check --target all --deny-warn
moon test --target all --deny-warn
moon test --target all --release --deny-warn
python3 scripts/test_export_cli.py
python3 scripts/test_fix_cli.py
python3 scripts/fetch_corpus.py && python3 scripts/test_corpus.py
python3 scripts/test_cross_backend.py
bash scripts/verify.sh
bash scripts/test-web.sh
python3 scripts/benchmark.py
```

关键输出示例：

```text
check: PASS format=content.xml sheets=2 topics=15 relationships=1
export: PASS format=content.json bytes=1177 members=3 sheets=2 topics=15 digest=74147ce990c99c44cdf494adb08160441eea5e88dad1b56448d73f9e80e65478
check: FAIL unsafe member ../evil.txt: parent-directory segment
lint: FAIL sheets=1 errors=3 warnings=2
fix: PASS applied=4 errors=3->0 warnings=2->1
corpus: PASS (19 pinned external samples, 18 valid round-tripped zero-diff with Python zipfile validation, 1 rejected cleanly, SHA-256 verified)
cross-backend: PASS (38 valid packages byte-identical across js/native/wasm-gc, metadata version=0.7.4, 9 invalid rejected on all 3, native fixed point verified)
```

## 5. 结论

这是一个**有明确边界的格式工具**，不是「全版本 XMind 兼容层」。评审可以按上表逐项复核；未验证与不保留的部分已主动列出，不用「支持 XMind」这种笼统表述。
