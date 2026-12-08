# moon-xmind-codec

MoonBit 的 `.xmind` 文件编解码与确定性指纹工具（W1 增量阶段）。

> 状态：W1。已能读取真实现代版 `content.json` 与旧版 `content.xml`，解析主题树，执行 ZIP 成员安全校验，并对现代版生成与 ZIP 压缩方式无关的规范化 SHA-256。关系/边界、Markdown 往返、旧版 XML 结构化解析与旧版指纹仍在开发中。当前代码不是可发布版本。

## 为什么做

`.xmind` 本质是 ZIP：现代版把导图放在 `content.json`，旧版放在 `content.xml`。同一份内容重新压缩后 ZIP 字节会变，普通文件哈希无法判断「内容是否真的变了」。本项目用 RFC 8785 风格的规范化 JSON 做内容级指纹，并逐步补齐主题树解析、路径安全、Markdown 往返与 CI 检查。

## 当前能力

- 识别 `content.json`（现代版）与 `content.xml`（旧版）；两者并存时优先 JSON。
- 读取 ZIP 成员并自动校验 CRC。
- ZIP 安全校验：拒绝绝对路径、盘符、反斜杠、`..` 段；限制成员数与解压大小。
- 解析主题树：Sheet / Topic / Children / 备注 / 标签 / 标记 / href，保留未知字段。
- 对现代版 `content.json` 生成规范化 SHA-256：
  - 对象键按 UTF-16 code unit 排序；
  - 字符串按 JSON 规则转义，保留 Unicode；
  - 整数 token 规范化；
  - 顶层数组顺序保持。
- CLI：
  - `inspect`：格式、成员数、sheet/topic/depth、指纹；
  - `fingerprint`：只输出内容指纹；
  - `check`：ZIP 安全 + JSON 解析 + 主题树检查。

## 快速开始

```bash
moon check --deny-warn
moon test --target js --deny-warn
moon run src/cmd --target js -- inspect fixtures/modern/real-app-fixture.xmind
moon run src/cmd --target js -- fingerprint fixtures/modern/real-app-fixture.xmind
moon run src/cmd --target js -- check fixtures/invalid/traversal.xmind
```

预期输出（路径随机器变化）：

```text
path=fixtures/modern/real-app-fixture.xmind format=content.json members=6 sheets=1 topics=6 depth=2 digest=4c1d7c79ce99c3debf25a49874e5a22c054971335abc8fd88eff3ad06b955f66
4c1d7c79ce99c3debf25a49874e5a22c054971335abc8fd88eff3ad06b955f66
check: FAIL Failure(... unsafe member ../evil.txt: parent-directory segment)
```

## 已验证事实（2026-12-08）

- 4 个现代样本的 MoonBit 指纹与 Python `json.dumps(sort_keys=True, separators=(',',':'), ensure_ascii=False)` + SHA-256 参考实现逐字节一致。
- 同一 `content.json` 分别用 DEFLATE level 1/9、STORED、增加一个 `metadata.json` 成员、反转 JSON 对象键序重新打包，指纹均为 `e146142bf5c03df7a5e814ba48d4a693513367300ca30b1ae067ae54a4b64b22`。
- 改一个根主题标题后，指纹变为 `f7039b6fb6d4fcb9fb2d546c41422ffbf7c75d59b2734757742a39c1ec087123`。
- `moon test --target js`：17/17 通过。
- 当前非测试代码 822 行（`src/*.mbt` + `src/cmd/*.mbt`，不含 `*_test.mbt`；2026-12-08）。
- `real-app-fixture.xmind` 解析为 1 个 sheet、6 个 topic、depth 2；`metadata.xmind` 的 notes/labels/markers/href 均可读取。
- 真实现代样本 `real-app-fixture.xmind` 含 `content.json` + 占位 `content.xml` + `metadata.json` + `manifest.json` + 缩略图，`metadata.json` 记录 creator `Vana 26.02.04171`；旧版 `demo.xmind` 只含 `content.xml`、`styles.xml`、`comments.xml`，`content.xml` 为 xmap 2.0。

## 已知限制

- 数字规范化只覆盖整数与 MoonBit 最短 Double 表示；尚未完整实现 ECMAScript `ToString` 的全部边界（例如 `1e21`、`-0` 的极端形态）。
- 旧版 `content.xml` 目前只做识别与读取，未做结构化解析与指纹。
- 关系/边界、Markdown 往返丢失报告尚未实现。
- ZIP 路径安全已拒绝 `..`、绝对路径、盘符、反斜杠；重复名依赖 ZIP 库的 Map 去重，未在原始中央目录层单独校验。
- 兼容性结论基于有限样本，不声称覆盖所有 XMind 版本。

## 样本与许可证

样本来源、提交号、许可证与 SHA-256 见 [`fixtures/README.md`](fixtures/README.md)。项目代码使用 MIT 许可证；第三方依赖 `bobzhang/zip`（Apache-2.0）与 `gmlewis/sha256`（Apache-2.0）的许可证与用途在提交材料中列明。

## 路线图

1. ✅ 主题树模型与未知字段保留。
2. ✅ ZIP 路径安全与资源上限（基础版）。
3. ✅ `inspect` / `fingerprint` / `check` CLI 子命令与退出码。
4. 旧版 `content.xml` 结构化解析。
5. 关系/边界与 Markdown 往返丢失报告。
6. 真实样本兼容矩阵、CI 实际运行、证据索引。
