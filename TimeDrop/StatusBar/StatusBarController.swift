import AppKit
import SwiftUI
import Carbon.HIToolbox

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {

    // MARK: - 依赖与组件

    private let timerManager: TimerManager
    private var statusItem: NSStatusItem!
    private let dragOverlayController = DragOverlayController()

    // MARK: - 拖拽状态追踪

    private var dragTimer: Timer?
    private var keyMonitorLocal: Any?
    private var keyMonitorGlobal: Any?

    private var isTracking = false
    private var isDragging = false
    private var startScreenPoint: NSPoint = .zero
    private var anchorScreenPoint: NSPoint = .zero
    private var currentDistance: CGFloat = 0

    init(timerManager: TimerManager) {
        self.timerManager = timerManager
        super.init()
        setupStatusItem()
        observeTimerUpdates()
    }

    // MARK: - 状态栏初始化

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusBarButtonClicked(_:))
            // 关键：使按钮在鼠标按下的第一瞬间（MouseDown）就触发 Action，而非等到 MouseUp
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }

        updateAppearance()
    }

    // MARK: - 按钮点击与按下处理

    @objc private func statusBarButtonClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }

        // 右键或按住 Control 键直接弹出菜单
        if event.type == .rightMouseDown || event.modifierFlags.contains(.control) {
            showContextMenu()
            return
        }

        // 左键按下：开启拖拽追踪管线
        if event.type == .leftMouseDown {
            beginDragTracking(startEvent: event)
        }
    }

    // MARK: - 拖拽追踪逻辑

    private func beginDragTracking(startEvent: NSEvent) {
        guard let button = statusItem?.button else { return }

        cleanupDragTracking()

        self.isTracking = true
        self.isDragging = false
        self.currentDistance = 0
        self.startScreenPoint = NSEvent.mouseLocation

        let window = button.window
        let frameInWindow = button.convert(button.bounds, to: nil)
        let frameInScreen = window?.convertToScreen(frameInWindow) ?? NSRect(origin: startScreenPoint, size: button.bounds.size)
        self.anchorScreenPoint = NSPoint(x: frameInScreen.midX, y: frameInScreen.minY)

        // 监听 ESC 键取消拖拽 (Local + Global)
        self.keyMonitorLocal = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == UInt16(kVK_Escape) {
                Task { @MainActor [weak self] in
                    self?.cancelDrag()
                }
                return nil
            }
            return event
        }

        self.keyMonitorGlobal = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == UInt16(kVK_Escape) {
                Task { @MainActor [weak self] in
                    self?.cancelDrag()
                }
            }
        }

        // 使用 60fps 高频定时器在 .common 模式下持续检测硬件鼠标状态（跨应用、跨全屏窗口 100% 有效）
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollMouseStatus()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.dragTimer = timer
    }

    private func pollMouseStatus() {
        guard isTracking,
              let button = statusItem?.button else { return }

        // 1. 硬件级按键状态检测：检查 ESC 键 (53) 是否被按下
        if CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(kVK_Escape)) {
            cancelDrag()
            return
        }

        // 2. 检测鼠标左键物理按下状态 (1: 左键)
        let isLeftPressed = (NSEvent.pressedMouseButtons & 1) != 0

        // 鼠标已松开 -> 结束拖拽
        if !isLeftPressed {
            finishDrag()
            return
        }

        let screen = button.window?.screen ?? NSScreen.main ?? NSScreen.screens.first ?? NSScreen()
        let curLoc = NSEvent.mouseLocation
        let dy = startScreenPoint.y - curLoc.y
        let dx = curLoc.x - startScreenPoint.x

        let pullDist = sqrt(dx * dx + dy * dy)
        let distance = dy > -25 ? pullDist : 0
        self.currentDistance = distance

        // 超过微小位移死区（6px）激活全屏拉绳与卡片预览
        if !isDragging && distance > 6 {
            isDragging = true
            dragOverlayController.show(on: screen, anchorScreenPoint: anchorScreenPoint)
        }

        if isDragging {
            // 触发拉线机械发条音效反馈
            SoundManager.shared.handleDragDisplacement(distance: distance)

            dragOverlayController.update(
                currentMouseScreenPoint: curLoc,
                anchorScreenPoint: anchorScreenPoint,
                distance: distance
            )
            CATransaction.flush()
        }
    }

    private func finishDrag() {
        guard isTracking else { return }
        let wasDragging = isDragging
        let finalDist = currentDistance

        cleanupDragTracking()

        if wasDragging {
            dragOverlayController.hide()
            if finalDist >= DragDistanceMapper.cancelThreshold {
                let seconds = DragDistanceMapper.seconds(fromPixels: finalDist)
                if seconds > 0 {
                    timerManager.start(duration: seconds)
                    updateAppearance()
                }
            }
        }
        // 普通左键单击不弹出菜单（仅限右键触发菜单）
    }

    private func cancelDrag() {
        guard isTracking else { return }
        cleanupDragTracking()
        dragOverlayController.hide()
    }

    private func cleanupDragTracking() {
        isTracking = false
        isDragging = false
        SoundManager.shared.resetDragSoundTracking()
        dragTimer?.invalidate()
        dragTimer = nil

        if let monitor = keyMonitorLocal {
            NSEvent.removeMonitor(monitor)
            keyMonitorLocal = nil
        }
        if let monitor = keyMonitorGlobal {
            NSEvent.removeMonitor(monitor)
            keyMonitorGlobal = nil
        }
    }

    // MARK: - 状态栏圆环进度图标动态生成

    /// 生成状态栏圆环图标（支持空闲纯圆环、倒计时进度环与暂停微标）
    private func makeStatusRingImage(progress: Double, isRunning: Bool, isPaused: Bool) -> NSImage {
        let size = NSSize(width: 17, height: 17)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = 6.2
            let lineWidth: CGFloat = 1.9

            if !isRunning && !isPaused {
                // MARK: 空闲状态：纯净通透的高清圆环
                ctx.setLineWidth(lineWidth)
                ctx.setStrokeColor(NSColor.labelColor.cgColor)
                ctx.strokeEllipse(in: CGRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: radius * 2,
                    height: radius * 2
                ))
                return true
            }

            // MARK: 运行/暂停状态：背景暗轨 + 动态进度弧线
            // 1. 底层浅色完整圆环轨道 (Track)
            ctx.setLineWidth(lineWidth)
            ctx.setStrokeColor(NSColor.labelColor.withAlphaComponent(0.25).cgColor)
            ctx.strokeEllipse(in: CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            ))

            // 2. 动态进度弧线 (从 12 点钟顺时针呈现倒计时进度)
            let clamped = min(max(progress, 0.0), 1.0)
            if clamped > 0.005 {
                let path = NSBezierPath()
                let startAngle: CGFloat = 90.0 // 12 点钟方向
                let endAngle: CGFloat = 90.0 - CGFloat(clamped * 360.0)

                path.appendArc(
                    withCenter: center,
                    radius: radius,
                    startAngle: startAngle,
                    endAngle: endAngle,
                    clockwise: true
                )
                path.lineWidth = lineWidth
                path.lineCapStyle = .round
                NSColor.labelColor.setStroke()
                path.stroke()
            }

            // 3. 暂停状态提示微标 (圆环中心绘制微型暂停双竖条)
            if isPaused {
                let barWidth: CGFloat = 1.6
                let barHeight: CGFloat = 4.8
                let barSpacing: CGFloat = 2.0
                let barY = center.y - barHeight / 2

                let leftBar = CGRect(x: center.x - barSpacing / 2 - barWidth, y: barY, width: barWidth, height: barHeight)
                let rightBar = CGRect(x: center.x + barSpacing / 2, y: barY, width: barWidth, height: barHeight)

                ctx.setFillColor(NSColor.labelColor.cgColor)
                ctx.fill(leftBar)
                ctx.fill(rightBar)
            }

            return true
        }

        image.isTemplate = true
        return image
    }

    // MARK: - 外观更新

    func updateAppearance() {
        guard let button = statusItem?.button else { return }

        if timerManager.isRunning || timerManager.isPaused {
            let text = timerManager.statusBarDisplayString
            let isPaused = timerManager.isPaused
            let progress = timerManager.progress

            button.image = makeStatusRingImage(progress: progress, isRunning: true, isPaused: isPaused)
            button.imagePosition = .imageLeading

            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold),
                .foregroundColor: NSColor.labelColor
            ]
            button.attributedTitle = NSAttributedString(string: " \(text)", attributes: attrs)
            button.needsDisplay = true
        } else {
            button.attributedTitle = NSAttributedString(string: "")
            button.title = ""
            button.image = makeStatusRingImage(progress: 0, isRunning: false, isPaused: false)
            button.imagePosition = .imageOnly
            button.needsDisplay = true
        }
    }

    // MARK: - 定时刷新状态栏

    private func observeTimerUpdates() {
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateAppearance()
            }
        }
        RunLoop.main.add(t, forMode: .common)
    }

    // MARK: - 上下文菜单 (系统级对齐与高亮)

    private func showContextMenu() {
        let menu = NSMenu()
        menu.delegate = self

        if timerManager.isRunning || timerManager.isPaused {
            let pauseTitle = timerManager.isPaused ? "▶️ 继续倒计时" : "⏸ 暂停倒计时"
            menu.addItem(NSMenuItem(
                title: pauseTitle,
                action: #selector(togglePause),
                keyEquivalent: ""
            ).configured { $0.target = self })

            menu.addItem(NSMenuItem(
                title: "⏹ 取消倒计时",
                action: #selector(cancelTimer),
                keyEquivalent: ""
            ).configured { $0.target = self })

            menu.addItem(.separator())
        }

        menu.addItem(NSMenuItem(
            title: "偏好设置...",
            action: #selector(openPreferences),
            keyEquivalent: ","
        ).configured { $0.target = self })

        menu.addItem(.separator())

        menu.addItem(NSMenuItem(
            title: "退出 Time Drop",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))

        // 通过设置 statusItem.menu 并 performClick，系统会自动精确对齐状态栏底部并附带原生选中高亮
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
    }

    @objc private func openPreferences() {
        // 等待系统菜单完全关闭并交还焦点后，再唤起设置窗口并置顶激活，避免被菜单关闭流程抢夺前台焦点
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            SettingsWindowController.shared.show()
        }
    }

    // MARK: - NSMenuDelegate

    nonisolated func menuDidClose(_ menu: NSMenu) {
        Task { @MainActor in
            self.statusItem.menu = nil
        }
    }

    @objc private func togglePause() {
        if timerManager.isPaused {
            timerManager.resume()
        } else {
            timerManager.pause()
        }
        updateAppearance()
    }

    @objc private func cancelTimer() {
        timerManager.cancel()
        updateAppearance()
    }

    // MARK: - 辅助：获取状态栏图标屏幕绝对锚点

    func getAnchorScreenPoint() -> NSPoint {
        guard let button = statusItem?.button,
              let window = button.window else {
            return NSEvent.mouseLocation
        }
        let frameInWindow = button.convert(button.bounds, to: nil)
        let frameInScreen = window.convertToScreen(frameInWindow)
        return NSPoint(x: frameInScreen.midX, y: frameInScreen.minY)
    }
}

// MARK: - NSMenuItem 便利扩展

private extension NSMenuItem {
    func configured(_ block: (NSMenuItem) -> Void) -> NSMenuItem {
        block(self)
        return self
    }
}
