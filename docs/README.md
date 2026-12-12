# 项目材料索引

| 文档 | 用途 |
|---|---|
| [`COMPATIBILITY.md`](COMPATIBILITY.md) | 样本级兼容矩阵、已支持/未支持/未验证边界 |
| [`EVIDENCE.md`](EVIDENCE.md) | 每条声明 → 代码 → 测试 → 命令；数字与 CI 记录 |
| [`DEMO.md`](DEMO.md) | 三分钟演示脚本、预期输出、离线备用方案 |
| [`APPLICATION-SKELETON.md`](APPLICATION-SKELETON.md) | 一页申报正文骨架（**非正文，需本人改写**） |
| [`REQUIREMENTS.md`](REQUIREMENTS.md) | 真实需求 → 软件，以及官方验收标准逐项对应 |
| [`AI-USAGE.md`](AI-USAGE.md) | AI 参与范围、本人负责范围、AI 失误与修正 |
| [`QA.md`](QA.md) | 14 个高频追问与证据锚点 |
| [`FACTS.md`](FACTS.md) | 给申报人的事实卡片：可写/不可写/待确认 |
| [`FINAL-CHECKLIST.md`](FINAL-CHECKLIST.md) | W4 冻结检查清单 |
| [`REGISTRATION.md`](REGISTRATION.md) | 十二月赛报名表字段清单与敏感信息边界 |
| [`STATEMENT-WORKSHEET.md`](STATEMENT-WORKSHEET.md) | 申报书填空稿：事实已填、正文留空 |

## 快速核对

```bash
python3 scripts/stats.py
moon test --target js --deny-warn
bash scripts/demo.sh
```

- 当前有效非测试源码：**2,031 行**（去空行/注释，不含测试）。
- 测试：**34/34**。
- 代码证据提交：`24ba227`；W3 材料快照：`45a44a0`；最新提交以 GitHub 仓库为准。
