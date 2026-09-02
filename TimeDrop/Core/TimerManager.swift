import Foundation
import UserNotifications
import AppKit
import Observation

@MainActor
@Observable
final class TimerManager {

    // MARK: - 持久化存储 Key

    private enum StorageKey {
        static let hasActiveTimer = "timedrop.hasActiveTimer"
        static let targetEndDate = "timedrop.targetEndDate"
        static let totalSeconds = "timedrop.totalSeconds"
        static let isPaused = "timedrop.isPaused"
        static let pausedRemainingSeconds = "timedrop.pausedRemainingSeconds"
    }

    // MARK: - 公开状态

    var remainingSeconds: Int = 0
    var totalSeconds: Int = 0
    var isRunning: Bool = false
    var isPaused: Bool = false

    /// 目标结束时间戳 (用于与自然时间强同步)
    var targetEndDate: Date?

    /// 倒计时完成时回调（由外部注入，触发持续弹窗）
    var onCompletion: (() -> Void)?

    // MARK: - 私有

    private var ticker: Timer?
    private var wakeObserver: Any?

    init() {
        setupWakeNotification()
    }

    // MARK: - 自然时间同步机制（Mac 唤醒 / 恢复）

    private func setupWakeNotification() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncWithNaturalTime()
            }
        }
    }

    // MARK: - 计算属性

    /// 状态栏显示字符串
    /// 运行中：>= 1小时显示 "H:MM:SS"，否则 "M:SS"
    var statusBarDisplayString: String {
        guard isRunning || isPaused else { return "" }
        let h = remainingSeconds / 3600
        let m = (remainingSeconds % 3600) / 60
        let s = remainingSeconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        } else {
            return String(format: "%02d:%02d", m, s)
        }
    }

    /// 进度 0.0 ~ 1.0
    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return Double(remainingSeconds) / Double(totalSeconds)
    }

    // MARK: - 控制

    func start(duration seconds: Int) {
        cancel()
        guard seconds > 0 else { return }

        let endDate = Date().addingTimeInterval(Double(seconds))
        self.targetEndDate = endDate
        self.remainingSeconds = seconds
        self.totalSeconds = seconds
        self.isRunning = true
        self.isPaused = false

        persistState()
        scheduleNotification(at: endDate, durationSeconds: seconds)
        scheduleTicker()
    }

    func pause() {
        guard isRunning, !isPaused else { return }
        isPaused = true
        ticker?.invalidate()
        ticker = nil

        // 计算当前暂停时锁定的剩余秒数
        if let target = targetEndDate {
            let diff = Int(ceil(target.timeIntervalSinceNow))
            remainingSeconds = max(0, diff)
        }

        persistState()
        clearPendingNotification()
    }

    func resume() {
        guard isRunning, isPaused, remainingSeconds > 0 else { return }
        isPaused = false

        let endDate = Date().addingTimeInterval(Double(remainingSeconds))
        self.targetEndDate = endDate

        persistState()
        scheduleNotification(at: endDate, durationSeconds: totalSeconds)
        scheduleTicker()
    }

    func cancel() {
        ticker?.invalidate()
        ticker = nil
        isRunning = false
        isPaused = false
        remainingSeconds = 0
        totalSeconds = 0
        targetEndDate = nil

        clearPersistedState()
        clearPendingNotification()
    }

    func addTime(seconds: Int) {
        guard isRunning else { return }
        let maxSecs = DragDistanceMapper.maxSeconds
        remainingSeconds = min(remainingSeconds + seconds, maxSecs)
        totalSeconds = max(totalSeconds, remainingSeconds)

        if !isPaused {
            let newEndDate = Date().addingTimeInterval(Double(remainingSeconds))
            self.targetEndDate = newEndDate
            scheduleNotification(at: newEndDate, durationSeconds: totalSeconds)
        }
        persistState()
    }

    // MARK: - 状态持久化与自然时间恢复

    private func persistState() {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: StorageKey.hasActiveTimer)
        defaults.set(totalSeconds, forKey: StorageKey.totalSeconds)
        defaults.set(isPaused, forKey: StorageKey.isPaused)
        if let target = targetEndDate {
            defaults.set(target.timeIntervalSince1970, forKey: StorageKey.targetEndDate)
        }
        defaults.set(remainingSeconds, forKey: StorageKey.pausedRemainingSeconds)
    }

    private func clearPersistedState() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: StorageKey.hasActiveTimer)
        defaults.removeObject(forKey: StorageKey.targetEndDate)
        defaults.removeObject(forKey: StorageKey.totalSeconds)
        defaults.removeObject(forKey: StorageKey.isPaused)
        defaults.removeObject(forKey: StorageKey.pausedRemainingSeconds)
    }

    /// 应用启动时恢复自然时间倒计时（即使 App 被退出或重启，也能精确同步自然时间）
    func restoreState() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: StorageKey.hasActiveTimer) else { return }

        let savedTotal = defaults.integer(forKey: StorageKey.totalSeconds)
        guard savedTotal > 0 else {
            clearPersistedState()
            return
        }

        self.totalSeconds = savedTotal
        let paused = defaults.bool(forKey: StorageKey.isPaused)

        if paused {
            // 处于暂停状态：恢复锁定的剩余秒数
            let savedRemaining = defaults.integer(forKey: StorageKey.pausedRemainingSeconds)
            self.remainingSeconds = max(1, savedRemaining)
            self.isRunning = true
            self.isPaused = true
        } else {
            // 处于运行状态：基于自然时间结束时刻做时间差对齐
            let endTimestamp = defaults.double(forKey: StorageKey.targetEndDate)
            guard endTimestamp > 0 else {
                clearPersistedState()
                return
            }

            let savedEndDate = Date(timeIntervalSince1970: endTimestamp)
            let diff = Int(ceil(savedEndDate.timeIntervalSinceNow))

            if diff > 0 {
                // 尚未结束：无缝接续剩余时长
                self.targetEndDate = savedEndDate
                self.remainingSeconds = diff
                self.isRunning = true
                self.isPaused = false
                scheduleTicker()
            } else {
                // 在 App 关闭期间已经自然倒计时结束：立即完成并触发通知
                self.remainingSeconds = 0
                self.isRunning = false
                self.isPaused = false
                clearPersistedState()
                clearPendingNotification()

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    self?.complete()
                }
            }
        }
    }

    // MARK: - 心跳与自然时间校准

    private func scheduleTicker() {
        ticker?.invalidate()
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncWithNaturalTime()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    /// 与当前墙上时间（Wall Clock）进行绝对时间差同步，杜绝任何休眠或节流导致的漂移
    private func syncWithNaturalTime() {
        guard isRunning, !isPaused else { return }
        guard let target = targetEndDate else { return }

        let diff = Int(ceil(target.timeIntervalSinceNow))
        if diff > 0 {
            remainingSeconds = diff
        } else {
            remainingSeconds = 0
            complete()
        }
    }

    private func complete() {
        ticker?.invalidate()
        ticker = nil
        isRunning = false
        isPaused = false
        targetEndDate = nil

        clearPersistedState()
        clearPendingNotification()

        // 播放自选结束音效
        SoundManager.shared.playCompletionSound()

        // 触发持续弹窗
        onCompletion?()
    }

    // MARK: - 系统通知

    private func scheduleNotification(at targetDate: Date, durationSeconds: Int) {
        let content = UNMutableNotificationContent()
        content.title = "Time Drop"
        let m = durationSeconds / 60
        content.body = m > 0 ? "倒计时已完成（\(m) 分钟）" : "倒计时已完成"
        content.sound = .default

        let interval = targetDate.timeIntervalSinceNow
        guard interval > 0 else { return }

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(
            identifier: "timedrop.completion",
            content: content,
            trigger: trigger
        )

        clearPendingNotification()
        UNUserNotificationCenter.current().add(request)
    }

    private func clearPendingNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["timedrop.completion"]
        )
    }
}
