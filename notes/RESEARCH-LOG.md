# 研究日志

## 2026-04-15: 终端激活与跳转机制

**研究主题**: 终端激活与跳转机制

**研究问题**: 点击会话后如何精准跳转到对应终端/IDE窗口（包括VS Code隐藏Terminal、Warp Tab切换等）

**仓库**: [CodeIsland](https://github.com/wxtsky/CodeIsland)

**核心发现**:
- 采用 5 级优先级分发策略（Native App → IDE → tmux → 精准Tab → 通用匹配）
- 各终端使用不同 API：iTerm2 用 AppleScript unique ID、Terminal.app 用 TTY、VS Code 用 Accessibility AXRaise、WezTerm/Kitty 用 CLI
- 所有耗时操作异步执行，双重激活确保跨 Space 兼容
- IDE 窗口匹配时优先选标题最短的，避免误匹配

**产出**:
- 研究笔记: `notes/terminal-activation-mechanism.md`
- 实操指南: `notes/terminal-activation-guide.md`
- Skill 模板: `notes/terminal-activation-skill.md`

**进度（持续更新）**:
- questions: 1
- notes: 1
- guides: 1
- skill templates: 1
- runnable skills: 0

---
