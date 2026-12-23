# 应用改名 TimeDrop 与多语言支持交付报告

**完成日期**：2026-12-23

## 一、改动背景与目标

1. 将应用名称由 `Time Drop` 统一修改为 `TimeDrop`。
2. 新增英文（`English`）语言支持，覆盖偏好设置面板、状态栏上下文菜单、拖拽浮窗表盘、倒计时完成弹窗以及系统通知。
3. 在偏好设置面板中新增「语言」切换选项，支持 **跟随系统 / 简体中文 / English** 三档实时切换（无需重启应用）。

## 二、核心改动清单

### 1. 应用名称统一为 `TimeDrop`
- [project.yml](file:///Users/jiuyue/Developer/Time%20Drop/project.yml)：工程名、Target 名与 `PRODUCT_NAME` 由 `Time Drop` 改为 `TimeDrop`；保留原有 `PRODUCT_BUNDLE_IDENTIFIER`（`com.timedrop.app`），确保用户偏好设置、通知与开机自启记录平滑继承。
- [Info.plist](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Resources/Info.plist)：`CFBundleName`、`CFBundleDisplayName` 改为 `TimeDrop`，并新增 `CFBundleDevelopmentRegion`（`zh-Hans`）与 `CFBundleLocalizations`（`zh-Hans`、`en`）。
- [build_and_run.sh](file:///Users/jiuyue/Developer/Time%20Drop/build_and_run.sh)：更新工程路径、Scheme 与安装路径为 `/Applications/TimeDrop.app`；在安装前自动退出并清理更名前遗留的旧版 `/Applications/Time Drop.app`，确保应用程序目录仅保留单份正式版。
- [.gitignore](file:///Users/jiuyue/Developer/Time%20Drop/.gitignore) 与 [AGENTS.md](file:///Users/jiuyue/Developer/Time%20Drop/AGENTS.md)：同步更新产物名称与规范描述。
- [TimerManager.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Core/TimerManager.swift)、[StatusBarController.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/StatusBar/StatusBarController.swift)、[SettingsView.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Views/SettingsView.swift)、[DragOverlayView.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Views/DragOverlayView.swift)：统一界面与系统通知中的品牌名为 `TimeDrop`。

### 2. 多语言体系与跟随系统语言
- 新增 [Localization.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Core/Localization.swift)：
  - 定义 `AppLanguage` 枚举（`system` / `zh-Hans` / `en`），持久化至 `UserDefaults`（key: `timedrop.language`）。
  - 在 `system`（跟随系统）模式下依据 `Locale.preferredLanguages.first` 自动匹配简体中文或英文，并监听 `NSLocale.currentLocaleDidChangeNotification` 自动刷新界面。
  - 提供集中式 `@MainActor` `L10n` 文案表，依托 `@Observable` 的 `LanguageManager.shared` 实现 SwiftUI 与 AppKit 界面无重启即时切换。
- 接入全量界面文案：
  - [SettingsView.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Views/SettingsView.swift)：在「通用」板块下方新增「语言」`SettingsCard` 与三段式胶囊选择器（`跟随系统` / `简体中文` / `English`），并完成全面板标题、按钮、提示语、红绿灯辅助标签本地化。
  - [StatusBarController.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/StatusBar/StatusBarController.swift)：菜单项支持继续/暂停、取消、偏好设置、退出 `TimeDrop` 的中英文切换。
  - [DragDistanceMapper.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Core/DragDistanceMapper.swift) 与 [DragOverlayView.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Views/DragOverlayView.swift)：外观模式、表盘样式、时长单位、结束时刻提示及柔光卡片文案全部接入 `L10n`。
  - [SoundManager.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Core/SoundManager.swift)：拉线手势音效与倒计时结束音效名称接入 `L10n`。
  - [CompletionView.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Views/CompletionView.swift)：完成弹窗标题、时长胶囊与操作按钮接入 `L10n`。
  - [TimerManager.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Core/TimerManager.swift)：系统通知正文接入 `L10n`。

## 三、构建与验证结果

- 已移除旧的 `Time Drop.xcodeproj`，通过 `./build_and_run.sh`（`xcodegen` + `Release` + `arm64 + x86_64` Universal Binary）编译通过（`** BUILD SUCCEEDED **`）。
- 新产物安装至 `/Applications/TimeDrop.app` 并完成 Ad-hoc 签名与单实例启动验证。

## 四、补充优化：合并「通用」与「语言」卡片以降低面板高度

- **问题**：独立「语言」卡片使偏好设置面板整体偏高；且 `textformat.abc` 图标在中文系统环境下被本地化渲染为「甲乙丙」。
- **调整**：在 [SettingsView.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Views/SettingsView.swift) 中将「语言」合并进「通用」卡片第二行（左侧标签，右侧紧凑型三段式胶囊选择器），并支持 `SettingsSegmentedPicker` 省略图标（移除 `textformat.abc` 等冗余图标），整体高度缩减约 70pt。
- **验证**：已重新通过 `./build_and_run.sh` 编译安装并启动运行。

## 五、补充优化：合并「外观模式」进「通用」卡片

- **调整**：在 [SettingsView.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Views/SettingsView.swift) 中将「外观模式」也合并至「通用」卡片第三行（左侧标签，右侧紧凑型三段式胶囊选择器），保留图标并右对齐。此时「通用」卡片包含「开机自动启动 / 语言 / 外观模式」三行，进一步降低面板总高度。
- **验证**：已通过 `./build_and_run.sh` 编译安装并启动运行。

## 六、补充修复：英文模式下结束时刻夹杂中文

- **根因**：中文 12 小时制 macOS 环境下，`DateFormatter` 未指定 `locale` 时会将 `HH:mm` 渲染为 `晚上8:54`，导致英文界面出现 `Ends at 晚上8:54` 混排。
- **修复**：在 [DragDistanceMapper.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Core/DragDistanceMapper.swift) 中显式设置 `formatter.locale = Locale(identifier: "en_US_POSIX")`，统一输出清晰的 24 小时制时刻（如 `Ends at 20:54` / `将在 20:54 提醒`）。
- **验证**：已通过 `./build_and_run.sh` 重新编译安装并启动运行 `/Applications/TimeDrop.app`。
