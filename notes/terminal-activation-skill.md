---
name: macos-terminal-activator
description: 在 macOS 上实现跨终端/IDE 的精准窗口激活和 Tab 切换，支持 iTerm2、Terminal.app、VS Code、Cursor、WezTerm、Kitty、Ghostty、Warp 等
triggers:
  - 终端激活
  - 窗口跳转
  - terminal activate
  - terminal jump
  - 终端 Tab 切换
---

# macOS 终端激活器 Skill

> 基于 CodeIsland 项目的终端激活机制研究，提取为可复用的 Skill 模板

## 适用场景

- 需要「点击跳转到指定终端窗口/Tab」的功能
- 需要激活隐藏的 IDE 窗口
- 需要跨终端兼容的 Tab 切换

## 核心原则

1. **三级识别**：Bundle ID > 环境变量 > 扫描检测
2. **多级 Fallback**：每种终端都有从精准到模糊的降级策略
3. **异步执行**：所有耗时操作在后台线程
4. **双重激活**：应用级别 + 窗口级别双重确保

## 实现模板

### 1. 数据收集层

```swift
// 从 Hook 事件或环境变量中收集终端元数据
struct TerminalMetadata {
    var termApp: String?         // TERM_PROGRAM
    var termBundleId: String?    // 应用 Bundle ID
    var ttyPath: String?         // TTY 设备路径
    var cwd: String?             // 工作目录
    var itermSessionId: String?  // iTerm2 专用
    var kittyWindowId: String?   // Kitty 专用
    var tmuxPane: String?        // tmux 窗格

    var isIDETerminal: Bool {
        guard let bid = termBundleId?.lowercased() else { return false }
        return bid.contains("vscode") || bid.contains("todesktop") || bid.contains("zed")
    }
}
```

### 2. 激活策略层

```
activate(metadata)
  ├─ IDE? → activateIDE(bundleId, cwd)
  │         1. NSWorkspace 找到进程
  │         2. unhide + activate
  │         3. AXRaise 匹配窗口标题
  │
  ├─ iTerm2? → AppleScript unique ID
  │             匹配 Session → 解除最小化 → 选择 Tab
  │
  ├─ Terminal.app? → AppleScript tty
  │                   TTY 路径精准匹配
  │
  ├─ WezTerm? → CLI api
  │              wezterm cli list → JSON 解析 → activate-tab
  │
  ├─ Kitty? → kitten @ RPC
  │            focus-window id: → focus-tab cwd:
  │
  ├─ Ghostty? → AppleScript 多策略
  │              tmux标题 → SessionID → CWD → 目录名
  │
  ├─ tmux? → tmux CLI
  │           select-window → select-pane
  │
  └─ 通用? → Bundle ID 激活
              NSWorkspace.unhide + activate + openApplication
```

### 3. 各终端适配器

#### iTerm2 适配器

```swift
func activateITerm(sessionId: String?) {
    // 核心：使用 AppleScript 通过 unique ID 精准匹配
    // 关键 API：iTerm2 → windows → tabs → sessions → unique ID
    // 步骤：解除最小化 → 选择 Tab → 选择 Session → 窗口置顶
}
```

#### IDE 适配器（VS Code / Cursor）

```swift
func activateIDE(bundleId: String, cwd: String?) {
    // 核心：NSWorkspace + Accessibility AXRaise
    // 步骤：
    // 1. NSWorkspace 找到运行中的进程
    // 2. unhide() 取消隐藏
    // 3. activate() 激活
    // 4. System Events AppleScript 匹配窗口标题
    // 5. AXRaise 激活最匹配的窗口
    // 技巧：优先选标题最短的匹配窗口
}
```

#### CLI 类适配器（WezTerm / Kitty）

```swift
func activateCLI(binary: String, matchArgs: [String], activateArgs: [String]) {
    // 核心模式：
    // 1. 先 bringToFront（应用级别激活）
    // 2. 异步 DispatchQueue.global 执行 CLI 查询
    // 3. 解析 JSON 输出获取 Tab/Window ID
    // 4. 执行激活命令
}
```

#### 通用适配器

```swift
func activateGeneric(bundleId: String) {
    // 双重激活确保跨 Space 兼容
    // 1. NSRunningApplication.unhide() + activate()
    // 2. NSWorkspace.openApplication()（确保 Space 切换）
}
```

## 关键 API 速查

| 终端 | 控制方式 | 匹配键 | Fallback |
|------|----------|--------|----------|
| iTerm2 | AppleScript | Session unique ID | 应用激活 |
| Terminal.app | AppleScript | TTY 路径 | CWD 目录名 |
| VS Code/Cursor | NSWorkspace + AXRaise | 窗口标题含项目名 | Bundle ID 激活 |
| WezTerm | CLI JSON API | TTY → Tab ID | CWD → Tab ID |
| Kitty | CLI RPC | Window ID | CWD → 标题 |
| Ghostty | AppleScript | 多策略级联 | CWD 目录名 |
| Warp | Bundle ID | 无 Tab 级 API | 应用激活 |
| tmux | CLI | Pane ID | 无 |

## 注意事项

1. **权限**：使用 AppleScript 和 Accessibility 需要在系统设置中授权
2. **异步**：所有 CLI/AppleScript 调用必须在后台线程执行
3. **Space**：Electron 应用（VS Code）需要 `openApplication` 才能跨 Space
4. **误匹配**：IDE 窗口标题匹配时优先选最短的匹配
5. **隐藏窗口**：必须先 `unhide()` 再 `activate()`

## 参考来源

- [CodeIsland TerminalActivator.swift](https://github.com/wxtsky/CodeIsland/blob/main/Sources/CodeIsland/TerminalActivator.swift)
