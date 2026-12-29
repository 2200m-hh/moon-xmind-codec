# 项目文档索引

| 文档 | 用途 |
|---|---|
| [`COMPATIBILITY.md`](COMPATIBILITY.md) | 样本级兼容矩阵、已支持 / 未支持 / 未验证边界（含 19 个固定外部真实语料） |
| [`EVIDENCE.md`](EVIDENCE.md) | 每条声明 → 代码 → 测试 → 命令；当前数字与本地验证记录 |
| [`AI-USAGE.md`](AI-USAGE.md) | AI 参与范围、参赛者负责的目标/取舍/质量门与出错修正记录 |
| [`DEMO.md`](DEMO.md) | 四分钟演示脚本、预期输出、浏览器导出演示与离线备用方案 |
| [`demo-output.txt`](demo-output.txt) | `bash scripts/demo.sh` 的逐字节留档输出（CI 校验一致性） |

## 快速核对

```bash
python3 scripts/stats.py
bash scripts/verify.sh
bash scripts/test-web.sh        # 需要 Node.js >= 22 与 Chrome/Chromium
python3 scripts/test_cross_backend.py
```

- 当前版本：**0.7.4**（包含 0.7.3 的旧版 `structureClass`/`branch`/`width`/`extensions`/`realHTML` 投影与 ElementTree 对账、ZIP 局部头一致性安全加固，新增 `js` / `native` / `wasm-gc` 三端导出字节一致性 CI 门禁 `scripts/test_cross_backend.py`；完整版本演进与发布记录见 `EVIDENCE.md`）。
- 当前非测试源码：**17 个文件，6,128 有效行**（原始 7,284 行；去空行/注释，不含 `*_test.mbt`）。
- 测试：**117/117**（114 条 `.mbt` 测试 + `src/README.mbt.md` 3 个 `mbt check` 块；wasm / wasm-gc / js / native 四后端 debug 与 release 均通过）。
- 可运行示例：8 个 CLI 子命令（`inspect` / `fingerprint` / `check` / `markdown` / `diff` / `export` / `lint` / `fix`）、`scripts/demo.sh`、`python3 scripts/test_export_cli.py`、`python3 scripts/test_fix_cli.py`、外部语料 `python3 scripts/fetch_corpus.py && python3 scripts/test_corpus.py`、`web/` 的 `wasm-gc` 浏览器演示（在线版：<https://2200m-hh.github.io/moon-xmind-codec/>；10 个内置样本 + 均衡思维导图工作台 + 语义 Lint 面板 + 自动修复并下载 + 折叠/搜索/缩放 + `.xmind` / SVG 下载）。
- 代码证据提交：以 `main` HEAD 为准；最新 CI 结果见 GitHub Actions 徽章。
- 早期申报/归档材料（AI 使用说明、申报骨架、Q&A 等）已从 `main` 移出，保存在独立分支 [`contest-materials`](https://github.com/2200m-hh/moon-xmind-codec/tree/contest-materials/docs)，不随产品文档维护。
