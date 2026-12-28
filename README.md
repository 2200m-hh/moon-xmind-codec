# moon-xmind-codec

[![ci](https://github.com/2200m-hh/moon-xmind-codec/actions/workflows/ci.yml/badge.svg)](https://github.com/2200m-hh/moon-xmind-codec/actions/workflows/ci.yml)

MoonBit 的 `.xmind` 文件编解码与确定性指纹工具（v0.1.0，已发布到 mooncakes.io）。

> 状态：v0.1.0 已发布（`moon add 2200m-hh/moon-xmind-codec`）。仓库 `main` 另提供基于 `wasm-gc` 的最小浏览器示例（`web/`，无需安装桌面软件即可在本地浏览器体验）。已能读取真实现代版 `content.json` 与旧版 `content.xml`，解析主题树、关系、边界、概要，执行 ZIP 成员安全校验（含原始成员名、真实解压长度与 CRC-32 的体积限制），对现代版与旧版均生成与 ZIP 压缩方式无关的规范化 SHA-256，并支持 Markdown 导出/导入与丢失报告。完整样式/主题保留与更完整的兼容矩阵仍在开发中；已知限制见文末。

## 为什么做

`.xmind` 本质是 ZIP：现代版把导图放在 `content.json`，旧版放在 `content.xml`。同一份内容重新压缩后 ZIP 字节会变，普通文件哈希无法判断「内容是否真的变了」。本项目用 RFC 8785 风格的规范化 JSON 做内容级指纹，并逐步补齐主题树解析、路径安全、Markdown 往返与 CI 检查。

## 当前能力

- 识别 `content.json`（现代版）与 `content.xml`（旧版）；两者并存时优先 JSON。
- 读取 ZIP 成员并自动校验 CRC。
- ZIP 安全校验：在 `@fpath.Fpath` 归一化之前检查中央目录中的原始成员名，拒绝绝对路径、盘符、反斜杠、冒号、控制字符、`.`/`..` 段、空段以及 Windows 会裁掉的尾随空格/点；限制成员数与解压大小；入库前扫描物理中央目录，要求物理条目数、EOCD 声明数、库解析唯一数三者一致，并校验每个本地头与 compressed_size 的物理边界，拒绝重复成员名与伪造结构。
- 解析主题树：Sheet / Topic / Children / 备注 / 标签 / 标记 / href，保留未知字段。
- 解析关系、边界、概要：sheet 级 `relationships`，topic 级 `boundaries` / `summaries` / summary children。
- 旧版 `content.xml` 结构化解析：sheet、topic、attached/detached、labels、notes、markers、relationships 映射到同一主题树；现代 JSON 与旧版 XML 共用 512 层主题嵌套上限，超限返回错误而不是栈溢出。
- Markdown 导出/导入：`@id`、`@labels`、`@markers`、`@href`、`@note`、`@boundary`、`@summary`、`@relationship` 元数据行；导出同时给出丢失报告。
- 结构差异：`diff` 按 ID 对齐，输出新增/删除主题、标题/备注/标签/标记/关系变化；有差异时退出码为 1。
- CLI 参数解析按命令 token 定位操作数，不依赖各后端注入的运行时前缀；无参数或缺少操作数时打印 usage 并以退出码 2 结束（回归样本见 `src/cli_args_test.mbt`）。
- JSON 检查报告 API：`report_json(bytes)` 一次返回 `ok` / `check` / `format` / 结构计数 / `digest` / `markdown` / `losses`，供 Web 前端与 CI 集成直接使用；拒绝包时输出干净的错误原因，不泄露编译器源码位置。
- 对现代版 `content.json` 生成规范化 SHA-256：
  - 对象键按 UTF-16 code unit 排序；
  - 字符串按 JSON 规则转义，保留 Unicode；
  - 整数 token 规范化；
  - 顶层数组顺序保持。
- CLI：
  - `inspect`：格式、成员数、sheet/topic/depth、指纹；
  - `fingerprint`：只输出内容指纹；
  - `check`：ZIP 安全 + JSON/XML 解析 + 主题树检查；
  - `markdown`：导出 Markdown，并打印 `# LOSS:` 丢失项；
  - `diff`：比较两个 `.xmind`，输出新增/删除/修改；无差异退出 0，有差异退出 1。

## 安装

### 从源码构建 CLI（可选）

先安装 MoonBit 工具链（安装说明见 <https://www.moonbitlang.com/download>），要求 **moonc 不低于 `1.0.0-rc3`**（当前已在 `v1.0.0-rc3+59b6157b9` 验证；用 `moon version --all` 查看），确认 `moon version` 可用；JS 后端需要 Node.js。

```bash
git clone https://github.com/2200m-hh/moon-xmind-codec.git
cd moon-xmind-codec
moon update
moon build --target js
node _build/js/debug/build/cmd/cmd.js check fixtures/legacy/demo.xmind
```

### 作为 MoonBit 库

已发布到 mooncakes.io（`2200m-hh/moon-xmind-codec@0.1.0`）：

```bash
moon add 2200m-hh/moon-xmind-codec
```

库入口为 `src/lib.mbt`，主要 API 见各 `src/*.mbt` 的 `pub fn`；运行 `moon info` 可生成接口摘要。

## 快速开始

```bash
moon check --deny-warn
moon test --target js --deny-warn
moon run src/cmd --target js -- inspect fixtures/modern/real-app-fixture.xmind
moon run src/cmd --target js -- fingerprint fixtures/modern/real-app-fixture.xmind
moon run src/cmd --target js -- check fixtures/legacy/demo.xmind
moon run src/cmd --target js -- markdown fixtures/generated/modern-relations.xmind
moon run src/cmd --target js -- diff fixtures/modern/minimal.xmind fixtures/generated/minimal-diff.xmind
```

预期输出（路径随机器变化）：

```text
path=fixtures/modern/real-app-fixture.xmind format=content.json members=6 sheets=1 topics=6 depth=2 relationships=0 digest=4c1d7c79ce99c3debf25a49874e5a22c054971335abc8fd88eff3ad06b955f66
4c1d7c79ce99c3debf25a49874e5a22c054971335abc8fd88eff3ad06b955f66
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
```

恶意样本 `fixtures/invalid/traversal.xmind` 的 `check` 会以非零退出并提示 `parent-directory segment`。

一键离线演示：`bash scripts/demo.sh`；输出留档见 `docs/demo-output.txt`（CI 会逐字节比对两者一致）。

## 浏览器示例（wasm-gc，最小 Web Demo）

`web/xmind-codec.wasm` 为编译产物（约 221 KB，**零外部 import**），不入库；一条命令即可从源码构建并启动本地静态服务：

```bash
bash scripts/build-web.sh
python3 -m http.server 8765 -d web
# 浏览器打开 http://localhost:8765/
```

页面能力（纯本地浏览器运行，不上传文件）：

- 一键切换 7 个内置离线样本：现代 JSON 基线、STORED 重打包、键序反转、修改标题、旧版 `content.xml`、关系/边界/概要、`../` 路径逃逸攻击包；
- 实时查看 `check` 通过/拒绝状态、格式、ZIP 成员数、主题结构、内容指纹（SHA-256）、Markdown 导出与 `# LOSS:` 丢失报告；
- 支持选择或拖拽自己的 `.xmind` 文件；Markdown 通过 `textContent` 渲染，避免不可信标题注入 HTML；
- 浏览器需支持 Wasm-GC（Chrome/Edge 119+、Firefox 120+、Safari 18.2+ 等现代版本）。`file://` 直接双击会被浏览器拦截 wasm 加载，请用上方的 `http.server`。

从源码重新构建 `.wasm` 与运行自动化测试：

```bash
bash scripts/build-web.sh   # moon build --target wasm-gc --release 并生成 web/xmind-codec.wasm
bash scripts/test-web.sh    # 需要 Node.js >= 22 与 Chrome/Chromium：跑 wasm 直测 + 无头浏览器端到端测试
```

`test-web.sh` 覆盖：零外部 import 断言、7 个内置样本结果断言、指纹不变量与状态隔离、空输入/垃圾字节边界、7 个按钮点击、文件选择上传、拖拽投放拒绝路径、页面零未捕获异常、Markdown 纯文本防注入检查。

## 持续集成

`.github/workflows/ci.yml` 包含两个 job：

- `check (ubuntu-latest / macos-latest / windows-latest)`：`moon check --deny-warn`、`moon build --target all --deny-warn`、`moon build --target wasm-gc --release --deny-warn`、`moon fmt --check`、`moon test --target all --deny-warn`、`moon test --target all --release --deny-warn`、`git diff --check`；
- `web-demo (ubuntu-latest)`：链接检查、代码行数统计、内置 Web 样本与 fixtures 一致性检查（`make_web_samples.py --check`）、`demo.sh` 输出逐字节比对、`scripts/test-web.sh` 真实 Chrome 端到端测试。

## 已验证事实（2026-12-12 初测，2026-12-27 rc3 复核）

- 4 个现代样本的 MoonBit 指纹与 Python `json.dumps(sort_keys=True, separators=(',',':'), ensure_ascii=False)` + SHA-256 参考实现逐字节一致。
- 同一 `content.json` 分别用 DEFLATE level 1/9、STORED、增加一个 `metadata.json` 成员、反转 JSON 对象键序重新打包，指纹均为 `e146142bf5c03df7a5e814ba48d4a693513367300ca30b1ae067ae54a4b64b22`。
- 改一个根主题标题后，指纹变为 `f7039b6fb6d4fcb9fb2d546c41422ffbf7c75d59b2734757742a39c1ec087123`。
- `moon test --target all --deny-warn`：wasm / wasm-gc / js / native 四个后端均 **53/53** 通过；`moon test --target all --release --deny-warn` 四后端同样 **53/53** 通过（2026-12-28 实测）。
- 当前非测试源码 3,011 行（含注释/空行）；按「去空行、去注释、不含 `*_test.mbt`」严格口径为 **2,459 行**（2026-12-28，`scripts/stats.py`）。
- `real-app-fixture.xmind` 解析为 1 个 sheet、6 个 topic、depth 2；`metadata.xmind` 的 notes/labels/markers/href 均可读取。
- 旧版 `demo.xmind` 解析为 2 个 sheet、15 个 topic、depth 4、1 条 relationship；`check` 输出 `check: PASS format=content.xml`。
- 关系/边界样本 `modern-relations.xmind` 解析为 6 个 topic、1 条 relationship、1 个 boundary、1 个 summary；Markdown 往返后结构与元数据保持。
- 真实现代样本 `real-app-fixture.xmind` 含 `content.json` + 占位 `content.xml` + `metadata.json` + `manifest.json` + 缩略图，`metadata.json` 记录 creator `Vana 26.02.04171`；旧版 `demo.xmind` 只含 `content.xml`、`styles.xml`、`comments.xml`，`content.xml` 为 xmap 2.0。
- 2026-12-27 在 `moonc v1.0.0-rc3+59b6157b9` 下复核：`moon check` / `moon build --target js` / `moon fmt --check` / `moon test --target js`（47/47）全部通过，`scripts/demo.sh` 输出与 `docs/demo-output.txt` 逐字节一致；`moon test --target all` 在 wasm / wasm-gc / js / native 四个后端均为 47/47。
- 2026-12-28 补强复核：新增 `report_json` API（`src/report.mbt`，含 6 条单元测试）与 `wasm-gc` 最小 Web 示例（`src/cmd/wasm`、`web/`）；本地在 `moonc v1.0.0-rc3+59b6157b9` 下通过 `moon check --deny-warn`、`moon build --target all --deny-warn`、`moon fmt --check`、四后端 debug 与 release 测试（各 53/53）、`bash scripts/verify.sh`、`bash scripts/test-web.sh`（Node 直测 + 本机 Chromium 146 无头浏览器端到端实测，截图人工复核）；CI 扩展为 Ubuntu/macOS/Windows 三系统矩阵 + `web-demo` 浏览器测试 job，实时结果见顶部 CI 徽章。

## 材料

- [兼容矩阵](docs/COMPATIBILITY.md)：样本级支持/未支持/未验证边界。
- [证据索引](docs/EVIDENCE.md)：每条声明 → 代码 → 测试 → 命令。
- [三分钟演示](docs/DEMO.md)：离线脚本、预期输出与演示步骤（验收不要求录屏）。
- [一页申报骨架](docs/APPLICATION-SKELETON.md)：**不是正文，需本人改写**。
- [需求→软件](docs/REQUIREMENTS.md)：真实需求、用户故事与官方验收标准对应。
- [AI 使用说明](docs/AI-USAGE.md)：AI 参与范围、本人负责范围、失误与修正。
- [答辩 Q&A](docs/QA.md)：14 个追问与证据锚点。
- [事实卡片](docs/FACTS.md)：给申报人写正文用，列出可写/不可写/待确认。
- [提交前检查清单](docs/FINAL-CHECKLIST.md)：发布前逐项检查。
- [报名表清单](docs/REGISTRATION.md)：字段、敏感信息边界、申报书硬要求。
- 浏览器示例：`web/`（预编译 `wasm-gc` + 7 个内置样本 + 文件选择/拖拽），测试入口 `scripts/test-web.sh`。
- 数字统一由 `python scripts/stats.py` 生成；当前有效非测试源码 2,459 行、测试 53/53。

## 已知限制

- 数字统一走 ECMAScript `ToString` 兼容的 Double 渲染，`1e21` 与 `1000000000000000000000`、`-0` 与 `0`、超 2^53 整数等价写法指纹一致；极端次正规数 `5e-324` 在 JS 后端实测渲染为 `5e-324`，未发现与 `0` 碰撞，更多边界仍待扩展样本。
- 旧版 `content.xml` 已结构化解析并生成内容指纹，但 `styles.xml`、`comments.xml` 尚未保留。
- Markdown 导出会丢失未知 JSON 字段、summary child topics、嵌套 detached topics；导出时以 `# LOSS:` 明确列出。
- ZIP 路径安全在归一化前检查原始成员名，拒绝 `..`、绝对路径、盘符、反斜杠、冒号、控制字符、空段和尾随空格/点；入库前扫描物理中央目录并要求「物理条目数 == EOCD 声明数 == 库解析唯一数」，用原始目录名查重并列出重复名称；同时按无符号边界校验每个本地头偏移与 compressed_size。伪造 EOCD 条目数、伪造 compressed_size、`dir\evil.txt`、`foo/.. /evil.txt`、含 NUL 的名字在 `fixtures/invalid/` 中均有回归样本，均被拒绝且不触发库的未捕获异常。
- 主题嵌套上限为 512 层；现代 JSON 与旧版 XML 都返回可读错误，`fixtures/invalid/legacy-deep-2000.xmind` 覆盖 2,000 层旧版 XML。
- 解压体积按**真实解出长度**与 CRC-32 校验，不采信头部声明值；但所依赖的解压库没有带输出上限的流式接口，篡改声明值的恶意包会先完整解压再被拒绝，其内存占用取决于真实大小（实测 48,726 字节的样本先膨胀到 50,000,000 字节，约 2.5 秒返回错误、退出码 1）。
- 兼容性结论基于有限样本，不声称覆盖所有 XMind 版本。
- 浏览器示例需要支持 Wasm-GC 的现代浏览器，并通过本地 HTTP 服务访问（非 `file://`）；只调用现有只读解析能力，不在浏览器里写回 `.xmind`。

## 样本与许可证

样本来源、提交号、许可证与 SHA-256 见 [`fixtures/README.md`](fixtures/README.md)。项目代码使用 MIT 许可证；第三方依赖 `bobzhang/zip`（Apache-2.0）、`gmlewis/sha256`（Apache-2.0）、`Milky2018/xml`（Apache-2.0）与 `moonbitlang/x`（Apache-2.0）的许可证与用途在提交材料中列明。

## 路线图

1. ✅ 主题树模型与未知字段保留。
2. ✅ ZIP 路径安全与资源上限（基础版）。
3. ✅ `inspect` / `fingerprint` / `check` CLI 子命令与退出码。
4. ✅ 旧版 `content.xml` 结构化解析（基础版）。
5. ✅ 关系/边界/概要与 Markdown 往返丢失报告。
6. 真实样本兼容矩阵、✅ CI 实际运行、证据索引。
7. ✅ 多系统 CI（三系统矩阵 + all-target debug/release 测试）与最小 `wasm-gc` 浏览器示例。
