import AppKit
import SwiftUI
import Carbon.HIToolbox

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {

    // MARK: - 依赖与组件

    private let timerManager: TimerManager
    private var statusItem: NSStatusItem!
    #if compiler(>=6.3)
    private var expandedHandler: AnyObject?
    #endif
    private var isMenuShowing = false
    private weak var activeMenu: NSMenu?
    private let dragOverlayController = DragOverlayController()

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
            // macOS 27 起状态栏按钮的子视图不再收到 mouseDown，改用按钮自带 action（按下即触发）
            button.target = self
            button.action = #selector(statusButtonPressed(_:))
            button.sendAction(on: [.rightMouseUp])
            // macOS 27：无 NSMenu 的状态栏项左键按下后由系统开启“展开界面会话”，通过该代理回调
            #if compiler(>=6.3)
            if #available(macOS 27.0, *) {
                let handler = ExpandedInterfaceHandler(controller: self)
                expandedHandler = handler
                statusItem.expandedInterfaceDelegate = handler
            }
            #endif
        }

        installPolling()
        updateAppearance()
    }

    // MARK: - 左键拖拽跟踪

    #if compiler(>=6.3)
    fileprivate func handleExpandedSessionBegan(_ cancel: () -> Void) {
        // 点击（非拖拽）由系统开启会话；我们不展示展开界面，立即取消（菜单显示期间不取消，否则菜单会瞬间消失）
        if !isMenuShowing { cancel() }
        if NSEvent.modifierFlags.contains(.control) { showContextMenu() }
    }
    #endif

    @objc private func statusButtonPressed(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showContextMenu()
        }
    }

    // MARK: - 全局鼠标监听（macOS 27 起状态栏按下/拖动由系统接管，应用窗口收不到事件）

    private var trackState = TrackState()
    private struct TrackState {
        var active = false
        var isDragging = false
        var distance: CGFloat = 0
        var start = NSPoint.zero
        var anchor = NSPoint.zero
        var screen: NSScreen?
    }

    private var pollTimer: Timer?
    private var isHighFrequencyPolling = false
    private var lastLeftDown = false

    /// 轮询左键状态：空闲 30Hz 低功耗待机，按下图标后切到 60Hz 保障拖拽丝滑跟手
    private func installPolling(highFrequency: Bool = false) {
        if pollTimer != nil, isHighFrequencyPolling == highFrequency { return }
        pollTimer?.invalidate()
        isHighFrequencyPolling = highFrequency

        let interval = highFrequency ? (1.0 / 60.0) : (1.0 / 30.0)
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollMouse() }
        }
        t.tolerance = highFrequency ? 0 : 0.01
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    private func pollMouse() {
        let down = NSEvent.pressedMouseButtons & 1 != 0
        if down && !lastLeftDown {
            handleMouse(type: .leftMouseDown, keyCode: 0)
        } else if down && trackState.active {
            handleMouse(type: .leftMouseDragged, keyCode: 0)
        } else if !down && lastLeftDown {
            handleMouse(type: .leftMouseUp, keyCode: 0)
        }
        lastLeftDown = down
        if trackState.active, CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(kVK_Escape)) {
            handleMouse(type: .keyDown, keyCode: UInt16(kVK_Escape))
        }
    }

    /// 拉绳起点：图标中心（有倒计时文字时按钮变宽，图标靠左，不能取整个按钮中心）
    private func iconAnchorPoint(in frame: NSRect) -> NSPoint {
        var x = frame.midX
        if let button = statusItem?.button, let window = button.window,
           button.imagePosition != .noImage, let image = button.image {
            let iconRect = button.cell?.imageRect(forBounds: button.bounds)
            let width = iconRect?.width ?? image.size.width
            let minX = iconRect?.minX ?? ((button.bounds.width - width) / 2)
            let inWindow = button.convert(NSRect(x: minX, y: 0, width: width, height: button.bounds.height), to: nil)
            x = window.convertToScreen(inWindow).midX
        }
        return NSPoint(x: x, y: frame.minY)
    }

    private func buttonScreenFrame() -> NSRect? {
        guard let button = statusItem?.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    private func handleMouse(type: NSEvent.EventType, keyCode: UInt16) {
        let loc = NSEvent.mouseLocation
        switch type {
        case .leftMouseDown:
            let frame = buttonScreenFrame()
            guard let frame, frame.insetBy(dx: -2, dy: -2).contains(loc),
                  !NSEvent.modifierFlags.contains(.control),
                  // 按住 Command 拖动是系统的“调整状态栏图标位置”手势，不能当作拉绳设定倒计时
                  !NSEvent.modifierFlags.contains(.command) else { return }
            let screen = NSScreen.screens.first { $0.frame.contains(loc) } ?? NSScreen.main
            trackState = TrackState(active: true, start: loc,
                                    anchor: iconAnchorPoint(in: frame), screen: screen)
            installPolling(highFrequency: true)
            SoundManager.shared.resetDragSoundTracking()
        case .leftMouseDragged:
            guard trackState.active, let screen = trackState.screen else { return }
            let dy = trackState.start.y - loc.y
            let dx = loc.x - trackState.start.x
            let pullDist = sqrt(dx * dx + dy * dy)
            let distance = dy > -25 ? pullDist : 0
            trackState.distance = distance
            if !trackState.isDragging && distance > 6 {
                trackState.isDragging = true
                dragOverlayController.show(on: screen, anchorScreenPoint: trackState.anchor)
            }
            if trackState.isDragging {
                SoundManager.shared.handleDragDisplacement(distance: distance)
                dragOverlayController.update(currentMouseScreenPoint: loc,
                                             anchorScreenPoint: trackState.anchor,
                                             distance: distance)
                CATransaction.flush()
            }
        case .leftMouseUp:
            guard trackState.active else { return }
            let st = trackState
            trackState = TrackState()
            installPolling(highFrequency: false)
            if st.isDragging {
                dragOverlayController.hide()
                SoundManager.shared.resetDragSoundTracking()
                if st.distance >= DragDistanceMapper.cancelThreshold {
                    let seconds = DragDistanceMapper.seconds(fromPixels: st.distance)
                    if seconds > 0 {
                        timerManager.start(duration: seconds)
                        updateAppearance()
                    }
                }
            }
        case .keyDown:
            if trackState.active, keyCode == UInt16(kVK_Escape) {
                if trackState.isDragging {
                    dragOverlayController.hide()
                    SoundManager.shared.resetDragSoundTracking()
                }
                trackState = TrackState()
                installPolling(highFrequency: false)
            }
        default: break
        }
    }

    // MARK: - 状态栏倒计时器图标动态生成 (原生带缺口造型 · 原生自适应单色模板)

    /// 生成原生风格倒计时器图标（SF Symbol `timer`，带缺口与指针造型，isTemplate = true 自适应菜单栏黑白色）
    private func makeStatusTimerImage(isRunning: Bool, isPaused: Bool) -> NSImage {
        let pointSize: CGFloat = 13.5
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)

        if let symbolImage = NSImage(systemSymbolName: "timer", accessibilityDescription: "TimeDrop")?.withSymbolConfiguration(config) {
            symbolImage.isTemplate = true
            return symbolImage
        }

        // 兜底降级：若系统符号不可用，绘制原生带缺口倒计时器造型
        let size = NSSize(width: 17, height: 17)
        let fallback = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = 6.2
            let lineWidth: CGFloat = 1.8

            ctx.setLineWidth(lineWidth)
            ctx.setLineCap(.round)
            ctx.setStrokeColor(NSColor.labelColor.cgColor)

            // 绘制带有缺口的圆弧 (约 300 度弧线，顶部左侧留出 60 度缺口)
            let path = CGMutablePath()
            path.addArc(
                center: center,
                radius: radius,
                startAngle: CGFloat(-Double.pi / 2),
                endAngle: CGFloat(Double.pi * 1.15),
                clockwise: false
            )
            ctx.addPath(path)
            ctx.strokePath()

            // 绘制指向缺口方向的指针
            ctx.setStrokeColor(NSColor.labelColor.cgColor)
            ctx.beginPath()
            ctx.move(to: center)
            ctx.addLine(to: CGPoint(x: center.x - 3.0, y: center.y + 3.0))
            ctx.strokePath()

            return true
        }
        fallback.isTemplate = true
        return fallback
    }

    // MARK: - 外观更新

    func updateAppearance() {
        guard let button = statusItem?.button else { return }

        if let primary = timerManager.primaryTimer {
            let isPaused = primary.isPaused

            button.image = makeStatusTimerImage(isRunning: !isPaused, isPaused: isPaused)
            button.imagePosition = .imageLeading

            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold),
                .foregroundColor: isPaused ? NSColor.secondaryLabelColor : NSColor.labelColor
            ]
            button.attributedTitle = NSAttributedString(string: " \(primary.formattedRemaining)", attributes: attrs)
            button.needsDisplay = true
        } else {
            button.attributedTitle = NSAttributedString(string: "")
            button.title = ""
            button.image = makeStatusTimerImage(isRunning: false, isPaused: false)
            button.imagePosition = .imageOnly
            button.needsDisplay = true
        }
    }

    // MARK: - 按需刷新状态栏（基于 @Observable，空闲时零定时器唤醒）

    private func observeTimerUpdates() {
        withObservationTracking { [weak self] in
            guard let self else { return }
            _ = self.timerManager.timers
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateAppearance()
                self.refreshOpenMenuTimerItems()
                self.observeTimerUpdates()
            }
        }
    }

    // MARK: - 上下文菜单 (系统级对齐、高亮与原生 SF Symbols)

    private func makeMenuIcon(_ name: String) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
            ?? NSImage(systemSymbolName: name, accessibilityDescription: nil)
        image?.isTemplate = true
        return image
    }

    private func makeTimerMenuRowTitle(for timer: CountdownTimer) -> NSAttributedString {
        let totalText = DragDistanceMapper.formatDuration(seconds: timer.totalSeconds)
        let title = L10n.menuTimerRowTitle(
            remaining: timer.formattedRemaining,
            totalText: totalText,
            isPaused: timer.isPaused
        )
        return NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            ]
        )
    }

    private func refreshOpenMenuTimerItems() {
        guard isMenuShowing, let menu = activeMenu else { return }
        let lookup = Dictionary(uniqueKeysWithValues: timerManager.timers.map { ($0.id, $0) })

        for item in menu.items {
            guard item.hasSubmenu, let id = item.representedObject as? UUID else { continue }
            if let timer = lookup[id] {
                item.attributedTitle = makeTimerMenuRowTitle(for: timer)
                item.image = makeMenuIcon(timer.isPaused ? "pause.circle" : "timer")
            } else {
                item.isHidden = true
            }
        }
    }

    private static func ensureMenuImagesVisible(in menu: NSMenu) {
        for item in menu.items {
            #if compiler(>=6.3)
            if #available(macOS 27.0, *), item.image != nil {
                item.preferredImageVisibility = .visible
            }
            #endif
            if let submenu = item.submenu {
                ensureMenuImagesVisible(in: submenu)
            }
        }
    }

    func showContextMenu() {
        let menu = NSMenu()
        menu.delegate = self

        let sortedTimers = timerManager.sortedTimers

        if sortedTimers.count == 1, let single = sortedTimers.first {
            // 单个倒计时：保持极致简洁的一级快捷操作
            let pauseTitle = single.isPaused ? L10n.menuResumeTimer : L10n.menuPauseTimer
            let pauseIconName = single.isPaused ? "play.fill" : "pause.fill"

            menu.addItem(NSMenuItem(
                title: pauseTitle,
                action: #selector(toggleSingleTimerPause(_:)),
                keyEquivalent: ""
            ).configured {
                $0.target = self
                $0.representedObject = single.id
                $0.image = makeMenuIcon(pauseIconName)
            })

            menu.addItem(NSMenuItem(
                title: L10n.menuCancelTimer,
                action: #selector(cancelSingleTimer(_:)),
                keyEquivalent: ""
            ).configured {
                $0.target = self
                $0.representedObject = single.id
                $0.image = makeMenuIcon("xmark.circle")
            })

            menu.addItem(.separator())
        } else if sortedTimers.count > 1 {
            // 多个倒计时：按到期顺序逐项展示，悬停子菜单进行单独控制
            for timer in sortedTimers {
                let rowItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
                rowItem.representedObject = timer.id
                rowItem.attributedTitle = makeTimerMenuRowTitle(for: timer)
                rowItem.image = makeMenuIcon(timer.isPaused ? "pause.circle" : "timer")
                rowItem.submenu = buildTimerSubmenu(for: timer)
                menu.addItem(rowItem)
            }

            menu.addItem(.separator())

            if timerManager.hasRunningTimer {
                menu.addItem(NSMenuItem(
                    title: L10n.menuPauseAll,
                    action: #selector(pauseAllTimers),
                    keyEquivalent: ""
                ).configured {
                    $0.target = self
                    $0.image = makeMenuIcon("pause.fill")
                })
            }

            if timerManager.hasPausedTimer {
                menu.addItem(NSMenuItem(
                    title: L10n.menuResumeAll,
                    action: #selector(resumeAllTimers),
                    keyEquivalent: ""
                ).configured {
                    $0.target = self
                    $0.image = makeMenuIcon("play.fill")
                })
            }

            menu.addItem(NSMenuItem(
                title: L10n.menuCancelAll,
                action: #selector(cancelAllTimers),
                keyEquivalent: ""
            ).configured {
                $0.target = self
                $0.image = makeMenuIcon("xmark.circle")
            })

            menu.addItem(.separator())
        }

        menu.addItem(NSMenuItem(
            title: L10n.menuPreferences,
            action: #selector(openPreferences),
            keyEquivalent: ","
        ).configured {
            $0.target = self
            $0.image = makeMenuIcon("gearshape")
        })

        menu.addItem(.separator())

        menu.addItem(NSMenuItem(
            title: L10n.menuQuit,
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ).configured {
            $0.image = makeMenuIcon("power")
        })

        Self.ensureMenuImagesVisible(in: menu)

        // 通过设置 statusItem.menu 并 performClick，系统会自动精确对齐状态栏底部并附带原生选中高亮
        isMenuShowing = true
        activeMenu = menu
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
    }

    private func buildTimerSubmenu(for timer: CountdownTimer) -> NSMenu {
        let submenu = NSMenu()

        submenu.addItem(NSMenuItem(
            title: timer.isPaused ? L10n.menuResume : L10n.menuPause,
            action: #selector(toggleSingleTimerPause(_:)),
            keyEquivalent: ""
        ).configured {
            $0.target = self
            $0.representedObject = timer.id
            $0.image = makeMenuIcon(timer.isPaused ? "play.fill" : "pause.fill")
        })

        submenu.addItem(NSMenuItem(
            title: L10n.menuCancelSingleTimer,
            action: #selector(cancelSingleTimer(_:)),
            keyEquivalent: ""
        ).configured {
            $0.target = self
            $0.representedObject = timer.id
            $0.image = makeMenuIcon("xmark.circle")
        })

        return submenu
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
            self.activeMenu = nil
            self.isMenuShowing = false
        }
    }

    @objc private func toggleSingleTimerPause(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        timerManager.togglePause(id: id)
        updateAppearance()
    }

    @objc private func cancelSingleTimer(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        timerManager.cancel(id: id)
        updateAppearance()
    }

    @objc private func pauseAllTimers() {
        timerManager.pauseAll()
        updateAppearance()
    }

    @objc private func resumeAllTimers() {
        timerManager.resumeAll()
        updateAppearance()
    }

    @objc private func cancelAllTimers() {
        timerManager.cancelAll()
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

// MARK: - macOS 27 状态栏展开界面会话代理

#if compiler(>=6.3)
@available(macOS 27.0, *)
@MainActor
final class ExpandedInterfaceHandler: NSObject, @MainActor NSStatusItemExpandedInterfaceDelegate {
    private weak var controller: StatusBarController?

    init(controller: StatusBarController) {
        self.controller = controller
    }

    func statusItem(_ statusItem: NSStatusItem, didBegin expandedInterfaceSession: NSStatusItemExpandedInterfaceSession) {
        controller?.handleExpandedSessionBegan { expandedInterfaceSession.cancel() }
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
    }
}
#endif
