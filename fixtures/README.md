# Fixtures

用于 `.xmind` 编解码测试的真实样本、派生变体与边界/恶意样本。所有第三方样本均来自公开仓库，按原仓库许可证使用；派生变体由本项目脚本从样本内容重新打包生成，不再引入新的版权内容。

当前清单：仓库内真实样本 5 个（`modern/` 4 + `legacy/` 1）、派生变体 15 个（`generated/`）、无效/边界样本 8 个（`invalid/`）；另在 [`external-corpus.json`](external-corpus.json) 固定了 19 个外部真实/恶意语料（按需下载、不入库）。

## 真实样本

| 文件 | 格式 | 来源 | 提交 | 许可证 | 大小 | SHA-256 |
|---|---|---|---|---|---|---|
| `modern/minimal.xmind` | `content.json` | [`ivan-94/xmind-cli`](https://github.com/ivan-94/xmind-cli) `tests/fixtures/xmind/minimal.xmind` | `62deb0f9c091864c5045e4f856fd4e11e9537e5f` | MIT（`Cargo.toml`） | 275 B | `0e1285dade1ebaa80f2b1d1aab0b2a68beb34498a8e14c61d173b3118f3774b0` |
| `modern/metadata.xmind` | `content.json` | 同上 `metadata.xmind` | 同上 | MIT | 467 B | `0e848ac74ea5942fd09307df45e6ba01b5e25722ed16dbb10d39dbc83928719a` |
| `modern/multiple-sheets.xmind` | `content.json` | 同上 `multiple-sheets.xmind` | 同上 | MIT | 288 B | `1b0e488197d00770b284f97014a1c8b1c912cb3d795c9b89242cda1af2e94c89` |
| `modern/real-app-fixture.xmind` | `content.json` + 占位 `content.xml` + `metadata.json` + `manifest.json` + 缩略图 | 同上 `real-app/real-app-fixture.xmind` | 同上 | MIT | 129,463 B | `5f1c3737cd66ab1c35903aee268018899882afbdd80ac156e98ce299b770595f` |
| `legacy/demo.xmind` | `content.xml` + `styles.xml` + `comments.xml` | [`zhuifengshen/xmind`](https://github.com/zhuifengshen/xmind) `example/demo.xmind` | `be2966776f2a7262b6a9960682380571a2e91ccf` | MIT（仓库 `LICENSE`，版权含 XMind, Ltd） | 4,263 B | `82a05ef268632091605a05d82aaee9a14ceb26123987e3af33625d4696c8abac` |

### 样本特征

- `modern/real-app-fixture.xmind` 是真实 XMind 应用生成的包：`metadata.json` 的 `creator` 为 `{"name":"Vana","version":"26.02.04171"}`；`manifest.json` 列出 `content.json`、`metadata.json`、`Thumbnails/thumbnail.png`；同时含一份旧版 `content.xml`，但它是现代包内的占位/兼容成员，**不能据此判定为旧版**。本项目因此优先检测 `content.json`。
- `legacy/demo.xmind` 只含 `content.xml`、`styles.xml`、`comments.xml`；`content.xml` 根元素为 `<xmap-content timestamp="1545567997164" version="2.0" ...>`，可作为 xmap 2.0 旧版样本。
- `modern/minimal.xmind` 等三个小样本是仓库测试夹具，结构简洁，适合做指纹不变量与错误分支测试；不等同于真实应用导出的完整包。

## 固定外部真实语料（`external-corpus.json`）

[`external-corpus.json`](external-corpus.json) 固定了 19 个来自 9 个公开仓库的 `.xmind` 文件（共 1,083,564 字节），用于 `scripts/fetch_corpus.py` 与 `scripts/test_corpus.py` 的真实语料往返测试：

- 每条记录包含 `id`、`repo`、`commit`（完整 40 位提交号）、`path`、`url`（固定 commit 的 raw URL）、`file`（下载到的本地文件名）、`bytes`、`sha256`、`format`（`content.json` / `content.xml`）、`expect`（`valid` / `invalid`）、`license`、`license_url` 与 `features`；
- 构成：现代 `content.json` 8 个（489,632 B）、旧版 `content.xml` 10 个（593,914 B）、恶意包 1 个（`xmind-cli-malformed`，18 B）；
- 许可证：18 个 MIT、1 个 MIT OR Apache-2.0（`ryusui-hiro/document-svg`，按 `LICENSE-MIT` 使用），`license_url` 指向固定 commit 的许可证原文；
- 下载位置 `fixtures/corpus/` 已在 `.gitignore` 中忽略，不随仓库分发；二进制文件仅通过 SHA-256 锁定与校验。

```bash
python3 scripts/fetch_corpus.py            # 下载到 fixtures/corpus/ 并校验 SHA-256
python3 scripts/fetch_corpus.py --check    # 只校验已缓存文件
python3 scripts/test_corpus.py             # 构建 CLI 并对 19 个样本做往返/拒绝测试
```

覆盖来源：`tobyqin/xmindparser`、`tobyqin/xmind2testlink`、`zhuifengshen/xmind`、`zhuifengshen/xmind2testcase`、`ivan-94/xmind-cli`、`sky-y/xmindoc`、`skyjjgw/xmind-to-html`、`libai4hao/xmind2obsidian`、`ryusui-hiro/document-svg`。

## 派生变体（`generated/`）

由 `fixtures/modern/minimal.xmind` 的 `content.json` 重新打包；标为「手写 JSON」的变体为本项目合成的最小结构，不含第三方内容：

| 文件 | 打包方式 | 用途 | SHA-256 |
|---|---|---|---|
| `generated/minimal-deflate-1.xmind` | DEFLATE level 1 | 与 level 9/STORED 对比指纹一致 | `86483aa260a6b4cec355e833ddb2f779bd483ba57735e004b20ea6006eb916a6` |
| `generated/minimal-deflate-9.xmind` | DEFLATE level 9 | 基准；小样本上与 level 1 字节相同 | `86483aa260a6b4cec355e833ddb2f779bd483ba57735e004b20ea6006eb916a6` |
| `generated/minimal-stored.xmind` | STORED（不压缩） | 证明 ZIP 字节变化不影响内容指纹 | `6a84ebcc6ca2e67de51faba27c547441e05bd2201a123a04053354b17a47da20` |
| `generated/minimal-extra-member.xmind` | DEFLATE level 9 + 额外 `metadata.json` | 证明 ZIP 成员集合变化不影响内容指纹 | `48dda81b50c5a689736fd92b39a9af897eb9445f53018102b40753b608997bf7` |
| `generated/minimal-reordered.xmind` | DEFLATE level 9 + 反转 JSON 键序 | 证明对象键序不影响指纹 | `0564d11842347a624484531708b6b5e416734b08a8e950d32501e4fb8171d9b6` |
| `generated/minimal-changed.xmind` | DEFLATE level 9 + 改标题 | 证明内容变化会改变指纹 | `c411266f5988f0c0495ccc7fb7b0176811f706cada9d31bc5fd512899f559a7b` |
| `generated/modern-relations.xmind` | 手写现代 JSON + 固定时间戳 | 测试 relationships / boundaries / summaries / summary children 解析与 Markdown 往返 | `1d6bf216be879dbe6d8613bd2b86144b409be41f0aa1f2582403d71f890a7c0e` |
| `generated/modern-lint-issues.xmind` | 手写现代 JSON：重复标签/重复主题 id、越界边界、空标题、悬空关系与 2 条关系 | 测试语义 Linter 的 3 Error + 2 Warning 与 Web Lint 面板（结构 `check` 仍 PASS） | `cdbf05b9c0dce1dcac2e3c23336cd3cc5741fe9db896eba14e10a897b297e966` |
| `generated/minimal-diff.xmind` | 由 minimal 修改：删 Payment、加 Refund/Q3、加 note/relationship | 测试 `diff` 的新增/删除/字段变化 | `22db0e9da251a36080eb29023dae6f9ca1e3934987eea6a35cc8b73117b780e7` |
| `generated/duplicate-id-left.xmind` | 手写 JSON：同一父节点下两个 `id: dup` 的主题（A、B） | 重复主题 id 按出现顺序对齐（基准） | `9bd32b8525fa4d75b4a9567ef7228ccf2164291c4fd125065b515df3065199b3` |
| `generated/duplicate-id-right.xmind` | 同上，第二个重复 id 主题改名为 C | 只应报出 1 处 `B -> C` | `8bf0f8398454dda1707aa5529d5520ed9b1a00c2714a7724012b86fd916f22d0` |
| `generated/duplicate-sheet-left.xmind` | 手写 JSON：两个 `id: sheet-dup` 的画布 | 重复画布 id 按出现顺序对齐（基准） | `d0634fbc0811d17e2402754b22b006cb5a15f36eb8c12bd2cb4bc7ec4119acf1` |
| `generated/duplicate-sheet-right.xmind` | 同上，第二个画布根主题改名 | 只应报出 1 处根主题标题变化 | `0e4d3ae98d18478708334e4285089458fef2d5701c2f4a2be30aa7b4988cd2c7` |
| `generated/duplicate-rel-left.xmind` | 手写 JSON：同一画布内两个 `id: rel` 的关系 | 重复关系 id 按出现顺序对齐（基准） | `e3bcc2887f352cfb89c47105bfbaa07a7a8dfc424a1d123fc4f65cd8550ce4f0` |
| `generated/duplicate-rel-right.xmind` | 同上，第二个关系改标题 | 只应报出 1 处关系标题变化 | `5e65de16c22038a653420e3278f452e477c5c16d43e11dfb4c54c6e274f92a8d` |

## 无效样本（`invalid/`）

| 文件 | 构造方式 | 用途 | SHA-256 |
|---|---|---|---|
| `invalid/traversal.xmind` | 含 `content.json` + `../evil.txt` | 验证 ZIP 路径逃逸拒绝策略 | `556fc5c431af6ee16c29276f15d8bb46bee5f8da9d2f28c8fe73cc520294ca2d` |
| `invalid/duplicate-content.xmind` | 含两个同名 `content.json` 中央目录条目 | 验证 EOCD 条目数与唯一成员数不一致时被拒绝 | `5268eb94c2009bbcd1a44edd5867b1e208eaf74b6e0f4f9293a439040c6b5fdf` |
| `invalid/forged-eocd-count.xmind` | EOCD 声明条目数被伪造，隐藏重复成员 | 验证物理条目数、声明数、库唯一数三方一致 | `388d5bf06adb570fd92e154dc4102e2834ef618aec4c7c2e0871f4cec77ecd05` |
| `invalid/forged-compressed-size.xmind` | 中央目录 `compressed_size` 超出实际数据 | 验证本地头/载荷边界检查先于库分配 | `7d2dff56f6c6361f81678402d0de69faf4c28de3fd2af426e0a861960f47ccbf` |
| `invalid/raw-backslash.xmind` | 原始成员名 `dir\evil.txt` | 验证反斜杠在 `Fpath` 归一化前被拒绝 | `1153af07a17291839542d8c7b9eb3eb8257ac55831abacefe1eca0e15178cfcc` |
| `invalid/raw-trailing-space.xmind` | 原始成员名 `foo/.. /evil.txt` | 验证 Windows 尾随空格裁剪不能绕过 `..` 检查 | `66062bab3f84371bdd50aef45003b43f8d82f4b3f803c9c0b431f4b7aa15ca80` |
| `invalid/raw-nul.xmind` | 原始成员名含 NUL | 验证控制字符在归一化/截断前被拒绝 | `5545ec34dc348791cfd0a8e09c2df3b1d25037f445344572dbdcecf1cfa156e7` |
| `invalid/legacy-deep-2000.xmind` | 2,000 层嵌套的旧版 `content.xml` | 验证主题嵌套上限，避免递归栈溢出 | `e607ac829860ec72a05f759a0872e84304d2d16103a5fa7667a74e5a2de6ce7f` |

> 以上均为手工构造的恶意/边界输入，不含真实用户数据；仅用于安全回归测试。

## 重新生成派生变体

```bash
python scripts/make_generated_fixtures.py
```

脚本只读取 `modern/minimal.xmind` 的 `content.json`，用 Python 标准库 `zipfile` 重新打包；不联网、不修改原始样本。

## 使用边界

- 这些样本用于格式兼容性与回归测试，不构成对 XMind 全部版本/全部特性的兼容性认证；`scripts/test_corpus.py` 要求每个有效样本写回后与原始内容 `diff: identical`，恶意样本被干净拒绝。
- 第三方样本的版权归原仓库/原作者；本项目按其许可证使用，来源与许可证记录在本文件与 `external-corpus.json` 中。
- 若要新增样本，必须同时记录来源 URL、提交号、许可证、SHA-256 与成员结构。
