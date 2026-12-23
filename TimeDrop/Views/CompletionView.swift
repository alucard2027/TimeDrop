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
    @State private var confettiTrigger = 0

    @Environment(\.colorScheme) private var systemColorScheme
    @AppStorage("timedrop.dialStyle") private var dialStyleRaw: String = DragDialStyle.soft.rawValue

    /// 表盘选了「柔光卡片」时，完成提醒同步切换为新拟态风格（默认柔光卡片）
    private var isSoftStyle: Bool { (DragDialStyle(rawValue: dialStyleRaw) ?? .soft) == .soft }
    private var softPalette: SoftPalette { SoftPalette(isDark: isDarkTheme) }

    /// 直接与系统/应用当前外观模式挂钩（由 AppAppearanceMode 统一驱动 NSApp.appearance）
    private var isDarkTheme: Bool { systemColorScheme == .dark }

    private var cardRadius: CGFloat { isSoftStyle ? 36 : 16 }

    // MARK: - 布局尺寸 (卡片主体与外围全域透明画布)
    static let cardWidth: CGFloat = 310
    static let cardHeight: CGFloat = 260
    static let horizontalPadding: CGFloat = 140
    static let topPadding: CGFloat = 40
    static let bottomPadding: CGFloat = 120
    static var windowWidth: CGFloat { cardWidth + horizontalPadding * 2 } // 590
    static var windowHeight: CGFloat { cardHeight + topPadding + bottomPadding } // 420

    var body: some View {
        ZStack {
            // MARK: - 1. 核心卡片 (液态毛玻璃卡片 + 真实高斯漫反射阴影)
            Group {
                if isSoftStyle {
                    softCardBody
                        .frame(width: Self.cardWidth, height: Self.cardHeight)
                        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
                        // 新拟态双向柔影：左上轻高光 + 右下暗影
                        .shadow(color: softPalette.light.opacity(isDarkTheme ? 0.6 : 0.35), radius: 6, x: -3, y: -3)
                        .shadow(color: softPalette.dark, radius: 18, x: 9, y: 12)
                } else {
                    cardBody
                        .frame(width: Self.cardWidth, height: Self.cardHeight)
                        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
                        // 真实物理高斯漫反射轻柔阴影（衰减平滑自然）
                        .shadow(color: Color.black.opacity(0.18), radius: 24, x: 0, y: 10)
                        .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 2)
                }
            }
                .padding(.top, Self.topPadding)
                .padding(.bottom, Self.bottomPadding)
                .padding(.horizontal, Self.horizontalPadding)

            // MARK: - 2. 全域彩色纸屑礼花动画层 (突破卡片边界扩散至全域画布，不拦截鼠标)
            ConfettiBurstView(
                trigger: confettiTrigger,
                origin: CGPoint(
                    x: Self.windowWidth / 2,
                    y: Self.topPadding + 62
                )
            )
            .allowsHitTesting(false)
        }
        .frame(width: Self.windowWidth, height: Self.windowHeight)
        .onAppear {
            isAppeared = true
            confettiTrigger += 1
        }
    }

    // MARK: - 柔光卡片（新拟态）风格完成卡片

    private var softCardBody: some View {
        let soft = softPalette
        let card = RoundedRectangle(cornerRadius: cardRadius, style: .continuous)

        return ZStack {
            WindowDragBackgroundView()
                .background {
                    card.fill(soft.base)
                        .overlay(card.strokeBorder(LinearGradient(colors: [soft.light, .clear, soft.dark.opacity(0.35)],
                                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8))
                }

            VStack(alignment: .center, spacing: 0) {
                // 凸起圆形徽标 + 渐变对勾
                ZStack {
                    Circle().fill(soft.base)
                        .frame(width: 64, height: 64)
                        .shadow(color: soft.light.opacity(isDarkTheme ? 0.8 : 0.9), radius: 4, x: -3, y: -3)
                        .shadow(color: soft.dark, radius: 6, x: 4, y: 5)
                    Image(systemName: "checkmark")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(LinearGradient(colors: [soft.accentA, soft.accentB],
                                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                        .symbolEffect(.bounce, value: isAppeared)
                }
                .contentShape(Circle())
                .onTapGesture { confettiTrigger += 1 }
                .padding(.top, 4)

                Text(L10n.timesUp)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(soft.ink)
                    .padding(.top, 16)

                // 凹槽胶囊：声波小图标 + 已计时
                HStack(spacing: 6) {
                    HStack(alignment: .center, spacing: 2) {
                        ForEach([0.45, 0.8, 1.0, 0.6, 0.35], id: \.self) { h in
                            Capsule()
                                .fill(LinearGradient(colors: [soft.accentA, soft.accentB], startPoint: .top, endPoint: .bottom))
                                .frame(width: 2.2, height: 11 * h)
                        }
                    }
                    Text(L10n.completedDuration(durationText))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(soft.subInk)
                        .fixedSize()
                }
                .padding(.horizontal, 14)
                .frame(height: 26)
                .background(soft.inset(Capsule()))
                .padding(.top, 8)

                Spacer(minLength: 0)

                // 渐变实心按钮 + 底色文字（按钮与文字配色互换）
                Button(action: onDismiss) {
                    Text(L10n.gotIt)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(isDarkTheme ? Color.white : soft.base)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                }
                .buttonStyle(SoftRaisedButtonStyle(palette: soft, isHovered: isButtonHovered))
                .keyboardShortcut(.defaultAction)
                .keyboardShortcut(.escape, modifiers: [])
                .onHover { isButtonHovered = $0 }
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)
            .padding(.bottom, 24)
        }
    }

    private var cardBody: some View {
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
                        .contentShape(Circle())
                        .onTapGesture {
                            confettiTrigger += 1
                        }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 2)

                // 标题与时长胶囊 (去除全角标点右空隙，实现与上方图标绝对水平对齐)
                VStack(alignment: .center, spacing: 8) {
                    Text(L10n.timesUp)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)

                    // 胶囊时长标签（使用语义化 secondary 颜色，适配深浅色模式）
                    HStack(spacing: 6) {
                        Image(systemName: "clock.badge.checkmark.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)

                        Text(L10n.completedDuration(durationText))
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

                // 大而醒目的操作按钮
                Button(action: onDismiss) {
                    Text(L10n.gotIt)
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
    }
}

// MARK: - 新拟态渐变按钮（靛紫→玫粉实心填充，按下轻微下沉）

private struct SoftRaisedButtonStyle: ButtonStyle {
    let palette: SoftPalette
    let isHovered: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let pressed = configuration.isPressed
        return configuration.label
            .background {
                shape.fill(LinearGradient(colors: [palette.accentA, palette.accentB],
                                          startPoint: .leading, endPoint: .trailing))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.35), .clear],
                                                               startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                    .brightness(pressed ? -0.06 : 0)
                    .shadow(color: palette.light.opacity(pressed ? 0 : (palette.isDark ? 0.6 : 0.8)), radius: 4, x: -3, y: -3)
                    .shadow(color: palette.accentA.mix(with: palette.accentB, by: 0.5).opacity(pressed ? 0.2 : (isHovered ? 0.45 : 0.32)),
                            radius: pressed ? 3 : (isHovered ? 10 : 7), x: 3, y: pressed ? 2 : (isHovered ? 6 : 5))
            }
            .scaleEffect(pressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.15), value: pressed)
            .animation(.easeOut(duration: 0.15), value: isHovered)
    }
}

// MARK: - 彩色纸屑礼花动画实现 (Confetti Burst)

private enum ConfettiShape: CaseIterable {
    case ribbon
    case rectangle
    case circle
    case star
}

private struct ConfettiParticle: Identifiable {
    let id = UUID()
    let shape: ConfettiShape
    let color: Color
    let size: CGSize
    let origin: CGPoint
    let velocity: CGPoint
    let gravity: CGFloat
    let drag: CGFloat
    let initialRotation: Double
    let angularVelocity: Double
    let flutterSpeed: Double
    let flutterPhase: Double
    let wobbleSpeed: Double
    let wobbleAmplitude: CGFloat
}

private struct ConfettiBurstView: View {
    let trigger: Int
    let origin: CGPoint

    @State private var startTime: Date? = nil
    @State private var isAnimating: Bool = false
    @State private var particles: [ConfettiParticle] = []

    private let totalDuration: Double = 3.5

    var body: some View {
        TimelineView(.animation(paused: !isAnimating)) { timeline in
            Canvas { context, _ in
                guard isAnimating, let startTime, !particles.isEmpty else { return }
                let elapsed = timeline.date.timeIntervalSince(startTime)
                guard elapsed >= 0, elapsed <= totalDuration else { return }

                // 2.2s 之前完全不透明，2.2s 到 3.5s 柔和淡出
                let opacity: Double = if elapsed < 2.2 {
                    1.0
                } else {
                    max(0, (totalDuration - elapsed) / 1.3)
                }

                for particle in particles {
                    let t = CGFloat(elapsed)

                    // 水平带空气阻力衰减 + 柔和风力摆动 (允许横向大幅扩散到卡片外侧)
                    let k = particle.drag
                    let xOffset = particle.velocity.x * (1 - exp(-k * t)) / k
                    let sway = sin(CGFloat(elapsed * particle.wobbleSpeed) + CGFloat(particle.flutterPhase)) * particle.wobbleAmplitude
                    let currentX = particle.origin.x + xOffset + sway

                    // 垂直重力加速度落体 (支持高冲出卡片上空后向两侧飘落)
                    let currentY = particle.origin.y + particle.velocity.y * t + 0.5 * particle.gravity * t * t

                    // 3D 纸片翻滚与平面旋转
                    let currentRotation = particle.initialRotation + particle.angularVelocity * elapsed
                    let flipScaleY = cos(elapsed * particle.flutterSpeed + particle.flutterPhase)

                    var pContext = context
                    pContext.opacity = opacity
                    pContext.translateBy(x: currentX, y: currentY)
                    pContext.rotate(by: Angle(radians: currentRotation))
                    pContext.scaleBy(x: 1.0, y: flipScaleY)

                    let w = particle.size.width
                    let h = particle.size.height

                    switch particle.shape {
                    case .ribbon:
                        let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
                        pContext.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(particle.color))
                    case .rectangle:
                        let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
                        pContext.fill(Path(rect), with: .color(particle.color))
                    case .circle:
                        let rect = CGRect(x: -w / 2, y: -w / 2, width: w, height: w)
                        pContext.fill(Path(ellipseIn: rect), with: .color(particle.color))
                    case .star:
                        pContext.fill(starPath(size: w), with: .color(particle.color))
                    }
                }
            }
        }
        .onAppear {
            if trigger > 0 && !isAnimating {
                spawnParticles()
            }
        }
        .onChange(of: trigger) { _, newTrigger in
            if newTrigger > 0 {
                spawnParticles()
            }
        }
        .task(id: trigger) {
            guard trigger > 0 else { return }
            try? await Task.sleep(nanoseconds: UInt64((totalDuration + 0.1) * 1_000_000_000))
            isAnimating = false
        }
    }

    private func spawnParticles() {
        startTime = Date()
        isAnimating = true

        let colors: [Color] = [
            Color(red: 1.00, green: 0.75, blue: 0.12), // 明亮暖金
            Color(red: 1.00, green: 0.40, blue: 0.20), // 活力珊瑚橙
            Color(red: 0.20, green: 0.65, blue: 1.00), // 纯净天蓝
            Color(red: 0.18, green: 0.82, blue: 0.50), // 薄荷嫩绿
            Color(red: 0.68, green: 0.36, blue: 0.98), // 梦幻雅紫
            Color(red: 1.00, green: 0.32, blue: 0.62)  // 欢庆粉红
        ]

        var newParticles: [ConfettiParticle] = []
        let count = 85

        for _ in 0..<count {
            let shape = ConfettiShape.allCases.randomElement() ?? .rectangle
            let color = colors.randomElement() ?? .orange

            let size: CGSize
            switch shape {
            case .ribbon:
                size = CGSize(width: CGFloat.random(in: 3.5...5.5), height: CGFloat.random(in: 10...16))
            case .rectangle:
                size = CGSize(width: CGFloat.random(in: 5.0...7.5), height: CGFloat.random(in: 6.5...10.0))
            case .circle:
                let d = CGFloat.random(in: 4.5...7.5)
                size = CGSize(width: d, height: d)
            case .star:
                let s = CGFloat.random(in: 8...13)
                size = CGSize(width: s, height: s)
            }

            // 发射源：徽标中心附近
            let pOrigin = CGPoint(
                x: origin.x + CGFloat.random(in: -18...18),
                y: origin.y + CGFloat.random(in: -10...10)
            )

            // 弧形全向喷发：斜上方为主，并伴随左右两侧横向强劲喷发，使纸屑大范围扩散至卡片外
            let angle = Double.random(in: -3.05 ... -0.08)
            let speed = CGFloat.random(in: 160...460)
            let vx = cos(angle) * speed
            let vy = sin(angle) * speed

            let particle = ConfettiParticle(
                shape: shape,
                color: color,
                size: size,
                origin: pOrigin,
                velocity: CGPoint(x: vx, y: vy),
                gravity: CGFloat.random(in: 320...430),
                drag: CGFloat.random(in: 0.5...0.95),
                initialRotation: Double.random(in: 0 ... (.pi * 2)),
                angularVelocity: Double.random(in: -5.5 ... 5.5),
                flutterSpeed: Double.random(in: 6.0 ... 14.0),
                flutterPhase: Double.random(in: 0 ... (.pi * 2)),
                wobbleSpeed: Double.random(in: 3.5 ... 8.5),
                wobbleAmplitude: CGFloat.random(in: 8.0 ... 22.0)
            )

            newParticles.append(particle)
        }

        particles = newParticles
    }

    private func starPath(size: CGFloat) -> Path {
        var path = Path()
        let r = size / 2
        let inner = r * 0.32
        path.move(to: CGPoint(x: 0, y: -r))
        path.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: inner, y: -inner))
        path.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: inner, y: inner))
        path.addQuadCurve(to: CGPoint(x: -r, y: 0), control: CGPoint(x: -inner, y: inner))
        path.addQuadCurve(to: CGPoint(x: 0, y: -r), control: CGPoint(x: -inner, y: -inner))
        return path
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
