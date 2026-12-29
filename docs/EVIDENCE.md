# 证据索引

**仓库**：https://github.com/2200m-hh/moon-xmind-codec
**分支**：`main`
**代码证据提交**：以 `main` HEAD 为准；本文件随代码同提交更新。
**快照时间**：2026-12-29

> 原则：每条 README 声明都必须能落到「代码文件 + 测试名 + 命令输出」三者之一；数字由 `scripts/stats.py` 与 `moon test` 输出，不手填。

## 1. 数字

| 指标 | 值 | 生成方式 |
|---|---:|---|
| 非测试源文件 | 17 个 | `scripts/stats.py` |
| 原始非测试行 | 7,284 | `scripts/stats.py` |
| 有效非测试源码行（去空行/注释） | **6,128** | `scripts/stats.py` |
| 测试 | **117/117 通过**（114 条 `.mbt` 测试 + `src/README.mbt.md` 3 个 `mbt check` 块；wasm / wasm-gc / js / native 四后端 debug 与 release 均通过） | `moon test --target all --deny-warn` |
| 浏览器示例 | `wasm-gc` 演示：10 个内置样本、12 个 wasm 导出、均衡思维导图工作台（折叠/搜索/缩放/边界/关系/详情/画布切换/Lint 面板/一键自动修复）、`.xmind` 与 SVG 导出 | `web/` + `bash scripts/test-web.sh` |
| 仓库真实/夹具样本 | 5 个（`modern/` 4 + `legacy/` 1） | `fixtures/README.md` |
| 派生变体 | 15 个 | `fixtures/generated/` |
| 无效/边界样本 | 8 个 | `fixtures/invalid/` |
| 固定外部真实语料 | 19 个（18 有效 + 1 恶意，共 1,083,564 B，9 个仓库，SHA-256 锁定） | `fixtures/external-corpus.json` + `scripts/test_corpus.py` |
| CI | 三系统矩阵 + `web-demo` job；最新 run 以 GitHub Actions 为准 | `.github/workflows/ci.yml` |

## 2. 声明 → 代码 → 测试 → 命令

| 声明 | 代码 | 测试 | 命令/输出 |
|---|---|---|---|
| 识别现代 `content.json` 与旧版 `content.xml`；JSON 优先 | `src/archive.mbt` | `archive_test.mbt::modern package is detected as content.json`；`::legacy package is detected as content.xml` | `inspect` 输出 `format=content.json` / `format=content.xml` |
| 同内容不同 ZIP 打包/成员/键序 → 同一指纹 | `src/canonical.mbt`、`src/archive.mbt` | `archive_test.mbt::fingerprint is invariant across zip compression levels`；`::fingerprint ignores zip metadata and JSON key order` | 5 个变体（deflate-1 / deflate-9 / stored / extra-member / reordered）均输出 `e146142b...64b22` |
| 内容改一个标题 → 指纹变化 | `src/canonical.mbt` | `archive_test.mbt::fingerprint changes when title changes` | `minimal-changed` 输出 `f7039b6f...87123` |
| 拒绝 `../` 路径逃逸 | `src/zip_core.mbt` | `model_test.mbt::reject parent-directory member` | `check: FAIL ... parent-directory segment`，exit 1 |
| 拒绝原始名中的反斜杠 / NUL / 尾随空格 | `src/zip_core.mbt::validate_physical_names` | `archive_test.mbt::raw ZIP names are rejected before Fpath normalization` | `check: FAIL unsafe member ...`，exit 1 |
| 旧版深 XML 不栈溢出 | `src/legacy_xml.mbt`、`src/model.mbt::max_topic_depth` | `archive_test.mbt::legacy XML topic nesting is bounded`；`property_test.mbt::regression: deeply nested Markdown is rejected before recursion` | `legacy topic nesting depth exceeds limit 512`，exit 1 |
| 流式解压按真实输出预算拦截压缩炸弹、损坏 Deflate 不 panic | `src/archive.mbt::read_member_bytes`（core `compress/flate` `inflate_exact(max_output_bytes)` + CRC-32） | `property_test.mbt` 随机包变异/随机字节 fuzz（2 fixture × 120 轮）；`scripts/test_export_cli.py` 第 5/6 节；300 例破坏性 fuzz 本地实测 | 50 MB 炸弹：`OutputLimitExceeded(limit=16777216, observed=16777226)`，约 140 ms 拦截；损坏流 fuzz 0 崩溃 0 源码位置泄露 |
| 主题树读取 notes/labels/markers/href | `src/model.mbt` | `model_test.mbt::parse notes labels markers and href` | `metadata.xmind` 的 Payment 节点；Web 详情面板同步显示 |
| 旧版 XML 结构化解析 | `src/legacy_xml.mbt` | `model_test.mbt::parse legacy content.xml`；`::parse legacy labels notes markers href`；`legacy_test.mbt` 6 条（position 映射与写回、非数值/缺字段 position 忽略、缺省 type `<topics>`、callout 投影写回、`structureClass`/`branch`/`width`/`extensions`/`realHTML` 投影与往返保留、2,000 层 HTML 非递归序列化） | `check: PASS format=content.xml sheets=2 topics=15 relationships=1` |
| 关系/边界/概要解析 | `src/model.mbt` | `model_test.mbt::parse modern relationships boundaries and summaries` | `modern-relations`：6 topic / 1 relationship；SVG 树显示 boundary 与 summary |
| Markdown 往返保持主题与元数据 | `src/markdown.mbt` | `markdown_test.mbt` 11 条（含 summary 子主题、嵌套 detached、多行备注、非法 `@role`、富文本 loss、元数据特殊字符转义、主题/画布多行标题与字面反斜杠无损往返）；`property_test.mbt` 随机完整特性 Markdown 往返（标题池已含多行/回车/反斜杠） | `markdown` 输出可再导入且完整特性零 diff；全量 117/117 |
| Markdown 完整往返与丢失报告 | `src/markdown.mbt`（`@role: summary` / `@role: detached`、`encode_markdown_note` / `decode_markdown_note`、`json_has_unknown_markdown_fields`） | `markdown_test.mbt` 11 条（含 summary 子主题、根级/嵌套 detached、多行/反斜杠备注与多行标题、非法 `@role` 拒绝、元数据特殊字符转义）；`property_test.mbt` 随机完整特性文档 Markdown 往返（含 summary/detached/多行备注）零 diff、无 loss；1500 层拒绝 / 512 层接受 | `modern-relations` 无 `# LOSS:`，summary 子主题以 `@role: summary` 导出并原样导入；未知 JSON 字段（样式/主题等）仍以 `# LOSS:` 披露 |
| Markdown 导入深嵌套前置拦截 | `src/markdown.mbt::from_markdown` | `property_test.mbt::regression: deeply nested Markdown is rejected before recursion` / `::regression: exactly 512 Markdown levels is accepted on every backend` / `::regression: over-deep nested JSON content is rejected cleanly` | 返回 `topic nesting depth exceeds limit 512`，不触发栈溢出 |
| diff 定位新增/删除/字段变化 | `src/diff.mbt` | `diff_test.mbt` 10 条（新增/删除/备注/关系基础、子主题/画布/关系顺序、边界 title 与 summary topicId、未知 raw 字段（含 theme/style）、富文本备注 payload、marker 属性、结构化 `entries()`/JSON）；`property_test.mbt::property: serialization differences are always reported by diff`；`scripts/test_export_cli.py` 第 9 节 | `diff: 5 change(s)`；`+` / `-` / `~` 输出兼容；`diff --json` 输出 `{identical,count,changes:[...]}`，退出码 0/1；顺序与富文本变化均被检出 |
| 未知 JSON 字段保留 | `src/model.mbt`（`raw`） | `model_test.mbt::unknown fields survive serialization`；`write_test.mbt::unknown JSON fields and styles survive write and edits take effect` | canonical digest 与原始 content 相同；写回后未知字段/样式仍在 |
| 规范化 JSON 与独立参考一致 | `src/canonical.mbt` | `canonical_test.mbt`（键序/数字/重复键/非法 JSON/Unicode/次正规数与指数阈值精确向量/孤立代理拒绝/长字符串流式写出，13 条） | 12 个含 `content.json` 的现代文件与独立 Node RFC 8785 参考实现 SHA-256 **12/12 一致**；11,979 个 IEEE-754 边界/随机双精度数在 JS 与 native 对照 V8 `JSON.stringify` **0 不一致** |
| 原生 `.xmind` 写回 API 与资源保留 | `src/write.mbt::to_xmind_json` / `to_xmind_bytes` / `convert_xmind_bytes` / `Document::to_xmind_bytes_preserving` / `markdown_to_xmind_bytes`（core `compress/flate` DEFLATE + CRC-32，核心 3 成员 + 保留资源成员） | `write_test.mbt` 13 条（现代往返字节固定点、旧版转换、Markdown 构造、未知字段保留、缺 id 确定性生成、干净错误、Builder 不可变性、`resource members survive conversion and preserving edits`、富文本备注在标题编辑/`with_notes`/`fix`/外部语料 export 下的保真、marker 重排与删除属性保真）；`property_test.mbt` 随机 Builder 文档 6 seed × 6 轮往返零 diff；`scripts/test_export_cli.py` 第 7 节校验 `resources/` / `Thumbnails/` / `attachments/` 与 manifest | `write_test` 全过；真实应用包导出为 4 成员（3 核心 + `Thumbnails/thumbnail.png`，剔除 `content.xml`）；`python3 scripts/test_export_cli.py` 用 Python `zipfile` 独立校验 CRC/解压、资源保留与 `diff: identical` |
| 语义 Linter（结构合法之外的语义错误） | `src/lint.mbt::lint_document` / `lint_bytes` / `lint_json`、`src/report.mbt`、`src/cmd/main.mbt::run_lint`、`src/cli_args.mbt` | `lint_test.mbt` 10 条（现有夹具 0 错、重复 sheet/topic/relationship id、同主题重复 boundary/summary id、悬空/空端点关系、概要目标与范围、边界格式/越界、空标题与重复标签仅 Warning、JSON 字段、`report_json.lint`）；`scripts/test_export_cli.py` 第 8 节 | `lint: FAIL sheets=1 errors=3 warnings=2`（5 条规则，exit 1）；干净样本 `lint: PASS sheets=1 errors=0 warnings=0`（exit 0） |
| 确定性语义自动修复 `fix` | `src/fix.mbt`、`src/cmd/main.mbt`、`src/cli_args.mbt` | `src/fix_test.mbt` 5 条；`scripts/test_fix_cli.py` 7 节；`scripts/test_export_cli.py` 第 8 节 lint 夹具对照 | `fix: PASS applied=4 errors=3->0 warnings=2->1`；修复后 `lint: PASS sheets=1 errors=0 warnings=1`（仅 `empty-title`）；重复 topic id 后续改名为 `plan~2`、labels 去重、越界 boundary 与悬空 relationship 删除；已修复包再次 `fix` 字节相同；`real-app-fixture.xmind` 修复保留 `Thumbnails/thumbnail.png` 与 manifest |
| 不可变 Builder API | `src/builder.mbt` | `write_test.mbt::builder constructs rich multi-sheet document with zero structural diff`；`::immutability of builder helpers leaves original unchanged` | 构建含 notes/labels/markers/boundary/summary/relationship/detached 的多画布文档并通过写回校验 |
| CLI `export` / `lint` / `fix` / `diff` | `src/cmd/main.mbt`、`src/cli_args.mbt`、`src/cli_args_test.mbt` | `scripts/test_export_cli.py`（10 节：旧版转换、Markdown 导出、逐字节固定点、损坏文件/炸弹/逃逸错误幂等、资源保留、`lint` 退出码与输出、`diff --json`/`lint --json`、顺序与富文本 diff、ZIP 局部头/重叠/同偏移 desync 与 XXE/实体预算安全回归）；`cli_args_test.mbt` 7 条（含 flag 跳过） | `export: PASS format=content.json bytes=1177 members=3 sheets=2 topics=15 digest=74147ce9...4478`；`lint: FAIL sheets=1 errors=3 warnings=2` |
| 外部真实语料往返 | `fixtures/external-corpus.json`、`scripts/fetch_corpus.py`、`scripts/test_corpus.py` | 18 有效样本 × (check/export/Python zipfile 校验/diff identical/二次导出一致) + 独立的逐主题路径 `notes`/`markers` deep-equal 保真断言 + 1 恶意样本拒绝 | `corpus: PASS (19 pinned external samples, 18 valid round-tripped zero-diff with Python zipfile validation, 1 rejected cleanly, SHA-256 verified)` |
| 单包 JSON 检查报告（含主题树、Lint 与干净错误） | `src/report.mbt::report_json`（`tree` 字段由 `report_topic_tree_json` 生成，`lint` 字段由 `LintReport::to_json` 生成） | `report_test.mbt` 8 条（现代/旧版/转义/树含 boundary+summary+relationship/元数据 notes+labels+markers+href/失败树为空/逃逸拒绝/垃圾/指纹不变量）；`lint_test.mbt::lint: report_json embeds lint results` | `report_json(bytes)` 输出合法 JSON；拒绝包 `ok=false`、`tree=[]`、`lint.ok=false` 且不输出 `src/zip_*.mbt` 内部位置 |
| 浏览器 `wasm-gc` 零外部 import 与导出能力 | `src/cmd/wasm/main.mbt`（`xmind_analyze`、`xmind_export_xmind`、`xmind_export_markdown`、`xmind_fix_xmind`、`xmind_get_export_len/byte`、`xmind_get_error_len/byte` 等 12 个导出） | `scripts/test_web.mjs` wasm-direct 断言（10 样本、有效样本导出往返指纹/树/Markdown 保持 + 字节固定点、真实应用包导出保留缩略图并剔除 `content.xml`、invalid 导出失败干净、Markdown 导出与非法 UTF-8 错误、lint 样本自动修复 4 项→0 Error+1 Warning 且二次修复字节相同） | `WebAssembly.Module.imports` 长度为 0；`wasm-direct: PASS (10 samples + tree report + write-back export + fix export + markdown export + invariance + state isolation + edge cases)` |
| 均衡思维导图工作台与浏览器端到端 | `web/index.html`、`web/app.js`、`web/tree.js`、`web/styles.css` | `scripts/test_web.mjs` browser-e2e（Chromium 无头实测）：10 按钮、每样本 Lint 状态/计数、均衡左右分支（1 左 / 4 右）、边界框与关系弧线/标签、折叠/展开（6→3→6 节点）、搜索高亮/弱化、缩放（适应 / 放大 / 缩小 / 适应）、SVG 下载与独立内容校验、Lint 面板 5 条规则逐项断言、自动修复按钮下载与修复后 UI 状态（WARN 0E/1W、6 节点、1 关系）、节点点击与键盘、详情字段、2 画布切换 7→8 节点、上传/拖拽、5 条真实下载链路+文件回读验证、失败态禁用导出 | `browser-e2e: PASS (10 buttons + mind-map workbench/lint panel + fix export + file input upload + drag-drop + 5 downloads + zero exceptions)`；下载目录精确为 `minimal-edited.xmind`、`minimal-export.xmind`、`modern-lint-issues-fixed.xmind`、`modern-relations-mindmap.svg`、`real-app-fixture-export.xmind`；`#result-markdown` 子元素数为 0；0 外部请求 |
| CI 在真实 runner 上通过 | `.github/workflows/ci.yml` | `check` 三系统矩阵 + `web-demo` job（含 CLI export、外部语料、demo 比对、浏览器 e2e） | 历史记录见第 5 节；最新矩阵结果见 Actions 徽章与最新 run |

## 3. 关键命令输出

```text
$ moon test --target js --deny-warn
Total tests: 117, passed: 117, failed: 0.

$ python3 scripts/stats.py
TOTAL   7284    6128

$ moon run src/cmd --target js -- inspect fixtures/modern/real-app-fixture.xmind
path=... format=content.json members=6 sheets=1 topics=6 depth=2 relationships=0 digest=4c1d7c79...955f66

$ moon run src/cmd --target js -- check fixtures/legacy/demo.xmind
check: PASS format=content.xml sheets=2 topics=15 relationships=1

$ moon run src/cmd --target js -- diff fixtures/modern/minimal.xmind fixtures/generated/minimal-diff.xmind
diff: 5 change(s)
~ topic Roadmap / Roadmap / Q2 notes: (none) -> [Q2 notes for the diff demo.]
- topic Roadmap / Roadmap / Q2 / Payment
+ topic Roadmap / Roadmap / Q2 / Refund
+ topic Roadmap / Roadmap / Q3
exit=1

$ moon run src/cmd --target js -- export fixtures/legacy/demo.xmind /tmp/converted.xmind
export: PASS format=content.json bytes=1177 members=3 sheets=2 topics=15 digest=74147ce990c99c44cdf494adb08160441eea5e88dad1b56448d73f9e80e65478

$ moon run src/cmd --target js -- lint fixtures/generated/modern-lint-issues.xmind
lint: FAIL sheets=1 errors=3 warnings=2
... (5 issues) ...
exit=1

$ moon run src/cmd --target js -- lint fixtures/generated/modern-relations.xmind
$ moon run src/cmd --target js -- fix fixtures/generated/modern-lint-issues.xmind /tmp/fixed.xmind
fix: PASS applied=4 errors=3->0 warnings=2->1
fixed[duplicate-label] sheet=Lint Demo target=root: removed duplicate label 'demo'
fixed[invalid-boundary-range] sheet=Lint Demo target=b-range: removed boundary: boundary 'b-range' range '(0,3)' is outside the valid child index range 0..=1
fixed[duplicate-topic-id] sheet=Lint Demo target=plan: renamed duplicate topic id 'plan' to 'plan~2'
fixed[dangling-relationship] sheet=Lint Demo target=rel-bad: removed relationship: end2Id 'ghost' does not match any topic
$ moon run src/cmd --target js -- lint /tmp/fixed.xmind
lint: PASS sheets=1 errors=0 warnings=1
lint: PASS sheets=1 errors=0 warnings=0

$ moon run src/cmd --target js -- check fixtures/invalid/traversal.xmind
check: FAIL unsafe member ../evil.txt: parent-directory segment
exit=1

$ python3 scripts/test_corpus.py
corpus: PASS (19 pinned external samples, 18 valid round-tripped zero-diff with Python zipfile validation, 1 rejected cleanly, SHA-256 verified)

$ bash scripts/test-web.sh
wasm-direct: PASS (10 samples + tree report + write-back export + fix export + markdown export + invariance + state isolation + edge cases)
browser-e2e: PASS (10 buttons + mind-map workbench/lint panel + fix export + file input upload + drag-drop + 5 downloads + zero exceptions)
```

## 4. 样本来源

来源、提交号、许可证、SHA-256 与成员结构见 [`fixtures/README.md`](../fixtures/README.md) 与 [`fixtures/external-corpus.json`](../fixtures/external-corpus.json)。

- 仓库现代真实包：`ivan-94/xmind-cli`，commit `62deb0f9c091864c5045e4f856fd4e11e9537e5f`，MIT。
- 仓库旧版真实包：`zhuifengshen/xmind`，commit `be2966776f2a7262b6a9960682380571a2e91ccf`，MIT。
- `modern-relations.xmind` 等为本项目手写合成样本，不含第三方版权内容。
- 外部固定语料：19 个文件，来自 9 个公开仓库的固定 commit（`tobyqin/xmindparser`、`tobyqin/xmind2testlink`、`zhuifengshen/xmind`、`zhuifengshen/xmind2testcase`、`ivan-94/xmind-cli`、`sky-y/xmindoc`、`skyjjgw/xmind-to-html`、`libai4hao/xmind2obsidian`、`ryusui-hiro/document-svg`），18 个 MIT + 1 个 MIT OR Apache-2.0，共 1,083,564 B；只在本地 `fixtures/corpus/` 按 SHA-256 下载校验，不随仓库分发。

## 5. CI 记录

- run 47994649564（`ab49b23`）：`Sync Mooncakes registry` / `Check` / `Format` / `Test` / `Diff hygiene` 全部 success。
- run 47994821830（`50c7c7d`）：全部 success。
- run 47995684828（`45a44a0`）：文档提交，全部 success。
- run 47996389311（`f764ece`）：事实卡片/检查清单提交，全部 success。
- run 48939042151（`0079e8f`）：原始成员名、深 XML 与 `canonical_json` 修复，全部 success。
- run 49252914185（`eefff84`）：`ci.yml` 增加 `Build` 步骤后，`Check` / `Build` / `Format` / `Test` 全部 success。
- run 49256637408（`63b817b`）：发布与文档同步提交，全部 success。
- run 49258604280（`34334d7`）：rc2 跨环境复现记录，全部 success。
- run 51037738602（`c8f3302`）：文档核对提交，全部 success。
- run 52211737924（`0b6397d`）：多系统 CI 矩阵 + `web-demo` job 首次全绿（4 个 job：`check (ubuntu-latest)`、`check (macos-latest)`、`check (windows-latest)`、`web-demo (wasm-gc + browser e2e)` 全部 success）。
- 失败历史：`c5130fe`、`24ba227`、`577b1e2` 三次均在 `Check` 因 runner 未同步 registry 失败；已在 `ci.yml` 增加 `moon update` 修复。
- 2026-12-28 补强提交（写回 / Builder / fuzz / 外部语料 / Web 主题树与浏览器导出）：本地门禁全部通过后推送 `main`，远端 4 个 job 结果见 GitHub Actions 最新 run。

- 2026-12-29 最终文档收口提交（`b1df663`）：run `52423654331` 整体 **Status Success**（`web-demo (wasm-gc + browser e2e)` 34s；`check` 矩阵 3/3 通过：ubuntu 49s、macOS 1m20s、windows 1m54s）。

## 6. 不构成证据的内容

- 没有用户采用数据、下载量、商业客户；本项目不虚构。
- 没有「全版本兼容」结论；兼容矩阵只覆盖列出的仓库样本与 19 个固定外部语料。
- 旧版 XML 指纹：先投影为统一 JSON 树再 canonical SHA-256；旧版写回现代包后因格式升级指纹会变化（逻辑树 `diff_documents` 为 0 差异），见 `write_test.mbt::legacy content.xml converts to modern content.json preserving structure`。
- 性能数字为本机可复现 CLI 基准（`python3 scripts/benchmark.py`）实测值，非跨硬件统一吞吐指标；不声称内存占用优势。

## 7. 跨环境复现与补强记录

- 2026-12-14 跨环境：换干净 Linux 机器、官方最新工具链重新 clone 公开仓库，`moon check` / `build` / `fmt --check` / `test --target js`（47/47）/ `inspect` 指纹与 README 记录逐项一致。
- 2026-12-22 复核（`34334d7`）：新鲜 clone 重跑 check/build/fmt/test（47/47）、`stats.py`（2,816 / 2,304）、`check_links.py`、`demo.sh` 全部通过；mooncakes 0.1.0 包的 `src/` 与仓库逐字节一致。
- 2026-12-27 rc3 复核（`c8f3302`）：升级 `moon 0.1.20261218`、`moonc v1.0.0-rc3+59b6157b9` 后四后端 47/47；满足「moonc 不低于 1.0.0-rc3」。
- 2026-12-28 验收展示补强：新增 `report_json`、`src/cmd/wasm` 与 `web/`，测试 53 条，多系统 CI + `web-demo` 推送后 run 52211737924 全绿。
- 2026-12-28 质量补强：发现并修复 core 解压预算/panic 泄漏、`bobzhang/zip` deflate 产出非法 Huffman 流、Markdown loss 误报与深嵌套栈溢出；新增原生写回 + Builder + CLI `export`（9 条 write 测试、7 条属性/fuzz 测试）、19 个外部真实语料、Web 主题树与浏览器导出。本地验证：四后端 debug/release 72/72、`check/build/fmt`、`scripts/verify.sh`、`test_export_cli.py`、`fetch_corpus.py --check` + `test_corpus.py`、`test-web.sh --screenshot`（Chromium 146 实测并人工审图）；`stats.py` 输出 4,009 / 3,250。`mooncakes.io` 发布版本仍为 `0.1.0`，本轮写回等新能力位于 `main`，当时待发布 `0.1.1`（后由 Round 2 的 `0.2.0` 覆盖）。
- 2026-12-28 Round 2 验收记录：GitHub Actions run `52287432237`（提交 `653d34d`）四个 job 全部成功——`check (ubuntu-latest)` 1m 3s、`check (windows-latest)` 1m 48s、`check (macos-latest)` 1m 19s、`web-demo (wasm-gc + browser e2e)` 38s。`mooncakes.io` 已发布 `2200m-hh/moon-xmind-codec@0.2.0`（`moon publish` 返回 `Server status: 200 OK`，`moon search moon-xmind-codec` 可检索到 `@0.2.0`）。
- 2026-12-28 Round 2（版本 `0.2.0`）：新增语义 Linter（`src/lint.mbt` + CLI `lint` + `report_json.lint` + Web 面板）、资源保留写回（`convert_xmind_bytes` / `Document::to_xmind_bytes_preserving`）、均衡思维导图工作台（折叠 / 搜索 / 缩放 / 边界框 / 关系弧线 / SVG 导出 / 初始自适应），并补全浏览器 E2E 断言。本地验证：四后端 debug/release 83/83、`test_export_cli.py` 8 节、`test_corpus.py`（lint + 资源成员）、`test-web.sh --screenshot`（10 样本、4 下载、Chromium 实测并人工审图）；`stats.py` 输出 4,741 / 3,865。
- 2026-12-28 Round 3（版本 `0.3.0`）：新增确定性语义自动修复 `fix_document` / `fix_xmind_bytes` 与 CLI `fix`（重复 sheet/topic/relationship id 后续改名 `<id>~N`、重复 label 去重保序、删除悬空 relationship、越界 boundary、非法 summary range / 悬空 summary topic；Warning `empty-title` 不自动编造标题）；保留未知 JSON 字段与资源成员，对已修复包幂等。本地验证：`moon fmt --check`、`moon check --deny-warn`、`moon build --target all --deny-warn` 通过；四后端 debug/release 均 87/87；`python3 scripts/test_fix_cli.py` 7 节、`scripts/verify.sh`（含外部 19 语料、demo 输出逐字节比对）与 `scripts/test-web.sh --screenshot`（wasm 直测 + Chromium 无头 E2E，4 下载）全部通过；`stats.py` 输出 5,251 / 4,298。GitHub Actions run `52313934110` 四个 job 全部成功：`check (ubuntu-latest)`、`check (macos-latest)`、`check (windows-latest)`、`web-demo (wasm-gc + browser e2e)`。`mooncakes.io` 已发布 `2200m-hh/moon-xmind-codec@0.3.0`（`moon publish` 返回 `Server status: 200 OK`，`moon search moon-xmind-codec` 显示 `@0.3.0`）。
- 2026-12-28 Round 4（版本 `0.4.0`）：深度补强 Markdown 无损往返与浏览器自动修复。Markdown 新增 `@role: summary` / `@role: detached`、多行备注与反斜杠转义（`encode_markdown_note` / `decode_markdown_note`），递归导出 attached / summary / 嵌套 detached 子主题，非法 `@role` 拒绝，属性测试改为全特性随机文档往返（零 diff、零 loss、导出文本稳定）；`markdown_test.mbt` 扩至 7 条。Web 新增 `wasm` 导出 `xmind_fix_xmind` 与语义 Linter 面板「自动修复并下载 .xmind」按钮（修复后自动切换到修复版文档并下载 `<base>-fixed.xmind`），浏览器 E2E 扩为 5 条下载并断言修复后 `0 Error / 1 Warning` 与二次修复幂等。本地验证：`moon fmt --check`、`moon build --target all --deny-warn` 通过；四后端 debug / release 均 89/89；`scripts/verify.sh` PASS（含 `test_fix_cli.py` 7 节、19 外部语料、demo 逐字节比对）；`scripts/test-web.sh --screenshot` PASS（`wasm-direct` + `browser-e2e`，5 下载，Chromium 实测并人工审图）；`stats.py` 输出 5,356 / 4,387（17 个非测试文件）。`mooncakes.io` 已发布 `2200m-hh/moon-xmind-codec@0.4.0`（`moon publish` 返回 `Server status: 200 OK`，`moon search moon-xmind-codec` 显示 `@0.4.0`）。GitHub Actions run `52319029831`（提交 `1a65b52`，含 0.4.0 代码提交 `574b3c4`）整体结论 SUCCESS（总耗时 6m 25s，`web-demo (wasm-gc + browser e2e)` 35s，三平台 `check` 矩阵全通过）。
- 2026-12-28 Round 5（版本 `0.5.0`）：把结构化 diff 从“已知字段对比”升级为**序列化完整性 diff**，并修复真实外部语料写回时的富文本保真缺口。`src/diff.mbt` 完整重写：`DiffReport` 新增 `entries()` / `to_json()` / `to_json_string()` 与 `DiffChange`（`kind/entity/sheet/topicId/path/field/before/after`）；新增子主题兄弟顺序、画布顺序、关系顺序、边界 title/range、概要 range/topicId、未知 `raw` JSON 递归字段（含 `theme` / `style` / `children` 内未知键）、富文本备注 payload（`notes.realHTML` / `html` / `ops`）与 marker 额外属性检测，旧人类可读行格式保持兼容。`src/write.mbt` 新增 `preserved_notes_json` / `marker_items_json`：纯文本未变时原样保留完整 `notes` 对象，marker 属性按 `markerId` 复用，修复重排/删除时的属性错配。`src/cli_args.mbt` / `src/cmd/main.mbt` 增加 `--json` flag（不视作操作数）与 `diff --json` / `lint --json` 输出。测试扩至 **96 条**（新增 diff_test 3 条、write_test 2 条、property_test 1 条、cli_args_test 1 条；`test_export_cli.py` 第 9 节；`test_corpus.py` 独立 Python 逐主题路径 `notes`/`markers` deep-equal）。本地验证：`moon fmt --check`、`moon build --target all --deny-warn` 通过；四后端 debug / release 均 96/96；`scripts/verify.sh` PASS（含 9 节 export CLI、7 节 fix CLI、19 外部语料、demo 逐字节比对）；`scripts/test-web.sh --screenshot` PASS（`wasm-direct` + `browser-e2e`，产物 `web/xmind-codec.wasm` 325 KB）；`stats.py` 输出 6,585 / 5,506（17 个非测试文件）。`xmindparser-2026.xmind` export 后 Python 断言 `notes` 含 `realHTML` 且与源包 deep-equal，diff 为 `identical`（0 条变化）。CI 首次运行 `52327099080` 暴露新增写回单测读取 `fixtures/corpus/xmindparser-2026.xmind`（check job 不下载外部语料）导致 Ubuntu/Windows `Test (all targets)` 失败；已将单测改为内联富文本包（外部语料保真仍由 `test_corpus.py` 独立覆盖）并推送修复提交。修复后的 run `52330256025`（提交 `60dc754`）：`web-demo`、`check (ubuntu-latest)`、`check (windows-latest)` 全部 success，`check (macos-latest)` 因 GitHub hosted runner 容量未获取（注解 `The job was not acquired by Runner of type hosted even after multiple attempts` / `ci Internal server error`）未执行，整体结论 Failure（基础设施原因，非测试失败）。随后 run `52333438986`（提交 `60d5b64`，代码与最终提交一致，仅多一个临时 workflow 文件）：GitHub Actions 整体 **Status Success**（总耗时 2m 1s），`web-demo (wasm-gc + browser e2e)` 与 Matrix `test` 的 3 个平台（ubuntu / macOS / windows）全部成功；最终清理提交 `ee29bb1` 仅删除临时 workflow，其 run `52333514681` 的 `web-demo` 通过、`check` 矩阵因 hosted runner 容量排队中（截至记录时未开始，非测试失败）。`mooncakes.io` 已发布 `2200m-hh/moon-xmind-codec@0.5.0`（`moon publish` 返回 `Server status: 200 OK`，`moon search moon-xmind-codec` 显示 `@0.5.0`）。
- 2026-12-29 Round 6（版本 `0.6.0`）：补深富文本备注、ID 修复与 Markdown loss 边界。`src/write.mbt` 保留仅有 `realHTML` / `html` / `ops` 而无 `plain` 的 `notes` 对象（仅剔除非对象占位），`src/builder.mbt::with_notes("")` 显式清除 raw `notes`、非空改写仍为 plain-only；`src/lint.mbt` 新增同主题重复 `boundary` / `summary` id 的 `duplicate-boundary-id` / `duplicate-summary-id` Error；`src/fix.mbt` 改名为预留文档全部原始 ID 的无碰撞后缀（已存在 `p~2` 时重复 `p` 改 `p~3`，覆盖 sheet / topic / relationship / boundary / summary），并修复重复 boundary / summary id；`src/markdown.mbt` 对 `notes` 富文本 payload 单独输出精确 loss，不再混入泛化 unknown 字段。测试扩至 **100 条**（write 13、lint 10、fix 5、markdown 8，其余不变）。本地验证：`moon fmt --check`、`scripts/verify.sh` PASS（四后端 debug 100/100、19 外部语料 zero-diff、demo 字节一致）、四后端 release 100/100、`scripts/test-web.sh --screenshot` PASS（wasm 327 KB，10 按钮 + 5 下载 0 异常）；`stats.py` 为 6,793 / 5,703（17 个非测试文件）。`mooncakes.io` 已发布 `2200m-hh/moon-xmind-codec@0.6.0`（`moon publish` 返回 `Server status: 200 OK`，`moon search moon-xmind-codec` 显示 `@0.6.0`）。GitHub 代码提交 `5d59b637` 经临时 workflow 清理提交 `736b8cc`，文档记录提交 `e1e5474` 的 CI run `52420221841` 整体 **Status Success**（`web-demo` 27s；`check` 矩阵 3/3 通过：ubuntu 1m00s、macOS 1m25s、windows 1m54s）。
- 2026-12-29 Round 7（版本 `0.7.0`）：补齐 Markdown 元数据特殊字符无损往返。`src/markdown.mbt` 新增 `encode_markdown_field` / `decode_markdown_field` / `split_unescaped_delimiter` / `encode_markdown_list_item`：`@boundary` / `@summary` / `@relationship` 各字段与 `@href` 转义 `|`、反斜杠、换行/回车，`@labels` / `@markers` 列表项额外转义逗号；解析按未转义分隔符切分并解码，未知旧转义序列原样保留；普通字段不产生多余转义，`docs/demo-output.txt` 逐字节不变。新增 1 条集成往返测试覆盖边界/概要/关系标题、labels/markers、href、id 中的 `|`、`, `、反斜杠与换行，导出再导入 `diff_documents` 为 0 且再次导出 Markdown 一致。测试扩至 **101 条**（markdown 9 条）；`stats.py` 为 6,939 / 5,835（17 个非测试文件）。本地验证：`moon fmt --check`、`scripts/verify.sh` PASS（四后端 debug 101/101、19 外部语料、demo 逐字节一致）、四后端 release 101/101、`scripts/test-web.sh --screenshot` PASS；`mooncakes.io` 已发布 `2200m-hh/moon-xmind-codec@0.7.0`（`moon publish` 返回 `Server status: 200 OK`，`moon search moon-xmind-codec` 显示 `@0.7.0`）。

- 2026-12-29 Round 8（版本 `0.7.1`，对照官方 70 分参照项目 `Milky2018/abc2midi@316a1e7` 实测审计后的补齐）：
  - **可执行 README（`src/README.mbt.md`）**：`moon.mod` 设 `readme = "src/README.mbt.md"`。注意实测因 `source = "src"`，放在仓库根目录的 `README.mbt.md` 不会被 `moon test` 收集，放在 `src/` 下才被作为同包黑盒测试编译执行（需写 `@moon-xmind-codec.` 前缀以满足 `--deny-warn` 的 `test_unqualified_package` 检查）。3 个 `mbt check` 块分别覆盖 Builder 往返零 diff、`lint`+`fix_document` 修复重复 id 与重复 label、Markdown 转 `.xmind` 并通过 `check_bytes`；测试总数由 101 变为 **104**，四后端 debug/release `--deny-warn` 全部通过。
  - **wasm 体积优化（`scripts/build-web.sh`）**：集成 binaryen `wasm-opt -Oz`（优先系统 `wasm-opt`，否则 `npx --yes --package binaryen wasm-opt`，失败回退未优化 wasm 保证离线构建可用）。实测 release wasm 从 **337,271 B 降至 260,972 B（-22.6%）**，并在优化后产物上实跑 `test_web.mjs`：`wasm-direct: PASS`、`browser-e2e: PASS`；输出文件权限固定 `0644`。
  - **`.moonignore` 发布瘦身**：排除 `_build/`、`.mooncakes/`、`.githooks/`、`.github/`、`web/`、`scripts/`、`docs/demo-output.txt`，保留 `fixtures/` 以保证包内测试可独立运行。实测 `moon package` 产物解压到干净目录 `moon update` 后 `moon test --target all --deny-warn` 四后端 104/104 通过。
  - **CLI `--help` 修复**：原 `--help` 走 usage 错误分支返回退出码 2，现单独 `print_usage()` 正常返回 0，usage 首行列出全部子命令；`scripts/test_export_cli.py` 新增 `--help` exit 0 及 8 个子命令名断言、未知子命令 `frobnicate` exit 2 断言，实测 `export-cli: PASS`。
  - **本地提交钩子**：`.githooks/pre-commit`（`moon fmt --check` 与 `moon check --deny-warn`），文档说明需 `chmod +x`。
  - **对照官方参照项目的客观差距（区分“我们更强”与“对方更深”）**：
    - 工程与发布维度本项目已达/超参照：公开顶层声明 `///` 文档注释 179/179（100%）；三系统（ubuntu/macos/windows）矩阵 CI 且 macOS 无 `continue-on-error`、四后端 debug + release 测试 + 四后端 build（参照跑 `--target all` 测试但 CI 无显式 release build）；CI 多 CLI export/fix E2E、19 个固定 commit + SHA-256 外部语料往返、浏览器无头 E2E 与 demo 逐字节比对；28 个入库夹具哈希与来源/许可证表；`.moonignore` 发布瘦身与 `.githooks`。
    - 领域深度维度参照仍有明显厚度（不盲目自称整体更强）：参照 `abc2midi` 覆盖 ABC 2.1 多声部/反复/导航/宏、GChord 伴奏/鼓/持续音、装饰音/力度/微分音与音律、打击乐映射与歌词对齐、SMF 0/1 编解码（Running Status）、纯 MoonBit WAV 合成器与 Web Audio 钢琴卷帘/Mute/Solo，且 `import {}` 零外部依赖（本项目依赖 4 个外部包处理 zip/sha256/xml/x）。两者领域不同，本项目深度在二进制 ZIP 安全（deflate bomb/路径逃逸拒绝）、规范化指纹、无损写回、语义 Lint/fix 与 Markdown 往返。测试条数差异（104 vs 34）只说明测试与可执行文档规模，不等同于功能复杂度评分。

---

### Round 8 收尾实测补充（`0.7.1` 发布与 GitHub Pages 上线）

- mooncakes `0.7.1` 已通过 `moon publish` 发布成功（返回 `Server status: 200 OK`），`moon search 2200m-hh/moon-xmind-codec` 查询到 `0.7.1`，`https://mooncakes.io/docs/2200m-hh/moon-xmind-codec` 页面已实际渲染 `Library Examples` 与 `mbt check` 示例代码。
- `.github/workflows/pages.yml` 在每次推送 `main` 时于 runner 运行 `bash scripts/build-web.sh`，把 5 个静态文件 + 优化后 wasm 与 `.nojekyll` 发布到 `gh-pages` 分支。仓库 Pages Source 已在设置页配置为 `gh-pages` `/ (root)`（返回 `GitHub Pages source saved.`）。
- 线上实测：
  - `https://2200m-hh.github.io/moon-xmind-codec/` 返回 `HTTP 200`（9,606 B，`text/html`）；
  - `https://2200m-hh.github.io/moon-xmind-codec/xmind-codec.wasm` 返回 `HTTP 200`、**260,972 B**、`Content-Type: application/wasm`（确认 runner 端 `wasm-opt -Oz` 生效）；
  - 将仓库完整浏览器 E2E（`scripts/test_web.mjs`）仅替换目标 URL 为线上地址后运行，结果 **`browser-e2e: PASS (10 buttons + mind-map workbench/lint panel + fix export + file input upload + drag-drop + 5 downloads + zero exceptions)`**；页面加载的全部 resource URL 均属于 `https://2200m-hh.github.io/` 源站（无第三方外部请求）。
- CI 状态记录：`ci #95`（提交 `c3592f8`）三系统 `check` 矩阵与 `web-demo` 共 4 个 job **全部 SUCCESS**；`ci #94`（提交 `109911f`）曾失败一次，核查日志确认失败原因是 GitHub 基础设施层报错 `The job was not acquired by Runner of type hosted even after multiple attempts`（macOS runner 未分配到机器，非代码或测试失败，同 run 的 `web-demo` 47s 通过）。为减少旧提交占用 runner 队列，`ci.yml` 增加同 ref `concurrency` `cancel-in-progress: true`，保证最新 `main` HEAD 的 CI 优先且完整执行。

---

### Round 9 领域深度打磨（版本 `0.7.2`，本地全量验证与独立真值交叉核对）

本轮针对 README 自列未验证边界与外部真实语料做深度审计，不靠行数凑指标；发现的问题里有两类是**原先 `diff: identical` 自检无法发现的静默丢失**（因为 `diff` 比较的是已投影的模型，原始投影漏掉的字段在两侧同时缺失时仍报 0 差异），本轮专门引入**独立 Python `ElementTree` / `zipfile` / Node 参考实现**直读原始文件交叉验证：

1. **规范化 JSON 流式写出：消除 O(n²) 字符串拼接退化**
   - 定位：`canonical_json_inner` 原先逐子项执行 `out = out + child`，`quote_string` 对每个字符执行 `out = out + ...`，在宽数组/长备注上产生 O(n²) 字节拷贝（`canonical_json` 被 `fingerprint`/`diff`/`lint`/`report_json`/写回共同调用）。
   - 修改：改为单个 `StringBuilder` 递归流式写出（`write_canonical_json` / `write_quoted_string`），输出字节严格不变（`canonical_test.mbt` 全量既有摘要断言不变）。
   - 纯 `canonical_json` 微基准（同数组 2k/4k/8k/16k 对象、每项约 80 字符标题，最优 3 次，单位 µs）：
     - native 改前：`17,904 → 62,101 → 416,053 → 2,001,145`（16k 项耗时约为 2k 的 **112 倍**，典型 O(n²)）；改后：`3,352 → 6,729 → 13,388 → 26,700`（严格 **2.0×** 线性，16k 项约快 **75 倍**）。
     - JS 后端：V8 rope 字符串本身掩盖了部分退化（改前 3.9–62.7 ms，改后同量级，本机共享环境波动较大，不宣称 JS 倍数提升）。
   - **端到端可复现 CLI 基准**（新增 `python3 scripts/benchmark.py`，纯标准库生成 2k/4k/8k/16k 主题 `.xmind`，预热后直接调用 native `cmd.exe` 计时，同机新旧代码各跑一遍；下表取多次实测区间/代表值，可用脚本自行复现）：

     | 主题数 | `content.json` 大小 | `fingerprint` 改前 → 改后 (ms) | `export` 改前 → 改后 (ms) |
     |---:|---:|---:|---:|
     | 2,000 | 238 KB | 31.58 → 14.11 | 74.19 → 43.00 |
     | 4,000 | 478 KB | 88.71 → 26.32 | 194.66 → 86.40 |
     | 8,000 | 959 KB | 513.92 → 51.26 | 888.87 → 167.94 |
     | 16,000 | 1,931 KB（约 1.98 MB） | **2,290.81 → 103.95**（约快 **22 倍**） | **4,111.73 → 333.01**（约快 **12 倍**） |

     复现方式：在任意提交 checkout 下运行 `python3 scripts/benchmark.py`（依赖 native 工具链，无需第三方 Python 包）。

2. **RFC 8785 数字与字符串安全验证闭环（用证据替代“未验证”声明）**
   - 生成 11,979 个 token：全部 10^-324..10^308 数量级幂及 ±1e-7 相对邻域、1e-7/1e-6/1e20/1e21/1e22/1e16/2^53 边界及邻域、`Number.MIN_VALUE`（`5e-324`）、`-0`、以及固定种子随机 IEEE-754 64 位位模式（剔除 NaN/Inf），转成 17 位精度十进制字符串经 `@json.parse(preserve_number_repr=true)` 解析后调 `canonical_json`。
   - 结果：`js` 与 `native` 两个后端输出互相比对 0 差异，对照 V8 `JSON.stringify` **各 11,979/11,979 完全一致**（其中覆盖的次正规数与指数阈值已写成跨后端永久测试 `canonical_test.mbt`）。客观边界：这是大样本差分验证而非对 2^64 位模式的穷举数学证明。
   - 孤立代理（lone surrogate）探测：`"\uD800"` / `"\uDC00"` 转义在 JS 与 native 均被 `@json.parse` 拒绝（`canonical_digest` 返回 `Err`），不会与真实 U+FFFD 字符（`"\uFFFD"` 正常通过）发生碰撞；代理对 `"\uD83D\uDE00"` 与字面 `😀` 规范化摘要相等。
   - 独立参考实现核对：用 Node 单独实现 RFC 8785 序列化（UTF-16 键排序 + `JSON.stringify` 数字/字符串）对仓库全部 12 个含 `content.json` 的现代文件算 SHA-256，与 CLI `fingerprint` 输出 **12/12 完全一致**（验证了本次 `StringBuilder` 改造后输出字节与外部基准严格一致）。

3. **旧版 `content.xml` 三处静默结构丢失修复 + 独立真值核对固化进 CI**
   - 独立 Python `ElementTree` 直读 `content.xml` 盘点 `<topic>` 总数与类型，发现模型原有自检遗漏：
     a) `<position svg:x="..." svg:y="...">`（自由/浮动主题坐标，真实语料 6 处）原先完全未投影；现解析为现代 `{"x": number, "y": number}`（非数值或缺字段忽略，不污染结构）。
     b) `<topics>` **省略 `type` 属性**时按默认语义应为 attached，原先 `xml_attr(topics, "type") == "attached"` 判空失败：`document-svg-legacy.xmind` 因此丢掉了 `child` 和 `grand` 两个真实子主题（XML 3 topic 原只读出 1）。现空 `type` 默认归入 attached。
     c) `<topics type="callout">`（标注子主题）原先完全未读取：`xmind-native-elements.xmind` 的 1 个 callout 主题及其 position 被静默丢弃（XML 19 topic 原只读出 18）。对照真实现代文件 `xmindparser-zen.xmind` 的 `children/callout` 结构，映射到 `children.callout`（仅非空时写入，避免改变无 callout 主题结构），随 `raw` 原样写回并纳入 `diff` residual 比较；模型 `Topic::children()`/`topic_count()` 仍只统计 attached/detached/summary（与现代 JSON 行为一致，已在兼容矩阵明确披露）。
   - 独立核对结果：11 个仅含 `content.xml` 的纯旧版包（不含 `content.json`），**284/284 个 XML `<topic>` ID 100% 保留在导出 `content.json` 中，6/6 个 `<position>` 坐标精确相等**。该 ElementTree 真值校验已永久写入 `scripts/test_corpus.py`（`entry["format"] == "content.xml"` 分支），在 CI 跑 JS 编译的 CLI 时自动执行，不再只靠自家模型 `diff` 自证。
   - 影响同步：`fixtures/legacy/demo.xmind` 因写入 detached 主题 `(0, 30)` position，`export` 输出由 `bytes=1160` 变为 **`bytes=1177`**，`digest` 由 `4c4325ad...` 变为 **`74147ce9...4478`**；`docs/demo-output.txt`、`README.md`、`docs/DEMO.md`、`docs/COMPATIBILITY.md` 及本节快照已同步实测值（并顺手修正了 `COMPATIBILITY.md` 中此前遗留的陈旧 `bytes=1158`）。

4. **Markdown 主题/画布多行标题无损往返**
   - 新增标题专用 `encode_markdown_title` / `decode_markdown_title`：只转义反斜杠（`\\`）、换行（`\n`）、回车（`\r`），不对 `|` 转义（标题是整行剩余字段，不存在 `|` 分隔歧义，也避免误伤含 `\|` 的旧标题）。
   - 不含反斜杠/换行的普通标题导出字节与旧版 **100% 一致**（有专门断言固定逐字节字符串），因此普通样本 demo/测试输出不受影响。
   - 随机属性测试 `prop_topic_titles()` 与 `sheet_titles` 字符池扩充了多行、CRLF、字面 `\n`、行尾反斜杠、`|` 与前导空格样本；既有随机完整特性 Markdown 往返（`diff_documents == 0`、二次导出字节不变、`markdown_to_xmind_bytes` 往返）在四后端继续全过。

5. **测试与门禁（本地实测，远端 CI 状态另见最新 Actions run）**
   - 测试总数由 104 增至 **113**（110 条 `.mbt` 测试 + `src/README.mbt.md` 3 个 `mbt check` 块；净增 9 条：canonical 3、Markdown 2、legacy 4）。四后端 debug 与 `--release`、`--deny-warn` 均 **113/113 通过**；`moon check --target all --deny-warn`、`moon fmt --check` 通过。
   - 未新增任何 `pub` 公开符号，公开 API `///` 文档注释保持 179/179（100%）。

### Round 9 发布与打包/外部消费者实测补充（`0.7.2`）

- `moon publish` 返回 **`Server status: 200 OK`**（官方打包后自动解压 `moon check` 通过）。
- 发布 tar 包解压到干净临时目录执行 `moon update` 后 `moon test --target all --deny-warn`：wasm / wasm-gc / js / native 四后端 **113/113 全部通过**；统计公开声明 **179 个、`///` 文档注释缺失 0 个（100%）**。
- 在全新外部工程（`moon new` 生成）中执行 `moon add 2200m-hh/moon-xmind-codec@0.7.2`，`moon.mod` 与拉取的依赖 `moon.mod` 均为 `version = "0.7.2"`；逐字写入 README 的 `build_roundtrip()` 并新增多行 Markdown 标题往返测试，`moon check . --target all --deny-warn` 零警告，`moon test . --target js --deny-warn` 与 `--target native` 均 1/1 通过。
- 本地 `scripts/test-web.sh`：wasm 经 `wasm-opt -Oz` 后体积 **261,990 B**，`wasm-direct: PASS` 与 `browser-e2e: PASS (10 buttons + ... + zero exceptions)` 全过。


### Round 10 安全纵深与旧版字段补齐（`0.7.3`，2026-12-29 本地实测）

1. **ZIP 局部头 vs 中央目录一致性（先发现漏洞再修）**
   - 修复前实测漏洞：把合法包第一个局部文件头的文件名改成同长 `../evil.json`（或任意 12 字节字符串）而中央目录保持 `content.json` 时，Python `zipfile` 抛 `BadZipFile: File name in directory ... and header ... differ`，我们 `check` 却输出 `check: PASS`（`validate_local_headers` 原只按局部名长跳偏移，从不比对名字）。两个中央条目指向同一局部偏移同样 PASS。
   - 修复（`src/zip_directory.mbt`、`src/archive.mbt`）：局部头文件名与中央目录逐字比对（`@utf8.decode` 单射保证原始字节相等）；收集每个成员局部区间 `[off, data_start + compressed_size)`（使用中央目录压缩大小，与 CPython 一致）并强制两两不重叠、不与中央目录重叠；中央目录起止偏移用 UInt64 求和防 UInt32 溢出回绕，条目步进 `next > position && next <= cd_end`；`load_bytes` 中重复成员名检查提前到局部头校验之前（保证 `forged-eocd-count.xmind` 仍准确报重复名，不误报局部名）。
   - 与 Python 对齐且不改语义的项：局部头 csize 偏差、局部 method 与中央 method 不同（中央目录优先）、伪 EOCD 塞 ZIP 注释（双方都因数量不一致拒绝）均经 Python `zipfile` 对照确认。
2. **2,000 例结构化 ZIP 变异 fuzz（native CLI 实测，固定种子 20261229）**
   - 10 类变异各 200 例：局部头名字节改写、局部 extra_len 篡改、局部 name_len 篡改、中央 csize 篡改、中央 local_offset 篡改、跨条目 local_offset 重叠、局部 method 篡改、EOCD 计数/大小/偏移篡改、注释中塞假 EOCD、随机截断。
   - 结果：1,800 例畸形输入 **200/200 全部 exit 1 拒绝**（stdout 为 `check: FAIL <原因>`）；仅 kind 6（只改局部头 method 字段）200 例被接受（中央目录优先语义，与 CPython 一致）。全程 **0 panic、0 stderr 非空、0 `src/` 源码位置泄露**。
3. **XML 实体与 XXE 实测（底层 `Milky2018/xml` 自带防护，写为永久回归测试）**
   - 外部实体 `SYSTEM "file:///etc/passwd"` 与 `SYSTEM "http://127.0.0.1:1/secret"`：均 `exit 1` 拒绝（`undefined entity reference`），未读取 `/etc/passwd`、未发起网络访问、无输出文件残留、stderr 为空。
   - 递归自引用/互引用实体：均 `exit 1` 拒绝（`recursive entity reference`）。
   - Billion Laughs 指数链：库内有全文档共享 `MAX_ENTITY_EXPANSION_CHARS = 262_144`（256 KiB）预算与 `MAX_ENTITY_EXPANSION_DEPTH = 32`（源码 `.mooncakes/Milky2018/xml/src/dtd.mbt:140-143` 核实）；实测 10 倍 5 层链（约 180 KB）正常导出，10 倍 6 层链（约 1.8 MB，输入 XML 不足 1 KB）以 `entity expansion limit exceeded` 拒绝且 exit 1、无输出残留。已将 XXE 与超预算膨胀固化进 `test_export_cli.py` 第 10 节。
4. **旧版 XML 剩余字段投影与独立全字段对账（不靠自比 `diff`）**
   - 新增映射：`structure-class`→`structureClass`、`branch`→`branch`、数值 `<title width>`→`width`（非数值忽略）、`<extensions>`→`extensions`（topic 与 sheet；`provider` + `<content>` 子项 `name`/`content`）、`<notes><html>`→`notes.realHTML.content`（用 `parts` 保留文本/子元素交错顺序，显式栈非递归序列化，属性按字典序排序，标签显式配对如 `<p></p>`，文本转义 `& < >`、属性另转义 `"`；避免 2,000 层嵌套 HTML 栈溢出）。`legacy_xml.mbt` 新辅助函数/枚举均私有，公开 API 仍为 **179 个、`///` 文档注释 179/179（100%）**。
   - 官方模型依据：`xmind-sdk-js` `src/common/model.ts` 确认 `Topic.structureClass` / `Topic.branch` / `width?: number` / `extensions?: Array<Extension>` 存在，`rootTopic.extensions`（如 `right-number`）在 `xmindparser-zen.xmind` 的 `content.json` 中存在，`notes.realHTML.content` 字符串在 `xmindparser-2026.xmind` 的 `content.json` 中存在（实例：`{"content": "<div>hello</div>"}`）。注：`model.ts` 的 `Notes` TS 接口仍写 `plain`/`html`（段落 spans），滞后于真实 XMind 包实际使用的 `realHTML` 字符串格式，故富文本备注以真实包样本形状为准。
   - 独立对账（Python `ElementTree` 直读源 XML vs 导出 `content.json`，固化在 `scripts/test_corpus.py`，覆盖 10 个外部旧版包 + 仓库 `fixtures/legacy/*.xmind`）：**11 个纯旧版包 0 差异**，累计核对 `{'topics': 284, 'sheets': 14, 'notes_plain': 18, 'notes_html': 15, 'labels': 5, 'markers': 22, 'relationships': 3, 'positions': 6, 'structure_class': 10, 'branch': 11, 'width': 5, 'extensions': 6, 'boundaries': 1, 'summaries': 2, 'href': 10}`。另将现代 notes/markers 保真快照遍历补上 `callout` 子桶。
   - 诚实边界：`<relationship><control-points>`（本地 3 个 relationship 中 1 个含此元素，属性为 `amount`/`angle`/`index`）未投影为 `controlPoints`——官方 `model.ts` 的 `ControlPoints` 形状为 `'0': Axis{x,y}, '1': Angle{angle,amount}`，但所有收集到的真实现代 `content.json` 样本中 `controlPoints` 出现 0 次，无真实 JSON 对照，不猜形状。CP437 非 UTF-8 成员名维持干净拒绝（底层 `bobzhang/zip` 同样强制 UTF-8 解码文件名）。
   - 内置 `fixtures/legacy/demo.xmind` 不含上述新增属性/非空富文本 HTML（实测特征计数均为 0），其 `content.json` 内容与 digest 不变（仍为 `74147ce990c99c44cdf494adb08160441eea5e88dad1b56448d73f9e80e65478`）；导出 ZIP 总字节为 `bytes=1176`（较 `0.7.2` 的 `1177` 少 1 B，原因是 `metadata.json` 内嵌 `"version":"0.7.3"` 替代 `"0.7.2"` 改变了 DEFLATE 压缩字节数，`content.json` 压缩后仍为 719 B）。已重生成 `docs/demo-output.txt` 并通过 `verify.sh` 逐字节比对。
5. **本地门禁与实测体积（远端 CI / Pages 以推送后核验结果为准）**
   - `moon test --target all --deny-warn` 四后端 **117/117 通过**（114 `.mbt` + 3 `README.mbt.md` `mbt check`）；新增 4 条原生 `.mbt` 测试四后端均通过。
   - `bash scripts/test-web.sh`：`wasm-direct: PASS` 与 `browser-e2e: PASS` 全过；`wasm-opt -Oz` 后 `web/xmind-codec.wasm` 实测 **268,437 B**（较 `0.7.2` 的 261,990 B **增加 6,447 B，约 +2.46%**，源于新增旧版映射与非递归 HTML 序列化代码——如实记录体积变大，不虚报变小）。
   - `scripts/stats.py`：非测试 17 个文件原始 **7,284** 行、有效 **6,128** 行。

- mooncakes 发布与消费者验证（均已实测执行）：
  - `moon publish` 返回 **`Server status: 200 OK`**，官方打包后自动解压 `moon check` 通过。
  - 发布包 `_build/publish/2200m-hh-moon-xmind-codec-0.7.3.zip` 解压到干净目录执行 `moon update` 后 `moon test --target all --deny-warn`：wasm / wasm-gc / js / native 四后端 **117/117 全部通过**。
  - 全新 `moon new` 外部工程执行 `moon add 2200m-hh/moon-xmind-codec@0.7.3`（日志显示 `Downloading 2200m-hh/moon-xmind-codec@0.7.3`，`moon.mod` 写入 `"2200m-hh/moon-xmind-codec@0.7.3"`），在测试目标中放入 README `build_roundtrip()` 原文及 0.7.3 旧版 `structureClass`/`width`/`realHTML` 往返断言，`moon test --target all --deny-warn` 四后端 **2/2 通过**。
  - `python3 scripts/benchmark.py` 复跑：2k / 4k / 8k / 16k 主题 fingerprint 分别约 19.4 / 36.4 / 70.9 / 141.5 ms，export 约 57.1 / 113.3 / 218.9 / 444.0 ms（8 倍规模对应约 7.3 倍 / 7.8 倍耗时，保持线性增长）。
  - 推送前全仓文档口径扫尾：修正根 `README.md`「已验证事实」残留的旧导出字节数 `1,177`（改为 `1,176` 并注明 metadata 版本号原因）、`test_export_cli.py` 节数描述由 `9 节` 改为 `10 节`（补第 10 节说明），并修正 `docs/DEMO.md` 演示表预期输出 `bytes=1177` 为 `bytes=1176`；`python3 scripts/check_links.py` 与 `git diff --check` 均通过。

### Round 11 跨后端字节一致性门禁与官方源码级边界核查（`0.7.4`，2026-12-29）

1. **三后端导出字节一致性永久门禁（`scripts/test_cross_backend.py`）**
   - 动因：排查中发现本地 `web/xmind-codec.wasm` 若是版本号升级前构建的旧文件，会出现导出 `metadata.json` 版本号与当前源码不一致的假差异（实为旧构建缓存，非代码分歧）。因此门禁第一步强制 `moon build --target js,native --release --deny-warn` 与 `bash scripts/build-web.sh` 全量重构建。
   - 校验内容：对所有 `fixtures/{modern,legacy,generated,invalid}/*.xmind` 及已下载的 `fixtures/corpus/*.xmind` 逐包执行 `js` release CLI `export`、`native` release CLI `export` 与 Node 直跑 `wasm-gc` `xmind_export_xmind`（同时断言 `WebAssembly.Module.imports` 为空）。
     - 有效包：`js` / `native` / `wasm-gc` 导出文件**逐字节完全相等**；三端 `metadata.json` 的 `creator.version` 均等于 `moon.mod` 的 `version`（防旧构建假一致）；`native` 二次导出为字节固定点。
     - 无效包：三个后端**全部非零拒绝**（`js`/`native` stderr 为空）。
     - 防抽样/防空转下限：有外部语料时要求有效包数 `>= 30` 且无效包数 `>= 1`。
   - 本地实测输出：`cross-backend: PASS (38 valid packages byte-identical across js/native/wasm-gc, metadata version=0.7.4, 9 invalid rejected on all 3, native fixed point verified)`。
   - 已接入 `scripts/verify.sh` 与 `.github/workflows/ci.yml` `web-demo` job（在语料下载后自动运行）。
2. **官方源码核查 `<control-points>` 不投影依据（替换原“缺样本”模糊说法）**
   - 旧版 `<control-point>` 属性为 `index`/`amount`/`angle`。核查 `xmindltd/xmind-model`（官方模型库）固定 commit：
     - `src/models/relationship.ts`（固定 commit 链接见 `docs/COMPATIBILITY.md`）源码注释明确写 `// control point type has two patten { x: number, y: number } or { amount: number, angle: number } // we only us the first patten now`，`getControlPoint0()`/`changeControlPoints(points: [Point, Point])` 使用 `{x,y}`。
     - `test/models/relationship.test.js` 真实测试数据 `controlPoints` 为 `"0": {"x": 0.3, "y": 0.2617993877991494}` 与像素坐标 `{"x": -42.55062372191395, "y": -287.12599854649284}`。
     - 官方 JSON Schema `schemas/relationship.json` 却仍定义 `"0"`/`"1"` 为 `angle`+`amount`，与自身 TS 实现及测试不一致。
   - 同时确认本地 138 个 `.xmind` 中 `content.json` 含 `controlPoints` 或存在 `styles.json` 的样本均为 **0** 个；用 GitHub 代码搜索 `"controlPoints" filename:content.json` 全站也仅命中 1 个无关文档文件。
   - 结论：旧版极坐标 `(amount, angle)` 到现代像素偏移 `{x, y}` 需要端点几何位置参与换算，不是字段改名；在官方自身 Schema 与实现冲突且无真实转换对照下，继续如实标注不投影，不伪造形状。
3. **版本号升级 `0.7.4` 实测值**
   - `demo.xmind` 导出 `bytes=1177`（`0.7.3` 为 `1176`，`0.7.4` 的 `"version":"0.7.4"` 在 `metadata.json` 中压缩结果恰好回到 `1177`；`content.json` 内容与 digest `74147ce9...4478` 不变）。已重新生成 `docs/demo-output.txt`。
   - `wasm-opt -Oz` 后 `web/xmind-codec.wasm` 实测仍为 **268,437 B**（与 `0.7.3` 完全相同）。
   - 公开 API 不变：`pub` 仍为 179 个（本轮无 `src/` 逻辑改动，仅版本字符串更新与脚本/CI/文档新增）。
4. **`0.7.4` mooncakes 发布与外部消费者实测（均已实际执行）**
   - `moon publish` 返回 **`Server status: 200 OK`**（服务端解压 `moon check` 通过）。
   - 发布包 `_build/publish/2200m-hh-moon-xmind-codec-0.7.4.zip` 干净解压后 `moon update` + `moon test --target all --deny-warn`：wasm / wasm-gc / js / native 四后端 **117/117 全部通过**。
   - 全新 `moon new` 外部工程 `moon add 2200m-hh/moon-xmind-codec@0.7.4`（日志确认 `Downloading 2200m-hh/moon-xmind-codec@0.7.4`），调用 Builder → `to_xmind_bytes` → `load_document` → `version()`，在 `moon check --target js,native --deny-warn` 无警告下，`moon run`（`js` 与 `native` 后端）均输出 `roundtrip sheets=1 ver=0.7.4`。
   - `bash scripts/verify.sh`（含新增跨后端门禁）与 `bash scripts/test-web.sh`、`moon test --target all --release --deny-warn`（四后端 117/117）在本地全部通过。远端 CI / Pages 结果以推送后核验为准。
