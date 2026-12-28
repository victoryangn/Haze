# Haze

[English](README.md) | **简体中文**

**调暗干扰，专注当下。** Haze 是一个轻量的 macOS 菜单栏应用，会自动调暗非当前活动的显示器，让你正在工作的那块屏幕更突出。把鼠标（或焦点窗口）移到另一块屏幕时，遮罩会跟着切换。

- **菜单栏应用** — 没有 Dock 图标，空闲几乎零开销。
- **跟随焦点** — 跟踪鼠标所在屏幕，备用根据前台窗口判断。
- **每块屏幕单独控制** — 可单独启用/禁用并设置每块显示器的调暗程度。
- **空闲自动调暗** — 可选：N 分钟无操作后调暗全部屏幕。
- **全局快捷键** — 按 ⌘⇧D 开关调暗。
- **登录自启** — 基于现代 `SMAppService` 接口，无外接屏时静默启动。

> 本仓库是基于上游 [markksantos/Haze](https://github.com/markksantos/Haze) 的 fork，新增功能见下方「本 fork 新增 / 修复」。

## 本 fork 新增 / 修复

- **调暗档位预设**：全黑（100%）/ 较暗（75%）/ 中等（50%）/ 较亮（25%）/ 很亮（0%），支持 0–100% 全范围
- **菜单栏图标显示方式可选**（设置 → 通用）：`自动（仅连接外接显示器时显示）`（默认，类似 MonitorControl，插拔外接屏实时显隐）/ `始终显示` / `始终隐藏`，切换后立即生效
- **手动打开应用总是弹出设置窗口**：双击 / 启动台 / Spotlight 打开时，无论哪种图标模式、有没有外接屏，都会显示设置窗口，不会「打开了没反应」；登录自启则保持静默
- **更平滑的渐变**：渐变时长可调（默认 0.5 s，ease-in-out）
- **更快的响应**：鼠标跨屏后立即开始渐变；默认延迟为 0
- **菜单栏一起变暗**：遮罩覆盖非激活屏的整个画面（含顶部菜单栏条）
- **设置实时生效**：延迟 / 渐变 / 同时调暗内置屏 / 空闲超时立即应用
- **无需辅助功能权限**：用轻量光标轮询跟踪焦点（仅在授权时代替为事件监听）
- **多显示器遮罩坐标修复**：外接屏不在主屏位置时也能正确覆盖
- **中英双语界面**：设置 / 菜单栏内可切换 English / 简体中文
- 修复：接上外接屏后 CPU 100% 卡死（`MenuBarExtra(isInserted:)` 更新循环）

下载 / 更新：见 [Releases](https://github.com/victoryangn/Haze/releases)。

## 架构

一个 Swift Package，包含三个 target，另有一个 Next.js 落地页：

```
Sources/
  HazeEngine/   # 纯系统逻辑（无 SwiftUI）：显示器 + 焦点跟踪、
                #   调暗遮罩窗口、空闲检测 + 全局快捷键。
  HazeUI/       # SwiftUI 视图 + HazeViewModel（把 engine 绑定到 UI，
                #   并将设置解析为 DimPolicy）。
  HazeApp/      # @main 入口 + AppDelegate（负责 engine 生命周期）。
landing/        # Next.js 14 宣传站点（静态导出，Three.js 首屏）。
Packaging/      # Info.plist、entitlements、图标、构建/DMG 脚本。
```

引擎通过协议（`DisplayProviding`、`CursorProviding`、
`FrontmostWindowProviding`、`OverlayWindowFactory`、
`IdleTimeProviding`）做依赖注入，因此所有核心逻辑都用 mock 做了单元测试，
不需要真实显示器。见 `Tests/`。

## 系统要求

- macOS 13 Ventura 或更高
- Xcode 命令行工具 / Swift 5.9+
- **辅助功能权限**（首次启动时授予）——仅用于通过前台窗口判断焦点；
  不授予也可以，Haze 会按鼠标所在屏幕跟踪。

## 构建与运行（开发）

```bash
swift build          # 构建所有 target
swift test           # 运行测试套件（45 tests）
./init.sh            # 构建 + 测试 + 启动裸二进制
```

> 直接运行 SwiftPM 生成的裸二进制可用于快速检查；但要获得正确的菜单栏应用行为
> （无 Dock 图标、登录项支持、图标），请按下面步骤构建真正的 `.app` 包。

## 构建可分发应用

```bash
./Packaging/build_app.sh     # -> dist/Haze.app  （ad-hoc 签名；本机可运行）
./Packaging/make_dmg.sh      # -> dist/Haze.dmg
open dist/Haze.app
```

需要**已签名、已公证**、可下载分发的版本，以及 Homebrew cask 说明，请见
[`Packaging/README.md`](Packaging/README.md)。

## 落地页（Landing page）

```bash
cd landing
npm install
npm run dev          # http://localhost:3000
npm run build        # 静态导出 -> landing/out/
```

以静态站点方式部署到 Vercel（见 `landing/vercel.json`）。发布 release 后，
将 `NEXT_PUBLIC_DOWNLOAD_URL` 设为 release DMG 的 URL；否则下载按钮会指向
仓库的 Releases 页面。

## 许可证

MIT —— 见 [LICENSE](LICENSE)。
