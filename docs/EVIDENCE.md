# 证据索引

**仓库**：https://github.com/2200m-hh/moon-xmind-codec
**分支**：`main`
**代码证据提交**：以 `main` HEAD 为准；本文件随代码同提交更新。
**快照时间**：2026-12-27

> 原则：每条 README/申报声明都必须能落到「代码文件 + 测试名 + 命令输出」三者之一；数字由 `scripts/stats.py` 与 `moon test` 输出，不手填。

## 1. 数字

| 指标 | 值 | 生成方式 |
|---|---:|---|
| 非测试源文件 | 11 个 | `scripts/stats.py` |
| 原始非测试行 | 2,816 | `scripts/stats.py` |
| 有效非测试源码行（去空行/注释） | **2,304** | `scripts/stats.py` |
| 测试 | **47/47 通过** | `moon test --target js --deny-warn` |
| 真实/夹具样本 | 5 个 | `fixtures/README.md` |
| 派生变体 | 14 个 | `fixtures/generated/` |
| 无效/边界样本 | 8 个 | `fixtures/invalid/` |
| CI | 历史 run 成功；最新 run 以 GitHub 为准 | GitHub Actions |

## 2. 声明 → 代码 → 测试 → 命令

| 声明 | 代码 | 测试 | 命令/输出 |
|---|---|---|---|
| 识别现代 `content.json` 与旧版 `content.xml`；JSON 优先 | `src/archive.mbt` | `archive_test.mbt::modern package is detected as content.json`；`::legacy package is detected as content.xml` | `inspect` 输出 `format=content.json` / `format=content.xml` |
| 同内容不同 ZIP 打包/成员/键序 → 同一指纹 | `src/canonical.mbt`、`src/archive.mbt` | `archive_test.mbt::fingerprint is invariant across zip compression levels`；`::fingerprint ignores zip metadata and JSON key order` | 5 个变体（deflate-1 / deflate-9 / stored / extra-member / reordered）均输出 `e146142b...64b22` |
| 内容改一个标题 → 指纹变化 | `src/canonical.mbt` | `archive_test.mbt::fingerprint changes when title changes` | `minimal-changed` 输出 `f7039b6f...87123` |
| 拒绝 `../` 路径逃逸 | `src/zip_core.mbt` | `model_test.mbt::reject parent-directory member` | `check: FAIL ... parent-directory segment`，exit 1 |
| 拒绝原始名中的反斜杠/NUL/尾随空格 | `src/zip_core.mbt::validate_physical_names` | `archive_test.mbt::raw ZIP names are rejected before Fpath normalization` | `check: FAIL unsafe member ...`，exit 1 |
| 旧版深 XML 不栈溢出 | `src/legacy_xml.mbt::legacy_topic_depth`、`src/model.mbt::max_topic_depth` | `archive_test.mbt::legacy XML topic nesting is bounded` | `legacy topic nesting depth exceeds limit 512`，exit 1 |
| 公开 `canonical_json` 拒绝非有限数 | `src/canonical.mbt::canonical_json` | `canonical_test.mbt::canonical_json rejects non-finite numbers` | `non-finite JSON number is not allowed in canonical form` |
| 按真实解压长度限量（不采信头部声明值） | `src/archive.mbt::read_member_bytes`（动态 inflate + `max_single_uncompressed` + CRC-32） | CLI 端到端：声明 1024、实际 20,000,092 字节的篡改包 | `check: FAIL ... expands to 20000092 bytes, exceeding limit 16777216`，exit 1（无 panic） |
| 主题树读取 notes/labels/markers/href | `src/model.mbt` | `model_test.mbt::parse notes labels markers and href` | `metadata.xmind` 的 Payment 节点 |
| 旧版 XML 结构化解析 | `src/legacy_xml.mbt` | `model_test.mbt::parse legacy content.xml`；`::parse legacy labels notes markers href` | `check: PASS format=content.xml sheets=2 topics=15 relationships=1` |
| 关系/边界/概要解析 | `src/model.mbt` | `model_test.mbt::parse modern relationships boundaries and summaries` | `modern-relations`：6 topic / 1 relationship |
| Markdown 往返保持主题与元数据 | `src/markdown.mbt` | `markdown_test.mbt::markdown roundtrip keeps ...`（4 条） | `markdown` 输出可再导入；全量测试 47/47 |
| diff 定位新增/删除/字段变化 | `src/diff.mbt` | `diff_test.mbt::diff reports added removed notes and relationship` | `diff: 5 change(s)`；`+` / `-` / `~` 输出 |
| Markdown 明确报告丢失项 | `src/markdown.mbt` | `markdown_test.mbt::markdown report lists unknown field loss` | `# LOSS: unknown JSON fields ...` |
| 未知 JSON 字段保留 | `src/model.mbt`（`raw`） | `model_test.mbt::unknown fields survive serialization` | canonical digest 与原始 content 相同 |
| 规范化 JSON 与独立参考一致 | `src/canonical.mbt` | `canonical_test.mbt`（键序/数字/重复键/非法 JSON/Unicode） | 4 个现代样本与 Python 参考逐字节一致 |
| CI 在真实 runner 上通过 | `.github/workflows/ci.yml` | CI job | run 49258604280（`34334d7`）及更早 run 47994649564、run 47996389311 |

## 3. 关键命令输出

```text
$ moon test --target js --deny-warn
Total tests: 47, passed: 47, failed: 0.

$ python3 scripts/stats.py
TOTAL   2816    2304

$ moon run src/cmd --target js -- inspect fixtures/modern/real-app-fixture.xmind
path=... format=content.json members=6 sheets=1 topics=6 depth=2 digest=4c1d7c79...955f66

$ moon run src/cmd --target js -- check fixtures/legacy/demo.xmind
check: PASS format=content.xml sheets=2 topics=15 relationships=1

$ moon run src/cmd --target js -- diff fixtures/modern/minimal.xmind fixtures/generated/minimal-diff.xmind
diff: 5 change(s)
~ topic Roadmap / Roadmap / Q2 notes: (none) -> [Q2 notes for the diff demo.]
- topic Roadmap / Roadmap / Q2 / Payment
+ topic Roadmap / Roadmap / Q2 / Refund
+ topic Roadmap / Roadmap / Q3
exit=1

$ moon run src/cmd --target js -- check fixtures/invalid/traversal.xmind
check: FAIL ... unsafe member ../evil.txt: parent-directory segment
exit=1

$ moon run src/cmd --target js -- check fixtures/invalid/raw-backslash.xmind
check: FAIL ... unsafe member dir\evil.txt: backslash in member name
exit=1

$ moon run src/cmd --target js -- check fixtures/invalid/legacy-deep-2000.xmind
check: FAIL legacy topic nesting depth exceeds limit 512 (found at least 2001)
exit=1
```

## 4. 样本来源

来源、提交号、许可证、SHA-256 与成员结构见 [`fixtures/README.md`](../fixtures/README.md).

- 现代真实包：`ivan-94/xmind-cli`，commit `62deb0f9c091864c5045e4f856fd4e11e9537e5f`，MIT。
- 旧版真实包：`zhuifengshen/xmind`，commit `be2966776f2a7262b6a9960682380571a2e91ccf`，MIT。
- `modern-relations.xmind` 为本项目手写合成样本，不含第三方版权内容。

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
- 失败历史：`c5130fe`、`24ba227`、`577b1e2` 三次均在 `Check` 因 runner 未同步 registry 失败；已在 `ci.yml` 增加 `moon update` 修复。

## 6. 不构成证据的内容

- 没有用户采用数据、下载量、商业客户；本项目不虚构。
- 没有「全版本兼容」结论；兼容矩阵只覆盖列出的样本。
- 旧版 XML 指纹：先投影为统一 JSON 树再 canonical SHA-256；`archive_test.mbt` 中「legacy fingerprint is deterministic and content based」验证稳定 64 位十六进制且与现代化样本不同。
- 没有性能基准；当前不声称吞吐/内存优势。

## 7. 跨环境复现（2026-12-14）

换一台干净的 Linux 机器、装官方最新工具链、重新 clone 公开仓库，确认结果不依赖原来的开发机：

- 工具链：`moon 0.1.20261207`、`moonc v1.0.0-rc2 (2026-12-04)`
- 提交：`63b817b`
- `moon check --deny-warn`：通过。
- `moon build --target js --deny-warn`：通过，产物 `_build/js/debug/build/cmd/cmd.js`。
- `moon test --target js --deny-warn`：47/47 通过。
- `moon fmt --check`：通过。
- `moon run src/cmd --target js -- inspect fixtures/modern/real-app-fixture.xmind`：`digest=4c1d7c79ce99c3debf25a49874e5a22c054971335abc8fd88eff3ad06b955f66`，与 README 记录一致。
- `moon run src/cmd --target js -- check fixtures/legacy/demo.xmind`：`check: PASS format=content.xml sheets=2 topics=15 relationships=1`。
- `moon run src/cmd --target js -- check fixtures/invalid/traversal.xmind`：`check: FAIL ... unsafe member ../evil.txt: parent-directory segment`。

结论：2026-12-14 复现时满足当时要求，且构建、测试与示例输出在另一台机器上逐项一致。

2026-12-22 复核（`34334d7`）：新鲜 clone 重跑 `moon check --deny-warn`、`moon build --target js --deny-warn`、`moon fmt --check`、`moon test --target js --deny-warn`（47/47）、`python3 scripts/stats.py`（2,816 / 2,304）、`python3 scripts/check_links.py`（PASS）、`bash scripts/demo.sh` 全部通过；4 个现代样本指纹与 Python 参考实现一致；mooncakes 0.1.0 包的 `src/` 与本仓库逐字节一致；在全新 MoonBit 工程中 `moon add 2200m-hh/moon-xmind-codec@0.1.0` 后 `moon check --deny-warn` 通过。

2026-12-27 rc3 复核（`c8f3302`）：按官方最新验收指南升级到 `moon 0.1.20261218`、`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)` 后，重跑 `moon check --deny-warn`、`moon build --target js --deny-warn`、`moon fmt --check`、`moon test --target js --deny-warn`（47/47）、`python3 scripts/stats.py`（2,816 / 2,304）、`python3 scripts/check_links.py`（PASS）、`bash scripts/demo.sh`（与 `docs/demo-output.txt` 逐字节一致）全部通过；`inspect` 与旧版 `check` 输出不变；另运行 `moon test --target all --deny-warn`，wasm / wasm-gc / js / native 四个后端均为 47/47。满足「moonc 不低于 1.0.0-rc3」。
