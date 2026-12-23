import SwiftUI
import ServiceManagement

// MARK: - 开机启动管理器

enum LaunchAtLoginManager {
    private static let label = "com.timedrop.app"
    private static let storageKey = "timedrop.launchAtLogin"

    private static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        get {
            FileManager.default.fileExists(atPath: plistURL.path) || SMAppService.mainApp.status == .enabled
        }
        set {
            UserDefaults.standard.set(newValue, forKey: storageKey)
            let fm = FileManager.default
            if newValue {
                let executable = Bundle.main.executablePath ?? "/Applications/TimeDrop.app/Contents/MacOS/TimeDrop"
                let plist: [String: Any] = [
                    "Label": label,
                    "ProgramArguments": [executable],
                    "RunAtLoad": true,
                    "KeepAlive": false
                ]
                do {
                    let dir = plistURL.deletingLastPathComponent()
                    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                    let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                    try data.write(to: plistURL, options: .atomic)
                } catch {
                    print("开机自启写入失败: \(error.localizedDescription)")
                }
            } else {
                try? fm.removeItem(at: plistURL)
                if SMAppService.mainApp.status == .enabled {
                    try? SMAppService.mainApp.unregister()
                }
            }
        }
    }
}

// MARK: - 面板几何常量（与 SettingsWindowController 共用）

enum SettingsPanelMetrics {
    /// 卡片宽度（规范：500~580pt）
    static let cardWidth: CGFloat = 520
    /// 无外延：窗口尺寸等于卡片尺寸，使用系统默认阴影（hasShadow = true），拖拽顶边可贴齐菜单栏下沿
    static let shadowExtent: CGFloat = 0
    /// 卡片外轮廓圆角（规范：16pt Apple G2 连续超椭圆）
    static let cardCornerRadius: CGFloat = 16
}

// MARK: - 深色外观取值（规范第三节第 5 条；浅色保持原样）

enum SettingsDarkSurface {
    /// 面板蒙层：近黑 75%
    static let panelTint = Color(red: 0.11, green: 0.11, blue: 0.12).opacity(0.75)
    /// 次级卡片：白 6%
    static let card = Color.white.opacity(0.06)
}

// MARK: - 原生窗口背景材质（NSVisualEffectView）
// 说明：NSGlassEffectView 自带浮层胶囊边框，铺满整窗会与系统窗口边框叠加显粗；
// 改用与 Finder 相同的 .underWindowBackground 材质，仅保留系统原生极细窗口边线。

struct GlassBackground: NSViewRepresentable {
    var cornerRadius: CGFloat = 0

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

// MARK: - 精细分段胶囊选择器（纯 SwiftUI，规范第六章 7）
// 选中项保留主题紫渐变；外层 10pt、子项 8pt 双层连续圆角，0.5pt 白色高光描边

private struct SettingsSegmentedPicker<T: Identifiable & Equatable>: View {
    let items: [T]
    @Binding var selection: T
    let titleFor: (T) -> String
    let iconFor: ((T) -> String?)?
    let namespace: Namespace.ID
    var expandsHorizontally: Bool = true
    var onSelect: ((T) -> Void)? = nil

    @State private var hoveredItem: T.ID? = nil

    init(
        items: [T],
        selection: Binding<T>,
        titleFor: @escaping (T) -> String,
        iconFor: ((T) -> String?)? = nil,
        namespace: Namespace.ID,
        expandsHorizontally: Bool = true,
        onSelect: ((T) -> Void)? = nil
    ) {
        self.items = items
        self._selection = selection
        self.titleFor = titleFor
        self.iconFor = iconFor
        self.namespace = namespace
        self.expandsHorizontally = expandsHorizontally
        self.onSelect = onSelect
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(items) { item in
                let isSelected = item == selection
                let isHovered = hoveredItem == item.id && !isSelected

                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
                        selection = item
                    }
                    onSelect?(item)
                } label: {
                    HStack(spacing: 3.5) {
                        if let icon = iconFor?(item) {
                            Image(systemName: icon)
                                .font(.system(size: 10.5, weight: .semibold))
                                .frame(width: 15, height: 14, alignment: .center)
                        }
                        Text(titleFor(item))
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .padding(.horizontal, iconFor == nil ? 11 : 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: expandsHorizontally ? .infinity : nil)
                    .frame(height: 27)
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
                                .overlay {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
                                        .allowsHitTesting(false)
                                }
                        } else if isHovered {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        }
                    }
                    .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.85))
                }
                .buttonStyle(.plain)
                .onHover { isHovered in
                    hoveredItem = isHovered ? item.id : nil
                }
            }
        }
        .padding(2.5)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        // 宽度按配置撑满或自适应，高度刚性锁定，防止 AppKit 固有尺寸重算导致抖动
        .fixedSize(horizontal: !expandsHorizontally, vertical: true)
    }
}

// MARK: - 精细小型按钮（规范第六章 3，8pt 连续圆角 + 0.5pt 高光描边）

private struct SettingsSmallButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SettingsSmallButtonBody(configuration: configuration)
    }
}

private struct SettingsSmallButtonBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    private var backgroundColor: Color {
        guard isEnabled else { return Color.primary.opacity(0.03) }
        if configuration.isPressed { return Color.primary.opacity(0.12) }
        return isHovered ? Color.primary.opacity(0.08) : Color.primary.opacity(0.05)
    }

    private var borderColor: Color {
        guard isEnabled else { return Color.white.opacity(0.04) }
        return isHovered ? Color.white.opacity(0.25) : Color.white.opacity(0.15)
    }

    var body: some View {
        configuration.label
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(isEnabled ? Color.primary.opacity(0.92) : Color.secondary.opacity(0.4))
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(backgroundColor)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .onHover { isHovered = $0 }
            .animation(.easeInOut(duration: 0.12), value: isHovered)
            .animation(.easeInOut(duration: 0.10), value: configuration.isPressed)
    }
}

// MARK: - 分组卡片（规范第六章 2：板块标题外置 + SF Symbols 图标，卡片内仅承载控件）

private struct SettingsCard<Accessory: View, Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        systemImage: String,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // 板块标题位于卡片外侧上方，右侧可挂载操作按钮
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                accessory
            }
            .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 14) {
                content
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(colorScheme == .dark ? SettingsDarkSurface.card : Color.black.opacity(0.03))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SettingsCard where Accessory == EmptyView {
    init(
        title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title,
            systemImage: systemImage,
            accessory: { EmptyView() },
            content: content
        )
    }
}

// MARK: - 标准红绿灯三键联动群组 (TrafficLightCluster)

struct TrafficLightCluster: View {
    var onClose: () -> Void
    var onMiniaturize: (() -> Void)? = nil
    var onZoom: (() -> Void)? = nil

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            // 1. 红灯：关闭 (⌘W / Esc)
            Button {
                onClose()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color(nsColor: .systemRed))
                        .frame(width: 12.5, height: 12.5)
                    Image(systemName: "xmark")
                        .font(.system(size: 7, weight: .black))
                        .foregroundColor(Color.black.opacity(0.75))
                        .opacity(isHovered ? 1.0 : 0.0)
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.escape, modifiers: [])
            .keyboardShortcut("w", modifiers: .command)
            .accessibilityLabel(L10n.closeWindow)
            .help(L10n.closeWindowHelp)

            // 2. 黄灯：最小化 (⌘M)
            Button {
                if let onMiniaturize {
                    onMiniaturize()
                } else {
                    NSApp.keyWindow?.miniaturize(nil)
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(Color(nsColor: .systemYellow))
                        .frame(width: 12.5, height: 12.5)
                    Image(systemName: "minus")
                        .font(.system(size: 7, weight: .black))
                        .foregroundColor(Color.black.opacity(0.75))
                        .opacity(isHovered ? 1.0 : 0.0)
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.minimizeWindow)
            .help(L10n.minimizeWindowHelp)

            // 3. 绿灯：缩放
            Button {
                if let onZoom {
                    onZoom()
                } else {
                    NSApp.keyWindow?.zoom(nil)
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(Color(nsColor: .systemGreen))
                        .frame(width: 12.5, height: 12.5)
                    Image(systemName: "plus")
                        .font(.system(size: 7, weight: .black))
                        .foregroundColor(Color.black.opacity(0.75))
                        .opacity(isHovered ? 1.0 : 0.0)
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.zoomWindow)
            .help(L10n.zoomWindowHelp)
        }
        .onHover { isHovered = $0 }
    }
}

// MARK: - 规范款设置专用硬件加速拖拽手柄

struct SettingsDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ nsView: Handle, context: Context) {}

    final class Handle: NSView {
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            window?.makeKeyAndOrderFront(nil)
            window?.performDrag(with: event)
        }
    }
}

// MARK: - 偏好设置主视图（单窗口 96pt 外延 + 卡片内自绘阴影）

struct SettingsView: View {

    var onClose: (() -> Void)? = nil
    /// 内容自然高度变化时回调，由窗口控制器按此平滑伸缩卡片高度
    var onContentHeight: ((CGFloat) -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var launchAtLogin: Bool = LaunchAtLoginManager.isEnabled
    @State private var contentHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0

    @AppStorage(AppAppearanceMode.storageKey) private var appearanceModeRaw: String = AppAppearanceMode.system.rawValue
    @AppStorage("timedrop.dialStyle") private var dialStyleRaw: String = DragDialStyle.classic.rawValue
    @AppStorage("timedrop.pullSound") private var pullSoundRaw: String = PullSoundEffect.clockwork.rawValue
    @AppStorage("timedrop.completionSound") private var completionSoundRaw: String = CompletionSoundEffect.glass.rawValue

    @Namespace private var languageNamespace
    @Namespace private var themeNamespace
    @Namespace private var dialNamespace
    @Namespace private var pullNamespace
    @Namespace private var completionNamespace

    private var languageManager: LanguageManager { LanguageManager.shared }

    private var isDark: Bool { colorScheme == .dark }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: SettingsPanelMetrics.cardCornerRadius, style: .continuous)
    }

    private var currentLanguage: Binding<AppLanguage> {
        Binding(
            get: { languageManager.language },
            set: { languageManager.language = $0 }
        )
    }

    private var currentAppearanceMode: Binding<AppAppearanceMode> {
        Binding(
            get: { AppAppearanceMode(rawValue: appearanceModeRaw) ?? .system },
            set: {
                appearanceModeRaw = $0.rawValue
                $0.apply()
            }
        )
    }

    private var currentDialStyle: Binding<DragDialStyle> {
        Binding(
            get: { DragDialStyle(rawValue: dialStyleRaw) ?? .classic },
            set: { dialStyleRaw = $0.rawValue }
        )
    }

    private var currentPullSound: Binding<PullSoundEffect> {
        Binding(
            get: { PullSoundEffect(rawValue: pullSoundRaw) ?? .clockwork },
            set: {
                pullSoundRaw = $0.rawValue
                SoundManager.shared.pullSound = $0
            }
        )
    }

    private var currentCompletionSound: Binding<CompletionSoundEffect> {
        Binding(
            get: { CompletionSoundEffect(rawValue: completionSoundRaw) ?? .glass },
            set: {
                completionSoundRaw = $0.rawValue
                SoundManager.shared.completionSound = $0
            }
        )
    }

    var body: some View {
        card
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
    }

    // MARK: - 卡片实体

    /// 卡片层级：材质（铺满透明标题栏） → 顶部拖拽区 / 滚动内容
    /// 边框、圆角、阴影与红绿灯均由 macOS 原生隐藏标题栏窗口框架（.titled + .fullSizeContentView）统一渲染
    private var card: some View {
        ZStack(alignment: .top) {
            dragBand
            page
        }
        .frame(width: SettingsPanelMetrics.cardWidth)
        .frame(maxHeight: .infinity)
        .background {
            cardMaterial
                .ignoresSafeArea()
        }
    }

    /// 纯系统默认窗口底色（与访达设置一致，不透壁纸，自动适配深浅色）
    private var cardMaterial: some View {
        Color(nsColor: .windowBackgroundColor)
            .allowsHitTesting(false)
    }

    // MARK: - 顶部拖拽区（避让左上角红绿灯，覆盖 136pt 顶部区域）

    private var dragBand: some View {
        HStack(spacing: 0) {
            Color.clear
                .frame(width: 80)
            SettingsDragHandle()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 136)
    }

    // MARK: - 滚动页面（永久隐藏滚动条，内容不超出时禁用滚动）

    private var page: some View {
        ScrollView {
            VStack(spacing: 28) {
                hero

                generalSection

                dialSection

                pullSoundSection

                completionSection

                tip
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDisabled(contentHeight <= viewportHeight + 1)
        // 直接读取滚动几何：内容自然高度与视口高度，驱动窗口高度自适应
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, height in
            contentHeight = height
            if height > 0 {
                onContentHeight?(height)
            }
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { _, height in
            viewportHeight = height
        }
    }

    // MARK: - 品牌区域

    private var hero: some View {
        VStack(spacing: 8) {
            // 直接使用系统应用图标（已自带圆角、高光与阴影，按规范不再叠加裁切、描边或阴影）
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 60, height: 60)

            VStack(spacing: 3) {
                HStack(spacing: 6) {
                    Text("TimeDrop")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text(L10n.preferencesTitle)
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Text("\(L10n.appTagline) · v\(appVersion)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 38)
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    // MARK: - 功能板块

    private var generalSection: some View {
        SettingsCard(title: L10n.sectionGeneral, systemImage: "gearshape") {
            HStack(spacing: 12) {
                Text(L10n.launchAtLogin)
                    .font(.system(size: 13, weight: .medium))

                Spacer()

                Toggle("", isOn: $launchAtLogin)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(Color(red: 0.44, green: 0.32, blue: 0.96))
                    .onChange(of: launchAtLogin) { _, newValue in
                        LaunchAtLoginManager.isEnabled = newValue
                    }
                    .onAppear {
                        launchAtLogin = LaunchAtLoginManager.isEnabled
                    }
            }

            HStack(spacing: 12) {
                Text(L10n.sectionLanguage)
                    .font(.system(size: 13, weight: .medium))

                Spacer()

                SettingsSegmentedPicker(
                    items: AppLanguage.allCases,
                    selection: currentLanguage,
                    titleFor: { $0.displayName },
                    namespace: languageNamespace,
                    expandsHorizontally: false
                )
            }

            HStack(spacing: 12) {
                Text(L10n.sectionAppearance)
                    .font(.system(size: 13, weight: .medium))

                Spacer()

                SettingsSegmentedPicker(
                    items: AppAppearanceMode.allCases,
                    selection: currentAppearanceMode,
                    titleFor: { $0.displayName },
                    iconFor: { $0.iconName },
                    namespace: themeNamespace,
                    expandsHorizontally: false
                )
            }
        }
    }

    private var dialSection: some View {
        SettingsCard(title: L10n.sectionDialStyle, systemImage: "gauge.with.dots.needle.67percent") {
            SettingsSegmentedPicker(
                items: DragDialStyle.allCases,
                selection: currentDialStyle,
                titleFor: { $0.displayName },
                iconFor: { $0.iconName },
                namespace: dialNamespace
            )
        }
    }

    private var pullSoundSection: some View {
        SettingsCard(
            title: L10n.sectionPullSound,
            systemImage: "hand.draw",
            accessory: {
                previewButton {
                    SoundManager.shared.preview(pullEffect: currentPullSound.wrappedValue)
                }
                .disabled(currentPullSound.wrappedValue == .mute)
                .help(L10n.previewPullSoundHelp)
            }
        ) {
            SettingsSegmentedPicker(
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
    }

    private var completionSection: some View {
        SettingsCard(
            title: L10n.sectionCompletionSound,
            systemImage: "bell.badge",
            accessory: {
                previewButton {
                    SoundManager.shared.preview(completionEffect: currentCompletionSound.wrappedValue)
                }
                .disabled(currentCompletionSound.wrappedValue == .mute)
                .help(L10n.previewCompletionSoundHelp)
            }
        ) {
            SettingsSegmentedPicker(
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
    }

    private func previewButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "play.fill")
                    .font(.system(size: 8.5, weight: .bold))
                Text(L10n.previewSound)
            }
        }
        .buttonStyle(SettingsSmallButtonStyle())
    }

    private var tip: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 11, weight: .medium))
            Text(L10n.settingsTip)
                .font(.system(size: 11, weight: .medium, design: .rounded))
        }
        .foregroundStyle(.secondary)
        .padding(.top, 4)
    }
}

#Preview {
    SettingsView(onClose: {})
        .padding(SettingsPanelMetrics.shadowExtent)
        .background(Color.gray.opacity(0.3))
}
