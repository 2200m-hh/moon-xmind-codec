# 三分钟演示脚本

**目标**：让评审在 3 分钟内看到「字节变了但内容没变」「内容变了」「危险包被拒绝」「旧版能读」「往返有边界」。

**前置**：仓库已 clone；MoonBit 工具链可用；全程离线，不依赖 XMind 安装或网络。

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
| 2:25–2:55 | `markdown fixtures/generated/modern-relations.xmind` | `@relationship` / `@boundary` / `@summary` + `# LOSS:` | 往返不是「假装无损」；summary child、未知字段明确列为 loss |
| 2:55–3:00 | 收束 | — | 「读得进、验得出、说得清边界」 |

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
# # LOSS: unknown JSON fields ...
# # LOSS: summary child topics ...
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

## 录屏备用（可选）

1. 2026-12-27 官方验收指南只验收 GitHub 仓库快照，不要求另行提交录屏。
2. 如需自行留存演示，提前跑 `bash scripts/demo.sh > docs/demo-output.txt`，只录终端 + 这份脚本，不依赖现场网络、不打开 XMind。
3. 若现场 MoonBit 环境异常，可直接展示 `docs/demo-output.txt`；不要现场重装工具链。

## 不要说的话

- 不说「首个」「唯一」「全版本兼容」「官方支持」。
- 不说「完全无损往返」；直接展示 `# LOSS:`。
- 不把 readme 念一遍；每一屏只讲一个对比。
