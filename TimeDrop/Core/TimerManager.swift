import Foundation
import UserNotifications
import AppKit
import Observation

/// 单个倒计时条目模型
struct CountdownTimer: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var totalSeconds: Int
    var remainingSeconds: Int
    var isPaused: Bool
    var targetEndDate: Date?
    let createdAt: Date

    init(
        id: UUID = UUID(),
        totalSeconds: Int,
        remainingSeconds: Int,
        isPaused: Bool = false,
        targetEndDate: Date? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.totalSeconds = totalSeconds
        self.remainingSeconds = remainingSeconds
        self.isPaused = isPaused
        self.targetEndDate = targetEndDate
        self.createdAt = createdAt
    }

    /// 格式化剩余时间：>= 1小时显示 "H:MM:SS"，否则 "MM:SS"
    var formattedRemaining: String {
        let clamped = max(0, remainingSeconds)
        let h = clamped / 3600
        let m = (clamped % 3600) / 60
        let s = clamped % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        } else {
            return String(format: "%02d:%02d", m, s)
        }
    }

    /// 剩余进度 0.0 ~ 1.0
    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return Double(remainingSeconds) / Double(totalSeconds)
    }

    var notificationIdentifier: String {
        "timedrop.completion.\(id.uuidString)"
    }
}

@MainActor
@Observable
final class TimerManager {

    // MARK: - 持久化存储 Key

    private enum StorageKey {
        /// 多倒计时持久化数组（JSON）
        static let timersV2 = "timedrop.timers.v2"

        // 旧版单倒计时 Key（用于平滑迁移）
        static let legacyHasActiveTimer = "timedrop.hasActiveTimer"
        static let legacyTargetEndDate = "timedrop.targetEndDate"
        static let legacyTotalSeconds = "timedrop.totalSeconds"
        static let legacyIsPaused = "timedrop.isPaused"
        static let legacyPausedRemainingSeconds = "timedrop.pausedRemainingSeconds"
        static let legacyNotificationID = "timedrop.completion"
    }

    // MARK: - 公开状态

    /// 所有活跃倒计时（运行中 + 已暂停）
    private(set) var timers: [CountdownTimer] = []

    /// 倒计时完成时回调（由外部注入，触发持续弹窗）
    var onCompletion: ((CountdownTimer) -> Void)?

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

    var hasTimers: Bool { !timers.isEmpty }
    var activeCount: Int { timers.count }
    var hasRunningTimer: Bool { timers.contains { !$0.isPaused } }
    var hasPausedTimer: Bool { timers.contains { $0.isPaused } }
    var allPaused: Bool { !timers.isEmpty && timers.allSatisfy { $0.isPaused } }

    /// 按优先级排序：运行中在前（最快到期优先），已暂停在后（剩余最短优先）
    var sortedTimers: [CountdownTimer] {
        timers.sorted { lhs, rhs in
            if lhs.isPaused != rhs.isPaused {
                return !lhs.isPaused
            }
            if lhs.remainingSeconds != rhs.remainingSeconds {
                return lhs.remainingSeconds < rhs.remainingSeconds
            }
            return lhs.createdAt < rhs.createdAt
        }
    }

    /// 状态栏主展示的倒计时（最快到期的运行中倒计时；若全部暂停则取剩余最短者）
    var primaryTimer: CountdownTimer? {
        sortedTimers.first
    }

    /// 状态栏显示主时间字符串
    var statusBarDisplayString: String {
        primaryTimer?.formattedRemaining ?? ""
    }

    /// 除主倒计时外剩余的倒计时数量（用于展示 "+N"）
    var additionalTimerCount: Int {
        max(0, timers.count - 1)
    }

    // MARK: - 新增与单个倒计时控制

    /// 新增并启动一个倒计时（追加模式，不覆盖已有倒计时）
    @discardableResult
    func start(duration seconds: Int) -> CountdownTimer? {
        guard seconds > 0 else { return nil }

        let now = Date()
        let endDate = now.addingTimeInterval(Double(seconds))
        let timer = CountdownTimer(
            totalSeconds: seconds,
            remainingSeconds: seconds,
            isPaused: false,
            targetEndDate: endDate,
            createdAt: now
        )

        timers.append(timer)
        persistState()
        scheduleNotification(for: timer)
        ensureTickerState()
        return timer
    }

    func pause(id: UUID) {
        guard let index = timers.firstIndex(where: { $0.id == id }),
              !timers[index].isPaused else { return }

        var item = timers[index]
        if let target = item.targetEndDate {
            let diff = Int(ceil(target.timeIntervalSinceNow))
            item.remainingSeconds = max(1, diff)
        }
        item.isPaused = true
        item.targetEndDate = nil
        timers[index] = item

        clearPendingNotification(for: item.id)
        persistState()
        ensureTickerState()
    }

    func resume(id: UUID) {
        guard let index = timers.firstIndex(where: { $0.id == id }),
              timers[index].isPaused,
              timers[index].remainingSeconds > 0 else { return }

        var item = timers[index]
        item.isPaused = false
        item.targetEndDate = Date().addingTimeInterval(Double(item.remainingSeconds))
        timers[index] = item

        scheduleNotification(for: item)
        persistState()
        ensureTickerState()
    }

    func togglePause(id: UUID) {
        guard let item = timers.first(where: { $0.id == id }) else { return }
        if item.isPaused {
            resume(id: id)
        } else {
            pause(id: id)
        }
    }

    func cancel(id: UUID) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        timers.remove(at: index)

        clearPendingNotification(for: id)
        persistState()
        ensureTickerState()
    }

    func addTime(id: UUID, seconds: Int) {
        guard seconds > 0,
              let index = timers.firstIndex(where: { $0.id == id }) else { return }

        var item = timers[index]
        let maxSecs = DragDistanceMapper.maxSeconds

        if !item.isPaused, let target = item.targetEndDate {
            let currentRemaining = max(0, Int(ceil(target.timeIntervalSinceNow)))
            item.remainingSeconds = min(currentRemaining + seconds, maxSecs)
            item.totalSeconds = max(item.totalSeconds, item.remainingSeconds)
            item.targetEndDate = Date().addingTimeInterval(Double(item.remainingSeconds))
            scheduleNotification(for: item)
        } else {
            item.remainingSeconds = min(item.remainingSeconds + seconds, maxSecs)
            item.totalSeconds = max(item.totalSeconds, item.remainingSeconds)
        }

        timers[index] = item
        persistState()
    }

    // MARK: - 批量控制

    func pauseAll() {
        var changed = false
        for index in timers.indices where !timers[index].isPaused {
            var item = timers[index]
            if let target = item.targetEndDate {
                let diff = Int(ceil(target.timeIntervalSinceNow))
                item.remainingSeconds = max(1, diff)
            }
            item.isPaused = true
            item.targetEndDate = nil
            timers[index] = item
            clearPendingNotification(for: item.id)
            changed = true
        }
        guard changed else { return }
        persistState()
        ensureTickerState()
    }

    func resumeAll() {
        var changed = false
        let now = Date()
        for index in timers.indices where timers[index].isPaused && timers[index].remainingSeconds > 0 {
            var item = timers[index]
            item.isPaused = false
            item.targetEndDate = now.addingTimeInterval(Double(item.remainingSeconds))
            timers[index] = item
            scheduleNotification(for: item)
            changed = true
        }
        guard changed else { return }
        persistState()
        ensureTickerState()
    }

    func cancelAll() {
        let ids = timers.map { $0.notificationIdentifier } + [StorageKey.legacyNotificationID]
        timers.removeAll()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        persistState()
        ensureTickerState()
    }

    // MARK: - 状态持久化与自然时间恢复

    private func persistState() {
        let defaults = UserDefaults.standard
        if timers.isEmpty {
            defaults.removeObject(forKey: StorageKey.timersV2)
            return
        }
        if let data = try? JSONEncoder().encode(timers) {
            defaults.set(data, forKey: StorageKey.timersV2)
        }
    }

    private func clearLegacyState() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: StorageKey.legacyHasActiveTimer)
        defaults.removeObject(forKey: StorageKey.legacyTargetEndDate)
        defaults.removeObject(forKey: StorageKey.legacyTotalSeconds)
        defaults.removeObject(forKey: StorageKey.legacyIsPaused)
        defaults.removeObject(forKey: StorageKey.legacyPausedRemainingSeconds)
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [StorageKey.legacyNotificationID]
        )
    }

    /// 应用启动时恢复自然时间倒计时（支持从旧版单倒计时平滑迁移）
    func restoreState() {
        let defaults = UserDefaults.standard
        var loaded: [CountdownTimer] = []

        if let data = defaults.data(forKey: StorageKey.timersV2),
           let decoded = try? JSONDecoder().decode([CountdownTimer].self, from: data) {
            loaded = decoded
        } else if defaults.bool(forKey: StorageKey.legacyHasActiveTimer) {
            // 平滑迁移旧版单倒计时状态
            let savedTotal = defaults.integer(forKey: StorageKey.legacyTotalSeconds)
            if savedTotal > 0 {
                let paused = defaults.bool(forKey: StorageKey.legacyIsPaused)
                if paused {
                    let savedRemaining = max(1, defaults.integer(forKey: StorageKey.legacyPausedRemainingSeconds))
                    loaded = [CountdownTimer(
                        totalSeconds: savedTotal,
                        remainingSeconds: savedRemaining,
                        isPaused: true,
                        targetEndDate: nil
                    )]
                } else {
                    let endTimestamp = defaults.double(forKey: StorageKey.legacyTargetEndDate)
                    if endTimestamp > 0 {
                        let endDate = Date(timeIntervalSince1970: endTimestamp)
                        let diff = Int(ceil(endDate.timeIntervalSinceNow))
                        loaded = [CountdownTimer(
                            totalSeconds: savedTotal,
                            remainingSeconds: max(0, diff),
                            isPaused: false,
                            targetEndDate: endDate
                        )]
                    }
                }
            }
            clearLegacyState()
        }

        guard !loaded.isEmpty else { return }

        var active: [CountdownTimer] = []
        var expired: [CountdownTimer] = []

        for var item in loaded {
            guard item.totalSeconds > 0 else { continue }
            if item.isPaused {
                item.remainingSeconds = max(1, item.remainingSeconds)
                item.targetEndDate = nil
                active.append(item)
            } else if let target = item.targetEndDate {
                let diff = Int(ceil(target.timeIntervalSinceNow))
                if diff > 0 {
                    item.remainingSeconds = diff
                    active.append(item)
                } else {
                    item.remainingSeconds = 0
                    clearPendingNotification(for: item.id)
                    expired.append(item)
                }
            }
        }

        timers = active
        persistState()
        ensureTickerState()

        if !expired.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self else { return }
                SoundManager.shared.playCompletionSound()
                for finished in expired {
                    self.onCompletion?(finished)
                }
            }
        }
    }

    // MARK: - 心跳与自然时间校准

    private func ensureTickerState() {
        if hasRunningTimer {
            if ticker == nil {
                scheduleTicker()
            }
        } else {
            ticker?.invalidate()
            ticker = nil
        }
    }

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
        guard hasRunningTimer else {
            ensureTickerState()
            return
        }

        var updated: [CountdownTimer] = []
        var completed: [CountdownTimer] = []
        var didChange = false

        for var item in timers {
            if item.isPaused {
                updated.append(item)
                continue
            }
            guard let target = item.targetEndDate else {
                updated.append(item)
                continue
            }

            let diff = Int(ceil(target.timeIntervalSinceNow))
            if diff > 0 {
                if item.remainingSeconds != diff {
                    item.remainingSeconds = diff
                    didChange = true
                }
                updated.append(item)
            } else {
                item.remainingSeconds = 0
                completed.append(item)
                didChange = true
            }
        }

        if didChange {
            timers = updated
        }

        if !completed.isEmpty {
            for finished in completed {
                clearPendingNotification(for: finished.id)
            }
            persistState()
            ensureTickerState()

            // 同一时刻多个倒计时到期只播放一次音效，避免音频叠加
            SoundManager.shared.playCompletionSound()
            for finished in completed {
                onCompletion?(finished)
            }
        }
    }

    // MARK: - 系统通知

    private func scheduleNotification(for timer: CountdownTimer) {
        guard let targetDate = timer.targetEndDate else { return }
        let interval = targetDate.timeIntervalSinceNow
        guard interval > 0 else { return }

        let content = UNMutableNotificationContent()
        content.title = "TimeDrop"
        let m = timer.totalSeconds / 60
        content.body = L10n.notificationFinished(minutes: m)
        // 倒计时结束时由 SoundManager 播放自选高质感音效，系统通知本身静音避免双重发声与打架
        content.sound = nil

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(
            identifier: timer.notificationIdentifier,
            content: content,
            trigger: trigger
        )

        clearPendingNotification(for: timer.id)
        UNUserNotificationCenter.current().add(request)
    }

    private func clearPendingNotification(for id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["timedrop.completion.\(id.uuidString)"]
        )
    }
}
