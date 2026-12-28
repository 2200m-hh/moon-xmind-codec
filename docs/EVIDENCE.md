# 证据索引

**仓库**：https://github.com/2200m-hh/moon-xmind-codec
**分支**：`main`
**代码证据提交**：以 `main` HEAD 为准；本文件随代码同提交更新。
**快照时间**：2026-12-28

> 原则：每条 README 声明都必须能落到「代码文件 + 测试名 + 命令输出」三者之一；数字由 `scripts/stats.py` 与 `moon test` 输出，不手填。

## 1. 数字

| 指标 | 值 | 生成方式 |
|---|---:|---|
| 非测试源文件 | 15 个 | `scripts/stats.py` |
| 原始非测试行 | 4,009 | `scripts/stats.py` |
| 有效非测试源码行（去空行/注释） | **3,250** | `scripts/stats.py` |
| 测试 | **72/72 通过**（wasm / wasm-gc / js / native 四后端 debug 与 release 均通过） | `moon test --target all --deny-warn` |
| 浏览器示例 | `wasm-gc` 演示：8 个内置样本、11 个 wasm 导出、SVG 主题树、节点详情、画布切换、浏览器内 `.xmind` 导出 | `web/` + `bash scripts/test-web.sh` |
| 仓库真实/夹具样本 | 5 个（`modern/` 4 + `legacy/` 1） | `fixtures/README.md` |
| 派生变体 | 14 个 | `fixtures/generated/` |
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
| 旧版 XML 结构化解析 | `src/legacy_xml.mbt` | `model_test.mbt::parse legacy content.xml`；`::parse legacy labels notes markers href` | `check: PASS format=content.xml sheets=2 topics=15 relationships=1` |
| 关系/边界/概要解析 | `src/model.mbt` | `model_test.mbt::parse modern relationships boundaries and summaries` | `modern-relations`：6 topic / 1 relationship；SVG 树显示 boundary 与 summary |
| Markdown 往返保持主题与元数据 | `src/markdown.mbt` | `markdown_test.mbt` 4 条往返测试；`property_test.mbt` 随机 Markdown 往返 | `markdown` 输出可再导入；全量 72/72 |
| Markdown 丢失报告只报真正未表示的内容 | `src/markdown.mbt::json_has_unknown_markdown_fields`、`topic_to_markdown` 的 `depth > 0` 判定 | `markdown_test.mbt` 相关断言；`property_test.mbt` 1500 层拒绝 / 512 层接受 | `modern-relations` 仅输出 `# LOSS: summary child topics are not represented in Markdown` |
| Markdown 导入深嵌套前置拦截 | `src/markdown.mbt::from_markdown` | `property_test.mbt::regression: deeply nested Markdown is rejected before recursion` / `::regression: exactly 512 Markdown levels is accepted on every backend` / `::regression: over-deep nested JSON content is rejected cleanly` | 返回 `topic nesting depth exceeds limit 512`，不触发栈溢出 |
| diff 定位新增/删除/字段变化 | `src/diff.mbt` | `diff_test.mbt::diff reports added removed notes and relationship` 等 | `diff: 5 change(s)`；`+` / `-` / `~` 输出 |
| 未知 JSON 字段保留 | `src/model.mbt`（`raw`） | `model_test.mbt::unknown fields survive serialization`；`write_test.mbt::unknown JSON fields and styles survive write and edits take effect` | canonical digest 与原始 content 相同；写回后未知字段/样式仍在 |
| 规范化 JSON 与独立参考一致 | `src/canonical.mbt` | `canonical_test.mbt`（键序/数字/重复键/非法 JSON/Unicode，10 条） | 4 个现代样本与 Python 参考逐字节一致 |
| 原生 `.xmind` 写回 API | `src/write.mbt::to_xmind_json` / `to_xmind_bytes` / `convert_xmind_bytes` / `markdown_to_xmind_bytes`（core `compress/flate` DEFLATE + CRC-32，固定 3 成员） | `write_test.mbt` 9 条（现代往返字节固定点、旧版转换、Markdown 构造、未知字段保留、缺 id 确定性生成、干净错误、Builder 不可变性）；`property_test.mbt` 随机 Builder 文档 6 seed × 6 轮往返零 diff | `write_test` 全过；`python3 scripts/test_export_cli.py` 用 Python `zipfile` 独立校验 CRC/解压与 `diff: identical` |
| 不可变 Builder API | `src/builder.mbt` | `write_test.mbt::builder constructs rich multi-sheet document with zero structural diff`；`::immutability of builder helpers leaves original unchanged` | 构建含 notes/labels/markers/boundary/summary/relationship/detached 的多画布文档并通过写回校验 |
| CLI `export`（`.xmind` / `.md` → 现代 `.xmind`） | `src/cmd/main.mbt::run_export`、`src/cli_args.mbt`、`src/cli_args_test.mbt` | `scripts/test_export_cli.py`（6 节：旧版转换、Markdown 导出、逐字节固定点、损坏文件/炸弹/逃逸错误幂等） | `export: PASS format=content.json bytes=1159 sheets=2 topics=15 digest=4c4325ad...6341` |
| 外部真实语料往返 | `fixtures/external-corpus.json`、`scripts/fetch_corpus.py`、`scripts/test_corpus.py` | 18 有效样本 × (check/export/Python zipfile 校验/diff identical/二次导出一致) + 1 恶意样本拒绝 | `corpus: PASS (19 pinned external samples, 18 valid round-tripped zero-diff with Python zipfile validation, 1 rejected cleanly, SHA-256 verified)` |
| 单包 JSON 检查报告（含主题树与干净错误） | `src/report.mbt::report_json`（`tree` 字段由 `report_topic_tree_json` 生成） | `report_test.mbt` 8 条（现代/旧版/转义/树含 boundary+summary+relationship/元数据 notes+labels+markers+href/失败树为空/逃逸拒绝/垃圾/指纹不变量） | `report_json(bytes)` 输出合法 JSON；拒绝包 `ok=false`、`tree=[]` 且不输出 `src/zip_*.mbt` 内部位置 |
| 浏览器 `wasm-gc` 零外部 import 与导出能力 | `src/cmd/wasm/main.mbt`（`xmind_analyze`、`xmind_export_xmind`、`xmind_export_markdown`、`xmind_get_export_len/byte`、`xmind_get_error_len/byte` 等 11 个导出） | `scripts/test_web.mjs` wasm-direct 断言（8 样本、有效样本导出往返指纹/树/Markdown 保持 + 字节固定点、invalid 导出失败干净、Markdown 导出与非法 UTF-8 错误） | `WebAssembly.Module.imports` 长度为 0；构建产物约 305 KB；`wasm-direct: PASS` |
| 浏览器端到端可用、防注入、可下载导出 | `web/index.html`、`web/app.js`、`web/tree.js`、`web/styles.css` | `scripts/test_web.mjs` browser-e2e（Chromium 146 无头实测）：8 按钮、SVG 树/节点点击与键盘、详情字段、2 画布切换 7→8 节点、关系列表、上传/拖拽、两条真实下载链路+文件回读验证、失败态禁用导出 | `browser-e2e: PASS (8 buttons + SVG tree/detail/sheet tabs + file input upload + drag-drop + 2 downloads + zero exceptions)`；`#result-markdown` 子元素数为 0；0 外部请求 |
| CI 在真实 runner 上通过 | `.github/workflows/ci.yml` | `check` 三系统矩阵 + `web-demo` job（含 CLI export、外部语料、demo 比对、浏览器 e2e） | 历史记录见第 5 节；最新矩阵结果见 Actions 徽章与最新 run |

## 3. 关键命令输出

```text
$ moon test --target js --deny-warn
Total tests: 72, passed: 72, failed: 0.

$ python3 scripts/stats.py
TOTAL   4009    3250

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
export: PASS format=content.json bytes=1159 sheets=2 topics=15 digest=4c4325ad009d56ecccf756811db870784fccb2c42baf4fca72e00715a9dd6341

$ moon run src/cmd --target js -- check fixtures/invalid/traversal.xmind
check: FAIL unsafe member ../evil.txt: parent-directory segment
exit=1

$ python3 scripts/test_corpus.py
corpus: PASS (19 pinned external samples, 18 valid round-tripped zero-diff with Python zipfile validation, 1 rejected cleanly, SHA-256 verified)

$ bash scripts/test-web.sh
wasm-direct: PASS (8 samples + tree report + write-back export + markdown export + invariance + state isolation + edge cases)
browser-e2e: PASS (8 buttons + SVG tree/detail/sheet tabs + file input upload + drag-drop + 2 downloads + zero exceptions)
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

## 6. 不构成证据的内容

- 没有用户采用数据、下载量、商业客户；本项目不虚构。
- 没有「全版本兼容」结论；兼容矩阵只覆盖列出的仓库样本与 19 个固定外部语料。
- 旧版 XML 指纹：先投影为统一 JSON 树再 canonical SHA-256；旧版写回现代包后因格式升级指纹会变化（逻辑树 `diff_documents` 为 0 差异），见 `write_test.mbt::legacy content.xml converts to modern content.json preserving structure`。
- 没有性能基准；当前不声称吞吐/内存优势。

## 7. 跨环境复现与补强记录

- 2026-12-14 跨环境：换干净 Linux 机器、官方最新工具链重新 clone 公开仓库，`moon check` / `build` / `fmt --check` / `test --target js`（47/47）/ `inspect` 指纹与 README 记录逐项一致。
- 2026-12-22 复核（`34334d7`）：新鲜 clone 重跑 check/build/fmt/test（47/47）、`stats.py`（2,816 / 2,304）、`check_links.py`、`demo.sh` 全部通过；mooncakes 0.1.0 包的 `src/` 与仓库逐字节一致。
- 2026-12-27 rc3 复核（`c8f3302`）：升级 `moon 0.1.20261218`、`moonc v1.0.0-rc3+59b6157b9` 后四后端 47/47；满足「moonc 不低于 1.0.0-rc3」。
- 2026-12-28 验收展示补强：新增 `report_json`、`src/cmd/wasm` 与 `web/`，测试 53 条，多系统 CI + `web-demo` 推送后 run 52211737924 全绿。
- 2026-12-28 质量补强（本轮）：发现并修复 core 解压预算/panic 泄漏、`bobzhang/zip` deflate 产出非法 Huffman 流、Markdown loss 误报与深嵌套栈溢出；新增原生写回 + Builder + CLI `export`（9 条 write 测试、7 条属性/fuzz 测试）、19 个外部真实语料、Web 主题树与浏览器导出。本地验证：四后端 debug/release 72/72、`check/build/fmt`、`scripts/verify.sh`、`test_export_cli.py`、`fetch_corpus.py --check` + `test_corpus.py`、`test-web.sh --screenshot`（Chromium 146 实测并人工审图）；`stats.py` 输出 4,009 / 3,250。`mooncakes.io` 发布版本仍为 `0.1.0`，本轮写回等新能力位于 `main`，待发布 `0.1.1`。