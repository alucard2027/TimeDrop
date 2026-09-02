import SwiftUI

@main
struct TimeDropApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // 无主窗口 - 纯状态栏 App
        Settings {
            EmptyView()
        }
    }
}

