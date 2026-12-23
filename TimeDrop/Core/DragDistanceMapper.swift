import CoreGraphics
import Foundation

/// 将拖拽像素距离映射为倒计时秒数（最长 12 小时）
enum DragDistanceMapper {

    /// 死区：小于此距离视为取消
    static let cancelThreshold: CGFloat = 25.0

    /// 最大拖拽距离（对应 12 小时）
    static let maxDistance: CGFloat = 900.0

    /// 第一段（1~15 分钟）分割点像素距离（超大行程，微调极度精准）
    static let firstSegmentMaxDistance: CGFloat = 300.0

    /// 第二段（15~60 分钟）分割点像素距离
    static let secondSegmentMaxDistance: CGFloat = 550.0

    /// 最大时长（秒）：12 小时
    static let maxSeconds: Int = 12 * 60 * 60

    // MARK: - 核心映射

    /// 像素距离 → 分钟数（浮点，未吸附）
    static func minutes(fromPixels px: CGFloat) -> Double {
        guard px >= cancelThreshold else { return 0 }

        let clampedPx = min(px, maxDistance)

        if clampedPx <= firstSegmentMaxDistance {
            // 第一段：25~300px → 1~15 分钟（超宽裕精细控制，每 ~19.6px = 1 分钟）
            let ratio = Double(clampedPx - cancelThreshold) / Double(firstSegmentMaxDistance - cancelThreshold)
            return 1.0 + ratio * 14.0 // 1 min ~ 15 min
        } else if clampedPx <= secondSegmentMaxDistance {
            // 第二段：300~550px → 15~60 分钟（每 ~5.5px = 1 分钟）
            let ratio = Double(clampedPx - firstSegmentMaxDistance) / Double(secondSegmentMaxDistance - firstSegmentMaxDistance)
            return 15.0 + ratio * 45.0 // 15 min ~ 60 min
        } else {
            // 第三段：550~900px → 60~720 分钟 (1 小时 ~ 12 小时)
            let ratio = Double(clampedPx - secondSegmentMaxDistance) / Double(maxDistance - secondSegmentMaxDistance)
            return 60.0 + ratio * 660.0 // 1h ~ 12h
        }
    }

    /// 像素距离 → 吸附后的秒数
    ///   < 60 分钟：吸附到 1 分钟整
    ///   1 ~ 3 小时：吸附到 5 分钟
    ///   3 ~ 12 小时：吸附到 15 分钟
    static func seconds(fromPixels px: CGFloat) -> Int {
        let rawMinutes = minutes(fromPixels: px)
        guard rawMinutes > 0 else { return 0 }

        let snapped: Int
        if rawMinutes < 60 {
            snapped = max(1, Int(rawMinutes.rounded()))
        } else if rawMinutes < 180 {
            // 1 ~ 3 小时：吸附到 5 分钟
            let rounded5 = (Int(rawMinutes.rounded()) / 5) * 5
            snapped = max(60, rounded5)
        } else {
            // 3 ~ 12 小时：吸附到 15 分钟
            let rounded15 = (Int(rawMinutes.rounded()) / 15) * 15
            snapped = max(180, rounded15)
        }

        return min(snapped * 60, maxSeconds)
    }

    /// 像素距离 → UI 显示字符串
    @MainActor
    static func displayString(fromPixels px: CGFloat) -> String {
        guard px >= cancelThreshold else { return "" }
        let secs = seconds(fromPixels: px)
        return formatDuration(seconds: secs)
    }

    /// 将秒数格式化为人类可读字符串（如 "5 分钟" / "5 min"、"1 小时 30 分钟" / "1 hr 30 min"）
    @MainActor
    static func formatDuration(seconds secs: Int) -> String {
        let totalMins = secs / 60
        let hours = totalMins / 60
        let mins = totalMins % 60
        return L10n.formatDuration(hours: hours, mins: mins)
    }

    /// 计算倒计时结束的具体时刻字符串（如 "将在 18:30 提醒" / "Ends at 18:30"）
    @MainActor
    static func targetTimeString(fromPixels px: CGFloat) -> String {
        guard px >= cancelThreshold else { return L10n.pullToSetTime }
        let secs = seconds(fromPixels: px)
        guard secs > 0 else { return "" }
        
        let targetDate = Date().addingTimeInterval(TimeInterval(secs))
        let formatter = DateFormatter()
        // 固定 POSIX 区域，避免中文 12 小时制系统下出现 "Ends at 晚上8:54" 混排
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return L10n.endsAt(time: formatter.string(from: targetDate))
    }

    /// 进度比例 0.0~1.0（用于绘制）
    static func progress(fromPixels px: CGFloat) -> Double {
        guard px >= cancelThreshold else { return 0 }
        return min(Double(px - cancelThreshold) / Double(maxDistance - cancelThreshold), 1.0)
    }
}
