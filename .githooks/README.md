# Git Hooks

提交前自动执行格式与类型检查，防止格式漂移进入 CI（可选本地启用）：

```bash
chmod +x .githooks/pre-commit
git config core.hooksPath .githooks
```
