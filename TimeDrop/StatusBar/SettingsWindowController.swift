import AppKit
import SwiftUI

// MARK: - 专用偏好设置面板（支持成为 Key 窗口，获得 120Hz 硬件加速与即时键盘响应）

private final class SettingsPanel: NSPanel {
    /// 使用窗口坐标表示的唯一可拖动区域，由控制器在创建窗口时设置。
    var dragRegion: NSRect = .zero
    private var dragStart: (mouseLocation: NSPoint, windowOrigin: NSPoint)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override var becomesKeyOnlyIfNeeded: Bool {
        get { false }
        set {}
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown where event.clickCount == 1 && dragRegion.contains(event.locationInWindow):
            // 在事件进入 NSHostingView/SwiftUI 前锁定起点，首个拖动手势立即生效。
            dragStart = (convertPoint(toScreen: event.locationInWindow), frame.origin)
            return

        case .leftMouseDragged:
            if let dragStart {
                let currentMouseLocation = convertPoint(toScreen: event.locationInWindow)
                let deltaX = currentMouseLocation.x - dragStart.mouseLocation.x
                let deltaY = currentMouseLocation.y - dragStart.mouseLocation.y
                setFrameOrigin(NSPoint(
                    x: dragStart.windowOrigin.x + deltaX,
                    y: dragStart.windowOrigin.y + deltaY
                ))
                return
            }

        case .leftMouseUp:
            if dragStart != nil {
                dragStart = nil
                return
            }

        default:
            break
        }

        super.sendEvent(event)
    }
}

/// 支持点击穿透透明阴影边缘的 Hosting 容器，彻底消除鬼影拦截
private final class SettingsHostingView<Content: View>: NSHostingView<Content> {
    var shadowPadding: CGFloat = 60

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true // 确保即使未激活时，首次点击也能直接响应
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let cardRect = bounds.insetBy(dx: shadowPadding, dy: shadowPadding)
        if !cardRect.contains(point) {
            return nil // 允许点击穿透透明外围阴影，完美杜绝鬼影点击
        }
        return super.hitTest(point)
    }
}

/// 管理偏好设置窗口
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {

    static let shared = SettingsWindowController()

    private var panel: NSPanel?
    private let autosaveName = "TimeDropSettingsWindow"
    private let originStorageKey = "timedrop.settingsWindowOrigin"
    private let shadowPadding: CGFloat = 60

    func show() {
        if let existing = panel, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let settingsView = SettingsView { [weak self] in
            self?.dismiss()
        }

        let contentWidth: CGFloat = 480
        let contentHeight: CGFloat = 550
        let windowWidth: CGFloat = contentWidth + (shadowPadding * 2)
        let windowHeight: CGFloat = contentHeight + (shadowPadding * 2)

        let p = SettingsPanel(
            contentRect: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = false
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isOpaque = false
        p.backgroundColor = .clear
        
        // 彻底根除系统 WindowServer 强制合成的 1px 灰色死线！
        p.hasShadow = false
        // 拖动只交给 SettingsPanel.sendEvent，避免多套机制争抢首个 mouseDown。
        p.isMovableByWindowBackground = false
        // 卡片顶部 72pt 为标题拖动区；右侧预留 54pt 给关闭按钮。
        p.dragRegion = NSRect(
            x: shadowPadding,
            y: windowHeight - shadowPadding - 72,
            width: contentWidth - 54,
            height: 72
        )
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary] // 严禁加入 .stationary，否则 macOS 会将窗口标记为静止不可拖动

        let hostingView = SettingsHostingView(rootView: settingsView)
        hostingView.shadowPadding = shadowPadding
        hostingView.frame = NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight)
        hostingView.autoresizingMask = [.width, .height]
        p.contentView = hostingView
        p.delegate = self

        // 首次显示前完成 SwiftUI/NSViewRepresentable 的挂载与布局，确保首个 mouseDown
        // 能直接命中 SettingsView 中的原生拖动区域。
        hostingView.layoutSubtreeIfNeeded()

        // 记忆窗口位置恢复
        p.setFrameAutosaveName(autosaveName)
        var restored = p.setFrameUsingName(autosaveName)

        if !restored, let saved = UserDefaults.standard.array(forKey: originStorageKey) as? [Double], saved.count == 2 {
            let origin = NSPoint(x: saved[0], y: saved[1])
            if let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(origin) }) ?? NSScreen.main {
                let maxX = targetScreen.visibleFrame.maxX - windowWidth
                let maxY = targetScreen.visibleFrame.maxY - windowHeight
                let clampedX = max(targetScreen.visibleFrame.minX, min(origin.x, maxX))
                let clampedY = max(targetScreen.visibleFrame.minY, min(origin.y, maxY))
                p.setFrameOrigin(NSPoint(x: clampedX, y: clampedY))
                restored = true
            }
        }

        if !restored {
            p.center()
        }

        // 在窗口显示前保存强引用，窗口移动回调从第一帧起即可正常工作。
        self.panel = p

        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        p.makeKey()
    }

    func dismiss() {
        saveCurrentPosition()
        panel?.orderOut(nil)
        panel = nil
    }

    // MARK: - NSWindowDelegate

    nonisolated func windowDidMove(_ notification: Notification) {
        Task { @MainActor in
            self.saveCurrentPosition()
        }
    }

    private func saveCurrentPosition() {
        guard let p = panel else { return }
        let origin = p.frame.origin
        UserDefaults.standard.set([Double(origin.x), Double(origin.y)], forKey: originStorageKey)
        p.saveFrame(usingName: autosaveName)
    }
}
