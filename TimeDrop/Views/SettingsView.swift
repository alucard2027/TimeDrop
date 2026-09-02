import SwiftUI
import ServiceManagement

// MARK: - 开机启动管理器

enum LaunchAtLoginManager {
    static var isEnabled: Bool {
        get {
            if #available(macOS 13.0, *) {
                return SMAppService.mainApp.status == .enabled
            }
            return false
        }
        set {
            if #available(macOS 13.0, *) {
                do {
                    if newValue {
                        if SMAppService.mainApp.status != .enabled {
                            try SMAppService.mainApp.register()
                        }
                    } else {
                        if SMAppService.mainApp.status == .enabled {
                            try SMAppService.mainApp.unregister()
                        }
                    }
                } catch {
                    print("开机自启切换失败: \(error.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - 丝滑液态分段胶囊选择器 (完整显示无截断、ProMotion 120Hz 弹簧动效、点击即播放)

private struct FluidSegmentedPicker<T: Identifiable & Equatable>: View {
    let items: [T]
    @Binding var selection: T
    let titleFor: (T) -> String
    let iconFor: (T) -> String
    let namespace: Namespace.ID
    var onSelect: ((T) -> Void)? = nil

    @State private var hoveredItem: T.ID? = nil

    var body: some View {
        HStack(spacing: 3) {
            ForEach(items) { item in
                let isSelected = item == selection
                let isHovered = hoveredItem == item.id && !isSelected

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        selection = item
                    }
                    onSelect?(item)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: iconFor(item))
                            .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                        Text(titleFor(item))
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6.5)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.44, green: 0.28, blue: 0.96),
                                            Color(red: 0.58, green: 0.32, blue: 0.98)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .matchedGeometryEffect(id: "activeSegment", in: namespace)
                                .shadow(
                                    color: Color(red: 0.44, green: 0.28, blue: 0.96).opacity(0.35),
                                    radius: 5,
                                    y: 2
                                )
                        } else if isHovered {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(0.7))
                        }
                    }
                    .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.80))
                }
                .buttonStyle(.plain)
                .onHover { isHovered in
                    hoveredItem = isHovered ? item.id : nil
                }
            }
        }
        .padding(3.5)
        .background {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.black.opacity(0.04))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.60), lineWidth: 0.5)
                }
        }
    }
}

// MARK: - 现代 #fff 纯白基调（0.7 透明度）毛玻璃偏好设置面板

struct SettingsView: View {

    var onClose: (() -> Void)? = nil

    @State private var launchAtLogin: Bool = LaunchAtLoginManager.isEnabled
    @State private var isCloseHovered: Bool = false
    @State private var isPullPlayHovered: Bool = false
    @State private var isCompletionPlayHovered: Bool = false

    @AppStorage("timedrop.dragTheme") private var dragThemeRaw: String = DragOverlayTheme.light.rawValue
    @AppStorage("timedrop.pullSound") private var pullSoundRaw: String = PullSoundEffect.clockwork.rawValue
    @AppStorage("timedrop.completionSound") private var completionSoundRaw: String = CompletionSoundEffect.glass.rawValue

    @Namespace private var themeNamespace
    @Namespace private var pullNamespace
    @Namespace private var completionNamespace

    private var currentDragTheme: Binding<DragOverlayTheme> {
        Binding(
            get: { DragOverlayTheme(rawValue: dragThemeRaw) ?? .light },
            set: { dragThemeRaw = $0.rawValue }
        )
    }

    private var currentPullSound: Binding<PullSoundEffect> {
        Binding(
            get: { PullSoundEffect(rawValue: pullSoundRaw) ?? .clockwork },
            set: { pullSoundRaw = $0.rawValue }
        )
    }

    private var currentCompletionSound: Binding<CompletionSoundEffect> {
        Binding(
            get: { CompletionSoundEffect(rawValue: completionSoundRaw) ?? .glass },
            set: { completionSoundRaw = $0.rawValue }
        )
    }

    var body: some View {
        ZStack {
            // MARK: - 1. #fff 纯白 0.7 透明度质感毛玻璃
            // 仅负责绘制；窗口拖动由顶部标题区的原生拖动层统一处理。
            Color.clear
                .background {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        // 以 #fff 纯白色为基调，搭配 0.7 透明度降低过度透明
                        .fill(Color.white.opacity(0.70))
                        .background {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(.ultraThinMaterial)
                        }
                        .overlay {
                            // 拖拽窗口同款 0.5px 精致液态高光折射微边框
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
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
                        .overlay {
                            // 雅致紫罗兰微弱漫反射，增添品牌微光
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            Color(red: 0.52, green: 0.35, blue: 0.98).opacity(0.08),
                                            Color.clear
                                        ],
                                        center: .center,
                                        startRadius: 0,
                                        endRadius: 120
                                    )
                                )
                                .frame(width: 240, height: 240)
                                .offset(x: -120, y: -100)
                                .blur(radius: 28)
                        }
                }

            // MARK: - 2. 主体设置内容排版
            VStack(spacing: 11) {

                // 2.1 顶栏：品牌图标、主副标题（为右上角关闭按钮保留对等空间）
                HStack(spacing: 12) {
                    // 品牌微光徽章
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.44, green: 0.28, blue: 0.96),
                                        Color(red: 0.68, green: 0.32, blue: 0.98)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 34, height: 34)
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [.white.opacity(0.55), .white.opacity(0.12)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 1
                                    )
                            }
                            .shadow(
                                color: Color(red: 0.52, green: 0.32, blue: 0.96).opacity(0.35),
                                radius: 7,
                                y: 2
                            )

                        Image(systemName: "hourglass")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text("Time Drop")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                            Text("偏好设置")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                        Text("Mac 极简下拉式灵动计时器")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }

                    Spacer()
                }
                .padding(.leading, 20)
                .padding(.trailing, 54) // 预留右上角关闭按钮的通行空间
                .padding(.top, 18)

                // 2.2 第一组：系统开机自启卡片
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(red: 0.44, green: 0.32, blue: 0.96).opacity(0.12))
                                .frame(width: 28, height: 28)

                            Image(systemName: "macwindow.badge.plus")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color(red: 0.48, green: 0.34, blue: 0.98))
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("开机自动启动")
                                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            Text("登录 macOS 系统时在菜单栏后台就绪")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Toggle("", isOn: $launchAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(Color(red: 0.44, green: 0.32, blue: 0.96))
                            .onChange(of: launchAtLogin) { _, newValue in
                                LaunchAtLoginManager.isEnabled = newValue
                            }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.75))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(0.95),
                                            Color.white.opacity(0.55),
                                            Color.white.opacity(0.20),
                                            Color.white.opacity(0.60)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.5
                                )
                        }
                        .shadow(color: Color.black.opacity(0.03), radius: 3, y: 1.5)
                }
                .padding(.horizontal, 20)

                // 2.3 第二组：拖拽窗口外观主题定制卡片（浅色微透 vs 深邃暗色）
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(red: 0.35, green: 0.45, blue: 0.95).opacity(0.12))
                                .frame(width: 28, height: 28)

                            Image(systemName: "circle.lefthalf.filled")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color(red: 0.35, green: 0.45, blue: 0.95))
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text("拖拽浮窗主题")
                                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            Text("下拉时间预览卡片的外观明暗与高对比度微晶质感")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }

                    // 浅色 / 暗色 分段选择器
                    FluidSegmentedPicker(
                        items: DragOverlayTheme.allCases,
                        selection: currentDragTheme,
                        titleFor: { $0.displayName },
                        iconFor: { $0.iconName },
                        namespace: themeNamespace
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.75))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(0.95),
                                            Color.white.opacity(0.55),
                                            Color.white.opacity(0.20),
                                            Color.white.opacity(0.60)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.5
                                )
                        }
                        .shadow(color: Color.black.opacity(0.03), radius: 3, y: 1.5)
                }
                .padding(.horizontal, 20)

                // 2.4 第三组：拉线交互音效定制卡片（分段胶囊设计，丝滑不卡顿）
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.orange.opacity(0.12))
                                .frame(width: 28, height: 28)

                            Image(systemName: "hand.draw.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.orange)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text("拉线手势音效")
                                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            Text("下拉拉绳设定倒计时过程中的触觉顿挫反馈")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        // 试听按钮
                        Button {
                            SoundManager.shared.preview(pullEffect: currentPullSound.wrappedValue)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 8.5, weight: .bold))
                                Text("试听")
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background {
                                Capsule()
                                    .fill(isPullPlayHovered ? Color.black.opacity(0.08) : Color.black.opacity(0.04))
                            }
                            .overlay {
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.70), lineWidth: 0.5)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(currentPullSound.wrappedValue == .mute)
                        .opacity(currentPullSound.wrappedValue == .mute ? 0.35 : 1.0)
                        .onHover { isPullPlayHovered = $0 }
                        .help("试听当前拉线音效")
                    }

                    // 4个分段胶囊选项
                    FluidSegmentedPicker(
                        items: PullSoundEffect.allCases,
                        selection: currentPullSound,
                        titleFor: { $0.displayName },
                        iconFor: { $0.iconName },
                        namespace: pullNamespace,
                        onSelect: { effect in
                            SoundManager.shared.preview(pullEffect: effect)
                        }
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.75))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(0.95),
                                            Color.white.opacity(0.55),
                                            Color.white.opacity(0.20),
                                            Color.white.opacity(0.60)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.5
                                )
                        }
                        .shadow(color: Color.black.opacity(0.03), radius: 3, y: 1.5)
                }
                .padding(.horizontal, 20)

                // 2.4 第三组：倒计时结束音效定制卡片 (文字完整平铺，无任何省略号截断)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(red: 0.2, green: 0.72, blue: 0.5).opacity(0.12))
                                .frame(width: 28, height: 28)

                            Image(systemName: "bell.badge.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color(red: 0.2, green: 0.72, blue: 0.5))
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text("倒计时结束音效")
                                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            Text("倒计时归零时弹出完成卡片伴随的提示音")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        // 试听按钮
                        Button {
                            SoundManager.shared.preview(completionEffect: currentCompletionSound.wrappedValue)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 8.5, weight: .bold))
                                Text("试听")
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background {
                                Capsule()
                                    .fill(isCompletionPlayHovered ? Color.black.opacity(0.08) : Color.black.opacity(0.04))
                            }
                            .overlay {
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.70), lineWidth: 0.5)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(currentCompletionSound.wrappedValue == .mute)
                        .opacity(currentCompletionSound.wrappedValue == .mute ? 0.35 : 1.0)
                        .onHover { isCompletionPlayHovered = $0 }
                        .help("试听当前结束音效")
                    }

                    // 5个分段胶囊选项（文字无省略截断）
                    FluidSegmentedPicker(
                        items: CompletionSoundEffect.allCases,
                        selection: currentCompletionSound,
                        titleFor: { $0.displayName },
                        iconFor: { $0.iconName },
                        namespace: completionNamespace,
                        onSelect: { effect in
                            SoundManager.shared.preview(completionEffect: effect)
                        }
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.75))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(0.95),
                                            Color.white.opacity(0.55),
                                            Color.white.opacity(0.20),
                                            Color.white.opacity(0.60)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.5
                                )
                        }
                        .shadow(color: Color.black.opacity(0.03), radius: 3, y: 1.5)
                }
                .padding(.horizontal, 20)

                // 2.5 底部操作说明提示
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11))
                    Text("提示：在顶部菜单栏按住圆环图标向下拖拽即可设定倒计时 · 按 ESC 键关闭")
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                }
                .foregroundStyle(.secondary.opacity(0.85))
                .padding(.top, 4)
                .padding(.bottom, 22)
            }
        }
        .frame(width: 480, height: 550)
        // MARK: - 3. 右上角关闭按钮（上边距与右边距严格一致，均为 18px）
        .overlay(alignment: .topTrailing) {
            if let onClose {
                Button(action: onClose) {
                    ZStack {
                        Circle()
                            .fill(isCloseHovered ? Color.black.opacity(0.14) : Color.black.opacity(0.08))
                            .frame(width: 21.66, height: 21.66)
                            .overlay {
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.80), lineWidth: 0.5)
                            }

                        Image(systemName: "xmark")
                            .font(.system(size: 8.75, weight: .black))
                            .foregroundStyle(isCloseHovered ? Color.primary : Color.secondary)
                    }
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
                .onHover { isCloseHovered = $0 }
                .help("关闭 (ESC)")
                .padding(.top, 18)
                .padding(.trailing, 18)
            }
        }
        // MARK: - 4. 真实物理高斯漫反射轻柔阴影（衰减平滑自然，彻底消除断层与浓黑感）
        .shadow(color: Color.black.opacity(0.13), radius: 24, x: 0, y: 10)
        .shadow(color: Color.black.opacity(0.05), radius: 6, x: 0, y: 2)
        .padding(60) // 预留 60px 空间，阴影在 34px 内完全柔化衰减为 0，绝对无硬切断层
        .preferredColorScheme(.light)
    }
}

#Preview {
    SettingsView(onClose: {})
        .padding(30)
        .background(Color.gray.opacity(0.3))
}
