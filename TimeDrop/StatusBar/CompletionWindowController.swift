import AppKit
import SwiftUI

/// 管理倒计时完成后的液态毛玻璃持续弹窗
/// - 无标题栏、无边框原生设计
/// - 浮在所有应用上方（.floating level）
/// - 在状态栏图标正下方居中弹出
/// - 支持整卡片在空白处自由拖动位置、ESC / 快捷键关闭
@MainActor
/// 支持点击穿透透明外围纸屑动画区域的 Hosting 容器
private final class CompletionHostingView<Content: View>: NSHostingView<Content> {
    var cardRect: NSRect = .zero

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if !cardRect.contains(point) {
            return nil // 允许点击穿透透明外围画布，用户可无缝点击背景桌面或其他窗口
        }
        return super.hitTest(point)
    }
}

/// 管理倒计时完成后的液态毛玻璃持续弹窗
/// - 无标题栏、无边框原生设计
/// - 浮在所有应用上方（.floating level）
/// - 在状态栏图标正下方居中弹出
/// - 突破卡片边界的全域彩色纸屑庆祝动画
/// - 支持整卡片在空白处自由拖动位置、ESC / 快捷键关闭
@MainActor
final class CompletionWindowController: NSObject {

    private var panels: [UUID: NSPanel] = [:]

    // MARK: - 展示

    func show(timerID: UUID = UUID(), totalSeconds: Int, anchorScreenPoint: NSPoint? = nil) {
        // 防止同一倒计时重复弹出
        if let existing = panels[timerID], existing.isVisible {
            existing.orderFrontRegardless()
            return
        }

        let durationText = DragDistanceMapper.formatDuration(seconds: totalSeconds)

        let contentView = CompletionView(
            durationText: durationText,
            onDismiss: { [weak self] in
                self?.dismiss(timerID: timerID)
            }
        )

        let cardWidth = CompletionView.cardWidth
        let cardHeight = CompletionView.cardHeight
        let horizontalPadding = CompletionView.horizontalPadding
        let bottomPadding = CompletionView.bottomPadding
        let windowWidth = CompletionView.windowWidth
        let windowHeight = CompletionView.windowHeight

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
        p.hasShadow = false // 由卡片自身渲染高质感高斯漫反射阴影，杜绝透明边缘死线与纸屑投影
        p.isMovableByWindowBackground = false // 避免在透明外围空白区域响应拖拽
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let hostingView = CompletionHostingView(rootView: contentView)
        // 在 AppKit 坐标系中（左下角为原点），卡片的 Y 坐标为 bottomPadding
        hostingView.cardRect = NSRect(
            x: horizontalPadding,
            y: bottomPadding,
            width: cardWidth,
            height: cardHeight
        )
        hostingView.frame = NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight)
        hostingView.autoresizingMask = [.width, .height]
        p.contentView = hostingView

        // 默认定位在状态栏小图标正下方居中（优先匹配锚点所在的屏幕，避免副屏弹到主屏）
        let screen: NSScreen
        if let anchor = anchorScreenPoint,
           let matched = NSScreen.screens.first(where: { $0.frame.contains(anchor) }) {
            screen = matched
        } else {
            screen = NSScreen.main ?? NSScreen.screens.first ?? NSScreen()
        }
        let visibleFrame = screen.visibleFrame

        // 多倒计时并发到期时，逐张向右下轻度错开以便辨识与逐个关闭
        let cascadeIndex = panels.count % 5
        let cascadeOffsetX = CGFloat(cascadeIndex) * 20
        let cascadeOffsetY = CGFloat(cascadeIndex) * 20

        if let anchor = anchorScreenPoint {
            // 卡片水平居中对齐 anchor.x
            var originX = anchor.x - (windowWidth / 2) + cascadeOffsetX
            // 卡片顶端距离 anchor.y 保持 12pt 间隙
            var originY = anchor.y - 12 - cardHeight - bottomPadding - cascadeOffsetY

            // 防止卡片主体超出屏幕可视区域
            let minOriginX = visibleFrame.minX + 16 - horizontalPadding
            let maxOriginX = visibleFrame.maxX - cardWidth - 16 - horizontalPadding
            originX = min(max(originX, minOriginX), maxOriginX)

            let minOriginY = visibleFrame.minY + 16 - bottomPadding
            let maxOriginY = visibleFrame.maxY - cardHeight - 8 - bottomPadding
            originY = min(max(originY, minOriginY), maxOriginY)

            p.setFrameOrigin(NSPoint(x: originX, y: originY))
        } else {
            p.center()
            if cascadeIndex > 0 {
                var origin = p.frame.origin
                origin.x += cascadeOffsetX
                origin.y -= cascadeOffsetY
                p.setFrameOrigin(origin)
            }
        }

        p.orderFrontRegardless()
        panels[timerID] = p
    }

    // MARK: - 关闭

    func dismiss(timerID: UUID) {
        panels[timerID]?.orderOut(nil)
        panels.removeValue(forKey: timerID)
    }

    func dismissAll() {
        for panel in panels.values {
            panel.orderOut(nil)
        }
        panels.removeAll()
    }
}
