<div align="center">

<img src="TimeDrop/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" height="128" alt="Time Drop App Icon" />

# Time Drop

**macOS 原生极简状态栏下拉倒计时工具。**

在顶部菜单栏按住倒计时图标向下拖拽，即可直观设定倒计时时长。

<p>
  <img src="https://img.shields.io/badge/macOS-26.0%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 26.0+" />
  <img src="https://img.shields.io/badge/Swift-6.4%2B-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.4+" />
  <img src="https://img.shields.io/badge/Arch-Universal%20(arm64%20%7C%20x86__64)-4A90E2?style=flat-square" alt="Universal Binary" />
  <img src="https://img.shields.io/badge/License-MIT-34C759?style=flat-square" alt="MIT License" />
</p>

[English](README.md) · **简体中文**

</div>

---

## 主要特性

- **下拉手势设定**：按住状态栏图标向下拉出流光拉绳与表盘，按距离自动吸附时长（支持 1 分钟至 12 小时）。
- **两款表盘样式**：提供 **怀表指针**（原生 Liquid Glass 物理透镜）与 **柔光卡片**（新拟态声波条）两种样式。
- **全局外观模式**：支持 **跟随系统 / 浅色 / 深色** 三种模式，表盘、完成弹窗与偏好设置实时联动。
- **音效反馈**：内置机械发条、轻快气泡、清脆滴答等拉线音效，以及多种倒计时结束提示音，支持偏好设置内即时试听。
- **完成提醒弹窗**：置顶无边框毛玻璃/新拟态提醒卡片与彩色纸屑动效，自动匹配锚点所在屏幕，支持拖拽与 `ESC` / `⌘W` 关闭。
- **轻量低功耗**：基于 `@Observable` 按需刷新状态栏，空闲时零刷新定时器；轮询自适应（空闲 30Hz / 拖拽 60Hz）。
- **开机自启与状态恢复**：支持 `SMAppService` 开机自动启动；重启 App 或系统休眠唤醒后仍与墙上时间精确同步。

## 安装与运行流程

1. 前往 [Releases](https://github.com/alucard2027/TimeDrop/releases) 下载最新 **`TimeDrop-*-universal.dmg`**（或 `.zip`）。
2. 将 **`Time Drop.app`** 拖入 **应用程序（`/Applications`）** 文件夹。
3. **首次运行（Ad-hoc 签名）**：由于本应用采用 Ad-hoc 签名且未经 Apple 公证，首次双击打开时若被 macOS 拦截：
   - 打开 **系统设置 → 隐私与安全性**，滑到底部点击 **「仍要打开」**；**或**
   - 在终端执行一次以下命令移除隔离标记：
     ```bash
     xattr -cr "/Applications/Time Drop.app"
     ```
4. **使用方式**：
   - 在顶部菜单栏按住 **倒计时图标** 向下拖拽即可设定时长（1 分钟 – 12 小时），松手开始计时；拖回顶部或按 `ESC` 取消。
   - 右键点击菜单栏图标可 **暂停 / 继续**、**取消倒计时**、打开 **偏好设置** 或 **退出**。

## 环境要求

- **系统**：macOS 26.0 或更高版本（深度适配 macOS 27）
- **架构**：Universal Binary（`arm64 + x86_64`，Apple Silicon 与 Intel 均可运行）
- **编译环境**：Xcode 27.3+（Swift 6.4+；代码已对 macOS 27 专属 API 添加 `#if compiler(>=6.3)` 隔离，亦兼容 Xcode 26 SDK 编译）
- **可选工具**：`xcodegen`（若已安装，构建脚本会自动根据 `project.yml` 更新 `.xcodeproj`）

## 构建与运行

项目采用全局 `~/Library/Developer/Xcode/DerivedData` 缓存编译，**不会**在源码目录内堆积构建垃圾或 `.app` 产物：

```bash
git clone https://github.com/alucard2027/TimeDrop.git
cd TimeDrop
./build_and_run.sh
```

脚本会自动：
1. 探测当前可用的 Xcode（优先 `DEVELOPER_DIR` → `xcode-select -p` → `Xcode.app` → `Xcode-beta.app`）；
2. 编译 `Release` 通用版（`arm64 + x86_64`）；
3. 关闭旧实例并将最新正式版安装至 `/Applications/Time Drop.app`；
4. 执行 Ad-hoc 签名并启动应用。

## 目录结构

```text
TimeDrop/
├── TimeDropApp.swift                  # 应用入口（纯状态栏无主窗口）
├── AppDelegate.swift                  # 生命周期、外观应用与通知授权
├── Core/
│   ├── DragDistanceMapper.swift       # 拖拽像素到时长/吸附规则映射
│   ├── SoundManager.swift             # 合成发条音效与系统音效缓存
│   └── TimerManager.swift             # 倒计时核心逻辑与自然时间同步
├── StatusBar/
│   ├── StatusBarController.swift      # 状态栏图标、拖拽追踪与右键菜单
│   ├── DragOverlayController.swift    # 全屏拖拽拉绳浮窗控制
│   ├── CompletionWindowController.swift # 完成提醒弹窗控制（多屏定位）
│   └── SettingsWindowController.swift # 偏好设置无边框面板控制
├── Views/
│   ├── DragOverlayView.swift          # 表盘视图、外观模式枚举与共享色板
│   ├── CompletionView.swift           # 完成提醒卡片与彩带动画
│   └── SettingsView.swift             # 偏好设置界面
└── Resources/
    ├── Info.plist
    └── Assets.xcassets
docs/                                  # 历次架构重构与修复交付报告
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
