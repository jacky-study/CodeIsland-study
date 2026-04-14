# 终端激活跳转实操指南

> 从零开始在 macOS 上实现「点击跳转到指定终端/IDE 窗口」的功能
> 基于 CodeIsland 项目的研究发现

## 目录

1. [基础概念](#一基础概念)
2. [准备工作](#二准备工作)
3. [实现步骤](#三实现步骤)
4. [各终端激活方案](#四各终端激活方案)
5. [常见问题](#五常见问题)
6. [参考资料](#六参考资料)

---

## 一、基础概念

### 什么是终端激活？

在 macOS 上，当你有多个终端窗口和 Tab 时，程序化地将某个特定的 Tab 或窗口置为前台焦点，就叫「终端激活」。

### 为什么这很难？

- 每种终端（iTerm2、Warp、Terminal.app）API 完全不同
- IDE（VS Code）的内置终端没有公开的 Tab 控制接口
- 隐藏的窗口需要先 `unhide` 再 `activate`
- macOS 的 Space（桌面）切换需要特殊处理

### 核心思路

```
收集元数据（Bundle ID / TTY / Session ID / CWD）
  → 识别终端类型
    → 选择对应的激活策略
      → 执行激活（AppleScript / CLI / NSWorkspace）
```

---

## 二、准备工作

### 2.1 环境要求

- macOS 14.0+ (Sonoma)
- Xcode 15+（Swift 开发）
- 了解 Swift 基础语法

### 2.2 需要了解的 macOS API

| API | 用途 | 文档 |
|-----|------|------|
| NSWorkspace | 应用管理（查找、激活、隐藏） | Apple Developer Docs |
| NSRunningApplication | 控制运行中的应用 | Apple Developer Docs |
| AppleScript | 脚本化控制终端应用 | AppleScript Guide |
| Accessibility API | 窗口级别控制（AXRaise） | Accessibility Programming Guide |

### 2.3 终端元数据收集

在你的 Hook 事件中，收集以下环境变量：

```bash
# 从进程中读取这些环境变量
TERM_PROGRAM          # 终端名称，如 "iTerm.app"
TERM_PROGRAM_VERSION  # 终端版本
ITERM_SESSION_ID      # iTerm2 专用会话 ID
TTY                   # 终端设备路径，如 /dev/ttys006
TMUX                  # tmux 环境变量（如果在 tmux 中）
```

Swift 中获取 Bundle ID 的方式：

```swift
// 通过 TERM_PROGRAM 环境变量推断
let termProgram = ProcessInfo.processInfo.environment["TERM_PROGRAM"]
// iTerm.app → com.googlecode.iterm2
// Apple_Terminal → com.apple.Terminal
// Warp → dev.warp.Warp-Stable
// Ghostty → com.mitchellh.ghostty

// 或通过进程的 bundleIdentifier 获取（更精准）
if let parentPID = getppid(),
   let app = NSRunningApplication(processIdentifier: parentPID) {
    let bundleId = app.bundleIdentifier
}
```

---

## 三、实现步骤

### 步骤 1：定义数据模型

```swift
// SessionMetadata.swift
struct SessionMetadata {
    let termApp: String?          // TERM_PROGRAM 值
    let termBundleId: String?     // Bundle ID（最可靠）
    let ttyPath: String?          // /dev/ttys00X
    let cwd: String?              // 工作目录
    let itermSessionId: String?   // iTerm2 专用
    let tmuxPane: String?         // tmux 窗格 ID
    let kittyWindowId: String?    // Kitty 窗口 ID

    // 判断是否是 IDE 内置终端
    var isIDETerminal: Bool {
        guard let bid = termBundleId?.lowercased() else { return false }
        return bid.contains("com.microsoft.vscode") ||
               bid.contains("com.todesktop") ||  // Cursor
               bid.contains("com.apple.dt.xcode") ||
               bid.contains("dev.zed")
    }
}
```

**检查点**：编译通过，确保所有字段都有默认值。

### 步骤 2：实现终端类型识别

```swift
// TerminalIdentifier.swift
enum TerminalType {
    case iterm2
    case terminalApp
    case ghostty
    case wezterm
    case kitty
    case warp
    case alacritty
    case ide           // VS Code / Cursor 等内置终端
    case nativeApp     // 独立应用
    case unknown
}

static func identify(session: SessionMetadata) -> TerminalType {
    let bid = session.termBundleId?.lowercased() ?? ""

    if bid.contains("iterm2") { return .iterm2 }
    if bid == "com.apple.terminal" { return .terminalApp }
    if bid.contains("ghostty") { return .ghostty }
    if bid.contains("wezterm") { return .wezterm }
    if bid.contains("kitty") { return .kitty }
    if bid.contains("warp") { return .warp }
    if bid.contains("alacritty") { return .alacritty }
    if session.isIDETerminal { return .ide }

    return .unknown
}
```

**检查点**：用不同终端的 Bundle ID 测试识别是否正确。

### 步骤 3：实现主激活函数

```swift
// TerminalActivator.swift
static func activate(session: SessionMetadata) {
    let type = TerminalIdentifier.identify(session: session)

    switch type {
    case .ide:
        activateIDE(bundleId: session.termBundleId!, cwd: session.cwd)
    case .iterm2:
        activateITerm(sessionId: session.itermSessionId)
    case .terminalApp:
        activateTerminalApp(ttyPath: session.ttyPath, cwd: session.cwd)
    case .wezterm:
        activateWezTerm(ttyPath: session.ttyPath, cwd: session.cwd)
    case .kitty:
        activateKitty(windowId: session.kittyWindowId, cwd: session.cwd)
    case .ghostty:
        activateGhostty(cwd: session.cwd)
    default:
        // 通用策略：Bundle ID 激活
        if let bid = session.termBundleId {
            activateByBundleId(bid)
        }
    }
}
```

**检查点**：编译通过，确保 switch 覆盖所有 case。

### 步骤 4：实现 AppleScript 执行器

```swift
// AppleScriptRunner.swift
@discardableResult
static func runAppleScript(_ source: String) -> String? {
    var error: NSDictionary?
    let script = NSAppleScript(source: source)
    let result = script?.executeAndReturnError(&error)

    if let error = error {
        print("AppleScript error: \(error)")
        return nil
    }

    return result?.stringValue
}
```

**检查点**：在 Xcode 中运行，测试简单的 AppleScript（如 `tell application "Finder" to get name`）。

### 步骤 5：实现各终端激活（见下一节）

---

## 四、各终端激活方案

### 4.1 iTerm2 — AppleScript Session 精准匹配

```swift
static func activateITerm(sessionId: String?) {
    guard let sid = sessionId else {
        // 没有 Session ID，只能激活应用
        activateByBundleId("com.googlecode.iterm2")
        return
    }

    let script = """
    tell application "iTerm2"
        repeat with aWindow in windows
            -- 解除最小化
            if miniaturized of aWindow then set miniaturized of aWindow to false
            repeat with aTab in tabs of aWindow
                repeat with aSession in sessions of aTab
                    if unique ID of aSession is "\(sid)" then
                        set miniaturized of aWindow to false
                        select aTab
                        select aSession
                        set index of aWindow to 1
                        return
                    end if
                end repeat
            end repeat
        end repeat
    end tell
    """
    runAppleScript(script)
}
```

**原理**：iTerm2 的 AppleScript 接口暴露了每个 Session 的 `unique ID`，可以精准定位到特定 Tab。

### 4.2 Terminal.app — TTY 精准匹配

```swift
static func activateTerminalApp(ttyPath: String?, cwd: String?) {
    if let tty = ttyPath {
        let script = """
        tell application "Terminal"
            repeat with w in windows
                repeat with t in tabs of w
                    if tty of t is "\(tty)" then
                        if miniaturized of w then set miniaturized of w to false
                        set selected tab of w to t
                        set index of w to 1
                    end if
                end repeat
            end repeat
            activate
        end tell
        """
        runAppleScript(script)
    }
}
```

**原理**：Terminal.app 的 AppleScript 支持 `tty` 属性，可通过 `/dev/ttys00X` 精准匹配。

### 4.3 VS Code / Cursor（IDE）— Accessibility AXRaise

```swift
static func activateIDE(bundleId: String, cwd: String?) {
    // 1. 找到运行中的 IDE 进程
    guard let app = NSWorkspace.shared.runningApplications.first(where: {
        $0.bundleIdentifier == bundleId
    }) else { return }

    // 2. 取消隐藏 + 激活
    if app.isHidden { app.unhide() }
    app.activate()

    // 3. 如果有 CWD，匹配窗口标题
    guard let cwd = cwd, !cwd.isEmpty else { return }
    let folderName = (cwd as NSString).lastPathComponent
    let appName = app.localizedName ?? bundleId

    let script = """
    tell application "System Events"
        tell process "\(appName)"
            set frontmost to true
            set bestWindow to missing value
            set bestLen to 999999
            repeat with w in windows
                if name of w contains "\(folderName)" then
                    -- 选标题最短的，避免误匹配
                    if (count of name of w) < bestLen then
                        set bestWindow to w
                        set bestLen to count of name of w
                    end if
                end if
            end repeat
            if bestWindow is not missing value then
                perform action "AXRaise" of bestWindow
            end if
        end tell
    end tell
    """
    runAppleScript(script)
}
```

**原理**：
- VS Code 窗口标题通常包含项目目录名（如 "my-project - Visual Studio Code"）
- 使用 `AXRaise`（Accessibility API）精确激活匹配的窗口
- 优先选标题最短的窗口，避免 "project" 匹配到 "project-backup"

### 4.4 WezTerm — CLI 工具链

```swift
static func activateWezTerm(ttyPath: String?, cwd: String?) {
    // 先把应用置顶
    bringToFront(bundleId: "com.github.wez.wezterm")

    // 异步执行 CLI 查询（避免阻塞 UI）
    DispatchQueue.global(qos: .userInitiated).async {
        guard let bin = findBinary("wezterm") else { return }
        guard let output = runProcess(bin, args: ["cli", "list", "--format", "json"]) else { return }

        // 解析 Tab 列表 JSON
        let panes = parseJSON(output)
        var targetTabId: Any? = nil

        // 优先 TTY 匹配
        if let tty = ttyPath {
            targetTabId = panes.first { $0["tty_name"] == tty }?["tab_id"]
        }

        // Fallback: CWD 匹配
        if targetTabId == nil, let cwd = cwd {
            targetTabId = panes.first { $0["cwd"] == cwd }?["tab_id"]
        }

        // 激活目标 Tab
        if let tabId = targetTabId {
            _ = runProcess(bin, args: ["cli", "activate-tab", "--tab-id", "\(tabId)"])
        }
    }
}
```

**原理**：WezTerm 提供 `wezterm cli` 命令行接口，可以列出所有 Tab 并通过 Tab ID 激活。

### 4.5 Kitty — RPC 风格

```swift
static func activateKitty(windowId: String?, cwd: String?) {
    bringToFront(bundleId: "net.kovidgoyal.kitty")
    guard let bin = findBinary("kitten") else { return }

    DispatchQueue.global(qos: .userInitiated).async {
        // 优先 Window ID
        if let wid = windowId {
            _ = runProcess(bin, args: ["@", "focus-window", "--match", "id:\(wid)"])
            return
        }
        // Fallback: CWD
        if let cwd = cwd {
            _ = runProcess(bin, args: ["@", "focus-tab", "--match", "cwd:\(cwd)"])
        }
    }
}
```

**原理**：Kitty 提供 `kitten @` 命令，类似 RPC 调用，支持按 ID、CWD、标题匹配。

### 4.6 通用激活 — Bundle ID 兜底

```swift
static func activateByBundleId(_ bundleId: String) {
    // 双重激活确保 Space 切换
    if let app = NSWorkspace.shared.runningApplications.first(where: {
        $0.bundleIdentifier == bundleId
    }) {
        if app.isHidden { app.unhide() }
        app.activate()
    }

    // 第二次激活确保跨 Space
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
        let config = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }
}
```

**原理**：双重激活是因为某些 Electron 应用（如 VS Code）需要 `openApplication` 才能正确处理 Space 切换。

---

## 五、常见问题

### Q1: VS Code 窗口标题不包含项目目录名怎么办？

某些配置下 VS Code 标题可能不包含目录名。此时退回到 `activateByBundleId`，只激活应用而不定位窗口。

### Q2: AppleScript 报错 "not allowed to send keystrokes"

需要在 **系统设置 → 隐私与安全性 → 辅助功能** 中添加你的应用。

### Q3: Warp 为什么没有 Tab 级别切换？

Warp 目前没有公开的 AppleScript 接口或 CLI 来切换 Tab。只能做到应用级别激活。

### Q4: tmux 场景如何处理？

tmux 场景下，先激活终端应用，再通过 `tmux select-pane` 切换窗格。需要注意传递正确的 `TMUX` 环境变量以定位 tmux server。

### Q5: 如何确保不阻塞 UI？

所有 AppleScript 和 CLI 调用都必须在 `DispatchQueue.global(qos: .userInitiated)` 后台队列中执行。

---

## 六、参考资料

- [CodeIsland 源码](https://github.com/wxtsky/CodeIsland) - 本指南的技术来源
- [NSWorkspace Apple Docs](https://developer.apple.com/documentation/appkit/nsworkspace)
- [NSRunningApplication Apple Docs](https://developer.apple.com/documentation/appkit/nsrunningapplication)
- [iTerm2 AppleScript Dictionary](https://iterm2.com/documentation-scripting.html)
- [WezTerm CLI Reference](https://wezfurlong.org/wezterm/cli/)
- [Kitty Remote Control](https://sw.kovidgoyal.net/kitty/remote-control/)
