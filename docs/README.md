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
```

- 当前版本：**0.7.2**（旧版 position/callout/缺省 type `<topics>` 保留、Markdown 多行标题转义无损往返、canonical JSON 流式写出消除 O(n²)（16k 主题 CLI fingerprint 端到端约快 22 倍）+ 0.7.1 的可执行 README 示例、wasm-opt 体积优化与 `.moonignore` 发布瘦身 + 0.7.0 的 Markdown 元数据分隔符/反斜杠/换行转义无损往返 + 0.6.0 的富文本-only 备注保留、重复 boundary/summary id 修复、无碰撞 ID 重命名；发布与 CI 记录见 `EVIDENCE.md`）。
- 当前非测试源码：**17 个文件，5,934 有效行**（原始 7,061 行；去空行/注释，不含 `*_test.mbt`）。
- 测试：**113/113**（110 条 `.mbt` 测试 + `src/README.mbt.md` 3 个 `mbt check` 块；wasm / wasm-gc / js / native 四后端 debug 与 release 均通过）。
- 可运行示例：8 个 CLI 子命令（`inspect` / `fingerprint` / `check` / `markdown` / `diff` / `export` / `lint` / `fix`）、`scripts/demo.sh`、`python3 scripts/test_export_cli.py`、`python3 scripts/test_fix_cli.py`、外部语料 `python3 scripts/fetch_corpus.py && python3 scripts/test_corpus.py`、`web/` 的 `wasm-gc` 浏览器演示（在线版：<https://2200m-hh.github.io/moon-xmind-codec/>；10 个内置样本 + 均衡思维导图工作台 + 语义 Lint 面板 + 自动修复并下载 + 折叠/搜索/缩放 + `.xmind` / SVG 下载）。
- 代码证据提交：以 `main` HEAD 为准；最新 CI 结果见 GitHub Actions 徽章。
- 早期申报/归档材料（AI 使用说明、申报骨架、Q&A 等）已从 `main` 移出，保存在独立分支 [`contest-materials`](https://github.com/2200m-hh/moon-xmind-codec/tree/contest-materials/docs)，不随产品文档维护。
