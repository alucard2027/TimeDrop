# Time Drop 开发会话归档（2026-09-02）

> **会话主题**：macOS 无边框毛玻璃窗口高光边框定制、物理阴影防断层算法、与状态栏菜单窗口激活拖拽深度解析  
> **归档时间**：2026-09-02  
> **核心产出**：[docs/BORDER_DESIGN_SPEC.md](file:///Users/jiuyue/Developer/Time%20Drop/docs/BORDER_DESIGN_SPEC.md)（通用设计规范）与代码实操验证

---

## 目录
1. [背景与核心问题清单](#一-背景与核心问题清单)
2. [关键技术突破与实操结论](#二-关键技术突破与实操结论)
   - [2.1 彻底消除系统 1px 灰色硬边框](#21-彻底消除系统-1px-灰色硬边框)
   - [2.2 物理阴影防断层与轻柔通透算法](#22-物理阴影防断层与轻柔通透算法)
   - [2.3 消除透明羽化区的鬼影点击拦截](#23-消除透明羽化区的鬼影点击拦截)
   - [2.4 首击无法拖拽窗口的底层因果分析](#24-首击无法拖拽窗口的底层因果分析)
3. [修改与涉及的关键文件清单](#三-修改与涉及的关键文件清单)
4. [未来调用与复用指引](#四-未来调用与复用指引)

---

## 一、 背景与核心问题清单

在为 macOS 极简灵动计时器（Time Drop）打磨偏好设置窗口时，经历了以下连续问题攻坚：

1. **边框死板感**：
   偏好设置窗口的外圈与内部卡片看起来是 macOS 传统的“系统默认黑灰边框”，与顶部拉绳拖拽预览浮窗精致的液态高光微晶质感格格不入。
2. **阴影断层与浓重**：
   在抹除系统灰边、转由 SwiftUI 绘制阴影的初步尝试中，窗口底部出现了明显的**笔直平切断层线**，且阴影偏浓发黑（`0.28` 透明度）。
3. **首击拖拽偶发失效疑云**：
   用户反馈打开偏好设置面板后，“第一次点击空白处拖不动，第二次才行”，怀疑是否与修改系统边框相关。

---

## 二、 关键技术突破与实操结论

### 2.1 彻底消除系统 1px 灰色硬边框
* **元凶**：在 `NSPanel` 或 `NSWindow` 上开启 `p.hasShadow = true` 时，macOS WindowServer 在为透明圆角窗口合成系统阴影时，会在 Alpha 外边缘强制附着 1px 的深灰色描边（System Rim Stroke）。
* **解法**：必须坚定设置 **`p.hasShadow = false`**，并将外圈与内部所有组件统一换装为对角线高光渐变微边框（`lineWidth: 0.5`）。彻底废除 `Color.black.opacity(...)` 黑色描边。

### 2.2 物理阴影防断层与轻柔通透算法
* **断层成因**：
  若留白内边距 $P$（`shadowPadding`）小于阴影扩散范围，阴影在衰减为 0 之前触碰到 `NSWindow` 物理边界，就会被窗口硬切出一条笔直的断层线。
* **防断层黄金公式**：
  设阴影垂直位移为 $y$，高斯模糊半径为 $r$，留白边距为 $P$：
  $$P \ge |y| + 1.5 \times r$$
  实测黄金参数：$y = 10, r = 24 \implies 10 + 36 = 46 \le P(60)$。在距离窗口边界还有 14px 时已完全衰减至 0，绝无断层！
* **Apple 原生级轻柔标准**：
  * 广域主漫反射：`Color.black.opacity(0.13), radius: 24, y: 10`
  * 近景微弱接地：`Color.black.opacity(0.05), radius: 6, y: 2`

### 2.3 消除透明羽化区的鬼影点击拦截
* **问题**：因为留出 60px 的透明羽化边距，导致 `NSWindow` 物理区域大于内容卡片。默认情况下，用户点击紧贴卡片外侧的桌面图标时，会被这圈透明区域阻挡。
* **解法**：在 `NSHostingView` 中重写 `hitTest`，外围 `shadowPadding` 留白区域直接返回 `nil`，让鼠标事件完全透传给下方的桌面图标与其它应用：
  ```swift
  final class TransparentShadowHostingView<Content: View>: NSHostingView<Content> {
      var shadowPadding: CGFloat = 60
      override func hitTest(_ point: NSPoint) -> NSView? {
          let cardRect = bounds.insetBy(dx: shadowPadding, dy: shadowPadding)
          if !cardRect.contains(point) { return nil }
          return super.hitTest(point)
      }
  }
  ```

### 2.4 首击无法拖拽窗口的底层因果分析
* **结论**：**与修改边框和阴影 100% 解耦，毫无因果关系**。
* **溯源取证**：查阅最初期完全没改动过边框（`hasShadow = true` 且纯原生紧凑窗口）的代码，该现象同样客观存在。
* **真实根因**：
  1. `Time Drop` 是纯状态栏应用（`LSUIElement = true` / `activationPolicy = .accessory`），没有普通应用的 Dock 焦点特权；
  2. 用户通过点击状态栏菜单唤起设置窗口，在点击瞬间，**macOS 系统菜单执行关闭清理流程，自动把系统前台焦点交还给了用户此前使用的应用（如 Chrome 或 Finder）**；
  3. 窗口弹出时在系统底层属于“未激活的后台窗口”；
  4. macOS 系统的 `isMovableByWindowBackground` 行为规定：**未激活窗口的第一次点击优先用于激活应用与置顶窗口，第二次点击才响应背景拖动**。

---

## 三、 修改与涉及的关键文件清单

| 文件路径 | 变更要点 |
| :--- | :--- |
| [TimeDrop/Views/SettingsView.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Views/SettingsView.swift) | 1. 采用 `0.5px` 拖拽浮窗同款对角线微晶渐变外边框；<br>2. 内部 4 张功能卡片、选择器槽位全量替换为微晶高光边框；<br>3. 顶层挂载 `opacity: 0.13` 双层轻柔漫反射阴影，加 `padding(60)`。 |
| [TimeDrop/StatusBar/SettingsWindowController.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/StatusBar/SettingsWindowController.swift) | 1. 采用自定义 `SettingsHostingView` 重写 `hitTest` 杜绝鬼影点击；<br>2. 设置 `p.hasShadow = false`，外扩 `shadowPadding = 60` 尺寸（`600 x 670`）；<br>3. 移除 `.stationary`，设置 `isFloatingPanel = false`。 |
| [TimeDrop/StatusBar/StatusBarController.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/StatusBar/StatusBarController.swift) | 优化菜单项打开偏好设置的生命周期，避免同步阻塞菜单关闭。 |
| [TimeDrop/Views/CompletionView.swift](file:///Users/jiuyue/Developer/Time%20Drop/TimeDrop/Views/CompletionView.swift) | 保持纯净的无边框与液态高光微晶规范，作为后续弹窗的标准范本。 |
| [docs/BORDER_DESIGN_SPEC.md](file:///Users/jiuyue/Developer/Time%20Drop/docs/BORDER_DESIGN_SPEC.md) | **核心工程规范文档**：抽象通用尺寸、防断层数学公式、通用控制器模板代码。 |

---

## 四、 未来调用与复用指引

在后续开发或新项目中需要创建高级 macOS 毛玻璃无边框窗口时：
1. **直接参考规范文档**：查阅 [docs/BORDER_DESIGN_SPEC.md](file:///Users/jiuyue/Developer/Time%20Drop/docs/BORDER_DESIGN_SPEC.md)，复制第四节的 `UniversalWindowController` 和 `TransparentShadowHostingView`；
2. **阴影公式套用**：只要窗口外扩满足 `shadowPadding >= |y| + 1.5 * radius`，即可在任何尺寸窗口上输出无断层、无灰线、无鬼影的顶级原生视觉效果；
3. **在对话中调用**：您只需直接说“*参考 2026-09-02 的边框阴影规范文档*”或使用 `/learn` 指令，即可直接复用本次沉淀的完整技术资产。
