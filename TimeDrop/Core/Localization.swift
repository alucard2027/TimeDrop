import Foundation
import Observation

// MARK: - 应用语言选项（跟随系统 / 简体中文 / English）

enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"

    static let storageKey = "timedrop.language"

    var id: String { rawValue }

    @MainActor
    var displayName: String {
        switch self {
        case .system:
            return L10n.followSystem
        case .zhHans:
            return "简体中文"
        case .en:
            return "English"
        }
    }

    var iconName: String {
        switch self {
        case .system: return "globe"
        case .zhHans: return "character"
        case .en: return "textformat.abc"
        }
    }

    /// 解析当前生效是否为英文环境
    var resolvedIsEnglish: Bool {
        switch self {
        case .zhHans:
            return false
        case .en:
            return true
        case .system:
            guard let preferred = Locale.preferredLanguages.first?.lowercased() else {
                return false
            }
            return !preferred.hasPrefix("zh")
        }
    }
}

// MARK: - 全局语言管理器（支持运行时即时切换与系统语言变更响应）

@MainActor
@Observable
final class LanguageManager {

    static let shared = LanguageManager()

    var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: AppLanguage.storageKey)
        }
    }

    /// 系统区域设置变更计数器，用于触发跟随系统模式下的 UI 自动刷新
    private(set) var localeRevision: Int = 0

    private var localeObserver: NSObjectProtocol?

    private init() {
        let saved = UserDefaults.standard.string(forKey: AppLanguage.storageKey) ?? AppLanguage.system.rawValue
        self.language = AppLanguage(rawValue: saved) ?? .system

        localeObserver = NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.localeRevision &+= 1
            }
        }
    }

    var isEnglish: Bool {
        _ = localeRevision
        return language.resolvedIsEnglish
    }

    func text(zh: String, en: String) -> String {
        isEnglish ? en : zh
    }
}

// MARK: - 集中式文案定义（简体中文 / 英文）

@MainActor
enum L10n {

    private static func t(_ zh: String, _ en: String) -> String {
        LanguageManager.shared.text(zh: zh, en: en)
    }

    // 通用与语言
    static var followSystem: String { t("跟随系统", "Follow System") }
    static var sectionGeneral: String { t("通用", "General") }
    static var sectionLanguage: String { t("语言", "Language") }
    static var launchAtLogin: String { t("开机自动启动", "Launch at Login") }

    // 偏好设置面板头部与底部提示
    static var preferencesTitle: String { t("偏好设置", "Preferences") }
    static var appTagline: String { t("菜单栏下拉式计时器", "Menu Bar Pull-Down Timer") }
    static var settingsTip: String {
        t(
            "在顶部菜单栏按住倒计时图标向下拖拽即可设定倒计时 · 按 ESC 键关闭",
            "Drag the menu bar timer icon down to set a timer · Press Esc to close"
        )
    }

    // 红绿灯辅助功能与提示
    static var closeWindow: String { t("关闭窗口", "Close window") }
    static var closeWindowHelp: String { t("关闭 (⌘W / Esc)", "Close (⌘W / Esc)") }
    static var minimizeWindow: String { t("最小化窗口", "Minimize window") }
    static var minimizeWindowHelp: String { t("最小化 (⌘M)", "Minimize (⌘M)") }
    static var zoomWindow: String { t("缩放窗口", "Zoom window") }
    static var zoomWindowHelp: String { t("缩放", "Zoom") }

    // 外观模式
    static var sectionAppearance: String { t("外观模式", "Appearance") }
    static var appearanceSystem: String { t("跟随系统", "System") }
    static var appearanceLight: String { t("浅色", "Light") }
    static var appearanceDark: String { t("深色", "Dark") }

    // 表盘样式
    static var sectionDialStyle: String { t("表盘样式", "Dial Style") }
    static var dialClassic: String { t("怀表指针", "Classic Dial") }
    static var dialSoft: String { t("柔光卡片", "Soft Card") }

    // 音效板块与试听
    static var sectionPullSound: String { t("拉线手势音效", "Pull Gesture Sound") }
    static var sectionCompletionSound: String { t("倒计时结束音效", "Completion Sound") }
    static var previewSound: String { t("试听", "Preview") }
    static var previewPullSoundHelp: String { t("试听当前拉线音效", "Preview pull sound") }
    static var previewCompletionSoundHelp: String { t("试听当前结束音效", "Preview completion sound") }

    static var pullSoundClockwork: String { t("机械发条", "Clockwork") }
    static var pullSoundBubble: String { t("轻快气泡", "Bubble") }
    static var pullSoundTick: String { t("清脆滴答", "Tick") }
    static var soundMute: String { t("静音", "Mute") }

    static var completionSoundGlass: String { t("优雅风铃", "Chime") }
    static var completionSoundPing: String { t("清澈叮咚", "Ping") }
    static var completionSoundHero: String { t("欢庆提示", "Celebrate") }
    static var completionSoundBottle: String { t("空灵回响", "Echo") }

    // 状态栏上下文菜单
    static var menuResumeTimer: String { t("继续倒计时", "Resume Timer") }
    static var menuPauseTimer: String { t("暂停倒计时", "Pause Timer") }
    static var menuCancelTimer: String { t("取消倒计时", "Cancel Timer") }
    static var menuPause: String { t("暂停", "Pause") }
    static var menuResume: String { t("继续", "Resume") }
    static var menuCancelSingleTimer: String { t("取消此倒计时", "Cancel This Timer") }
    static var menuPauseAll: String { t("全部暂停", "Pause All") }
    static var menuResumeAll: String { t("全部继续", "Resume All") }
    static var menuCancelAll: String { t("取消全部倒计时", "Cancel All Timers") }
    static var timerPausedTag: String { t("已暂停", "Paused") }
    static var menuPreferences: String { t("偏好设置...", "Preferences...") }
    static var menuQuit: String { t("退出 TimeDrop", "Quit TimeDrop") }

    static func menuAddMinutes(_ minutes: Int) -> String {
        t("+\(minutes) 分钟", "+\(minutes) min")
    }

    static func menuTimerRowTitle(remaining: String, totalText: String, isPaused: Bool) -> String {
        if isPaused {
            return t("\(remaining)（\(totalText) · 已暂停）", "\(remaining) (\(totalText) · Paused)")
        } else {
            return t("\(remaining)（\(totalText)）", "\(remaining) (\(totalText))")
        }
    }

    // 拖拽浮窗
    static var pullToSetTime: String { t("继续往下拉设置时间", "Keep pulling to set time") }
    static var timerLabel: String { t("倒计时", "Timer") }
    static var unitMinute: String { t("分钟", "min") }
    static var unitHour: String { t("小时", "hr") }

    static func endsAt(time: String) -> String {
        t("将在 \(time) 提醒", "Ends at \(time)")
    }

    static func formatDuration(hours: Int, mins: Int) -> String {
        switch (hours, mins) {
        case (0, let m):
            return t("\(m) 分钟", "\(m) min")
        case (let h, 0):
            return t("\(h) 小时", "\(h) hr")
        case (let h, let m):
            return t("\(h) 小时 \(m) 分钟", "\(h) hr \(m) min")
        }
    }

    static func formatCompactDuration(hours: Int, mins: Int) -> String {
        switch (hours, mins) {
        case (0, let m):
            return t("\(m) 分钟", "\(m) min")
        case (let h, 0):
            return t("\(h) 小时", "\(h) hr")
        case (let h, let m):
            return t("\(h)小时 \(m)分", "\(h)h \(m)m")
        }
    }

    // 倒计时完成弹窗
    static var timesUp: String { t("时间到了", "Time's Up") }
    static var gotIt: String { t("知道了", "Got It") }

    static func completedDuration(_ durationText: String) -> String {
        t("已计时 \(durationText)", "Completed \(durationText)")
    }

    // 系统通知
    static func notificationFinished(minutes: Int) -> String {
        if minutes > 0 {
            return t("倒计时已完成（\(minutes) 分钟）", "Timer finished (\(minutes) min)")
        } else {
            return t("倒计时已完成", "Timer finished")
        }
    }
}
