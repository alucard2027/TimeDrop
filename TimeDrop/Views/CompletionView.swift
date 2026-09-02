import SwiftUI
import AppKit

// MARK: - 原生窗口背景拖动支持

struct WindowDragBackgroundView: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowDragView {
        WindowDragView()
    }

    func updateNSView(_ nsView: WindowDragView, context: Context) {}
}

final class WindowDragView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true // 关键：即便窗口处于未激活状态，首次点击空白处也能直接响应拖拽，无需先点一次激活
    }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

// MARK: - 倒计时完成弹窗（液态毛玻璃无边框卡片）

struct CompletionView: View {

    let durationText: String
    let onDismiss: () -> Void

    @State private var isAppeared = false
    @State private var isButtonHovered = false

    private let cardRadius: CGFloat = 24

    var body: some View {
        ZStack {
            // MARK: - 1. 窗口拖动支撑层与液态玻璃质感背景
            WindowDragBackgroundView()
                .background {
                    RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            // 液态高光折射边缘 (Refraction Highlight Border)
                            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            .white.opacity(0.65),
                                            .white.opacity(0.25),
                                            .white.opacity(0.08),
                                            .white.opacity(0.35)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.2
                                )
                        }
                        .overlay {
                            // 柔和环境微光晕
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [Color.accentColor.opacity(0.20), Color.clear],
                                        center: .center,
                                        startRadius: 0,
                                        endRadius: 100
                                    )
                                )
                                .frame(width: 180, height: 180)
                                .offset(y: -35)
                                .blur(radius: 20)
                        }
                }

            // MARK: - 2. 主体内容 (严格中心对称对齐)
            VStack(alignment: .center, spacing: 18) {

                // 顶端居中徽标 (水平绝对居中)
                ZStack {
                    // 外部微光脉冲光环
                    Circle()
                        .fill(Color.accentColor.opacity(0.18))
                        .frame(width: 76, height: 76)
                        .scaleEffect(isAppeared ? 1.06 : 0.94)
                        .animation(
                            .easeInOut(duration: 2.0).repeatForever(autoreverses: true),
                            value: isAppeared
                        )

                    // 中间精致玻璃圆盘
                    Circle()
                        .fill(.regularMaterial)
                        .frame(width: 64, height: 64)
                        .overlay {
                            Circle()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [.white.opacity(0.7), .white.opacity(0.2)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 1.5
                                )
                        }

                    // 居中核心图标
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 36, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.accentColor, Color(nsColor: .systemOrange)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 36, height: 36, alignment: .center)
                        .symbolEffect(.bounce, value: isAppeared)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 2)

                // 标题与时长胶囊 (去除全角标点右空隙，实现与上方图标绝对水平对齐)
                VStack(alignment: .center, spacing: 8) {
                    Text("时间到了")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)

                    // 胶囊时长标签（已计时前面的小图标用 rgba(0, 0, 0, 0.2) 浅灰色）
                    HStack(spacing: 6) {
                        Image(systemName: "clock.badge.checkmark.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(red: 0, green: 0, blue: 0, opacity: 0.20))

                        Text("已计时 \(durationText)")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 6)
                    .background {
                        Capsule()
                            .fill(.white.opacity(0.08))
                            .overlay {
                                Capsule()
                                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                            }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)

                // 大而醒目的「知道了」操作按钮
                Button(action: onDismiss) {
                    Text("知道了")
                        .font(.system(size: 15.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color.orange,
                                            Color(red: 0.96, green: 0.42, blue: 0.05)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: [.white.opacity(0.5), .clear],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            ),
                                            lineWidth: 1
                                        )
                                }
                                .shadow(
                                    color: Color.orange.opacity(isButtonHovered ? 0.6 : 0.35),
                                    radius: isButtonHovered ? 14 : 7,
                                    y: isButtonHovered ? 4 : 2
                                )
                        }
                        .scaleEffect(isButtonHovered ? 1.02 : 1.0)
                        .animation(.easeOut(duration: 0.15), value: isButtonHovered)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .keyboardShortcut(.escape, modifiers: [])
                .onHover { isButtonHovered = $0 }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
        .frame(width: 310, height: 260)
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .onAppear {
            isAppeared = true
        }
    }
}

#Preview {
    CompletionView(
        durationText: "25 分钟",
        onDismiss: {}
    )
    .padding(40)
    .background(Color.gray.opacity(0.3))
}
