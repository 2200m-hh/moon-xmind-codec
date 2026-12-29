# 四分钟演示脚本

**目标**：让评审在 4 分钟内看到「字节变了但内容没变」「内容变了」「危险包被拒绝」「旧版能读」「往返有边界」「旧版/现代版原生写回」「语义错误被 Lint 拦住」，「语义错误被自动修复」以及「浏览器里用均衡思维导图工作台检查并导出 `.xmind` / SVG」。

**前置**：仓库已 clone；MoonBit 工具链可用；CLI 演示全程离线，不依赖 XMind 安装或网络。

**在线入口（可选）**：评审若联网，可直接打开 <https://2200m-hh.github.io/moon-xmind-codec/> 在浏览器内体验下表第 4 分钟对应的 wasm-gc 工作台（无需本地构建）。

```bash
cd moon-xmind-codec
bash scripts/demo.sh
```

## 时间轴

| 时间 | 命令 | 预期输出 | 讲解要点 |
|---|---|---|---|
| 0:00–0:20 | `inspect fixtures/modern/real-app-fixture.xmind` | `format=content.json members=6 sheets=1 topics=6 depth=2` + digest | 这是 XMind 26.02 真实应用包；同时含占位 `content.xml`，程序仍正确识别为现代版 |
| 0:20–0:50 | 对 4 个变体分别 `fingerprint` | 4 个输出完全相同 `e146142b...64b22` | DEFLATE/STORED、额外成员、键序反转都不影响逻辑内容指纹 |
| 0:50–1:10 | `fingerprint fixtures/generated/minimal-changed.xmind` | `f7039b6f...87123` | 只改一个根主题标题，指纹就变；不是文件哈希 |
| 1:10–1:40 | `diff fixtures/modern/minimal.xmind fixtures/generated/minimal-diff.xmind` | `diff: 5 change(s)`；`- Payment`、`+ Refund`、`+ Q3`、notes、relationship | 指纹只说「变了」；diff 说「哪里变了」，这是从检测到定位的闭环 |
| 1:40–2:05 | `check fixtures/legacy/demo.xmind` | `check: PASS format=content.xml sheets=2 topics=15 relationships=1` | 旧版 xmap 2.0 也能解析；关系也计数 |
| 2:05–2:25 | `check fixtures/invalid/traversal.xmind` | `check: FAIL ... parent-directory segment`，`exit=1` | 路径逃逸被拒绝，错误可定位，退出码可用于 CI |
| 2:25–2:55 | `markdown fixtures/generated/modern-relations.xmind` | `@relationship` / `@boundary` / `@summary` + 子主题 `@role: summary`（可再导入且无 LOSS）；含样式等未知字段时才出现 `# LOSS:` | Markdown 往返不假装无损：summary 子主题、嵌套 detached、多行备注都能往返；真正未表示的未知 JSON 字段才列出 loss |
| 2:55–3:20 | `export fixtures/legacy/demo.xmind <临时文件>` + `check` | `export: PASS format=content.json bytes=1177 members=3 ... topics=15` + `check: PASS format=content.json sheets=2 topics=15 relationships=1` | 原生 `.xmind` 写回闭环：旧版 `content.xml` 直接重编码为标准现代 `.xmind`（DEFLATE `content.json` + `manifest.json` + `metadata.json`） |
| 3:20–3:40 | `lint fixtures/generated/modern-lint-issues.xmind` + `lint fixtures/generated/modern-relations.xmind` | 首行 `lint: FAIL sheets=1 errors=3 warnings=2`，逐条规则与位置，`exit=1`；干净样本 `lint: PASS ...`，`exit=0` | 结构检查只保证「包能读」，语义 Linter 额外拦截重复 id、悬空关系/概要、越界范围、空标题与重复标签；退出码可直接接 CI |
| 3:40–4:05 | `fix fixtures/generated/modern-lint-issues.xmind <临时文件>` + `lint <临时文件>` | `fix: PASS applied=4 errors=3->0 warnings=2->1`，逐条 `fixed[...]`；修复后 `lint: PASS sheets=1 errors=0 warnings=1`（仅剩 `empty-title`） | 从「发现问题」到「安全自动修复」闭环：重复 id 后续改名 `plan~2`、labels 去重、越界 boundary 与悬空 relationship 删除，不自动编造空标题；对已修复包再 `fix` 字节不变 |
| 4:05–4:15 | 收束 | — | 「读得进、写得回、验得出、查得出语义问题、修得安全、说得清边界」 |

## 逐条命令与输出

```bash
moon run src/cmd --target js -- inspect fixtures/modern/real-app-fixture.xmind
# path=... format=content.json members=6 sheets=1 topics=6 depth=2
# digest=4c1d7c79ce99c3debf25a49874e5a22c054971335abc8fd88eff3ad06b955f66

moon run src/cmd --target js -- fingerprint fixtures/generated/minimal-deflate-9.xmind
moon run src/cmd --target js -- fingerprint fixtures/generated/minimal-stored.xmind
moon run src/cmd --target js -- fingerprint fixtures/generated/minimal-extra-member.xmind
moon run src/cmd --target js -- fingerprint fixtures/generated/minimal-reordered.xmind
# 4 次都是 e146142bf5c03df7a5e814ba48d4a693513367300ca30b1ae067ae54a4b64b22

moon run src/cmd --target js -- fingerprint fixtures/generated/minimal-changed.xmind
# f7039b6fb6d4fcb9fb2d546c41422ffbf7c75d59b2734757742a39c1ec087123

moon run src/cmd --target js -- diff fixtures/modern/minimal.xmind fixtures/generated/minimal-diff.xmind
# diff: 5 change(s)
# ~ topic Roadmap / Roadmap / Q2 notes: (none) -> [Q2 notes for the diff demo.]
# - topic Roadmap / Roadmap / Q2 / Payment
# + topic Roadmap / Roadmap / Q2 / Refund
# + topic Roadmap / Roadmap / Q3
# + relationship rel-q2-q3
# exit=1

moon run src/cmd --target js -- check fixtures/legacy/demo.xmind
# check: PASS format=content.xml sheets=2 topics=15 relationships=1

moon run src/cmd --target js -- check fixtures/invalid/traversal.xmind
# check: FAIL ... unsafe member ../evil.txt: parent-directory segment
# exit=1

moon run src/cmd --target js -- markdown fixtures/generated/modern-relations.xmind
# # Relations ... @relationship ... @boundary ... @summary ...
# - Summary of A
#   @id: sum1
#   @role: summary
```

追加第 7 段（脚本内部用 `mktemp -d` 建临时目录并在结束时清理，标准输出不含临时路径）：

```bash
moon run src/cmd --target js -- export fixtures/legacy/demo.xmind /tmp/converted.xmind
# export: PASS format=content.json bytes=... members=3 sheets=2 topics=15 digest=...
moon run src/cmd --target js -- check /tmp/converted.xmind
# check: PASS format=content.json sheets=2 topics=15 relationships=1

# Markdown 也可直接导出为 .xmind：
printf '# Demo\n- Root\n  - Child\n' > /tmp/demo.md
moon run src/cmd --target js -- export /tmp/demo.md /tmp/from-md.xmind
```

追加第 8 段：语义 Lint（问题样本以退出码 1 结束，干净样本以 0 结束）：

```bash
moon run src/cmd --target js -- lint fixtures/generated/modern-lint-issues.xmind
# lint: FAIL sheets=1 errors=3 warnings=2
# warning[duplicate-label] ...
# error[invalid-boundary-range] ...
# error[duplicate-topic-id] ...
# warning[empty-title] ...
# error[dangling-relationship] ...
# exit=1

moon run src/cmd --target js -- lint fixtures/generated/modern-relations.xmind
moon run src/cmd --target js -- fix fixtures/generated/modern-lint-issues.xmind /tmp/fixed.xmind
moon run src/cmd --target js -- lint /tmp/fixed.xmind
# lint: PASS sheets=1 errors=0 warnings=1
# exit=0
```

```bash
# CLI 写回与 lint 独立端到端测试（含 Python zipfile 外部校验、资源成员保留、往返零 diff 与错误码断言）：
python3 scripts/test_export_cli.py
```

## 浏览器 wasm-gc 演示（可选）

```bash
# 方式 A：构建 wasm（产物不入库，由脚本生成）后启动本地静态服务
bash scripts/build-web.sh
python3 -m http.server 8765 -d web
# 打开 http://localhost:8765/ ，依次点击「现代 JSON 基线」「STORED 重新打包」「改一个标题」「路径逃逸攻击包」

# 方式 B：从源码重新构建 wasm 并跑自动化端到端测试（需要 Node.js >= 22 与 Chrome/Chromium）
bash scripts/build-web.sh
bash scripts/test-web.sh
```

讲解要点：前两个样本的指纹都是 `e146142b...64b22`（ZIP 打包方式变了、内容没变）；「改一个标题」变为 `f7039b6f...87123`；「路径逃逸攻击包」在浏览器里同样返回 `check: FAIL unsafe member ../evil.txt: parent-directory segment`。

浏览器互动演示步骤（约 45 秒）：

1. 点击「关系 / 边界 / 概要」：工作台按左右分支画出均衡思维导图（初始自动适应画布宽度，约 72%），左边 `B`、中间 `Root`、右边 `A` 及其子主题；`A` 的子主题带蓝色边界框 `Group A`，`Summary of A` 为金色虚线概要节点，`A to B` 为洋红关系弧线。点击节点 `A`，右侧详情显示边界 `Group A · range (0,1)` 与概要 `(0,1) → sum1`。
2. 在同一画布演示工作台交互：点击 `A` 右上角圆点折叠子树（节点 6→3、边界框隐藏），再点展开；在搜索框输入 `summary`（1 个匹配高亮、其余弱化），清空恢复；点 `+` / `−` / `适应` 看缩放百分比与画布尺寸变化；点「导出 SVG」下载 `modern-relations-mindmap.svg`。
3. 点击「语义 Lint 问题示例」：结构检查仍为 PASS，但 Lint 面板变红并列出 3 个 Error + 2 个 Warning（5 条规则），非法边界被渲染器跳过、悬空关系不画、空标题显示占位。
4. 点击「旧版 content.xml」：出现 2 个画布标签，切换后主题树节点由 7 个变为 8 个，第二画布显示 `relationship test` 关系。
5. 点击「备注 / 标签 / 外链」再点 `Payment`：详情显示 notes、标签 `MVP` / `Payments`、标记 `priority-1` / `task-start` 与外链。
6. 点击「真实 XMind 应用包」并导出下载 `real-app-fixture-export.xmind`：重新分析为 4 个成员，保留 `Thumbnails/thumbnail.png` 并剔除占位 `content.xml`；回到「现代 JSON 基线」导出 `minimal-export.xmind`，在 Markdown 编辑框改动后导出 `minimal-edited.xmind`。所有文件都由浏览器内 wasm-gc 本地重新打包，可重新拖回页面验证。

外部固定语料（可选）：

```bash
python3 scripts/fetch_corpus.py && python3 scripts/test_corpus.py
```

19 个固定 commit 的外部样本（18 有效 + 1 恶意）全部通过 SHA-256 校验；18 个有效样本完成 `check → lint → export → Python zipfile 校验（含资源成员保留）→ diff: identical → 二次导出字节一致`，恶意样本被干净拒绝。

跨后端导出字节一致性（可选，`0.7.4` 起纳入 CI `web-demo` job）：

```bash
# 强制重构建 js / native release CLI 与 wasm-gc（防旧构建缓存造成假差异），
# 对每个有效包比对 js / native / wasm-gc 三路 export 的完整 ZIP 字节完全相等，
# 并断言 metadata.json 的 creator.version 等于 moon.mod 版本、二次导出字节不变；无效包三路全部拒绝。
python3 scripts/test_cross_backend.py
# 下载外部语料后：cross-backend: PASS (38 valid packages byte-identical across js/native/wasm-gc, metadata version=0.7.4, 9 invalid rejected on all 3, native fixed point verified)
# 纯离线仓库夹具（未下载外部语料）：有效包不少于 10 个，同样全量逐字节比对并拒绝全部无效包
```

## 录屏备用（可选）

1. 2026-12-27 官方验收指南只验收 GitHub 仓库快照，不要求另行提交录屏。
2. 如需自行留存演示，提前跑 `bash scripts/demo.sh > docs/demo-output.txt`，只录终端 + 这份脚本，不依赖现场网络、不打开 XMind。
3. 若现场 MoonBit 环境异常，可直接展示 `docs/demo-output.txt`；不要现场重装工具链。

## 不要说的话

- 不说「首个」「唯一」「全版本兼容」「官方支持」。
- 不说「完全无损往返」；直接展示 `# LOSS:`。
- 不把 readme 念一遍；每一屏只讲一个对比。
