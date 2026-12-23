import SwiftUI
import Observation
import CoreImage
import AppKit

// MARK: - 原生 Liquid Glass (NSGlassEffectView) 桥接组件 (macOS 26+ 真实液态微晶物理折射玻璃)

@available(macOS 26.0, *)
struct GlassEffectView: NSViewRepresentable {
    var style: NSGlassEffectView.Style = .regular
    var cornerRadius: CGFloat = 98
    var tintColor: NSColor? = nil
    var isDark: Bool = false

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.style = style
        view.cornerRadius = cornerRadius
        view.tintColor = tintColor
        view.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSGlassEffectView, context: Context) {
        nsView.style = style
        nsView.cornerRadius = cornerRadius
        nsView.tintColor = tintColor
        nsView.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
    }
}

// MARK: - 全局外观模式（跟随系统 / 浅色 / 深色）
enum AppAppearanceMode: String, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    static let storageKey = "timedrop.appearanceMode"

    var id: String { rawValue }

    @MainActor
    var displayName: String {
        switch self {
        case .system: return L10n.appearanceSystem
        case .light: return L10n.appearanceLight
        case .dark: return L10n.appearanceDark
        }
    }

    var iconName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    @MainActor
    func apply() {
        switch self {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    @MainActor
    static func applyCurrent() {
        let raw = UserDefaults.standard.string(forKey: storageKey) ?? AppAppearanceMode.system.rawValue
        (AppAppearanceMode(rawValue: raw) ?? .system).apply()
    }
}

// MARK: - 表盘样式
enum DragDialStyle: String, CaseIterable, Identifiable {
    case classic = "classic"
    case soft = "soft"

    var id: String { rawValue }

    @MainActor
    var displayName: String {
        switch self {
        case .classic: return L10n.dialClassic
        case .soft: return L10n.dialSoft
        }
    }

    var iconName: String {
        switch self {
        case .classic: return "clock"
        case .soft: return "waveform"
        }
    }
}

// MARK: - 新拟态共享色板：柔光卡片表盘与完成提醒卡片共用
struct SoftPalette {
    let isDark: Bool

    var base: Color {
        isDark ? Color(red: 0.135, green: 0.145, blue: 0.175) : Color(red: 0.925, green: 0.930, blue: 0.955)
    }
    var ink: Color {
        isDark ? Color.white.opacity(0.92) : Color(red: 0.30, green: 0.31, blue: 0.40)
    }
    var subInk: Color {
        isDark ? Color.white.opacity(0.60) : Color(red: 0.50, green: 0.51, blue: 0.60)
    }
    var light: Color { isDark ? Color.white.opacity(0.12) : Color.white.opacity(0.95) }
    var dark: Color {
        isDark ? Color.black.opacity(0.68) : Color(red: 0.64, green: 0.66, blue: 0.75).opacity(0.55)
    }
    /// 主色渐变起点 / 终点
    var accentA: Color { Self.violet }
    var accentB: Color { Self.pink }

    static let violet = Color(red: 0.45, green: 0.47, blue: 0.86)
    static let pink = Color(red: 0.88, green: 0.40, blue: 0.56)

    /// 凹陷（内阴影）形状
    func inset<S: Shape>(_ shape: S) -> some View {
        shape.fill(base)
            .overlay(shape.stroke(dark, lineWidth: 3).blur(radius: 2.5).offset(x: 1.5, y: 1.5).mask(shape))
            .overlay(shape.stroke(light, lineWidth: 3).blur(radius: 2.5).offset(x: -1.5, y: -1.5).mask(shape))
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

// MARK: - 极简高精度机械表针组件 (带有腕表动平衡配重与高光微阴影)

private struct ClockHandView: View {
    let length: CGFloat
    let width: CGFloat
    let tailLength: CGFloat
    let color: Color
    let angle: Double
    let shadowColor: Color

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // 前端主针身
                Capsule()
                    .fill(color)
                    .frame(width: width, height: length)
                
                // 后端动平衡配重尾针 (Counterbalance)
                Capsule()
                    .fill(color.opacity(0.85))
                    .frame(width: width * 0.9, height: tailLength)
            }
            .offset(y: -(length - tailLength) / 2)
            .shadow(color: shadowColor, radius: 2.5, y: 1)
        }
        .rotationEffect(.degrees(angle))
    }
}

// MARK: - 现代 Liquid Glass (NSGlassEffectView) 液态微晶圆形时钟拖拽浮窗

struct DragOverlayView: View {

    var state: DragOverlayState

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var systemColorScheme
    @AppStorage("timedrop.dialStyle") private var dialStyleRaw: String = DragDialStyle.classic.rawValue

    private var dialStyle: DragDialStyle { DragDialStyle(rawValue: dialStyleRaw) ?? .classic }

    /// 直接与系统/应用当前外观模式挂钩（由 AppAppearanceMode 统一驱动 NSApp.appearance）
    private var isDarkTheme: Bool { systemColorScheme == .dark }

    private var isCancelling: Bool {
        state.dragDistance < DragDistanceMapper.cancelThreshold
    }

    /// 精炼主时长显示（自适应长文本紧凑排版，防出框）
    private var mainText: String {
        guard state.dragDistance >= DragDistanceMapper.cancelThreshold else { return "" }
        let secs = DragDistanceMapper.seconds(fromPixels: state.dragDistance)
        let totalMins = secs / 60
        let hours = totalMins / 60
        let mins = totalMins % 60
        return L10n.formatCompactDuration(hours: hours, mins: mins)
    }

    private var dragProgress: Double {
        DragDistanceMapper.progress(fromPixels: state.dragDistance)
    }

    /// 浮点分钟数（未吸附，供指针获得连续顺滑的物理跟手旋转体验）
    private var rawMinutes: Double {
        DragDistanceMapper.minutes(fromPixels: state.dragDistance)
    }

    /// 分针旋转角度：一小时（60分钟）顺时针转满 360 度
    private var minuteAngle: Double {
        (rawMinutes.truncatingRemainder(dividingBy: 60.0) / 60.0) * 360.0
    }

    /// 时针旋转角度：十二小时（720分钟）顺时针转满 360 度（每小时 30 度，每分钟 0.5 度）
    private var hourAngle: Double {
        min(360.0, (rawMinutes / 720.0) * 360.0)
    }

    /// 外圈流光弧度扫过角度：60分钟内紧随分针展开，超过60分钟保持全满
    private var progressArcAngle: Double {
        if rawMinutes <= 60.0 {
            return min(360.0, max(0.0, (rawMinutes / 60.0) * 360.0))
        } else {
            return 360.0
        }
    }

    /// 随拖拽距离从短到长，动态计算鲜活彩虹渐变色系
    private var rainbowColors: (start: Color, end: Color) {
        let p = dragProgress
        let c1 = Self.pastelRainbowColor(at: p)
        let c2 = Self.pastelRainbowColor(at: min(1.0, p + 0.15))
        return (c1, c2)
    }

    private static func pastelRainbowColor(at progress: Double) -> Color {
        let clamped = max(0.0, min(1.0, progress))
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

    // 表盘物理尺寸基线 (196pt，开阔透亮且绝不出框)
    private let clockDiameter: CGFloat = 196

    var body: some View {
        ZStack {
            if state.isVisible {
                let start = state.anchorPointInView
                let end = state.mousePointInView

                // 怀表中心坐标计算（表盘顶部挂环精确扣入鼠标拖拽点）
                let clockCenter = CGPoint(
                    x: end.x,
                    y: end.y + (clockDiameter / 2) + 12
                )

                let controlPoint = CGPoint(
                    x: (start.x + end.x) / 2,
                    y: (start.y + end.y) / 2
                )

                // MARK: - 1. 动态流光拉线 (Streamer Beam，深浅色自适应)
                // 1.1 外层泛光微晕光束
                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: controlPoint)
                }
                .stroke(
                    LinearGradient(
                        colors: isCancelling
                            ? [isDarkTheme ? Color.white.opacity(0.12) : Color.secondary.opacity(0.25), Color.clear]
                            : [Color.accentColor.opacity(0.45), rainbowColors.start.opacity(isDarkTheme ? 0.45 : 0.35), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round)
                )
                .blur(radius: 4)

                // 1.2 核心流光渐变光束
                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: controlPoint)
                }
                .stroke(
                    LinearGradient(
                        colors: isCancelling
                            ? [isDarkTheme ? Color.white.opacity(0.25) : Color.secondary.opacity(0.55), Color.clear]
                            : [
                                Color.accentColor,
                                rainbowColors.start,
                                rainbowColors.end
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    style: StrokeStyle(
                        lineWidth: isCancelling ? 3.0 : 4.5,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
                .shadow(
                    color: isCancelling ? Color.clear : rainbowColors.start.opacity(isDarkTheme ? 0.65 : 0.5),
                    radius: 7,
                    y: 2
                )

                // 1.3 内部微晶高光内芯
                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: controlPoint)
                }
                .stroke(
                    LinearGradient(
                        colors: isCancelling
                            ? [Color.white.opacity(isDarkTheme ? 0.35 : 0.25), Color.clear]
                            : [Color.white.opacity(isDarkTheme ? 0.85 : 0.75), Color.white.opacity(0.25), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
                )

                // MARK: - 2. 状态栏顶部流光微珠
                ZStack {
                    Circle()
                        .fill(isCancelling ? Color.secondary.opacity(0.3) : rainbowColors.start.opacity(0.40))
                        .frame(width: 15, height: 15)
                        .blur(radius: 2)

                    Circle()
                        .fill(isCancelling ? Color.secondary : rainbowColors.start)
                        .frame(width: 8.5, height: 8.5)
                        .overlay {
                            Circle()
                                .strokeBorder(Color.white.opacity(0.90), lineWidth: 1)
                        }
                }
                .position(state.anchorPointInView)

                // MARK: - 3. 圆形仿时钟 Liquid Glass 悬浮浮窗
                if !isCancelling {
                    Group {
                        switch dialStyle {
                        case .classic: clockDialView
                        case .soft: softCardDialView
                        }
                    }
                        .position(clockCenter)
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.88).combined(with: .opacity),
                            removal: .opacity
                        ))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }


    // MARK: - 柔光卡片（新拟态 Neumorphism：同色凸起卡片 / 双向柔影 / 声波条读数）

    private var soft: SoftPalette { SoftPalette(isDark: isDarkTheme) }
    private var softBase: Color { soft.base }
    private var softInk: Color { soft.ink }
    private var softSubInk: Color { soft.subInk }
    private var softLight: Color { soft.light }
    private var softDark: Color { soft.dark }
    private var softViolet: Color { SoftPalette.violet }
    private var softPink: Color { SoftPalette.pink }

    /// 大号数字 + 单位
    private var softReading: (value: String, unit: String) {
        let totalMins = DragDistanceMapper.seconds(fromPixels: state.dragDistance) / 60
        let h = totalMins / 60, m = totalMins % 60
        if h == 0 { return ("\(m)", L10n.unitMinute) }
        if m == 0 { return ("\(h)", L10n.unitHour) }
        return ("\(h):" + String(format: "%02d", m), L10n.unitHour)
    }

    private func softInset<S: Shape>(_ shape: S) -> some View { soft.inset(shape) }

    /// 15 根声波条：一小时内按分钟逐根点亮，长度随拖拽轻微律动
    private var softWaveform: some View {
        let pattern: [CGFloat] = [0.38, 0.62, 0.30, 0.78, 0.46, 1.0, 0.55, 0.34, 0.70, 0.42, 0.88, 0.36, 0.60, 0.28, 0.50]
        let fraction = rawMinutes >= 60 && minuteAngle < 1 ? 1.0 : minuteAngle / 360.0
        let lit = fraction * Double(pattern.count)
        let phase = Double(state.dragDistance) / 16.0
        return HStack(alignment: .center, spacing: 5) {
            ForEach(pattern.indices, id: \.self) { i in
                let t = Double(i) / Double(pattern.count - 1)
                let on = Double(i) < lit
                let pulse = on ? 0.82 + 0.18 * sin(phase + Double(i) * 0.9) : 1.0
                Capsule()
                    .fill(on ? AnyShapeStyle(LinearGradient(colors: [softViolet.mix(with: softPink, by: t * 0.7),
                                                                     softViolet.mix(with: softPink, by: min(1, t * 0.7 + 0.25))],
                                                            startPoint: .top, endPoint: .bottom))
                             : AnyShapeStyle(softSubInk.opacity(isDarkTheme ? 0.38 : 0.28)))
                    .frame(width: 4, height: max(6, 40 * pattern[i] * pulse))
                    .shadow(color: on ? softViolet.mix(with: softPink, by: t).opacity(isDarkTheme ? 0.38 : 0.175) : .clear,
                            radius: isDarkTheme ? 4 : 3, y: 1.5)
            }
        }
        .frame(height: 42)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: lit)
    }

    private var softCardDialView: some View {
        let side = clockDiameter
        let card = RoundedRectangle(cornerRadius: 44, style: .continuous)
        let reading = softReading
        let hours = min(12, Int(rawMinutes / 60))

        return ZStack {
            // 凸起卡片本体（同色底 + 左上高光 / 右下暗影）
            card.fill(softBase)
                .overlay(card.strokeBorder(LinearGradient(colors: [softLight.opacity(isDarkTheme ? 1.0 : 1.0),
                                                                   isDarkTheme ? Color.white.opacity(0.04) : .clear,
                                                                   softDark.opacity(isDarkTheme ? 0.55 : 0.35)],
                                                          startPoint: .topLeading, endPoint: .bottomTrailing),
                                           lineWidth: isDarkTheme ? 0.9 : 0.8))
                .frame(width: side, height: side)
                .shadow(color: softLight.opacity(isDarkTheme ? 0.65 : 0.175), radius: isDarkTheme ? 8 : 6, x: -3, y: -3)
                .shadow(color: softDark, radius: isDarkTheme ? 18 : 16, x: 9, y: 11)

            VStack(alignment: .center, spacing: 0) {
                // 读数：大号数字 + 单位（居中）
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(reading.value)
                        .font(.system(size: 34, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(reading.unit)
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(softInk)
                .lineLimit(1).minimumScaleFactor(0.7)
                .animation(.spring(response: 0.22, dampingFraction: 0.85), value: reading.value)

                Text(L10n.timerLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(softSubInk)
                    .padding(.top, -1)
                    .frame(maxWidth: .infinity)

                Spacer(minLength: 0)
                softWaveform.frame(maxWidth: .infinity)
                Spacer(minLength: 0)

                // 小时凹点（0–12，单行居中）
                HStack(spacing: 4) {
                    ForEach(0..<12, id: \.self) { idx in
                        Circle()
                            .fill(idx < hours ? AnyShapeStyle(softPink) : AnyShapeStyle(softSubInk.opacity(isDarkTheme ? 0.36 : 0.25)))
                            .frame(width: 4, height: 4)
                    }
                }
                .animation(.spring(response: 0.24, dampingFraction: 0.8), value: hours)
                .padding(.bottom, 8)

                // 目标时刻凹槽胶囊（独占一行，按文字实际宽度展开，不截断）
                HStack(spacing: 3) {
                    Image(systemName: "bell.fill").font(.system(size: 8, weight: .bold)).foregroundStyle(softPink)
                    Text(subText).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(softSubInk)
                        .lineLimit(1)
                }
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background(softInset(Capsule()))
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 18)
            .frame(width: side, height: side)

            // 顶部挂扣：凸起小胶囊，拉线末端恰好扣在其顶沿
            Capsule().fill(softBase)
                .frame(width: 20, height: 11)
                .overlay(Capsule().fill(softViolet).frame(width: 8, height: 3))
                .shadow(color: softLight, radius: 2, x: -1, y: -1)
                .shadow(color: softDark, radius: 2.5, x: 1.5, y: 1.5)
                .offset(y: -side / 2 - 6.5)
        }
        .frame(width: clockDiameter + 30, height: clockDiameter + 40)
    }

    // MARK: - 圆形 Liquid Glass 表盘主体构建

    private var clockDialView: some View {
        let rainbow = rainbowColors
        let arcRadius = (clockDiameter - 18) / 2

        return ZStack {
            // MARK: 3.1 顶部怀表挂环（Pocket Watch Crown Loop）与拉线自然穿连
            ZStack {
                // 挂环外圈金属微晶高光
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDarkTheme ? 0.75 : 0.95),
                                rainbow.start.opacity(0.85),
                                Color.white.opacity(0.35)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.0
                    )
                    .frame(width: 22, height: 16)
                    .background(
                        Group {
                            if #available(macOS 26.0, *) {
                                GlassEffectView(style: .regular, cornerRadius: 8, isDark: isDarkTheme)
                            } else {
                                Capsule().fill(.ultraThinMaterial)
                            }
                        }
                    )
                
                // 表顶连接卡扣
                RoundedRectangle(cornerRadius: 2)
                    .fill(isDarkTheme ? Color.white.opacity(0.45) : Color.black.opacity(0.20))
                    .frame(width: 8, height: 4)
                    .offset(y: 8)
            }
            .offset(y: -(clockDiameter / 2) - 8)

            // MARK: 3.2 表盘底层：正宗 macOS 原生 Liquid Glass (NSGlassEffectView) 物理透镜 (深浅双模最透明档位)
            ZStack {
                // 1. 系统底层真实 Liquid Glass 渲染核心（浅色保持极透；深色叠加轻烟熏玻璃染色，确保任意壁纸下对比度清晰）
                if reduceTransparency {
                    Circle()
                        .fill(Color(nsColor: .windowBackgroundColor))
                } else if #available(macOS 26.0, *) {
                    GlassEffectView(
                        style: .regular,
                        cornerRadius: clockDiameter / 2,
                        tintColor: isDarkTheme ? NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.11, alpha: 0.38) : nil,
                        isDark: isDarkTheme
                    )
                    .clipShape(Circle())
                } else {
                    Circle()
                        .fill(.ultraThinMaterial)
                }

                // 2. 深浅模式环境微折射层（浅色保持极轻量冷光；深色轻压暗色衬底避免白字发灰）
                Circle()
                    .fill(
                        LinearGradient(
                            colors: isDarkTheme ? [
                                Color(red: 0.10, green: 0.11, blue: 0.14).opacity(0.28),
                                Color(red: 0.05, green: 0.06, blue: 0.08).opacity(0.42)
                            ] : [
                                Color.white.opacity(0.03),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .allowsHitTesting(false)

                // 3. 1px 精致液态微晶折射高光切边（锐利立体，强化外轮廓晶体质感）
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: isDarkTheme ? [
                                Color.white.opacity(0.60),
                                Color.white.opacity(0.26),
                                Color.white.opacity(0.08),
                                Color.white.opacity(0.38)
                            ] : [
                                Color.white.opacity(0.92),
                                Color.white.opacity(0.50),
                                Color.white.opacity(0.15),
                                Color.white.opacity(0.60)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )

                // 4. 内层 0.5px 液态晶体微折射环 (内缩 2.0pt，呈现双层水滴透镜立体光学折射)
                Circle()
                    .inset(by: 2.0)
                    .strokeBorder(
                        LinearGradient(
                            colors: isDarkTheme ? [
                                Color.white.opacity(0.18),
                                Color.clear,
                                Color.white.opacity(0.08)
                            ] : [
                                Color.white.opacity(0.24),
                                Color.clear,
                                Color.white.opacity(0.14)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.5
                    )

                // 5. 穹顶蓝宝石镜面月牙反射（Sapphire Crystal Dome Specular Highlight，轻柔水光）
                Ellipse()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDarkTheme ? 0.20 : 0.22),
                                Color.white.opacity(isDarkTheme ? 0.04 : 0.05),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: clockDiameter * 0.74, height: clockDiameter * 0.34)
                    .offset(y: -(clockDiameter * 0.28))
                    .blur(radius: 5)
                    .allowsHitTesting(false)
            }
            .frame(width: clockDiameter, height: clockDiameter)

            // MARK: 3.3 极简微晶刻度盘 (12个刻度点与4个主要方位长条标)
            ForEach(0..<12) { i in
                let isMain = (i % 3 == 0)
                let tickAngle = Double(i) * 30.0

                VStack {
                    if isMain {
                        // 12、3、6、9 点高光微晶长条刻度
                        Capsule()
                            .fill(
                                isDarkTheme
                                    ? Color.white.opacity(0.88)
                                    : Color.primary.opacity(0.65)
                            )
                            .frame(width: 1.8, height: 7.0)
                    } else {
                        // 次级整点微晶圆点刻度
                        Circle()
                            .fill(
                                isDarkTheme
                                    ? Color.white.opacity(0.48)
                                    : Color.primary.opacity(0.30)
                            )
                            .frame(width: 2.5, height: 2.5)
                    }
                    Spacer()
                }
                .frame(width: clockDiameter - 30, height: clockDiameter - 30)
                .rotationEffect(.degrees(tickAngle))
            }

            // MARK: 3.4 表盘中央极简信息层 (自适应防出框约束，文字在指针底层)
            // 上半部：主时长显示（纯白高对比 + 悬浮阴影）
            Text(mainText)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: 136)
                .contentTransition(.numericText())
                .animation(.spring(response: 0.22, dampingFraction: 0.8), value: mainText)
                .foregroundStyle(isDarkTheme ? Color.white : .primary)
                .shadow(color: isDarkTheme ? Color.black.opacity(0.65) : Color.black.opacity(0.08), radius: 3.5, y: 1.5)
                .offset(y: -36)

            // 下半部：目标时刻微晶胶囊（带小铃铛，黑曜石微晶底衬）
            HStack(spacing: 3.5) {
                Image(systemName: "bell.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(rainbow.start)
                    .shadow(color: rainbow.start.opacity(isDarkTheme ? 0.8 : 0), radius: 3)

                Text(subText)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(isDarkTheme ? Color.white.opacity(0.95) : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .frame(maxWidth: 126)
            .background {
                Capsule()
                    .fill(isDarkTheme ? Color.white.opacity(0.12) : Color.black.opacity(0.06))
                    .overlay {
                        Capsule()
                            .strokeBorder(isDarkTheme ? Color.white.opacity(0.24) : Color.black.opacity(0.10), lineWidth: 0.5)
                    }
            }
            .offset(y: 38)

            // MARK: 3.5 外圈动态流光刻度光弧（Liquid Arc Ring）与滑行微水珠
            // 背景暗轨
            Circle()
                .strokeBorder(
                    isDarkTheme ? Color.white.opacity(0.12) : Color.black.opacity(0.05),
                    lineWidth: 2.5
                )
                .frame(width: arcRadius * 2, height: arcRadius * 2)

            // 动态彩虹流光进度弧（暗色下带有更鲜活的霓虹外发光）
            Circle()
                .trim(from: 0, to: CGFloat(progressArcAngle / 360.0))
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            rainbow.start,
                            rainbow.end,
                            rainbow.start
                        ]),
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: arcRadius * 2, height: arcRadius * 2)
                .shadow(color: rainbow.start.opacity(isDarkTheme ? 0.75 : 0.45), radius: isDarkTheme ? 7 : 5, x: 0, y: 0)

            // 光弧末端伴随滑行的微晶水珠 (TimeDrop Pip)
            if progressArcAngle > 2.0 {
                let angleRad = (progressArcAngle - 90.0) * .pi / 180.0
                let tipX = arcRadius * cos(angleRad)
                let tipY = arcRadius * sin(angleRad)

                ZStack {
                    Circle()
                        .fill(rainbow.start)
                        .frame(width: 7, height: 7)
                        .shadow(color: rainbow.start.opacity(isDarkTheme ? 0.95 : 0.8), radius: isDarkTheme ? 5 : 4)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 3.5, height: 3.5)
                }
                .offset(x: tipX, y: tipY)
            }

            // MARK: 3.6 双针联动机械钟表系统（时针 + 分针）
            // 时针（短而稳健，纯净冷白高合金质感，带立体微阴影）
            ClockHandView(
                length: 34,
                width: 3.4,
                tailLength: 8,
                color: isDarkTheme ? Color.white : Color.primary.opacity(0.85),
                angle: hourAngle,
                shadowColor: Color.black.opacity(isDarkTheme ? 0.55 : 0.15)
            )

            // 分针（纤细流线，随分钟飞速旋转，霓虹流光光彩）
            ClockHandView(
                length: 56,
                width: 2.2,
                tailLength: 13,
                color: rainbow.start,
                angle: minuteAngle,
                shadowColor: rainbow.start.opacity(isDarkTheme ? 0.75 : 0.55)
            )

            // MARK: 3.7 中心双层微晶宝石轴心 (压在指针最顶层)
            ZStack {
                Circle()
                    .fill(isDarkTheme ? Color.white.opacity(0.35) : Color.white.opacity(0.85))
                    .frame(width: 10, height: 10)
                    .overlay {
                        Circle()
                            .strokeBorder(isDarkTheme ? Color.white.opacity(0.7) : Color.black.opacity(0.15), lineWidth: 0.5)
                    }
                Circle()
                    .fill(rainbow.start)
                    .frame(width: 4.5, height: 4.5)
                    .shadow(color: rainbow.start.opacity(isDarkTheme ? 0.8 : 0), radius: 3)
            }
            .shadow(color: Color.black.opacity(isDarkTheme ? 0.45 : 0.25), radius: 2, y: 1)
        }
        .frame(width: clockDiameter + 30, height: clockDiameter + 40)
        // MARK: 3.8 真实物理高斯漫反射环境柔和阴影（轻柔通透，绝不向超透玻璃后方反渗深黑）
        .shadow(color: isDarkTheme ? Color.black.opacity(0.18) : Color.black.opacity(0.10), radius: 22, x: 0, y: 9)
        .shadow(color: isDarkTheme ? Color.black.opacity(0.06) : Color.black.opacity(0.03), radius: 6, x: 0, y: 2)
        .shadow(color: rainbow.start.opacity(isDarkTheme ? 0.32 : 0.20), radius: 20, y: 5)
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
        .background(Color.black.opacity(0.8))
}
