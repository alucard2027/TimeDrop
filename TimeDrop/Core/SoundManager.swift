import Foundation
import AppKit
import AVFoundation

// MARK: - 音效枚举定义

enum PullSoundEffect: String, CaseIterable, Identifiable {
    case clockwork = "clockwork"
    case bubble = "bubble"
    case tick = "tick"
    case mute = "mute"

    var id: String { rawValue }

    @MainActor
    var displayName: String {
        switch self {
        case .clockwork: return L10n.pullSoundClockwork
        case .bubble: return L10n.pullSoundBubble
        case .tick: return L10n.pullSoundTick
        case .mute: return L10n.soundMute
        }
    }

    var iconName: String {
        switch self {
        case .clockwork: return "gearshape.2.fill"
        case .bubble: return "bubbles.and.sparkles.fill"
        case .tick: return "metronome.fill"
        case .mute: return "speaker.slash.fill"
        }
    }
}

enum CompletionSoundEffect: String, CaseIterable, Identifiable {
    case glass = "glass"
    case ping = "ping"
    case hero = "hero"
    case bottle = "bottle"
    case mute = "mute"

    var id: String { rawValue }

    @MainActor
    var displayName: String {
        switch self {
        case .glass: return L10n.completionSoundGlass
        case .ping: return L10n.completionSoundPing
        case .hero: return L10n.completionSoundHero
        case .bottle: return L10n.completionSoundBottle
        case .mute: return L10n.soundMute
        }
    }

    var iconName: String {
        switch self {
        case .glass: return "bell.fill"
        case .ping: return "waveform"
        case .hero: return "sparkles"
        case .bottle: return "wind"
        case .mute: return "speaker.slash.fill"
        }
    }
}

// MARK: - 全局音效管理器

@MainActor
final class SoundManager: NSObject {

    static let shared = SoundManager()

    // MARK: - 用户偏好持久化

    var pullSound: PullSoundEffect {
        get {
            let saved = UserDefaults.standard.string(forKey: "timedrop.pullSound") ?? PullSoundEffect.clockwork.rawValue
            return PullSoundEffect(rawValue: saved) ?? .clockwork
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "timedrop.pullSound")
        }
    }

    var completionSound: CompletionSoundEffect {
        get {
            let saved = UserDefaults.standard.string(forKey: "timedrop.completionSound") ?? CompletionSoundEffect.glass.rawValue
            return CompletionSoundEffect(rawValue: saved) ?? .glass
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "timedrop.completionSound")
        }
    }

    private var lastPullSoundDistance: CGFloat = 0
    private var clockworkPlayer: AVAudioPlayer?
    private var soundCache: [String: NSSound] = [:]

    private override init() {
        super.init()
        setupSynthesizedSounds()
        preloadSystemSounds()
    }

    // MARK: - 预热并缓存系统音效（消除首次点击与选择动画中的 I/O 顿挫）

    private func preloadSystemSounds() {
        let soundNames = ["Pop", "Tink", "Glass", "Ping", "Hero", "Bottle"]
        for name in soundNames {
            if let sound = NSSound(named: name) {
                soundCache[name] = sound
            }
        }
    }

    // MARK: - 机械发条音效合成器

    private func setupSynthesizedSounds() {
        let wavData = Self.createClockworkWavData()
        do {
            let player = try AVAudioPlayer(data: wavData)
            player.prepareToPlay()
            player.volume = 0.85
            self.clockworkPlayer = player
        } catch {
            print("初始化发条音效失败: \(error)")
        }
    }

    /// 生成清脆机械齿轮/发条咔哒声（无需外部音频文件）
    private static func createClockworkWavData() -> Data {
        let sampleRate: Double = 44100
        let duration: Double = 0.016 // 16毫秒清脆微齿轮撞击
        let numSamples = Int(sampleRate * duration)
        var samples = [Int16]()

        for i in 0..<numSamples {
            let t = Double(i) / sampleRate
            let decay = exp(-t * 280.0) // 快速指数衰减
            let tone = sin(2.0 * .pi * 3400.0 * t) * 0.65 + sin(2.0 * .pi * 6800.0 * t) * 0.35
            let clickNoise = Double.random(in: -1.0...1.0) * 0.25 * exp(-t * 500.0)
            let floatSample = (tone + clickNoise) * decay * 0.85
            let clamped = max(-1.0, min(1.0, floatSample))
            let sample = Int16(clamped * 32760.0)
            samples.append(sample)
        }

        var data = Data()
        // RIFF header
        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        let fileSize = UInt32(36 + numSamples * 2)
        data.append(contentsOf: withUnsafeBytes(of: fileSize) { Array($0) })
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
        // fmt chunk
        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        let subChunk1Size: UInt32 = 16
        data.append(contentsOf: withUnsafeBytes(of: subChunk1Size) { Array($0) })
        let audioFormat: UInt16 = 1 // PCM
        data.append(contentsOf: withUnsafeBytes(of: audioFormat) { Array($0) })
        let numChannels: UInt16 = 1 // Mono
        data.append(contentsOf: withUnsafeBytes(of: numChannels) { Array($0) })
        let sRate = UInt32(sampleRate)
        data.append(contentsOf: withUnsafeBytes(of: sRate) { Array($0) })
        let byteRate = UInt32(sampleRate * 2)
        data.append(contentsOf: withUnsafeBytes(of: byteRate) { Array($0) })
        let blockAlign: UInt16 = 2
        data.append(contentsOf: withUnsafeBytes(of: blockAlign) { Array($0) })
        let bitsPerSample: UInt16 = 16
        data.append(contentsOf: withUnsafeBytes(of: bitsPerSample) { Array($0) })
        // data chunk
        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        let dataSize = UInt32(numSamples * 2)
        data.append(contentsOf: withUnsafeBytes(of: dataSize) { Array($0) })
        for sample in samples {
            data.append(contentsOf: withUnsafeBytes(of: sample) { Array($0) })
        }
        return data
    }

    // MARK: - 播放控制

    func handleDragDisplacement(distance: CGFloat) {
        guard pullSound != .mute else { return }

        // 每拖拽位移 ~12px 触发一次发条顿挫
        let step: CGFloat = 12.0
        if abs(distance - lastPullSoundDistance) >= step {
            lastPullSoundDistance = distance
            playPullEffect(pullSound)
        }
    }

    func resetDragSoundTracking() {
        lastPullSoundDistance = 0
    }

    private func playCachedSound(_ name: String) {
        if let sound = soundCache[name] {
            sound.stop()
            sound.play()
        } else if let sound = NSSound(named: name) {
            soundCache[name] = sound
            sound.play()
        }
    }

    private func playPullEffect(_ effect: PullSoundEffect) {
        switch effect {
        case .clockwork:
            if let player = clockworkPlayer {
                player.currentTime = 0
                player.play()
            } else {
                playCachedSound("Tink")
            }
        case .bubble:
            playCachedSound("Pop")
        case .tick:
            playCachedSound("Tink")
        case .mute:
            break
        }
    }

    func playCompletionSound() {
        guard completionSound != .mute else { return }
        playCompletionEffect(completionSound)
    }

    private func playCompletionEffect(_ effect: CompletionSoundEffect) {
        switch effect {
        case .glass:
            playCachedSound("Glass")
        case .ping:
            playCachedSound("Ping")
        case .hero:
            playCachedSound("Hero")
        case .bottle:
            playCachedSound("Bottle")
        case .mute:
            break
        }
    }

    // MARK: - 偏好设置面板试听

    func preview(pullEffect: PullSoundEffect) {
        playPullEffect(pullEffect)
    }

    func preview(completionEffect: CompletionSoundEffect) {
        playCompletionEffect(completionEffect)
    }
}
