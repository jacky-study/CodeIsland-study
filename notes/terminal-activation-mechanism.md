# 终端激活与跳转机制

> CodeIsland 如何实现点击会话后精准跳转到对应的终端/IDE 窗口，包括隐藏窗口激活、Tab 切换、跨终端兼容。

## 背景问题

当用户在 Notch 面板上看到某个 AI 会话时，点击该会话需要精准跳转到对应的终端窗口/Tab 或 IDE 窗口。涉及终端类型识别、Tab 级别切换、窗口级别激活、跨工具兼容等复杂问题。

## 核心发现

### 一、点击触发链路

```
用户点击 Notch 面板中的会话卡片
  → NotchPanelView.swift:1716 Button 触发
    → TerminalActivator.activate(session, sessionId)
      → 根据 session 类型分发到不同策略
```

### 二、激活策略优先级（5 级分发）

| 优先级 | 类型 | 条件 | 目标行为 |
|--------|------|------|----------|
| 1 | Native App | `termBundleId` 匹配 native 表 | 直接激活应用（如 Codex APP） |
| 2 | IDE 集成终端 | `isIDETerminal == true` | 激活 IDE + 匹配窗口标题 |
| 3 | tmux 会话 | `tmuxPane` 不为空 | `tmux select-window` + `select-pane` |
| 4 | 精准 Tab 切换 | iTerm2/Ghostty/Terminal/WezTerm/Kitty | 各终端专属 API |
| 5 | 通用窗口匹配 | 其他终端 | Bundle ID + CWD 匹配 |

### 三、终端识别策略

**三级识别**：
1. **Bundle ID**（最精准）：`session.termBundleId`（如 `com.googlecode.iterm2`）
2. **环境变量**：`session.termApp`（TERM_PROGRAM）
3. **扫描检测**：`detectRunningTerminal()` 兜底

### 四、各终端的具体激活方式

#### 4.1 iTerm2 — AppleScript Session ID 精准匹配

```swift
// TerminalActivator.swift:454-483
// 使用 iTerm2 的 AppleScript 接口，通过 unique ID 精准定位 Session
tell application "iTerm2"
    repeat with aWindow in windows
        if miniaturized of aWindow then set miniaturized to false  // 先解除最小化
        repeat with aTab in tabs of aWindow
            repeat with aSession in sessions of aTab
                if unique ID of aSession is "<sessionId>" then
                    select aTab        // 选择 Tab
                    select aSession    // 选择 Session
                    return
                end if
            end repeat
        end repeat
    end repeat
end tell
```

#### 4.2 Ghostty — 多策略级联匹配

```swift
// TerminalActivator.swift:189-388
// 策略1: tmux 标题前缀匹配
// 策略2: Session ID 前缀匹配（取前 8 位）
// 策略3: CWD 精准匹配
// 策略4: 标题包含 CWD 目录名（兜底）
```

#### 4.3 Terminal.app — TTY 精准匹配

```swift
// TerminalActivator.swift:487-540
// 使用 AppleScript 通过 TTY 路径（/dev/ttys00X）精准匹配 Tab
tell application "Terminal"
    repeat with w in windows
        repeat with t in tabs of w
            if tty of t is "/dev/ttys006" then
                set miniaturized of w to false
                set selected tab of w to t
            end if
        end repeat
    end repeat
end tell
```

#### 4.4 WezTerm — CLI 工具链

```swift
// TerminalActivator.swift:544-568
// 使用 wezterm cli list --format json 获取 Tab 列表
// 通过 TTY 或 CWD 匹配 Tab ID
// 使用 wezterm cli activate-tab --tab-id <id> 激活
```

#### 4.5 Kitty — RPC 风格控制

```swift
// TerminalActivator.swift:572-591
// 使用 kitten @ focus-window --match id:<windowId>
// Fallback: kitten @ focus-tab --match cwd:<cwd>
```

### 五、IDE 窗口激活（VS Code/Cursor）

```swift
// TerminalActivator.swift:608-660
// 1. 通过 NSWorkspace 找到运行中的 IDE 进程
// 2. 如果隐藏 → app.unhide() + app.activate()
// 3. 使用 System Events AppleScript 匹配窗口标题（含项目目录名）
// 4. AXRaise 激活最匹配的窗口（选标题最短的，避免误匹配）
```

**关键**：使用 Accessibility API（`AXRaise`）激活窗口，优先选择标题最短的匹配窗口。

### 六、tmux 跨终端兼容

```swift
// TerminalActivator.swift:595-602
// 支持 tmux 嵌套场景
// 1. tmux select-window -t <pane>  // 先切到目标窗口
// 2. tmux select-pane -t <pane>    // 再切到目标窗格
// 通过 TMUX 环境变量定位正确的 tmux server
```

### 七、终端可见性检测（Smart Suppress）

| 检测级别 | 方法 | 用途 |
|----------|------|------|
| 应用级别 | `NSWorkspace.frontmostApplication` | 快速判断终端是否前台 |
| Tab 级别 | 各终端专属 API | 判断用户是否在看特定会话 |

**Smart Suppress**：只有当用户正在查看特定会话的 Tab 时才抑制通知，而非仅检测终端是否前台。

## 关键代码位置

| 文件 | 行号 | 说明 |
|------|------|------|
| `Sources/CodeIsland/TerminalActivator.swift` | 全文件 (~856行) | 终端激活核心逻辑 |
| `Sources/CodeIsland/TerminalVisibilityDetector.swift` | 全文件 (~303行) | 可见性检测 |
| `Sources/CodeIsland/NotchPanelView.swift` | 1716-1717 | 点击事件入口 |
| `Sources/CodeIslandCore/SessionSnapshot.swift` | 9-90 | 会话元数据结构 |
| `Sources/CodeIsland/AppState.swift` | 多处 | 应用状态管理 |

## macOS 系统 API 使用

| API | 用途 |
|-----|------|
| `NSWorkspace.runningApplications` | 查找运行中的应用进程 |
| `NSRunningApplication.activate()` | 激活应用 |
| `NSRunningApplication.unhide()` | 取消隐藏 |
| `NSWorkspace.openApplication()` | 跨 Space 激活 |
| AppleScript (iTerm2/Terminal) | Tab/Session 精准控制 |
| System Events `AXRaise` | 窗口级别无障碍激活 |
| CLI 工具 (wezterm/kitten/tmux) | 外部终端控制 |

## 设计亮点

1. **多层级 Fallback**：每种终端都有从精准到模糊的多级匹配策略
2. **异步非阻塞**：所有耗时操作（AppleScript、CLI 调用）都在后台线程执行
3. **元数据丰富收集**：从 Hook 事件中收集 Bundle ID、TTY、Session ID、CWD 等丰富信息
4. **误匹配防护**：优先选择标题最短的匹配窗口，避免"project" 匹配到 "my-project-backup"
5. **tmux 容器感知**：能正确处理 tmux 嵌套在终端中的场景
