import AppKit
import SwiftUI

/// 管理全屏拖拽拉绳预览的浮动窗口控制器
@MainActor
final class DragOverlayController {

    private var overlayWindow: NSPanel?
    private var activeScreen: NSScreen?
    private let state = DragOverlayState()

    // MARK: - 显示全屏遮罩

    func show(on screen: NSScreen, anchorScreenPoint: NSPoint) {
        self.activeScreen = screen
        let screenFrame = screen.frame

        if overlayWindow == nil {
            let panel = NSPanel(
                contentRect: screenFrame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .popUpMenu          // 处于菜单栏上方，确保拉绳与卡片不被任何窗口遮挡
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true   // 鼠标事件直接穿透，由主追踪循环处理
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

            let rootView = DragOverlayView(state: state)
            let hosting = NSHostingView(rootView: rootView)
            hosting.frame = NSRect(origin: .zero, size: screenFrame.size)
            hosting.autoresizingMask = [.width, .height]
            hosting.wantsLayer = true
            hosting.layer?.backgroundColor = NSColor.clear.cgColor
            panel.contentView = hosting

            self.overlayWindow = panel
        }

        guard let window = overlayWindow else { return }
        window.setFrame(screenFrame, display: true)

        // 转换锚点到 SwiftUI 视图坐标 (左上角原点)
        let anchorInView = CGPoint(
            x: anchorScreenPoint.x - screenFrame.origin.x,
            y: screenFrame.height - (anchorScreenPoint.y - screenFrame.origin.y)
        )

        state.anchorPointInView = anchorInView
        state.mousePointInView = anchorInView
        state.dragDistance = 0
        state.isVisible = true

        window.orderFrontRegardless()
    }

    // MARK: - 实时更新鼠标位置与拖拽距离

    func update(currentMouseScreenPoint: NSPoint, anchorScreenPoint: NSPoint, distance: CGFloat) {
        guard let screen = activeScreen ?? overlayWindow?.screen ?? NSScreen.main else { return }
        let screenFrame = screen.frame

        let mouseInView = CGPoint(
            x: currentMouseScreenPoint.x - screenFrame.origin.x,
            y: screenFrame.height - (currentMouseScreenPoint.y - screenFrame.origin.y)
        )

        state.mousePointInView = mouseInView
        state.dragDistance = distance
    }

    // MARK: - 关闭与隐藏

    func hide() {
        state.isVisible = false
        overlayWindow?.orderOut(nil)
        overlayWindow = nil
        activeScreen = nil
    }
}

