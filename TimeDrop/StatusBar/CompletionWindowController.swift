import AppKit
import SwiftUI

/// 管理倒计时完成后的液态毛玻璃持续弹窗
/// - 无标题栏、无边框原生设计
/// - 浮在所有应用上方（.floating level）
/// - 在状态栏图标正下方居中弹出
/// - 支持整卡片在空白处自由拖动位置、ESC / 快捷键关闭
@MainActor
final class CompletionWindowController: NSObject {

    private var panel: NSPanel?

    // MARK: - 展示

    func show(totalSeconds: Int, anchorScreenPoint: NSPoint? = nil) {
        // 防止重复弹出
        if let existing = panel, existing.isVisible {
            existing.orderFrontRegardless()
            return
        }

        let durationText = DragDistanceMapper.formatDuration(seconds: totalSeconds)

        let contentView = CompletionView(
            durationText: durationText,
            onDismiss: { [weak self] in
                self?.dismiss()
            }
        )

        let hosting = NSHostingController(rootView: contentView)
        let windowWidth: CGFloat = 310
        let windowHeight: CGFloat = 260

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true // 启用系统原生窗口阴影，自动跟随透明圆角边缘柔和投射
        p.isMovableByWindowBackground = true // 允许用户点击背景任意空白位置自由拖动窗口
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
        p.contentViewController = hosting

        // 默认定位在状态栏小图标正下方居中
        let screen = NSScreen.main ?? NSScreen.screens.first ?? NSScreen()
        let visibleFrame = screen.visibleFrame

        if let anchor = anchorScreenPoint {
            var originX = anchor.x - (windowWidth / 2)
            var originY = anchor.y - windowHeight - 12

            // 防止超出屏幕可视区域
            originX = min(max(originX, visibleFrame.minX + 16), visibleFrame.maxX - windowWidth - 16)
            originY = min(max(originY, visibleFrame.minY + 16), visibleFrame.maxY - windowHeight - 8)

            p.setFrameOrigin(NSPoint(x: originX, y: originY))
        } else {
            p.center()
        }

        p.orderFrontRegardless()
        p.invalidateShadow()
        self.panel = p
    }

    // MARK: - 关闭

    func dismiss() {
        panel?.orderOut(nil)
        panel = nil
    }
}
