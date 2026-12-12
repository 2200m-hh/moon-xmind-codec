# 提交前检查清单

**目标**：发布/提交前冻结代码与材料，只做事实校对，不再扩功能。

## 1. 代码与 CI

- [x] `moon check --deny-warn`
- [x] `moon fmt --check`
- [x] `moon test --target js --deny-warn`（47/47）
- [x] `git diff --check`
- [x] `python scripts/stats.py`（2,816 / 2,304）
- [x] `python scripts/check_links.py`
- [x] `bash scripts/demo.sh` 可离线跑通
- [ ] 推送后确认 GitHub Actions 最新 run success
- [ ] 发布 tag（可选，建议 `v0.1.0`；由本人决定）

## 2. 材料

- [x] `README.md` 有安装、CLI、兼容矩阵入口、限制、许可证
- [x] `docs/COMPATIBILITY.md` 样本级矩阵
- [x] `docs/EVIDENCE.md` 声明→代码→测试→命令
- [x] `docs/DEMO.md` + `docs/demo-output.txt`
- [x] `docs/QA.md`
- [x] `docs/FACTS.md`（事实卡片）
- [ ] 一页申报正文（**本人写**；骨架见 `docs/APPLICATION-SKELETON.md`）
- [ ] 三分钟录屏（脚本已备；录屏由本人完成）
- [ ] 报名表/截止日期/提交入口核对（本人）

## 3. 提交前最后一遍

```bash
cd moon-xmind-codec
python3 scripts/check_links.py
python3 scripts/stats.py
moon test --target js --deny-warn
bash scripts/demo.sh
git status --porcelain
```

要求：

- `git status` 干净；
- HEAD 与推送分支（如 `origin/fix/review-p0`）一致；
- README/正文/证据索引三处数字一致（47、2,304、2,816）；
- 不出现「首个/唯一/全版本兼容/保证获奖」。

## 4. 明确不做的

- 不扩成渲染器/桌面应用。
- 不为凑行数写空壳。
- 不在截止前改格式模型；只修事实错误与坏链。
- 不代写申报正文，不代报名。
