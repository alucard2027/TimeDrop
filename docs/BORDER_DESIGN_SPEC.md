# macOS 原生无边框浮窗与液态微晶高光设计规范（通用工程指南）

> 本规范提炼自 macOS AppKit 与 SwiftUI 混合开发实战，专注于解决无边框毛玻璃窗口开发中的三大核心痛点：**彻底剔除系统 1px 灰色死线**、**实现豪华轻柔且绝无断层的物理阴影**、以及**消除外层透明留白的鬼影点击拦截**。本文档采用抽象参数化设计，适用于任意尺寸与形态的 macOS 窗口组件。

---

## 一、 痛点与核心渲染机制

在开发自定义透明、毛玻璃质感的 macOS 无边框窗口时，常规方案容易陷入以下两难：

| 方案 | 效果 | 核心痛点 |
| :--- | :--- | :--- |
| **方案 A：开启系统原生阴影 (`p.hasShadow = true`)** | 拥有系统硬件级立体投影 | **系统死灰边污染**：macOS WindowServer 在为透明圆角窗口生成阴影时，会在 Alpha 外边缘**强行烙印一圈 1px 的深灰色硬边框（System Rim Stroke）**，破坏精致的高光微晶质感。 |
| **方案 B：直接关闭系统阴影 (`p.hasShadow = false`) 且盲目设置内边距** | 抹除 1px 系统灰线 | **1. 阴影硬切断层**：若留白边距小于阴影扩散范围，阴影在羽化完成前会被 `NSWindow` 物理边界一刀切断，形成极为难看的硬切直边；<br>**2. 鬼影点击拦截（Ghost Click）**：外圈用于容纳阴影羽化的透明留白区域，默认仍会拦截用户的鼠标点击，导致紧贴窗口外的桌面与应用无法点击。 |

---

## 二、 通用三位一体架构（The Universal Triad Architecture）

通过结合 **AppKit 穿透 Hit-Testing** + **SwiftUI 顶层轻柔高斯漫反射阴影** + **对角线液态微晶折射边框**，形成全套通用闭环：

```
┌────────────────────────────────────────────────────────────────────────┐
│ NSPanel (hasShadow = false, 尺寸外扩: content + shadowPadding * 2)       │
│   ┌──────────────────────────────────────────────────────────────┐     │
│   │ CustomHostingView (hitTest 裁剪: 外围 shadowPadding 区域直接穿透) │     │
│   │   ┌────────────────────────────────────────────────────┐     │     │
│   │   │ 业务内容卡片 (contentWidth x contentHeight)          │     │     │
│   │   │ 1. 0.5px 液态物理高光渐变微边框 (lineWidth: 0.5)      │     │     │
│   │   │ 2. 顶层轻柔双层物理漫反射阴影 (完全衰减，绝无断层)   │     │     │
│   │   │ 3. 内部所有卡片与微控件统一采用微晶渐变边框        │     │     │
│   │   └────────────────────────────────────────────────────┘     │     │
│   └──────────────────────────────────────────────────────────────┘     │
└────────────────────────────────────────────────────────────────────────┘
```

### 1. 根除系统灰线与防断层数学公式
* **禁用系统阴影**：设置 `panel.hasShadow = false`，从源头消灭系统强行生成的 1px 硬灰边。
* **防断层留白黄金公式（防硬切）**：
  设阴影垂直位移为 $y$，高斯漫反射模糊半径为 $r$，外围留白边距为 $P$（`shadowPadding`）：
  $$P \ge |y| + 1.5 \times r$$
  * 只有满足此公式，阴影在抵达 `NSWindow` 物理边界前才能**彻底平滑衰减至 0% 透明度**，从数学层面 100% 杜绝断层与硬切。
* **通用窗口尺寸计算**：
  * 窗口物理宽度：`windowWidth = contentWidth + shadowPadding * 2`
  * 窗口物理高度：`windowHeight = contentHeight + shadowPadding * 2`

### 2. 智能裁剪 Hit-Testing 消除鬼影拦截
由于窗口物理尺寸大于内容卡片，必须在 `NSHostingView` 中重写 `hitTest`，让多出的阴影羽化留白区域完全透传鼠标事件：

```swift
final class TransparentShadowHostingView<Content: View>: NSHostingView<Content> {
    var shadowPadding: CGFloat = 60

    override func hitTest(_ point: NSPoint) -> NSView? {
        // 将交互区域严格限制在内容卡片内；外围留白区域直接返回 nil 透传事件
        let contentRect = bounds.insetBy(dx: shadowPadding, dy: shadowPadding)
        if !contentRect.contains(point) {
            return nil // 鼠标点击直接穿透至窗口下方的桌面或应用，零拦截
        }
        return super.hitTest(point)
    }
}
```

### 3. SwiftUI 顶层双层轻柔自然阴影
严禁将阴影藏在 `.background { ... }` 内部，**必须直接附着在内容卡片最外层**，模拟现实光学中“广域环境漫反射 + 近处接地接触面”的双层结构：

```swift
// 附着在任意尺寸的内容容器最外层
.frame(width: contentWidth, height: contentHeight)
// 1. 广域柔和环境漫反射（透明度严格控制在 0.10 ~ 0.15，切忌浓黑）
.shadow(color: Color.black.opacity(0.13), radius: 24, x: 0, y: 10)
// 2. 近景微弱接触接地投影
.shadow(color: Color.black.opacity(0.05), radius: 6, x: 0, y: 2)
// 3. 预留满足防断层公式的羽化外边距
.padding(shadowPadding)
```

---

## 三、 通用边框色彩规范（Design Tokens）

### 1. 外窗与大卡片微晶高光微边框（0.5px）
模拟 135° 顶光物理环境，采用对角线四色阶微折射渐变，既晶莹剔透又与系统桌面柔和过渡：

```swift
.overlay {
    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        .strokeBorder(
            LinearGradient(
                colors: [
                    Color.white.opacity(0.80), // 左上顶光：强烈纯净高光
                    Color.white.opacity(0.40), // 右上侧光：柔和晶体折射
                    Color.white.opacity(0.12), // 左下暗面：通透微反射
                    Color.white.opacity(0.45)  // 右下底光：环境微光回弹
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            lineWidth: 0.5 // 严格保持 0.5px 细腻线宽
        )
}
```

### 2. 内部次级卡片（0.5px 强化对比）
用于窗口内部的功能区块、设置行卡片：
```swift
.overlay {
    RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
        .strokeBorder(
            LinearGradient(
                colors: [
                    Color.white.opacity(0.95),
                    Color.white.opacity(0.55),
                    Color.white.opacity(0.20),
                    Color.white.opacity(0.60)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            lineWidth: 0.5
        )
}
.shadow(color: Color.black.opacity(0.03), radius: 3, y: 1.5)
```

### 3. 微型控件（胶囊选择器、图标按钮）
彻底废除原先发灰发黑的 `Color.black.opacity(0.10 ~ 0.12)`，统一换用白透折射边框：
```swift
// 选择器底槽 / 试听胶囊 / 关闭按钮圆形外边框
.strokeBorder(Color.white.opacity(0.60 ~ 0.80), lineWidth: 0.5)
```

---

## 四、 通用窗口控制器模板代码（AppKit Standard Controller）

以下控制器代码完全抽象了业务尺寸，可直接复制到任意 macOS 项目中复用：

```swift
import AppKit
import SwiftUI

@MainActor
final class UniversalWindowController: NSObject, NSWindowDelegate {

    private var panel: NSPanel?
    
    // 可配置参数：完全脱离特定业务尺寸
    private let contentWidth: CGFloat
    private let contentHeight: CGFloat
    private let shadowPadding: CGFloat
    private let autosaveName: String

    init(contentWidth: CGFloat, contentHeight: CGFloat, shadowPadding: CGFloat = 60, autosaveName: String) {
        self.contentWidth = contentWidth
        self.contentHeight = contentHeight
        self.shadowPadding = shadowPadding
        self.autosaveName = autosaveName
        super.init()
    }

    func show<V: View>(contentView: V) {
        if let existing = panel, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let windowWidth = contentWidth + (shadowPadding * 2)
        let windowHeight = contentHeight + (shadowPadding * 2)

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        
        // 核心 1：关闭系统阴影，彻底消除 1px 灰色硬边框
        p.hasShadow = false
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        // 核心 2：使用裁剪 hitTest 的 HostingView 杜绝鬼影点击
        let hostingView = TransparentShadowHostingView(rootView: contentView)
        hostingView.shadowPadding = shadowPadding
        hostingView.frame = NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight)
        hostingView.autoresizingMask = [.width, .height]
        p.contentView = hostingView
        p.delegate = self

        // 窗口位置持久化
        p.setFrameAutosaveName(autosaveName)
        if !p.setFrameUsingName(autosaveName) {
            p.center()
        }

        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        self.panel = p
    }

    func dismiss() {
        panel?.orderOut(nil)
        panel = nil
    }
}
```

---

## 五、 接入检查清单（Universal Checklist）

在新建或迁移任何 macOS 无边框窗口时，逐项核对本清单：

- [ ] **是否设置了 `panel.hasShadow = false`**？（杜绝系统 1px 死板灰边）
- [ ] **是否采用了重写 `hitTest` 的 `TransparentShadowHostingView`**？（杜绝外圈透明留白拦截桌面点击）
- [ ] **羽化留白是否满足防断层公式：`shadowPadding >= abs(y) + 1.5 * radius`**？（如 `10 + 1.5 * 24 = 46 <= 60`，确保阴影自然衰减至 0，杜绝任何硬切）
- [ ] **主阴影透明度是否严格处于 `0.10 ~ 0.15` 轻浅范围**？（模拟原生光影，严禁使用浓黑死影）
- [ ] **双层 `.shadow` 是否挂在业务卡片视图的最外层**？（严禁挂在 `.background` 等内部容器）
- [ ] **外窗高光边框线宽是否为 `0.5px` 并采用 135° 对角线渐变**？（呈现细腻液态微晶质感）
- [ ] **内部卡片与控件是否彻底清除了 `Color.black.opacity(...)` 黑色描边**？
