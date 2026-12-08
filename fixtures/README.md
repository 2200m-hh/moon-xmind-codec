# Fixtures

用于 `.xmind` 编解码测试的真实样本与派生变体。所有第三方样本均来自公开仓库，按原仓库许可证使用；派生变体由本项目脚本从样本内容重新打包生成，不再引入新的版权内容。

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

## 派生变体（`generated/`）

由 `fixtures/modern/minimal.xmind` 的 `content.json` 重新打包：

| 文件 | 打包方式 | 用途 | SHA-256 |
|---|---|---|---|
| `generated/minimal-deflate-1.xmind` | DEFLATE level 1 | 与 level 9/STORED 对比指纹一致 | `86483aa260a6b4cec355e833ddb2f779bd483ba57735e004b20ea6006eb916a6` |
| `generated/minimal-deflate-9.xmind` | DEFLATE level 9 | 基准；小样本上与 level 1 字节相同 | `86483aa260a6b4cec355e833ddb2f779bd483ba57735e004b20ea6006eb916a6` |
| `generated/minimal-stored.xmind` | STORED（不压缩） | 证明 ZIP 字节变化不影响内容指纹 | `6a84ebcc6ca2e67de51faba27c547441e05bd2201a123a04053354b17a47da20` |
| `generated/minimal-extra-member.xmind` | DEFLATE level 9 + 额外 `metadata.json` | 证明 ZIP 成员集合变化不影响内容指纹 | `48dda81b50c5a689736fd92b39a9af897eb9445f53018102b40753b608997bf7` |
| `generated/minimal-reordered.xmind` | DEFLATE level 9 + 反转 JSON 键序 | 证明对象键序不影响指纹 | `0564d11842347a624484531708b6b5e416734b08a8e950d32501e4fb8171d9b6` |
| `generated/minimal-changed.xmind` | DEFLATE level 9 + 改标题 | 证明内容变化会改变指纹 | `c411266f5988f0c0495ccc7fb7b0176811f706cada9d31bc5fd512899f559a7b` |
| `generated/modern-relations.xmind` | 手写现代 JSON + 固定时间戳 | 测试 relationships / boundaries / summaries / summary children 解析与 Markdown 往返 | `1d6bf216be879dbe6d8613bd2b86144b409be41f0aa1f2582403d71f890a7c0e` |
| `generated/minimal-diff.xmind` | 由 minimal 修改：删 Payment、加 Refund/Q3、加 note/relationship | 测试 `diff` 的新增/删除/字段变化 | `22db0e9da251a36080eb29023dae6f9ca1e3934987eea6a35cc8b73117b780e7` |

## 无效样本（`invalid/`）

| 文件 | 构造方式 | 用途 | SHA-256 |
|---|---|---|---|
| `invalid/traversal.xmind` | 含 `content.json` + `../evil.txt` | 验证 ZIP 路径逃逸拒绝策略 | `556fc5c431af6ee16c29276f15d8bb46bee5f8da9d2f28c8fe73cc520294ca2d` |

> 该样本是手工构造的恶意输入，不含真实用户数据；仅用于安全回归测试。

## 重新生成派生变体

```bash
python scripts/make_generated_fixtures.py
```

脚本只读取 `modern/minimal.xmind` 的 `content.json`，用 Python 标准库 `zipfile` 重新打包；不联网、不修改原始样本。

## 使用边界

- 这些样本用于格式兼容性与回归测试，不构成对 XMind 全部版本/全部特性的兼容性认证。
- 第三方样本的版权归原仓库/原作者；本项目按其 MIT 许可证使用，并在提交材料中保留来源与许可证说明。
- 若要新增样本，必须同时记录来源 URL、提交号、许可证、SHA-256 与成员结构。
