# Time Drop

macOS 原生极简状态栏下拉倒计时工具。在顶部菜单栏按住倒计时图标向下拖拽，即可直观设定倒计时时长。

## 主要特性

- **下拉手势设定**：按住状态栏图标向下拉出流光拉绳与表盘，按距离自动吸附时长（支持 1 分钟至 12 小时）。
- **两款表盘样式**：提供 **怀表指针**（原生 Liquid Glass 物理透镜）与 **柔光卡片**（新拟态声波条）两种样式。
- **全局外观模式**：支持 **跟随系统 / 浅色 / 深色** 三种模式，表盘、完成弹窗与偏好设置实时联动。
- **音效反馈**：内置机械发条、轻快气泡、清脆滴答等拉线音效，以及多种倒计时结束提示音，支持偏好设置内即时试听。
- **完成提醒弹窗**：置顶无边框毛玻璃/新拟态提醒卡片与彩色纸屑动效，自动匹配锚点所在屏幕，支持拖拽与 `ESC` / `⌘W` 关闭。
- **轻量低功耗**：基于 `@Observable` 按需刷新状态栏，空闲时低频轮询、拖拽时自动切至 60Hz 跟手。
- **开机自启与状态恢复**：支持 `SMAppService` 开机自动启动；重启 App 或系统休眠唤醒后仍与墙上时间精确同步。

## 环境要求

- **系统**：macOS 26.0 或更高版本（深度适配 macOS 27）
- **架构**：Universal Binary（`arm64 + x86_64`，Apple Silicon 与 Intel 均可运行）
- **编译环境**：Xcode 27.3+（Swift 6.4+；代码已对 macOS 27 专属 API 添加 `#if compiler(>=6.3)` 隔离，亦兼容 Xcode 26 SDK 编译）
- **可选工具**：`xcodegen`（若已安装，构建脚本会自动根据 `project.yml` 更新 `.xcodeproj`）

## 构建与运行

项目采用全局 `~/Library/Developer/Xcode/DerivedData` 缓存编译，**不会**在源码目录内堆积构建垃圾或 `.app` 产物：

```bash
git clone git@github.com:alucard2027/TimeDrop.git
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
├── TimeDropApp.swift                 # 应用入口（纯状态栏无主窗口）
├── AppDelegate.swift                 # 生命周期、外观应用与通知授权
├── Core/
│   ├── DragDistanceMapper.swift      # 拖拽像素到时长/吸附规则映射
│   ├── SoundManager.swift            # 合成发条音效与系统音效缓存
│   └── TimerManager.swift            # 倒计时核心逻辑与自然时间同步
├── StatusBar/
│   ├── StatusBarController.swift     # 状态栏图标、拖拽追踪与右键菜单
│   ├── DragOverlayController.swift   # 全屏拖拽拉绳浮窗控制
│   ├── CompletionWindowController.swift # 完成提醒弹窗控制（多屏定位）
│   └── SettingsWindowController.swift   # 偏好设置无边框面板控制
├── Views/
│   ├── DragOverlayView.swift         # 表盘视图、外观模式枚举与共享色板
│   ├── CompletionView.swift          # 完成提醒卡片与彩带动画
│   └── SettingsView.swift            # 偏好设置界面
└── Resources/
    ├── Info.plist
    └── Assets.xcassets
docs/                                 # 历次架构重构与修复交付报告
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
