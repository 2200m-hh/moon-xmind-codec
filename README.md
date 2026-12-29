# moon-xmind-codec

[![ci](https://github.com/2200m-hh/moon-xmind-codec/actions/workflows/ci.yml/badge.svg)](https://github.com/2200m-hh/moon-xmind-codec/actions/workflows/ci.yml)
[![pages](https://github.com/2200m-hh/moon-xmind-codec/actions/workflows/pages.yml/badge.svg)](https://github.com/2200m-hh/moon-xmind-codec/actions/workflows/pages.yml)
[![license](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**用 MoonBit 编写的 `.xmind` 安全读写、校验与修复工具**：既读得进现代/旧版文件，也验得出内容是否真的变化、查得出语义错误、修得安全、写得回且不丢富文本与资源；同时提供 CLI、可嵌入的 MoonBit 库和零外部 import 的 `wasm-gc` 浏览器工作台。

> 当前版本 **0.7.4**，已发布到 mooncakes.io，可直接 `moon add 2200m-hh/moon-xmind-codec@0.7.4`。在线演示：<https://2200m-hh.github.io/moon-xmind-codec/>（每次推送 `main` 由 `pages.yml` 自动构建发布）。版本演进见[证据索引](docs/EVIDENCE.md)，兼容边界见[兼容矩阵](docs/COMPATIBILITY.md)。

## 解决什么问题

`.xmind` 不是普通 JSON：它是一个 ZIP 包，内部可能是现代版 `content.json` 或旧版 xmap 2.0 `content.xml`，还带有缩略图、附件、富文本备注、关系、边界与概要。开发者和 CI 常遇到四类真实问题：

| 真实痛点 | 这个项目怎么解决 |
|---|---|
| 重新压缩、换键序后文件哈希就变了，根本不知道内容变没变 | **规范化内容指纹**：对 RFC 8785 风格规范化 JSON 做 SHA-256，与 ZIP 压缩级别/成员/键序无关 |
| 收到的 `.xmind` 可能带路径穿越、压缩炸弹、损坏流，解压库不一定拦得住 | **安全读取**：解压前校验原始成员名与物理结构，按真实解出长度限制预算，错误返回可读信息而不是 panic |
| 自动化改写/修复容易丢富文本、未知字段、缩略图和附件 | **保真写回 + 完整性 diff**：未知 `raw` 字段原样保留，富文本备注/marker 属性按 ID 保留，`diff` 能定位到具体字段和顺序变化 |
| 改完不知道语义对不对，也不放心全自动修 | **语义 Lint + 确定性 fix + Markdown 往返**：重复 ID/悬空引用/非法范围可查可修；Markdown 往返明确报告 `# LOSS:` |

## 30 秒看到结果

```bash
git clone https://github.com/2200m-hh/moon-xmind-codec.git
cd moon-xmind-codec
moon update

# 1. 旧版 xmap 2.0 直接读
moon run src/cmd --target js -- check fixtures/legacy/demo.xmind
# check: PASS format=content.xml sheets=2 topics=15 relationships=1

# 2. 同一内容换 ZIP 压缩/成员/键序，指纹一致；改标题指纹立刻变
moon run src/cmd --target js -- fingerprint fixtures/generated/minimal-deflate-9.xmind
moon run src/cmd --target js -- fingerprint fixtures/generated/minimal-changed.xmind

# 3. 安全拒绝路径逃逸（退出码 1，CI 可直接用）
moon run src/cmd --target js -- check fixtures/invalid/traversal.xmind
# check: FAIL ... parent-directory segment

# 4. 语义检查 → 修复 → 复检 → 写回后内容 diff 为 identical
moon run src/cmd --target js -- lint fixtures/generated/modern-lint-issues.xmind
moon run src/cmd --target js -- fix fixtures/generated/modern-lint-issues.xmind /tmp/fixed.xmind

# 5. 一条命令跑完整本地门禁（检查/四后端测试/外部语料/CLI 端到端/demo 逐字节比对）
bash scripts/verify.sh
```

浏览器端到端见 [`docs/DEMO.md`](docs/DEMO.md)：`bash scripts/test-web.sh --screenshot` 会构建 `wasm-gc` 并在无头 Chromium 中验证均衡思维导图工作台、Lint 面板、一键修复与 `.xmind` / SVG 下载。

## 四个核心使用场景

1. **CI 内容漂移检测**：`fingerprint` 比较规范化内容而不是文件字节；`diff [--json]` 进一步告诉你是哪个主题、字段、顺序变了，无差异退出 0、有差异退出 1。
2. **不可信 `.xmind` 入库前检查**：`check` 拦截路径逃逸、重复成员名、伪造物理结构、压缩炸弹与损坏 DEFLATE；`lint` 再检查重复 ID、悬空关系/概要、非法边界范围与空标题。
3. **安全批量修复与格式迁移**：`fix` 只做确定性保守修复（预留全部原始 ID，避免改名覆盖；不编造空标题），同时保留未知字段与原包 `resources/` / `Thumbnails/` / `attachments/` 成员；`export` 支持旧版 XML / Markdown → 现代 `.xmind`。
4. **MoonBit 程序直接嵌入**：`moon add 2200m-hh/moon-xmind-codec@0.7.4` 后调用解析、指纹、diff、Lint、修复、Builder 与写回 API；同一套核心代码可编译到 wasm / wasm-gc / js / native，并驱动 `web/` 的纯本地浏览器演示。

## 为什么是 MoonBit

- **核心实现全部是 MoonBit**：ZIP 解析/写入、现代 JSON 与旧版 XML 模型、规范化指纹、Markdown 往返、diff、Lint、fix、CLI 和 `wasm-gc` 桥接都在 `src/`，不是外壳调用别的语言。
- **一套代码多后端可运行**：wasm、wasm-gc、js、native 四个后端 debug/release 全部通过 117 条测试（114 条 `.mbt` 测试 + `src/README.mbt.md` 中 3 个可执行 `mbt check` 示例块）；`web/xmind-codec.wasm` 零外部 JS import，可直接在浏览器里完成读取、修复和导出。
- **可复用的生态组件**：发布到 mooncakes.io，供其他 MoonBit 项目直接依赖；第三方依赖只用于通用底层（zip/xml/sha256/base64/x），XMind 语义与安全逻辑均为本项目实现。

## 功能一览

- **格式识别**：识别现代版 `content.json` 与旧版 `content.xml`（xmap 2.0）；两者并存时优先采用 JSON，避免把真实 XMind 包里的占位 `content.xml` 误判为旧版。
- **ZIP 安全校验**：在路径归一化之前检查中央目录原始成员名，拒绝绝对路径、盘符、反斜杠、冒号、控制字符、`.`/`..` 段、空段、Windows 尾随空格/点与重复成员名；要求「物理条目数 == EOCD 声明数 == 库解析唯一数」，并以无符号边界校验本地头偏移与 `compressed_size`。资源上限：最多 4,096 个成员、单成员解压 16 MiB、总解压 64 MiB。
- **受预算约束的流式解压**：使用 MoonBit core `compress/flate` 的带输出上限接口按真实解出长度拦截压缩炸弹（不采信头部声明大小），随后校验 CRC-32；损坏的 Huffman 流返回可读错误而不是 panic。
- **主题树模型**：Sheet / Topic / `children.attached` / `detached` / `summary`、备注、标签、标记、href、boundaries、summaries、sheet 级 relationships；未知 JSON 字段原样保留；现代 JSON 与旧版 XML 统一投影，共用 512 层嵌套上限（超限返回错误，不栈溢出）。
- **语义 Linter**：检查重复画布 / 主题 / 关系 id、同一主题内重复 boundary / summary id、悬空关系、悬空概要主题、非法边界与概要范围（Error），以及空标题与重复标签（Warning）；提供库 API、CLI `lint`（有 Error 退出 1）、`report_json.lint` 与 Web Lint 面板。
- **确定性语义自动修复**：`fix_document` / `fix_xmind_bytes` 与 CLI `fix` 只做无歧义的安全修复——重复 sheet/topic/relationship/boundary/summary id 的后续出现者改名为 `<id>~N`（首次保留原 id，关系与 summary 引用继续指向首次；改名前预留文档中全部原始 ID 并继续递增，已存在 `p~2` 时改为 `p~3`，不覆盖原本唯一的 ID）、重复 label 去重保序、删除悬空 relationship、删除越界 boundary、删除非法 summary range / 悬空 summary topic；`empty-title` 等 Warning 不自动编造文本；保留 `raw` 未知 JSON 字段和原包资源成员，修复报告逐条列出 `fixed[code] sheet=... target=...`。
- **确定性内容指纹**：RFC 8785 风格的规范化 JSON（键按 UTF-16 code unit 排序、ECMAScript `ToString` 兼容数字、保留 Unicode）再做 SHA-256；与 ZIP 压缩级别、成员集合、JSON 键序无关。
- **Markdown 双向转换**：保留 `@id` / `@labels` / `@markers` / `@href` / `@note` / `@boundary` / `@summary` / `@relationship` 元数据行；**summary 子主题、嵌套 detached、含换行/反斜杠/制表符的多行备注均可无损往返**（分别用 `@role: summary` / `@role: detached` / 转义单行 `@note:` 表示）；**元数据字段对分隔符与反斜杠/换行做转义**（`@boundary` / `@summary` / `@relationship` 字段转义 `|`、反斜杠、换行/回车，`@labels` / `@markers` 列表项额外转义逗号，`@href` 转义反斜杠与换行，解析时识别转义且兼容旧版未转义输出）；只有未知 JSON 字段等真正无法表示的键会以 `# LOSS:` 明确列出；富文本备注（`realHTML` / `html` / `ops`）单独给出“仅导出纯文本”的精确 loss 说明，不假装无损。
- **结构化 diff（序列化完整性）**：按 ID 对齐主题与关系，报告新增 / 删除 / 标题 / 备注 / 标签 / 标记 / 关系变化，并进一步检测子主题兄弟顺序、画布顺序、关系顺序、边界/概要字段（`title` / `range` / `topicId`）、未知 `raw` JSON 字段（含 `theme` / `style` 等递归字段）、富文本备注 payload（`notes.realHTML` / `html` / `ops` 等）以及 marker 额外属性变化；人类可读输出保持 `+` / `-` / `~` 行格式，`DiffReport::entries()` / `to_json_string()` 与 CLI `diff --json` 提供结构化条目。
- **原生 `.xmind` 写回与数据保真**：把解析后的文档（现代版、旧版，或 `from_markdown` 得到的文档）重新打包为现代 `content.json` 包（标准 ZIP + DEFLATE `content.json` + `manifest.json` + `metadata.json`）；同一文档导出字节确定且为固定点（再导出字节完全一致）。`convert_xmind_bytes` 与 `Document::to_xmind_bytes_preserving` 保留原包 `resources/`、`Thumbnails/`、`attachments/` 二进制资源成员，并写入 `manifest.json` 的 `file-entries`。写回时富文本备注（`notes.realHTML` / `html` / `ops` 等）在纯文本 `plain.content` 未变时原样保留；仅有富文本而无 `plain` 的备注在标题编辑、修复等写回中也不再丢失，`Topic::with_notes("")` 显式清除整个备注，`with_notes(新文本)` 写 plain-only 以免与旧富文本矛盾；marker 额外属性按 `markerId` 对齐复用，重排/删除 marker 不泄漏属性。
- **旧版 XML 字段补齐与 ZIP/XXE 安全纵深**：旧版 `structureClass` / `branch` / 数值 `width` / `extensions` / `notes.realHTML` 高保真投影并保留内层富文本标签；ZIP 强制局部头文件名与中央目录一致、局部数据区间互不重叠且避开中央目录；XML 不解析外部实体（防 XXE/SSRF），自定义实体展开受 256 KiB 文档级预算与深度 32 限制。
- **不可变 Builder**：纯 MoonBit 构造/编辑文档：`new_topic` / `with_*` / `add_child` / `add_detached` / `add_summary_child` / `add_boundary` / `add_summary` / `new_sheet` / `Sheet::add_relationship` / `new_document`。
- **CLI**：`inspect` / `fingerprint` / `check` / `markdown` / `diff` / `export` / `lint` / `fix`。
- **`report_json` 与 `wasm-gc` 演示**：一次输出检查结果、指纹、Markdown、丢失项、`lint` 与主题树 JSON；浏览器内纯本地运行，提供均衡思维导图工作台（折叠 / 搜索 / 缩放 / 边界框 / 关系连线 / 节点详情 / 画布切换）、Lint 面板、`.xmind` 与独立 SVG 下载。

## 安装

### 作为 MoonBit 库（mooncakes）

```bash
moon add 2200m-hh/moon-xmind-codec
```

> `mooncakes.io` 当前可检索到的发布版本为 `0.7.4`（与 0.7.3 一样包含旧版字段补齐、富文本 HTML 备注与 ZIP 局部头一致性加固，并新增 `js` / `native` / `wasm-gc` 三端导出字节一致性 CI 门禁，含 `metadata.json` 版本防旧构建校验）；也可按下节从源码构建。

在你的包目录 `moon.pkg` 中声明导入（默认包别名为连字符写法 `@moon-xmind-codec`）：

```moonbit
import {
  "2200m-hh/moon-xmind-codec",
}
```

随后在 `.mbt` 文件中调用（已在独立外部项目对 mooncakes `0.7.4` 以 `--deny-warn` 实测通过，`js` / `native` 后端均可运行）：

```moonbit
pub fn build_roundtrip() -> Int raise {
  let child = @moon-xmind-codec.new_topic("Child", id="c")
  let root = @moon-xmind-codec.new_topic("Root", id="r").add_child(child)
  let doc = @moon-xmind-codec.new_document([@moon-xmind-codec.new_sheet("Demo", root, id="s")])
  let bytes = @moon-xmind-codec.to_xmind_bytes(doc)
  match @moon-xmind-codec.load_document(bytes) {
    Ok(back) => back.sheets().length()
    Err(_) => -1
  }
}
```

> 注意：`to_xmind_bytes` 可能抛出错误（函数签名需标 `raise`），`load_document` 返回 `Result[Document, String]`，需用 `match` 或 `?` 处理。

### 从源码构建（仓库最新版本）

先安装 MoonBit 工具链（<https://www.moonbitlang.com/download>），要求 **moonc 不低于 `1.0.0-rc3`**（当前在 `moonc v1.0.0-rc3+59b6157b9`、`moon 0.1.20261218` 下验证；用 `moon version --all` 查看版本）；JS 后端需要 Node.js，浏览器测试需要 Node.js ≥ 22 与 Chrome/Chromium。

```bash
git clone https://github.com/2200m-hh/moon-xmind-codec.git
cd moon-xmind-codec
moon update
moon build --target js
node _build/js/debug/build/cmd/cmd.js check fixtures/legacy/demo.xmind
```

## 命令行使用

| 命令 | 作用 | 退出码 |
|---|---|---|
| `inspect <file.xmind>` | 输出格式、成员数、sheet/topic/depth/relationships 与指纹 | 成功 0，失败 1 |
| `fingerprint <file.xmind>` | 只输出规范化内容指纹 | 成功 0，失败 1 |
| `check <file.xmind>` | ZIP 安全 + 内容解析 + 主题树检查 | 成功 0，失败 1 |
| `markdown <file.xmind>` | 导出 Markdown（summary/detached/多行备注可往返）并逐条打印 `# LOSS:` | 成功 0，失败 1 |
| `diff [--json] <left.xmind> <right.xmind>` | 比较两份文档的完整序列化内容，输出 `+` / `-` / `~`；`--json` 输出 `{identical,count,changes:[...]}` | 无差异 0，有差异 1，失败 1 |
| `export <input.xmind\|input.md> <output.xmind>` | 原生写回：`.xmind`（现代/旧版）或 Markdown 转为现代 `.xmind`；自动保留 `resources/` / `Thumbnails/` / `attachments/` 资源成员 | 成功 0，失败 1 |
| `lint [--json] <file.xmind>` | 语义检查：重复 id、悬空关系/概要、非法范围、空标题、重复标签；`--json` 输出 `{ok,errors,warnings,issues:[...]}` | 无 Error（0）或仅 Warning（0），有 Error 或读包失败 1 |
| `fix <input.xmind> <output.xmind>` | 确定性语义自动修复：重复 id 后续改名、重复 label 去重、删除悬空关系/越界 boundary/非法 summary；保留未知字段与资源成员；打印 `fix: PASS/FAIL ...` 与逐条 `fixed[...]` | 修复后无 Error 且写出成功 0，仍有 Error 或读包/写出失败 1 |

`--help` / `-h` 打印 usage 并以退出码 0 结束；无参数、缺少操作数或未知子命令时打印 usage 并以退出码 2 结束；输入无法读取、格式非法或写出失败时打印单行 `error: ...` 原因。

```bash
moon run src/cmd --target js -- inspect fixtures/modern/real-app-fixture.xmind
moon run src/cmd --target js -- fingerprint fixtures/generated/minimal-changed.xmind
moon run src/cmd --target js -- check fixtures/legacy/demo.xmind
moon run src/cmd --target js -- markdown fixtures/generated/modern-relations.xmind
moon run src/cmd --target js -- diff fixtures/modern/minimal.xmind fixtures/generated/minimal-diff.xmind
moon run src/cmd --target js -- diff --json fixtures/modern/minimal.xmind fixtures/generated/minimal-diff.xmind
moon run src/cmd --target js -- export fixtures/legacy/demo.xmind /tmp/converted.xmind
moon run src/cmd --target js -- export path/to/notes.md /tmp/from-markdown.xmind
moon run src/cmd --target js -- lint fixtures/generated/modern-lint-issues.xmind
moon run src/cmd --target js -- lint fixtures/generated/modern-relations.xmind
moon run src/cmd --target js -- fix fixtures/generated/modern-lint-issues.xmind /tmp/fixed.xmind
```

示例输出（路径随机器变化）：

```text
path=fixtures/modern/real-app-fixture.xmind format=content.json members=6 sheets=1 topics=6 depth=2 relationships=0 digest=4c1d7c79ce99c3debf25a49874e5a22c054971335abc8fd88eff3ad06b955f66
f7039b6fb6d4fcb9fb2d546c41422ffbf7c75d59b2734757742a39c1ec087123
check: PASS format=content.xml sheets=2 topics=15 relationships=1
# Relations
@id: sheet-relations
@relationship: rel1 | a | b | A to B
- Root
  @id: root
...
diff: 5 change(s)
~ topic Roadmap / Roadmap / Q2 notes: (none) -> [Q2 notes for the diff demo.]
- topic Roadmap / Roadmap / Q2 / Payment
+ topic Roadmap / Roadmap / Q2 / Refund
+ topic Roadmap / Roadmap / Q3
+ relationship rel-q2-q3
export: PASS format=content.json bytes=1177 members=3 sheets=2 topics=15 digest=74147ce990c99c44cdf494adb08160441eea5e88dad1b56448d73f9e80e65478
lint: PASS sheets=1 errors=0 warnings=0
fix: PASS applied=4 errors=3->0 warnings=2->1
fixed[duplicate-label] sheet=Lint Demo target=root: removed duplicate label 'demo'
fixed[invalid-boundary-range] sheet=Lint Demo target=b-range: removed boundary: boundary 'b-range' range '(0,3)' is outside the valid child index range 0..=1
fixed[duplicate-topic-id] sheet=Lint Demo target=plan: renamed duplicate topic id 'plan' to 'plan~2'
fixed[dangling-relationship] sheet=Lint Demo target=rel-bad: removed relationship: end2Id 'ghost' does not match any topic
```

有语义问题时 `lint` 逐条列出 `warning[...]` / `error[...]`，首行汇总为 `lint: FAIL sheets=N errors=N warnings=N`，并以退出码 1 结束：参见 `fixtures/generated/modern-lint-issues.xmind`（3 个 Error、2 个 Warning）。对同一示例运行 `fix` 会把 4 个 Error/Warning 项自动修好（`errors=3->0 warnings=2->1`，仅剩需人工补标题的 `empty-title` Warning），再次 `lint` 为 `PASS`；对已修复包再运行 `fix` 输出字节完全不变。

恶意样本 `fixtures/invalid/traversal.xmind` 的 `check` 会以退出码 1 结束并提示 `check: FAIL unsafe member ../evil.txt: parent-directory segment`。

一键离线演示：`bash scripts/demo.sh`；完整输出留档在 [`docs/demo-output.txt`](docs/demo-output.txt)（CI 会逐字节比对两者一致）。

## 库 API 速览

库入口为 `src/lib.mbt`，完整公开接口见 `src/pkg.generated.mbti`。主要入口：

| 分类 | API（`@moon-xmind-codec.` 前缀） |
|---|---|
| 读取 / 校验 | `load_bytes`、`load_document`、`check_bytes`、`summary`、`fingerprint`、`fingerprint_json`、`canonical_digest`、`canonical_json` |
| 写回 / 转换 | `to_xmind_bytes`、`to_xmind_json`、`Document::to_xmind_bytes`、`Document::to_xmind_bytes_preserving`、`Document::to_xmind_json`、`document_to_xmind_bytes`、`markdown_to_xmind_bytes`、`convert_xmind_bytes` |
| 语义检查 | `lint_bytes`、`lint_document`、`lint_json`、`LintReport::to_string` / `to_json` / `is_clean` / `error_count` / `warning_count`、`LintIssue::to_string` |
| 语义自动修复 | `fix_document`、`fix_xmind_bytes`、`FixReport::to_string` / `to_json` / `actions` / `applied_count` / `changed` / `is_clean` / `before_errors` / `before_warnings` / `after_errors` / `after_warnings`、`FixAction::to_string` / `code` / `sheet` / `target` / `message` |
| Markdown | `to_markdown`、`from_markdown`、`markdown_to_xmind_bytes` |
| diff / 结构化差异 | `diff_documents`、`DiffReport::to_string` / `count` / `changes` / `entries` / `to_json` / `to_json_string`、`DiffChange::kind` / `entity` / `sheet` / `topic_id` / `path` / `field` / `before` / `after` / `to_json` |
| 构造编辑 | `new_topic`、`new_sheet`、`new_document`、`Topic::with_title` / `with_id` / `with_notes` / `with_href` / `with_labels` / `with_markers`、`Topic::add_child` / `add_detached` / `add_summary_child` / `add_boundary` / `add_summary`、`Sheet::with_title` / `with_root` / `add_relationship` |
| Web / 集成 | `report_json`（返回 `ok` / `check` / `format` / `members` / `sheets` / `topics` / `depth` / `relationships` / `digest` / `markdown` / `losses` / `lint` / `tree`） |

示意代码（Builder → 原生 `.xmind` → 检查与指纹）：

```moonbit
///|
fn build_demo() -> Unit raise {
  let child = @moon-xmind-codec.new_topic("Child A", id="a")
    .with_labels(["demo", "moonbit"])
    .with_notes("built with the immutable builder")
  let root = @moon-xmind-codec.new_topic("Root", id="root")
    .add_child(child)
    .add_boundary("(0,0)", "Group A", id="b1")
  let sheet = @moon-xmind-codec.new_sheet("Demo", root, id="sheet-1")
    .add_relationship("root", "a", "Root -> A", id="rel-1")
  let document = @moon-xmind-codec.new_document([sheet])
  let bytes = @moon-xmind-codec.to_xmind_bytes(document)
  let info = @moon-xmind-codec.load_bytes(bytes)
  println(@moon-xmind-codec.fingerprint(info))
  let report = @moon-xmind-codec.report_json(bytes)
  println(report)
}
```

单文件处理可用 `convert_xmind_bytes(bytes)`（`.xmind` → 现代 `.xmind`）或 `markdown_to_xmind_bytes(text)`（Markdown → `.xmind`），两者返回 `Result[Bytes, String]`，错误信息为可读原因且不包含编译器源码位置。

## 浏览器演示（wasm-gc）

**在线演示**：<https://2200m-hh.github.io/moon-xmind-codec/>（GitHub Pages，`gh-pages` 分支，由 `.github/workflows/pages.yml` 在每次推送 `main` 时自动构建 `wasm-opt -Oz` 产物并发布；已对线上 URL 实跑完整无头浏览器 E2E 通过）。

本地构建运行：`web/xmind-codec.wasm` 是编译产物（`scripts/build-web.sh` 默认经 `wasm-opt -Oz` 优化，0.7.4 优化后实测 268,437 B（约 262.1 KiB；与 0.7.3 相同，较 0.7.2 的 261,990 B 增加 6,447 B，来自旧版字段映射与非递归 HTML 序列化器）；离线无 binaryen 时回退未优化产物），均**零外部 import**，不入库。一条命令即可从源码构建并启动本地静态服务：

```bash
bash scripts/build-web.sh
python3 -m http.server 8765 -d web
# 浏览器打开 http://localhost:8765/
```

页面能力（全部在本地浏览器内计算，不上传文件、不请求外部资源）：

- 10 个内置离线样本：现代 JSON 基线、STORED 重打包、键序反转、修改标题、旧版 `content.xml`、关系/边界/概要、备注/标签/外链、语义 Lint 问题例子（3 Error + 2 Warning）、真实 XMind 应用包（含缩略图）、`../` 路径逃逸攻击包；
- 检查结果面板：PASS/FAIL、格式、ZIP 成员数、Sheets / Topics / 最大深度、关系数、规范化 SHA-256 指纹、`check` 详情、Markdown 只读导出与 `# LOSS:` 丢失报告；
- **语义 Lint 面板**：逐条展示 Error / Warning 的规则名、位置与说明，与结构检查分离（结构 PASS 但 lint 有 Error 时仍可导出）；无问题时显示 PASS；当存在可修复的语义问题（重复 sheet/topic/relationship id、重复 label、越界 boundary/summary、悬空 relationship/summary topic）时启用 **「自动修复并下载 .xmind」**：在浏览器内调用 `fix_xmind_bytes`，下载修复后的现代包并把当前工作台切换到修复后文档（`empty-title` 等 Warning 留给人工）；
- **均衡思维导图工作台**：主题按左右分支均衡排布（子主题 / 游离主题 `◇` / 概要主题 `◈` 不同配色与线型），初始自动适应画布宽度；支持节点折叠/展开（`−` / `+`）、标题/备注/标签/标记/外链搜索高亮与弱化、缩放（`−` / `+` / `适应` / 25%–250% 区间）、边界框与关系弧线/标签；多画布（sheet）标签切换，节点点击或键盘 Enter/Space 查看右侧详情（备注、标签、标记、外链、边界、概要），以及本画布关系列表；
- **浏览器内导出**：`导出当前文档 .xmind` 直接下载由 wasm 重新打包的现代包，并保留原包 `resources/` / `Thumbnails/` / `attachments/` 资源成员；`Markdown 编辑` 文本框可修改导出后的 Markdown，点击 `从 Markdown 导出 .xmind` 重新生成并下载 `.xmind`；`导出 SVG` 下载当前画布的独立矢量图（内嵌样式、标题、背景与关系/边界）；非法输入给出干净错误提示且不产生下载；
- 支持选择或拖拽自己的 `.xmind` 文件；所有来自卡片的文本通过 `textContent` 写入 DOM，避免不可信标题注入 HTML；
- 浏览器需支持 Wasm-GC（Chrome/Edge 119+、Firefox 120+、Safari 18.2+ 等现代版本）。`file://` 直接双击会被浏览器拦截 wasm 加载，请使用上方的 `http.server`。

从源码重新构建 `.wasm` 并运行自动化测试：

```bash
bash scripts/build-web.sh   # moon build --target wasm-gc --release 并生成 web/xmind-codec.wasm
bash scripts/test-web.sh    # 需要 Node.js >= 22 与 Chrome/Chromium：跑 wasm 直测 + 无头浏览器端到端测试
```

`scripts/test_web.mjs` 覆盖：零外部 import 断言；12 个 wasm 导出存在性；10 个内置样本报告、Lint 状态与主题树断言；每个有效样本的写回导出在 wasm 内重新分析后「指纹 / Markdown / 主题树 / 计数」保持一致且导出为字节固定点；路径逃逸包导出失败且不泄露源码位置；Markdown → `.xmind` 导出与空/非法 UTF-8 错误；鼠标与键盘选择节点、详情字段、画布切换（7→8 节点）、关系列表；均衡布局左右分支、边界框与关系弧线/标签、折叠/展开、搜索高亮/弱化、缩放（放大 / 缩小 / 适应）、Lint 面板逐条断言、SVG 下载内容校验；语义自动修复在 wasm 内验证 4 项修复、0 Error + 1 Warning、字节幂等与干净文档 0 修复；真实应用包导出保留 `Thumbnails/thumbnail.png` 且剔除 `content.xml`；文件选择上传、拖拽拒绝、Lint 面板「自动修复并下载」、`导出当前文档`、`从 Markdown 导出`、`导出 SVG` 与真实应用包导出共 5 条浏览器下载链路（下载文件回读校验）；页面零未捕获异常与零外部请求。

## 测试与质量门禁

```bash
moon check --target all --deny-warn
moon build --target all --deny-warn
moon fmt --check
moon test --target all --deny-warn
moon test --target all --release --deny-warn

bash scripts/verify.sh          # 本地完整门禁：链接、stats、样本新鲜度、CLI export/fix、外部语料、跨后端字节一致性、demo 逐字节比对
bash scripts/test-web.sh        # Node 直测 + Chromium 无头端到端（含自动修复下载）
python3 scripts/test_cross_backend.py  # js / native / wasm-gc 导出字节一致性硬门禁
python3 scripts/test_export_cli.py
python3 scripts/test_fix_cli.py
python3 scripts/fetch_corpus.py && python3 scripts/test_corpus.py
```

- **库与可执行 README 测试共 117 条**（2026-12-29 实测）：114 条 `.mbt` 单元/集成/属性测试 + `src/README.mbt.md` 中 3 个 `mbt check` 代码块（`moon.mod` 的 `readme` 指向该文件，既是 mooncakes 包页面 README，又被 `moon test` 实际编译执行），wasm / wasm-gc / js / native 四个后端 debug 与 `--release` 均通过。包含规范化 JSON / 数字边界（`canonical_test.mbt` 13 条：含 `5e-324` 次正规数与 `1e-6`/`1e21` 指数阈值精确向量、孤立代理拒绝、长字符串流式写出往返）、ZIP 安全与伪造结构、旧版 XML、关系边界概要、Markdown 往返与 loss 报告、完整 diff（10 条：新增/删除/备注/关系基础变化、子主题/画布/关系顺序、边界 title 与 summary topicId、未知 `raw` 字段、富文本备注、marker 属性、结构化 `entries()` 与 JSON；属性测试额外校验序列化差异必被 diff 捕获）、`report_json`、语义 Lint（10 条：含同一主题重复 boundary / summary id）、语义自动修复（5 条：含 `p` / `p~2` 同存时冲突避让为 `p~3`，以及重复 boundary / summary id 修复）、Markdown 完整往返（11 条：含 summary 子主题、嵌套 detached、多行/反斜杠备注、非法 `@role` 拒绝、富文本备注精确 loss、元数据分隔符/反斜杠/换行转义无损往返、主题/画布多行标题与字面反斜杠转义无损往返且普通标题字节不变）、写回往返与资源保留（13 条：含富文本-only 备注保留、`with_notes("")` 清除、改写覆盖、marker 重排/删除属性保真、修复后保留 `ops`、外部语料 export 保留 `realHTML` 且 diff 为 0）、旧版 XML 投影与富文本保留（`legacy_test.mbt` 6 条：position、缺省 type、callout、`structureClass`/`branch`/`width`/`extensions`/`realHTML` 投影往返、2,000 层 HTML 非递归序列化）、ZIP 局部头/区间重叠（`archive_test.mbt` 14 条）与 CLI 安全回归（`test_export_cli.py` 第 10 节：`../` 局部头名、区间重叠、同偏移别名、XXE 外部实体与超预算实体膨胀），以及纯 MoonBit 属性/fuzz 测试（`src/property_test.mbt` 8 条：SplitMix64 确定性 PRNG，随机完整特性 Builder 文档往返、随机完整特性 Markdown 往返、随机包变异与纯随机字节 fuzz 共 2 fixture × 120 轮、随机 JSON/Markdown 文本 fuzz、1500 层拒绝 / 512 层接受、513 层 JSON 拒绝、序列化差异必被 diff 捕获）。
- **CLI 写回端到端** `scripts/test_export_cli.py`（10 节）：独立用 Python `zipfile` 校验导出的现代包（成员、CRC、解压），往返 `diff: identical`；第 7 节验证 `resources/` / `Thumbnails/` / `attachments/` 资源成员与 `manifest.json` 保留；第 8 节验证 `lint` 子命令的成功 / 失败输出与退出码；第 9 节验证 `diff --json` / `lint --json` 机器可读输出与退出码、兄弟主题顺序变化被检测、富文本备注 payload 变化被检测；第 10 节验证 ZIP 局部头名不一致、区间重叠、同偏移别名、UTF-8 非 ASCII 成员正例、XXE 外部实体与超预算实体膨胀；以及损坏 DEFLATE 流、谎报大小、CRC 篡改、50 MB 压缩炸弹（`OutputLimitExceeded` 拦截）、路径逃逸与缺失文件等错误分支（均要求干净 stderr、无 panic、无源码位置泄露）。
- **CLI 自动修复端到端** `scripts/test_fix_cli.py`（7 节）：`lint` 失败退出 1 → `fix` 报告 `fix: PASS applied=4 errors=3->0 warnings=2->1` → 修复后 `lint` PASS（仅 1 个 `empty-title` Warning）→ 用独立 Python `zipfile` 校验输出：重复 topic id 后续改名为 `plan~2`、labels 去重为 `["demo"]`、越界 boundary 与悬空 relationship 删除 → 二次 `fix` 输出字节相同 → 真实应用包 `real-app-fixture.xmind` 保留 `Thumbnails/thumbnail.png` 与 manifest 记录 → usage / 缺文件 / 路径逃逸 / 写失败错误分支。
- **外部真实语料** `fixtures/external-corpus.json` + `scripts/fetch_corpus.py` + `scripts/test_corpus.py`：19 个来自 9 个公开仓库、固定 commit 的 `.xmind` 样本（18 个有效：8 个 `content.json`、10 个 `content.xml`；1 个恶意包），共 1,083,564 字节，按 SHA-256 校验下载到 `fixtures/corpus/`（gitignore）；每个有效样本依次通过 `check`、`lint`、`export`、Python `zipfile` CRC/解压与资源成员保留校验、与原始内容 `diff: identical`、二次导出字节一致；对 `content.json` 样本还由独立 Python 函数逐主题路径比对导出前后的 `notes`（含 `realHTML` / `html` / `ops`）与 `markers` 对象完全相等；无效样本被干净拒绝。
- **CI**（`.github/workflows/ci.yml`）：`check` job 在 Ubuntu / macOS / Windows 三系统上执行 check / build all / build wasm-gc release / fmt / test all debug 与 release / `git diff --check`；`web-demo` job 执行链接检查、stats、内置样本新鲜度、CLI export 端到端、CLI fix 端到端、外部语料往返、离线 demo 输出逐字节比对、跨后端导出字节一致性（`test_cross_backend.py`）与真实 Chrome 无头浏览器测试。

## 已验证事实（2026-12-29）

- 4 个现代样本的 MoonBit 指纹与 Python `json.dumps(sort_keys=True, separators=(',', ':'), ensure_ascii=False)` + SHA-256 参考实现逐字节一致。
- 同一 `content.json` 分别用 DEFLATE level 1/9、STORED、增加 `metadata.json` 成员、反转 JSON 键序重新打包，指纹均为 `e146142bf5c03df7a5e814ba48d4a693513367300ca30b1ae067ae54a4b64b22`；改一个根主题标题后变为 `f7039b6fb6d4fcb9fb2d546c41422ffbf7c75d59b2734757742a39c1ec087123`。
- 旧版 `fixtures/legacy/demo.xmind` 解析为 2 sheet / 15 topic / depth 4 / 1 relationship；导出为现代包后字节数 1,177（`0.7.4` 版本号写入 `metadata.json` 后压缩字节恰好回到与 `0.7.2` 相同的 1,177；`0.7.3` 时曾为 1,176），重新 `check` 为 `content.json` 且 `topics=15 relationships=1`。
- 19 个外部固定语料样本：18 个有效样本全部完成 `check` → `export` → Python `zipfile` 校验 → `diff: identical` → 二次导出字节一致；1 个无效样本被拒绝并返回干净错误。
- 写回使用 MoonBit core `compress/flate` 的 DEFLATE 压缩 + 显式 CRC-32，写出的包经 Python `zipfile` 与 `unzip -t` 独立测试可解压且 CRC 正确；同一文档两次导出字节完全一致，导出再导出为固定点。
- 损坏 DEFLATE 流 fuzz（300 个破坏样本）0 崩溃、0 源码位置泄露；谎报声明大小 1024、实际解压 50,000,000 字节的压缩炸弹被 `OutputLimitExceeded(limit=16777216, ...)` 在约 140 ms 内拦截。
- 语义 Lint 示例 `fixtures/generated/modern-lint-issues.xmind` 结构检查 PASS（1 sheet / 6 topics），Lint 报告 3 Error + 2 Warning（`duplicate-label`、`invalid-boundary-range`、`duplicate-topic-id`、`empty-title`、`dangling-relationship`）；真实应用包 `real-app-fixture.xmind` 导出后为 4 成员（3 个核心成员 + `Thumbnails/thumbnail.png`），不再包含占位 `content.xml`。
- 行数（`python3 scripts/stats.py`）：非测试源文件 17 个，原始 7,284 行；去空行/注释严格口径 **6,128 行**。
- Markdown 元数据转义：含 `A | B` 的边界/关系标题、含 `, ` / `|` / 反斜杠 / 换行的 labels 与 markers、含 `|` / 反斜杠 / 换行的 href、含 `|` 的 id，导出再导入 `diff_documents` 为 0 条变化且再次导出 Markdown 字节一致；原有 `docs/demo-output.txt` 逐字节不变（普通字段不加多余转义）。
- 富文本-only 备注与无碰撞修复：内联包仅含 `notes.ops`（无 `plain`）时导出仍保留 `ops`，`with_title` 编辑后仍保留；`with_notes("")` 后 `notes` 键完全消失；`with_notes("plain only")` 后 `ops` 被替换为 plain-only。重复 `p` 且原文档已含 `p~2` 时修复为 `p~3`（sheet/relationship/boundary/summary 同规则），修复后 lint Error 5→0；Lint 对重复 boundary / summary id 各报 1 个 Error。
- 富文本备注与 marker 保真：对 `xmindparser-2026.xmind` 执行 `export` 后，Python 解析 `content.json` 断言 `notes` 对象（含 `realHTML`）与源包 deep-equal；与原始内容 `diff: identical`（0 条变化、exit 0）。`write_test.mbt` 覆盖纯文本标题编辑保留 `realHTML`、`with_notes` 改纯文本后清为 plain-only、marker 重排保留各自属性、删除 marker 不泄漏旧属性、`fix` 后保留 `ops`、真实语料 export 后 `realHTML` 仍在且 diff 为 0。
- 完整 diff：`minimal` vs `minimal-diff` 人类可读输出仍为 5 条变化；`diff --json` 为 `{identical:false,count:5,changes:[...]}`（含 `entity` / `field` / `topicId` / `before` / `after`）；`lint --json` 输出 `{ok:false,errors:3,warnings:2,issues:[...]}` 并以 1 退出；兄弟主题顺序变化、富文本 `notes.realHTML.content` 变化均由 CLI `diff --json` 检出（exit 1）。
- 自动修复实测：`fix fixtures/generated/modern-lint-issues.xmind /tmp/fixed.xmind` 输出 `fix: PASS applied=4 errors=3->0 warnings=2->1`（重复 label、非法 boundary range、重复 topic id、悬空 relationship 四项）；修复后 `lint` 为 `PASS errors=0 warnings=1`（仅剩 `empty-title`）；对已修复包再运行 `fix` 字节不变。
- 浏览器端到端：wasm 直测 + Chromium 无头浏览器 10 样本、均衡思维导图（左右分支 / 边界框 / 关系弧线）、折叠 / 搜索 / 缩放、Lint 面板、自动修复按钮、页面详情/画布切换/关系列表、5 条真实下载（`.xmind` ×4 + `.svg`）、上传与拖拽全部通过；零异常、零外部请求。
- Markdown 完整往返：`modern-relations.xmind` 的 summary 子主题经 `@role: summary` 导出再导入后指纹/diff 一致且无 `# LOSS:`；新增单测覆盖 summary 子主题、根级与嵌套 detached、含 `\n` / `\\` / `\t` 的多行备注和非法 `@role` 拒绝；属性测试改为随机完整特性文档（含 summary/detached/多行备注）Markdown 与 `.xmind` 往返零差异。

- 跨后端导出字节一致性：`scripts/test_cross_backend.py` 强制重新构建 `js` / `native` release CLI 与 `wasm-opt -Oz` 后的 `wasm-gc`，对 38 个有效包（18 个外部语料 + 20 个内置/生成有效样本）三路 `export` 产物逐字节完全一致，9 个无效包三路一致拒绝；并断言三端导出包 `metadata.json` 的 `creator.version` 均等于 `moon.mod` 版本（防旧构建缓存假一致），native 二次导出为字节固定点。
- 干净 clone 与外部依赖复现：按 README「30 秒看到结果」从公开仓库新克隆后逐条执行命令，旧版读取、指纹一致/变化、路径逃逸 exit 1、`lint` exit 1 → `fix` exit 0 → 复检 `PASS errors=0 warnings=1` 全部符合预期；新建外部 MoonBit 项目并 `moon add 2200m-hh/moon-xmind-codec@0.7.4` 后调用 Builder API 编译运行，`moon check --target js,native --deny-warn` 无警告通过，`js` / `native` 后端运行均输出 `roundtrip sheets=1 ver=0.7.4`。

## 已知限制

- 数字渲染走 ECMAScript `ToString` 兼容路径：`1e21`/`1000000000000000000000`、`-0`/`0`、超 2^53 整数等价写法指纹一致；已对 11,979 个边界与随机 IEEE-754 双精度数（含 `5e-324` 次正规数、`1e-6`/`1e21` 阈值）在 JS 与 native 后端对照 V8 `JSON.stringify` 差分验证为 **0 不一致**，并已把关键边界固化为跨后端回归测试（这不是对所有 2^64 位模式的数学穷举证明）。孤立代理转义（如 `\uD800`）被 `@json.parse` 直接拒绝，不会静默替换成 U+FFFD 造成指纹碰撞。
- 旧版 `content.xml` 已结构化解析并生成内容指纹，支持 sheet、attached/detached/summary 子树、缺省 `type` 的 `<topics>`（按 attached 处理）、`callout`（写入 `children.callout` 并随 `raw` 写回/参与 diff，但 `Topic::children()`/`topic_count()` 仅统计 attached/detached/summary）、自由主题 `<position>` 数值坐标、labels、纯文本 `<notes><plain>` notes、markers、relationships，以及 `0.7.3` 新增的 `structure-class`→`structureClass`、`branch`→`branch`、数值型 `<title width="...">`→`width`（非数值忽略）、`<extensions>`→`extensions`（topic 与 sheet 均投影，保留 provider 与 `<content>` 子项 `name`/`content`）、富文本 `<notes><html>`→`notes.realHTML.content`（非递归生成显式配对、属性字典序排序并转义的 HTML 字符串；保留内层标签与 `style-id` 属性文本，无 `<plain>` 仅有富文本备注时写回也不丢；导出 Markdown 时按既有规则给出精确 `# LOSS` 富文本样式提示）。
  独立验证不依赖我们自己的 `diff`：`scripts/test_corpus.py` 用 Python 标准库 `xml.etree.ElementTree` 直接解析源 `content.xml`，与导出包 `content.json` 逐字段对账。11 个有效纯旧版包（10 个外部语料 + 内置 `legacy/demo.xmind`）实测 **0 差异**：284 topic、14 sheet、18 纯文本备注、15 富文本 HTML 备注（文本内容与顺序一致）、5 labels、22 markers、3 relationship、6 position、10 `structureClass`、11 `branch`、5 数值 `width`、6 extension、1 boundary、2 summary、10 `href` 全部一致，且每个 topic 的四类子节点桶与顺序序列完全一致。
- **旧版明确未投影项（客观边界，不伪造形状）**：① `styles.xml` 与 `comments.xml` 文件本体不写入现代包；`style-id` 引用未解析为内联样式对象（`style-id` 仅作为 HTML 字符串内的属性名随 `realHTML.content` 文本保留），主题/样式表视觉样式会丢失。② 旧版 `<relationship>` 下的 `<control-points>`（属性为 `amount` / `angle` / `index`）暂不映射为现代 `controlPoints`：旧版 XML 是极坐标参数（`amount` / `angle` / `index`），而官方模型库 `xmindltd/xmind-model` 的 `src/models/relationship.ts` 注释明确写现代实际只使用像素坐标 `{x, y}`（官方测试数据亦为 `{"x": -42.55, "y": -287.12}` 这类值），其 `schemas/relationship.json` 却仍写 `angle`/`amount`，官方 Schema 与实现自身不同步；极坐标到像素偏移需要关系两端点几何位置参与换算而非字段改名，且我们收集的全部现代真实样本 `content.json` 中 `controlPoints` 出现 **0 次**（固定 commit 源码链接见 [`docs/COMPATIBILITY.md`](docs/COMPATIBILITY.md)），故宁可如实披露未投影也不猜造结构；relationship 的 `id` / `end1Id` / `end2Id` / `title` 均保留。关系数共 3 个（其中 1 个含 `<control-points>`）。
- 写回产出统一为现代 `content.json` 包（固定时间戳，保证跨后端字节确定）。`to_xmind_bytes` / `markdown_to_xmind_bytes` 只写 `content.json`、`metadata.json`、`manifest.json` 三个核心成员；`convert_xmind_bytes` 与 `Document::to_xmind_bytes_preserving(original)` 会保留 `original` 包中的 `resources/`、`Thumbnails/`、`attachments/` 二进制资源成员并登记进 `manifest.json`。旧版 `styles.xml`、`comments.xml`、`Revisions/` 快照与占位旧 `content.xml` 不保留；`raw` 未知 JSON 字段（如样式对象）随 `content.json` 保留；`to_xmind_bytes` 直接调用时不会自动复制资源。富文本备注在纯文本 `plain.content` 未变时原样保留，仅含 `realHTML` / `html` / `ops` 而无 `plain` 的备注在标题编辑或修复写回时也保留；调用 `Topic::with_notes("")` 显式清除备注，`with_notes(新文本)` 写 plain-only（不保留旧 `realHTML` / `html` / `ops`），以免富文本与纯文本内容矛盾。
- Markdown 往返不保留未知 JSON 字段（如样式/主题对象），导出时会以 `# LOSS:` 明确列出；summary 子主题、嵌套 detached（`@role:`）与多行备注（`\n` / `\r` / `\\` 转义）均已支持无损往返，根级 detached 由 `## Detached` 表示。边界/概要/关系字段、标签/标记、href 以及主题/画布标题均已支持转义无损往返：标题只对反斜杠、`\n`、`\r` 转义（不对 `|` 转义，避免分隔符歧义），普通不含反斜杠/换行的标题导出与旧版逐字节一致；旧版未转义元数据字段保持兼容解析，但旧版 `.md` 若标题中本就含字面两字符 `\n` 或 `\\`，按新转义约定解析时会被解码（与 `0.7.0` 元数据字段同一约定）。
- ZIP 安全在归一化前检查原始成员名并做物理结构校验，同时校验局部文件头与中央目录一致性：局部头文件名必须与中央目录完全一致（堵住只在局部头藏 `../` 的错位绕过），局部数据区间两两不重叠且不覆盖中央目录，中央目录起止与步进用 UInt64 边界防 32 位回绕。2,000 例结构化 ZIP 畸形变异 fuzz 实测：1,800 个局部头名/extra 长度/偏移重叠/EOCD 篡改/截断样本 100% 干净拒绝（exit 1），其余 200 个仅改局部头压缩方式字段的样本按中央目录优先语义接受（与 Python `zipfile` 一致），全程 **0 panic、0 stderr 输出、0 源码内部路径泄露**；这些回归已固化进 `test_export_cli.py` 第 10 节和四后端 `archive_test.mbt`。
- XML 解析安全：底层 `Milky2018/xml` 不解析外部实体（`<!ENTITY ... SYSTEM "file:///...">` 与 `SYSTEM "http://..."` 均以 `undefined entity reference` 干净拒绝，无文件读取与网络外联，无残留输出文件），内部自定义实体受文档级 **262,144 字符展开预算**与 **深度 32** 上限约束（实测 10 倍 5 层链约 180 KB 文本可正常导出，10 倍 6 层链约 1.8 MB 文本在 256 KiB 预算处被 `entity expansion limit exceeded` 拒绝，exit 1 且不产生输出文件）。CP437 等非 UTF-8 编码的成员文件名会被干净拒绝（`encoding/utf8: malformed UTF-8 input`，exit 1、stderr 为空、无 panic），不做 CP437 猜测解码（底层 `bobzhang/zip` 成员读取同样要求 UTF-8 名）；合法 UTF-8 非 ASCII 成员名（如 `extra-utf8-café-中文.txt`）已实测正常读取通过。
- 主题嵌套上限 512 层；Markdown 导入同样前置拦截超深缩进（512 层上限，1500 层返回错误而非栈溢出）。
- 性能基准可复现：`python3 scripts/benchmark.py` 自动生成 2k/4k/8k/16k 主题 `.xmind` 并用 native CLI 实测 `fingerprint`/`export`（native `canonical` 写出由逐子串拼接改为单一 `StringBuilder` 流式递归，消除 O(n²) 字符串拷贝；16k 主题 1.98 MB JSON 本机实测 `fingerprint` 最优 3 次由 2,290.8 ms 降至约 104 ms，`export` 由 4,111.7 ms 降至约 333–346 ms，输出字节与规范指纹完全不变）。
- 兼容性结论基于仓库样本与 19 个固定外部语料，不声称覆盖所有 XMind 版本或全部特性。
- 浏览器演示需要支持 Wasm-GC 的现代浏览器，并通过本地 HTTP 服务访问（非 `file://`）；`mooncakes.io` 上的 `0.2.0` 已包含语义 Linter、资源保留写回、CLI `lint` 与均衡思维导图工作台能力（`0.1.0` 不含）；`fix` 为 `0.3.0` 新增能力，Markdown 完整往返与 Web 自动修复为 `0.4.0` 新增能力，序列化完整性 diff / `--json` 与富文本备注/marker 保真为 `0.5.0` 新增能力，富文本-only 备注保留与显式清除、重复 boundary/summary id 的 Lint/修复及无碰撞 ID 重命名为 `0.6.0` 新增能力，Markdown 元数据特殊字符转义与无损往返为 `0.7.0` 新增能力，可执行 README、wasm-opt 与 Pages 工作台为 `0.7.1` 内容，旧版 position/callout/缺省 type 补齐、Markdown 多行标题转义与规范化 JSON 流式写出提速为 `0.7.2` 新增能力；旧版 `structureClass`/`branch`/`width`/`extensions`/`realHTML` 补齐、ZIP 局部头一致性校验与独立 ElementTree 全字段对账为 `0.7.3` 新增能力；跨后端导出字节一致性门禁为 `0.7.4` 新增保障。
- `fix` 只做确定性保守修复，不猜测用户意图：`empty-title` 不自动补标题；重复 id 改名策略固定为首次保留原名、后续加 `~N`，并预留文档全部原始 ID（若 `~N` 已被任意原始 ID 占用则继续递增，直到唯一）；不修复缺失字段或损坏 ZIP；修复后仍存在无法自动消除的 Error 时 CLI 退出 1。

## 材料

- [文档索引](docs/README.md)
- [兼容矩阵](docs/COMPATIBILITY.md)：样本级支持 / 未支持 / 未验证边界。
- [证据索引](docs/EVIDENCE.md)：每条声明 → 代码 → 测试 → 命令与实测记录。
- [AI 使用说明](docs/AI-USAGE.md)：AI 参与范围、参赛者负责的目标/取舍/质量门，以及出错与修正记录。
- [四分钟演示](docs/DEMO.md) 与离线输出 [`docs/demo-output.txt`](docs/demo-output.txt)。
- [样本说明](fixtures/README.md)：仓库夹具来源与许可证、派生变体，以及 [`fixtures/external-corpus.json`](fixtures/external-corpus.json) 固定外部真实语料（commit、SHA-256、许可证）。
- 浏览器演示：`web/`（`wasm-gc` + 10 个内置样本 + 均衡思维导图工作台 + Lint 面板 + `.xmind` / SVG 导出），测试入口 `scripts/test-web.sh`。

## 样本与许可证

项目代码使用 [MIT 许可证](LICENSE)。仓库夹具与外部语料的来源、固定 commit、许可证与 SHA-256 见 [`fixtures/README.md`](fixtures/README.md) 与 [`fixtures/external-corpus.json`](fixtures/external-corpus.json)（19 个样本全部来自公开仓库，18 个 MIT、1 个 MIT OR Apache-2.0）。

第三方 MoonBit 依赖及其许可证：

| 依赖 | 版本 | 许可证 | 用途 |
|---|---|---|---|
| [`bobzhang/zip`](https://mooncakes.io/docs/bobzhang/zip) | `0.1.4` | Apache-2.0 | ZIP 归档/成员读取、Fpath 与 CRC 字段（压缩与解压分别改用 core `compress/flate`） |
| [`gmlewis/sha256`](https://mooncakes.io/docs/gmlewis/sha256) | `0.18.3` | Apache-2.0 | SHA-256 内容指纹 |
| [`Milky2018/xml`](https://mooncakes.io/docs/Milky2018/xml) | `0.6.1` | Apache-2.0 | 旧版 `content.xml` 解析 |
| [`moonbitlang/x`](https://mooncakes.io/docs/moonbitlang/x) | `0.5.0` | Apache-2.0 | 文件系统读写（CLI 与测试） |
| `moonbitlang/core`（随工具链提供） | — | Apache-2.0 | JSON、UTF-8、`compress/flate`、编码与基础库 |

传递依赖（如 `gmlewis/base64`）均为 Apache-2.0，随对应上游包声明。

## 路线图

1. ✅ 主题树模型与未知字段保留。
2. ✅ ZIP 路径安全与资源上限（流式解压预算 + 物理中央目录校验）。
3. ✅ `inspect` / `fingerprint` / `check` / `markdown` / `diff` CLI 与退出码。
4. ✅ 旧版 `content.xml` 结构化解析与统一投影。
5. ✅ 关系 / 边界 / 概要与 Markdown 往返丢失报告。
6. ✅ 多系统 CI（三系统矩阵 + all-target debug/release 测试）、外部固定语料往返与最小 `wasm-gc` 浏览器示例。
7. ✅ 原生 `.xmind` 写回、不可变 Builder、CLI `export`、属性/fuzz 测试。
8. ✅ 浏览器 SVG 主题树、节点详情、画布切换与浏览器内 `.xmind` 导出下载。
9. ✅ 语义 Linter（核心 + CLI + `report_json` + Web 面板）、资源保留写回、均衡思维导图工作台（折叠 / 搜索 / 缩放 / 边界框 / 关系连线 / SVG 导出）。
10. ✅ 确定性语义自动修复 `fix_document` / `fix_xmind_bytes` + CLI `fix` + 端到端测试（保留未知字段与资源成员、幂等）。
11. 后续：扩展样式 / 主题保真与更多版本兼容样本。
