import AppKit
import SwiftUI

// MARK: - 专用偏好设置面板（支持成为 Key 窗口，获得 120Hz 硬件加速与即时键盘响应）

private final class SettingsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override var becomesKeyOnlyIfNeeded: Bool {
        get { false }
        set {}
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

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        // 关键核心：在首次点击未激活时，直接调用系统原生 performDrag，确保首次点击空白处立即拖拽！
        if event.clickCount == 1 {
            window?.performDrag(with: event)
        }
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
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary] // 严禁加入 .stationary，否则 macOS 会将窗口标记为静止不可拖动

        let hostingView = SettingsHostingView(rootView: settingsView)
        hostingView.shadowPadding = shadowPadding
        hostingView.frame = NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight)
        hostingView.autoresizingMask = [.width, .height]
        p.contentView = hostingView
        p.delegate = self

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

        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        p.makeKey()
        self.panel = p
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
