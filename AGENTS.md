# TimeDrop AI Agent 开发规范与行为约束 (AGENTS.md)

本项目为 macOS 原生极简状态栏下拉倒计时工具 **TimeDrop**。所有协助开发的 AI Agent（包括 Antigravity、Cursor、Claude Code、Windsurf、GitHub Copilot 等）必须严格遵守以下红线规则：

---

## 1. 核心架构与系统兼容性
- **通用架构（Universal Binary）**：构建默认针对 `arm64 + x86_64` 通用架构（Apple Silicon 与 Intel 均可运行），产物在 Finder 中显示为「应用程序(通用)」。
- **非沙盒应用**：应用涉及状态栏动态交互、全局鼠标事件监听监控与窗口穿透拖拽，采用非沙盒（Non-Sandbox）原生 macOS 架构，附带 entitlements 并执行 Ad-hoc 签名。
- **系统版本要求**：针对 macOS 26 及 macOS 27 等现代系统进行深度适配与兼容。

---

## 2. 严禁目录污染与构建缓存残留（杜绝膨胀）
- **绝不在项目目录下生成构建中间产物**：
  - 严禁使用 `-derivedDataPath ./build` 或任何将 DerivedData 写入项目目录的命令；
  - 编译中间产物必须一律使用 Xcode 全局缓存 `~/Library/Developer/Xcode/DerivedData`；
  - 严禁随意运行无路径约束的 `swift build` 产生本地 `.build/` 垃圾。
- **统一构建入口与产物规范**：
  - 编译与启动必须调用项目标准脚本 `./build_and_run.sh`；
  - 正式版 `.app` 由 `build_and_run.sh` 直接安装到 `/Applications/TimeDrop.app`（应用程序文件夹），项目根目录不再保留 `.app` 副本。

---

## 3. UI 设计规范（UI Design Standard）
- **唯一设计文档**：[`macOS应用设计规范.md`](file:///Users/jiuyue/Developer/docs/macOS%E5%BA%94%E7%94%A8%E8%AE%BE%E8%AE%A1%E8%A7%84%E8%8C%83.md)。
- 任何 UI 设计、窗口改造、材质、阴影、控件、动效、菜单图标相关工作，动手前完整阅读该文档并按其执行。
- 本文件不复述设计规则与参数；设计相关内容只在该文档中维护，需要调整时直接修改该文档。

---

## 4. macOS 27+ 菜单图标（Menu Item Image Visibility）
- 带图标的 `NSMenuItem` 必须声明 `preferredImageVisibility = .visible`，具体做法见 [`macOS应用设计规范.md`](file:///Users/jiuyue/Developer/docs/macOS%E5%BA%94%E7%94%A8%E8%AE%BE%E8%AE%A1%E8%A7%84%E8%8C%83.md) 第十节。

---

## 5. 交付前编译与单实例生命周期管控
- **交付前必须自动编译并启动验证**：修改代码后必须调用 `./build_and_run.sh` 编译通过并验证。
- **严格保持单实例运行**：启动新版本前必须关闭旧实例，系统中任何时刻只允许运行一个 TimeDrop 实例。

---

## 6. 本地化与文档归档原则
- **全简体中文本地化**：向用户展示的内容、本地生成的 Markdown 文档、新增 UI 文本与核心注释一律使用简体中文。
- **项目内持久化文档归档**：针对本项目完成重要功能、缺陷修复或架构重构后，**必须同步在 `docs/` 目录下生成正式归档的 Markdown 文档**（如 `docs/xxx执行计划.md`、`docs/xxx交付报告.md`），确保历史方案随代码资产沉淀并可在 Finder 中直接查阅。

---

## 7. 源文件编辑与编辑器标签页管理规范（Source File & Tab Management Standard）
- **后台直接修改原则（非必要不常驻打开标签页）**：
  - AI Agent 在读取、创建或修改代码时，优先通过底层文件工具直接操作，**非必要不要在 IDE 编辑器中打开源文件标签页**，避免造成多标签堆叠与工作区杂乱；
- **即时保存与关闭原则（修改完成即刻保存并关闭）**：
  - 若因开发交互或特殊原因在编辑器中打开了源文件，**在完成代码修改与校验后，必须立即保存并主动关闭对应的源文件标签页**；
  - 严禁在编辑器中遗留未保存的脏缓冲区（Dirty Buffer）或与磁盘版本不同步的标签页，彻底杜绝出现“文件内容较新，无法保存”或版本冲突提示。

