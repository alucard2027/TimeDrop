import AppKit
import SwiftUI

// MARK: - 遵循《macOS应用设计规范》的原生隐藏标题栏偏好设置面板
// 1. styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]，隐藏标题栏文字且透明
// 2. 边框、圆角、阴影、红绿灯均完全由 macOS 原生窗口框架渲染，无任何透明外延或旧式 Alpha 粗黑边
// 3. 高度自适应：由 SwiftUI 测得自然高度后，顶边固定，16ms Smoothstep 缓动伸缩（0.24s）
// 4. level = .normal、hidesOnDeactivate = false，失焦遵循系统 Z-Order，支持 ⌘W / Esc / 红灯关闭

// MARK: - 偏好设置窗口（标准 NSWindow，与 Finder 边框和阴影完全同源）

final class SettingsPanelWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            SettingsWindowController.shared.dismiss()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        SettingsWindowController.shared.dismiss()
    }
}

// MARK: - Hosting 容器（首击即响应拖拽手柄）

final class SettingsHostingView: NSHostingView<SettingsView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = convert(point, from: superview)
        // 避开左上角原生红绿灯区域，避免拖拽手柄拦截红绿灯点击
        if localPoint.y <= 136 && localPoint.x >= 80, let handle = dragHandle(in: self, at: localPoint) {
            return handle
        }
        return super.hitTest(point)
    }

    private func dragHandle(in view: NSView, at point: NSPoint) -> NSView? {
        for child in view.subviews {
            if child is SettingsDragHandle.Handle,
               !child.isHidden,
               child.bounds.contains(child.convert(point, from: self)) {
                return child
            }
            if let found = dragHandle(in: child, at: point) {
                return found
            }
        }
        return nil
    }
}

// MARK: - 偏好设置窗口控制器

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {

    static let shared = SettingsWindowController()

    private var window: SettingsPanelWindow?
    private var heightTask: Task<Void, Never>?
    private var requestedCardHeight: CGFloat?
    private var lastContentHeight: CGFloat = 0
    private var isChangingHeight = false

    private let cardWidth = SettingsPanelMetrics.cardWidth
    private let shadowExtent = SettingsPanelMetrics.shadowExtent
    private let minCardHeight: CGFloat = 200
    private let initialCardHeight: CGFloat = 600

    private let topStorageKey = "timedrop.settingsWindowTopLeft.v2"

    func show() {
        if let window, window.isVisible {
            ensureWindowOnScreen(window)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let w = SettingsPanelWindow(
            contentRect: NSRect(
                x: 0,
                y: 0,
                width: cardWidth,
                height: initialCardHeight
            ),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.titlebarSeparatorStyle = .none
        w.standardWindowButton(.zoomButton)?.isEnabled = false
        w.isMovable = true
        w.isMovableByWindowBackground = false
        // 使用标准 NSWindow 默认不透明背景与原生 WindowServer 边框/阴影
        w.hasShadow = true
        // 严格锁定 Layer 0，失焦遵从 macOS 原生 Z-Order 秩序
        w.level = .normal
        w.collectionBehavior = []
        // 杜绝失焦自动隐藏
        w.hidesOnDeactivate = false
        w.isReleasedWhenClosed = false
        w.delegate = self

        let settingsView = SettingsView(
            onClose: { [weak self] in self?.dismiss() },
            onContentHeight: { [weak self] height in self?.updateCardHeight(for: height) }
        )
        let hostingView = SettingsHostingView(rootView: settingsView)
        hostingView.sizingOptions = []
        w.contentView = hostingView

        // 首次显示前完成挂载与布局，确保首击即能命中手柄
        hostingView.layoutSubtreeIfNeeded()

        restorePosition(for: w)
        ensureWindowOnScreen(w)

        self.window = w
        updateCardHeight(for: lastContentHeight)

        w.alphaValue = 0
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        w.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            w.animator().alphaValue = 1
        }
    }

    func dismiss() {
        guard let w = window else { return }
        saveCurrentPosition()

        heightTask?.cancel()
        heightTask = nil
        isChangingHeight = false
        requestedCardHeight = nil
        window = nil

        // 规范：关闭时 0.12s easeIn 渐出，随后再 orderOut
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            w.animator().alphaValue = 0
        }, completionHandler: {
            // 动画完成回调固定在主线程执行
            MainActor.assumeIsolated {
                w.orderOut(nil)
            }
        })
    }

    // MARK: - 高度自适应：顶边绝对固定 + 16ms Smoothstep 缓动

    /// 根据 SwiftUI 测得的自然内容高度，平滑伸缩卡片高度（窗口高度 = 卡片 + 96pt 上下外延）
    func updateCardHeight(for contentHeight: CGFloat) {
        guard contentHeight > 0 else { return }
        // 首次布局可能早于窗口赋值完成，先缓存，show() 挂载窗口后再应用
        lastContentHeight = contentHeight
        guard let window else { return }

        // 屏幕可用空间安全夹取：卡片底边不越过屏幕可见区域底部，顶边不超过可见区域顶部
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let cardTop = window.frame.maxY - shadowExtent
        let availableCardHeight = min(cardTop - visible.minY, visible.height)
        let target = min(max(contentHeight, minCardHeight), max(minCardHeight, availableCardHeight))

        guard requestedCardHeight != target else { return }
        requestedCardHeight = target

        heightTask?.cancel()
        let startHeight = window.frame.height
        let targetHeight = target + shadowExtent * 2
        let top = window.frame.maxY
        // 无障碍“减弱动态效果”模式下直接跳至终点
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.24
        let began = Date.timeIntervalSinceReferenceDate

        heightTask = Task { @MainActor [weak self, weak window] in
            guard let self, let window else { return }
            self.isChangingHeight = true

            while true {
                // 被新的高度任务取代时直接退出，标志位交由新任务管理
                if Task.isCancelled { return }

                let t = duration == 0 ? 1.0 : min(1.0, (Date.timeIntervalSinceReferenceDate - began) / duration)
                // Smoothstep 三次平滑缓动：t * t * (3 - 2 * t)
                let eased = t * t * (3.0 - 2.0 * t)
                let height = startHeight + (targetHeight - startHeight) * eased

                // 顶边绝对固定：frame.origin.y = frame.maxY - height
                var frame = window.frame
                frame.origin.y = top - height
                frame.size.height = height
                window.setFrame(frame, display: true, animate: false)

                if t >= 1.0 {
                    window.invalidateShadow()
                    self.saveCurrentPosition()
                    break
                }
                try? await Task.sleep(for: .milliseconds(16))
            }

            self.isChangingHeight = false
        }
    }

    // MARK: - NSWindowDelegate

    nonisolated func windowShouldClose(_ sender: NSWindow) -> Bool {
        MainActor.assumeIsolated {
            self.dismiss()
        }
        return false
    }

    nonisolated func windowDidMove(_ notification: Notification) {
        MainActor.assumeIsolated {
            // 高度缓动期间严禁持久化中间态坐标
            if !self.isChangingHeight {
                self.saveCurrentPosition()
            }
        }
    }

    // MARK: - 位置持久化与多屏自愈

    private func saveCurrentPosition() {
        guard let w = window else { return }
        let frame = w.frame
        // 规范：保存左上角坐标 (minX, maxY)，窗口高度变化时顶边保持不动
        UserDefaults.standard.set([Double(frame.minX), Double(frame.maxY)], forKey: topStorageKey)
    }

    private func restorePosition(for w: NSWindow) {
        if let savedTop = UserDefaults.standard.array(forKey: topStorageKey) as? [Double], savedTop.count == 2 {
            w.setFrameTopLeftPoint(NSPoint(x: savedTop[0], y: savedTop[1]))
            return
        }
        // 首次启动无历史记录时居中
        w.center()
    }

    /// 窗口外延允许部分超出可见区域（卡片本体仍需可见），以卡片边界做越界夹取
    private func ensureWindowOnScreen(_ w: NSWindow) {
        let screen = w.screen ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        var frame = w.frame
        frame.origin.x = max(visible.minX - shadowExtent, min(frame.minX, visible.maxX + shadowExtent - frame.width))
        frame.origin.y = max(visible.minY - shadowExtent, min(frame.minY, visible.maxY + shadowExtent - frame.height))
        w.setFrame(frame, display: true)
    }
}
