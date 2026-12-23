import AppKit
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    var statusBarController: StatusBarController?
    let timerManager = TimerManager()
    let completionWindowController = CompletionWindowController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 纯状态栏 App，隐藏 Dock 图标
        NSApp.setActivationPolicy(.accessory)

        // 应用用户保存的外观模式（默认跟随系统）
        AppAppearanceMode.applyCurrent()

        // 预热音效管理器与合成器
        _ = SoundManager.shared

        // 请求通知权限
        requestNotificationPermission()

        // 注入完成回调 → 触发持续弹窗（在状态栏图标正下方居中弹出，支持多倒计时并发提醒）
        timerManager.onCompletion = { [weak self] finishedTimer in
            guard let self else { return }
            let anchor = self.statusBarController?.getAnchorScreenPoint()
            self.completionWindowController.show(
                timerID: finishedTimer.id,
                totalSeconds: finishedTimer.totalSeconds,
                anchorScreenPoint: anchor
            )
        }

        // 初始化状态栏控制器
        statusBarController = StatusBarController(timerManager: timerManager)

        // 恢复之前进行中的自然时间倒计时（或触发已到期的完成弹窗）
        timerManager.restoreState()
        statusBarController?.updateAppearance()

        if CommandLine.arguments.contains("--open-settings") {
            SettingsWindowController.shared.show()
        }

        if CommandLine.arguments.contains("--open-menu") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.statusBarController?.showContextMenu()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindowController.shared.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        // 关闭或重启 App 时不打断计时器，保留状态与自然时间同步
    }

    @objc func openPreferences(_ sender: Any? = nil) {
        SettingsWindowController.shared.show()
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge]
        ) { granted, error in
            if let error {
                print("通知权限请求失败: \(error.localizedDescription)")
            }
        }
    }
}
