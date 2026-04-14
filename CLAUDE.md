# CodeIsland 研究项目

> 研究 [wxtsky/CodeIsland](https://github.com/wxtsky/CodeIsland) 的技术实现

## 项目概览

**CodeIsland** 是一个 macOS 原生应用，在 MacBook 灵动岛（Notch）区域实时显示 AI 编程助手的工作状态。

### 基本信息

| 属性 | 值 |
|------|-----|
| 语言 | Swift 5.9+ |
| 平台 | macOS 14.0+ (Sonoma) |
| 协议 | MIT |
| Stars | 937 |
| 支持工具数 | 9 (Claude Code, Codex, Gemini CLI, Cursor, Copilot, Qoder, Factory, CodeBuddy, OpenCode) |

### 架构概览

```
AI Tool (Claude/Codex/Gemini/Cursor/...)
  → Hook 事件触发
    → codeisland-bridge (原生 Swift 二进制, ~86KB)
      → Unix Socket → /tmp/codeisland-<uid>.sock
        → CodeIsland 主应用接收事件
          → 实时更新 Notch 面板 UI
```

### 目录结构

```
CodeIsland-study/
├── CLAUDE.md              # 本文件 - 项目研究指南
├── .study-meta.json       # 研究元数据
├── CodeIsland/            # 源码（浅克隆，无 .git）
│   ├── Sources/
│   │   ├── CodeIsland/         # 主应用
│   │   ├── CodeIslandBridge/   # IPC 桥接二进制
│   │   └── CodeIslandCore/     # 共享核心库
│   ├── Tests/                  # 测试
│   └── Package.swift           # SPM 配置
├── notes/                 # 研究笔记
└── scripts/               # 状态脚本
```

### 关键文件速查

| 文件 | 说明 |
|------|------|
| `Sources/CodeIsland/HookServer.swift` | Unix Socket 服务器，接收 Hook 事件 |
| `Sources/CodeIsland/ConfigInstaller.swift` | Hook 自动安装器 |
| `Sources/CodeIsland/IslandSurface.swift` | 灵动岛 UI 表面 |
| `Sources/CodeIsland/NotchPanelView.swift` | Notch 面板视图 |
| `Sources/CodeIsland/Models.swift` | 数据模型 |
| `Sources/CodeIsland/AppState.swift` | 应用状态管理 |
| `Sources/CodeIslandBridge/main.swift` | 桥接二进制入口 |
| `Sources/CodeIslandCore/EventNormalizer.swift` | 事件标准化 |
| `Sources/CodeIslandCore/Models.swift` | 核心数据模型 |

## 研究规范

- 笔记存放在 `notes/` 目录，按主题分类
- 研究日志记录在 `notes/RESEARCH-LOG.md`
- 写作原则：让完全不懂的人也能看懂
