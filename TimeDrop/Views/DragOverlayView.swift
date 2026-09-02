import SwiftUI
import Observation
import CoreImage

// MARK: - 拖拽预览窗口外观主题
enum DragOverlayTheme: String, CaseIterable, Identifiable {
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .light: return "浅色微透"
        case .dark: return "深邃暗色"
        }
    }

    var iconName: String {
        switch self {
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
}

/// 拖拽预览的全局驱动状态
@Observable
final class DragOverlayState {
    var isVisible: Bool = false
    var anchorPointInView: CGPoint = .zero
    var mousePointInView: CGPoint = .zero
    var dragDistance: CGFloat = 0
}

/// 现代液态毛玻璃全屏流光光束拉线与自适应时间卡片预览
struct DragOverlayView: View {

    var state: DragOverlayState

    @AppStorage("timedrop.dragTheme") private var dragThemeRaw: String = DragOverlayTheme.light.rawValue

    private var isDarkTheme: Bool {
        dragThemeRaw == DragOverlayTheme.dark.rawValue
    }

    private var isCancelling: Bool {
        state.dragDistance < DragDistanceMapper.cancelThreshold
    }

    private var mainText: String {
        DragDistanceMapper.displayString(fromPixels: state.dragDistance)
    }

    private var dragProgress: Double {
        DragDistanceMapper.progress(fromPixels: state.dragDistance)
    }

    /// 随拖拽距离从短到长，动态计算浅色彩虹渐变（浅紫 ➔ 浅蓝 ➔ 浅青 ➔ 浅绿 ➔ 浅金 ➔ 浅红）
    private var rainbowColors: (start: Color, end: Color) {
        let p = dragProgress
        let c1 = Self.pastelRainbowColor(at: p)
        let c2 = Self.pastelRainbowColor(at: min(1.0, p + 0.15))
        return (c1, c2)
    }

    private static func pastelRainbowColor(at progress: Double) -> Color {
        let clamped = max(0.0, min(1.0, progress))
        // 浓郁鲜活彩虹色阶（从短到长：紫色 ➔ 蓝色 ➔ 青色 ➔ 绿色 ➔ 金橙色 ➔ 红色）
        let stops: [(Double, (Double, Double, Double))] = [
            (0.00, (0.58, 0.35, 0.96)), // 鲜活紫罗兰 Iris Violet
            (0.20, (0.18, 0.55, 0.98)), // 鲜澈海蓝 Vivid Sky Blue
            (0.40, (0.08, 0.75, 0.72)), // 鲜亮翡青 Vivid Teal Cyan
            (0.60, (0.12, 0.78, 0.42)), // 鲜翠绿 Vivid Mint Emerald
            (0.80, (0.98, 0.60, 0.12)), // 暖阳金橙 Warm Amber Gold
            (1.00, (0.96, 0.24, 0.35))  // 鲜亮玫瑰红 Vivid Coral Rose
        ]

        for i in 0..<(stops.count - 1) {
            let (p0, rgb0) = stops[i]
            let (p1, rgb1) = stops[i + 1]
            if clamped >= p0 && clamped <= p1 {
                let t = (clamped - p0) / (p1 - p0)
                let r = rgb0.0 + t * (rgb1.0 - rgb0.0)
                let g = rgb0.1 + t * (rgb1.1 - rgb0.1)
                let b = rgb0.2 + t * (rgb1.2 - rgb0.2)
                return Color(red: r, green: g, blue: b)
            }
        }
        return Color(red: 0.98, green: 0.38, blue: 0.46)
    }

    private var subText: String {
        DragDistanceMapper.targetTimeString(fromPixels: state.dragDistance)
    }

    var body: some View {
        ZStack {
            if state.isVisible {
                // MARK: - 1. 动态流光光束拉线 (Streamer Beam)
                let start = state.anchorPointInView
                let end = state.mousePointInView
                let controlPoint = CGPoint(
                    x: (start.x + end.x) / 2,
                    y: (start.y + end.y) / 2
                )

                // 1.1 外层泛光微晕光束
                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: controlPoint)
                }
                .stroke(
                    LinearGradient(
                        colors: isCancelling
                            ? [Color.secondary.opacity(0.3), Color.clear]
                            : [Color.accentColor.opacity(0.5), Color.orange.opacity(0.4), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round)
                )
                .blur(radius: 4)

                // 1.2 核心流光胶囊渐变光束
                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: controlPoint)
                }
                .stroke(
                    LinearGradient(
                        colors: isCancelling
                            ? [Color.secondary.opacity(0.6), Color.secondary.opacity(0.2)]
                            : [
                                Color.accentColor,
                                Color(red: 1.0, green: 0.58, blue: 0.0),
                                Color(red: 0.98, green: 0.42, blue: 0.08)
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    style: StrokeStyle(
                        lineWidth: isCancelling ? 3.5 : 5.0,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
                .shadow(
                    color: isCancelling ? Color.clear : Color.orange.opacity(0.55),
                    radius: 8,
                    y: 3
                )

                // 1.3 内部高光内芯 (模拟液体玻璃流光核心)
                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: controlPoint)
                }
                .stroke(
                    LinearGradient(
                        colors: isCancelling
                            ? [.white.opacity(0.3), .clear]
                            : [.white.opacity(0.7), .white.opacity(0.25), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
                )

                // MARK: - 2. 状态栏顶部流光液态微珠
                ZStack {
                    Circle()
                        .fill(isCancelling ? Color.secondary.opacity(0.3) : Color.orange.opacity(0.35))
                        .frame(width: 16, height: 16)
                        .blur(radius: 2)

                    Circle()
                        .fill(isCancelling ? Color.secondary : Color.orange)
                        .frame(width: 9, height: 9)
                        .overlay {
                            Circle()
                                .strokeBorder(Color.white.opacity(0.8), lineWidth: 1)
                        }
                }
                .position(state.anchorPointInView)

                // MARK: - 3. 随鼠标移动的自适应液态毛玻璃时间卡片
                if !isCancelling {
                    VStack(spacing: 9) {

                        // 主时长显示行
                        HStack(spacing: 10) {
                            // 浅色彩虹动态渐变徽标（从浅紫 ➔ 浅蓝 ➔ 浅青 ➔ 浅绿 ➔ 浅金 ➔ 浅红）
                            let rainbow = rainbowColors
                            ZStack {
                                // 1. 随拖曳深度动态演进的彩虹漫反射光晕 (Rainbow Bloom Glow)
                                Circle()
                                    .fill(
                                        RadialGradient(
                                            colors: [
                                                rainbow.start.opacity(isDarkTheme ? 0.48 : 0.40),
                                                rainbow.end.opacity(isDarkTheme ? 0.22 : 0.16),
                                                Color.clear
                                            ],
                                            center: .center,
                                            startRadius: 0,
                                            endRadius: 22
                                        )
                                    )
                                    .frame(width: 44, height: 44)
                                    .blur(radius: 5)

                                // 2. 底衬圆盘（暗色主题下采用纯净深色高对比衬垫，浅色下 0.40）
                                Circle()
                                    .fill(isDarkTheme ? Color.white.opacity(0.12) : Color.white.opacity(0.40))
                                    .frame(width: 36, height: 36)
                                    .overlay {
                                        Circle()
                                            .strokeBorder(
                                                LinearGradient(
                                                    colors: [
                                                        rainbow.start.opacity(isDarkTheme ? 0.80 : 0.60),
                                                        rainbow.end.opacity(isDarkTheme ? 0.45 : 0.30)
                                                    ],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                ),
                                                lineWidth: 0.5
                                            )
                                    }
                                    .shadow(color: Color.black.opacity(isDarkTheme ? 0.20 : 0.04), radius: 2, y: 1)

                                // 3. 核心彩虹动态渐变图标 + 动态光谱聚光辉光
                                Image(systemName: "timer")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(
                                        LinearGradient(
                                            colors: [rainbow.start, rainbow.end],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .shadow(color: rainbow.start.opacity(isDarkTheme ? 0.95 : 0.85), radius: 4, x: 0, y: 0)
                                    .shadow(color: rainbow.end.opacity(isDarkTheme ? 0.55 : 0.45), radius: 8, x: 0, y: 0)
                                    .symbolEffect(.pulse)
                            }

                            Text(mainText)
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .animation(.spring(response: 0.22, dampingFraction: 0.8), value: mainText)
                                .foregroundStyle(isDarkTheme ? Color.white : .primary)
                        }

                        // 胶囊副标题标签 (预测提醒时刻)
                        HStack(spacing: 5) {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(rainbowColors.start)

                            Text(subText)
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(isDarkTheme ? Color.white.opacity(0.85) : .secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background {
                            Capsule()
                                .fill(isDarkTheme ? Color.white.opacity(0.12) : Color.black.opacity(0.06))
                                .overlay {
                                    Capsule()
                                        .strokeBorder(isDarkTheme ? Color.white.opacity(0.20) : Color.black.opacity(0.10), lineWidth: 0.5)
                                }
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 15)
                    .frame(minWidth: 210, maxWidth: 280) // 自适应宽度，舒适且不压抑
                    .background {
                        // 直接照搬设置窗口与完成弹窗同款原生毛玻璃架构
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(isDarkTheme ? Color(red: 0, green: 0, blue: 0, opacity: 0.20) : Color(red: 1.0, green: 1.0, blue: 1.0, opacity: 0.20))
                            .background {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(.ultraThinMaterial)
                                    .environment(\.colorScheme, isDarkTheme ? .dark : .light)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay {
                            // 0.5px 精致液态高光折射微边框（明暗自适应）
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: isDarkTheme ? [
                                            Color.white.opacity(0.26),
                                            Color.white.opacity(0.12),
                                            Color.white.opacity(0.04),
                                            Color.white.opacity(0.16)
                                        ] : [
                                            Color.white.opacity(0.80),
                                            Color.white.opacity(0.40),
                                            Color.white.opacity(0.12),
                                            Color.white.opacity(0.45)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.5
                                )
                        }
                        .shadow(color: isDarkTheme ? .black.opacity(0.40) : .black.opacity(0.20), radius: 24, x: 0, y: 10)
                        .shadow(
                            color: Color.orange.opacity(isDarkTheme ? 0.12 : 0.18),
                            radius: 16,
                            y: 5
                        )
                    }
                    // 将卡片定位于拉绳末端
                    .position(
                        x: state.mousePointInView.x,
                        y: state.mousePointInView.y + 46
                    )
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.92).combined(with: .opacity),
                        removal: .opacity
                    ))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }
}

#Preview {
    let state = DragOverlayState()
    state.isVisible = true
    state.anchorPointInView = CGPoint(x: 200, y: 20)
    state.mousePointInView = CGPoint(x: 200, y: 180)
    state.dragDistance = 160

    return DragOverlayView(state: state)
        .frame(width: 400, height: 400)
        .background(Color.gray.opacity(0.3))
}
