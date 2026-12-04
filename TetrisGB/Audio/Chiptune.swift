import AVFoundation
import Foundation

/// 8-bit 音频合成器：方波音源，离线渲染成 PCM 缓冲后循环播放。
/// 旋律为俄罗斯民歌《Korobeiniki》（公有领域），采用接近掌机的方波音色。
final class Chiptune {
    static let shared = Chiptune()

    enum SFX {
        case lock
        case clear(Int)
        case levelUp
        case gameOver
        case win
    }

    var musicEnabled = false {
        didSet {
            guard musicEnabled != oldValue else { return }
            if musicEnabled {
                startMusic()
            } else {
                stopMusic()
            }
        }
    }

    private let audioEngine = AVAudioEngine()
    private let musicNode = AVAudioPlayerNode()
    private let sfxNode = AVAudioPlayerNode()
    private let sampleRate: Double = 44_100
    private var format: AVAudioFormat?
    private var musicBuffer: AVAudioPCMBuffer?
    private var sfxCache: [String: AVAudioPCMBuffer] = [:]
    private var isConfigured = false
    private var musicScheduled = false

    // 后台离线渲染的结果。只做纯 PCM 计算，不碰 AVAudioEngine；
    // 主线程按需「取走」，取不到就走原来的同步合成路径，预热失败不会导致静音。
    private let prewarmLock = NSLock()
    private var prewarmStarted = false
    private var prewarmedMusic: AVAudioPCMBuffer?
    private var prewarmedSFX: [String: AVAudioPCMBuffer] = [:]

    private init() {}

    // MARK: - 生命周期

    /// 提前在后台把音乐循环和音效渲染好。首次开局原本要在主线程同步算
    /// 约 56 万个采样（`tanh` 逐样本），会卡住首帧；预热后开局直接取缓存。
    func prewarm() {
        guard !prewarmStarted else { return }
        prewarmStarted = true
        DispatchQueue.global(qos: .utility).async {
            // 单例常驻，不捕获 self；这里只调用纯计算方法和独立的 format
            let synth = Chiptune.shared
            guard let format = AVAudioFormat(standardFormatWithSampleRate: synth.sampleRate, channels: 1) else { return }
            let music = synth.makeBuffer(from: synth.renderMusicSamples(), using: format)
            var effects: [String: AVAudioPCMBuffer] = [:]
            for sfx in Chiptune.allSFX {
                let key = Chiptune.key(for: sfx)
                if let buffer = synth.makeBuffer(from: synth.renderSFXSamples(for: sfx), using: format) {
                    effects[key] = buffer
                }
            }
            synth.prewarmLock.lock()
            synth.prewarmedMusic = music
            synth.prewarmedSFX = effects
            synth.prewarmLock.unlock()
        }
    }

    private func takePrewarmedMusic() -> AVAudioPCMBuffer? {
        prewarmLock.lock()
        defer { prewarmLock.unlock() }
        let buffer = prewarmedMusic
        prewarmedMusic = nil
        return buffer
    }

    private func takePrewarmedSFX(_ key: String) -> AVAudioPCMBuffer? {
        prewarmLock.lock()
        defer { prewarmLock.unlock() }
        return prewarmedSFX.removeValue(forKey: key)
    }

    // MARK: - 系统版本兼容封装
    //
    // iOS 27 起 AVAudioEngine.connect(_:to:format:) 与 AVAudioPlayerNode.play()
    // 被标记弃用，替代 API（connectNode(_:to:format:) / playAudio()）是 iOS 27+ 才有的。
    // 工程部署目标是 iOS 17，因此按可用性分支：新系统走新 API，旧系统走老 API。
    // 老 API 在 iOS 27 上已经不会再被调用，用 #available 包住后编译器不再告警。

    private func connect(_ node: AVAudioNode, format: AVAudioFormat) {
        let destination = audioEngine.mainMixerNode
        if #available(iOS 27.0, *) {
            do {
                try audioEngine.connectNode(node, to: destination, format: format)
            } catch {
                // 连接失败时引擎启动会抛错，走 isConfigured = false 的回退分支
            }
        } else {
            audioEngine.connect(node, to: destination, format: format)
        }
    }

    private func startPlayback(_ node: AVAudioPlayerNode) {
        if #available(iOS 27.0, *) {
            try? node.playAudio()
        } else {
            node.play()
        }
    }

    private func configureIfNeeded() {
        guard !isConfigured else { return }
        isConfigured = true

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        guard let mono = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        format = mono
        audioEngine.attach(musicNode)
        audioEngine.attach(sfxNode)
        connect(musicNode, format: mono)
        connect(sfxNode, format: mono)
        audioEngine.mainMixerNode.outputVolume = 0.9
        do {
            try audioEngine.start()
        } catch {
            isConfigured = false
        }
    }

    func startMusic() {
        configureIfNeeded()
        guard isConfigured, let buffer = musicLoopBuffer() else { return }
        if !audioEngine.isRunning {
            try? audioEngine.start()
        }
        if !musicScheduled {
            musicNode.scheduleBuffer(buffer, at: nil, options: .loops)
            musicScheduled = true
        }
        if !musicNode.isPlaying {
            startPlayback(musicNode)
        }
    }

    func stopMusic() {
        musicNode.stop()
        musicScheduled = false
    }

    func play(_ sfx: SFX) {
        configureIfNeeded()
        guard isConfigured, let buffer = buffer(for: sfx) else { return }
        if !audioEngine.isRunning {
            try? audioEngine.start()
        }
        sfxNode.stop()
        sfxNode.scheduleBuffer(buffer, at: nil, options: .interrupts)
        startPlayback(sfxNode)
    }

    // MARK: - 合成

    private func midiToFreq(_ midi: Int) -> Double {
        440.0 * pow(2.0, (Double(midi) - 69) / 12.0)
    }

    private func envelope(at time: Double, duration: Double) -> Float {
        let attack = 0.005
        let release = 0.028
        if time < attack { return Float(time / attack) }
        if time > duration - release {
            return Float(max(0, (duration - time) / release)) * 0.85
        }
        // 轻微衰减，模拟掌机音符的短促感
        let decay = 1.0 - 0.18 * min(1.0, (time - attack) / 0.09)
        return Float(decay)
    }

    private func addTone(into samples: inout [Float], midi: Int, start: Double, duration: Double, amp: Float, duty: Double) {
        guard duration > 0, midi > 0 else { return }
        let freq = midiToFreq(midi)
        let startIndex = Int(start * sampleRate)
        let frameCount = Int(duration * sampleRate)
        guard frameCount > 0 else { return }
        var phase = 0.0
        let increment = freq / sampleRate
        for i in 0..<frameCount {
            let index = startIndex + i
            guard index >= 0, index < samples.count else { break }
            let t = Double(i) / sampleRate
            let value: Float = phase < duty ? 1.0 : -1.0
            samples[index] += value * amp * envelope(at: t, duration: duration)
            phase += increment
            if phase >= 1 { phase -= 1 }
        }
    }

    private func makeBuffer(from samples: [Float], using format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        for i in 0..<samples.count {
            channel[i] = tanh(samples[i] * 1.15)
        }
        return buffer
    }

    private func makeBuffer(from samples: [Float]) -> AVAudioPCMBuffer? {
        guard let format else { return nil }
        return makeBuffer(from: samples, using: format)
    }

    /// 《Korobeiniki》A 段 8 小节，150 BPM，4/4 拍。
    /// 纯 PCM 计算，不读取可变共享状态，因此可以在后台线程跑。
    private func renderMusicSamples() -> [Float] {
        let bpm = 150.0
        let beat = 60.0 / bpm
        let totalBeats = 32.0
        let total = totalBeats * beat
        var samples = [Float](repeating: 0, count: Int(total * sampleRate))

        // (MIDI 音高, 时值/拍)，0 表示休止
        let melody: [(Int, Double)] = [
            // 第 1 小节
            (76, 1.0), (71, 0.5), (72, 0.5), (74, 1.0), (72, 0.5), (71, 0.5),
            // 第 2 小节
            (69, 1.0), (69, 0.5), (72, 0.5), (76, 1.0), (74, 0.5), (72, 0.5),
            // 第 3 小节
            (71, 1.5), (72, 0.5), (74, 1.0), (76, 1.0),
            // 第 4 小节
            (72, 1.0), (69, 1.0), (69, 1.0), (0, 1.0),
            // 第 5 小节
            (74, 1.5), (77, 0.5), (81, 1.0), (79, 0.5), (77, 0.5),
            // 第 6 小节
            (76, 1.5), (72, 0.5), (76, 1.0), (74, 0.5), (72, 0.5),
            // 第 7 小节
            (71, 1.0), (71, 0.5), (72, 0.5), (74, 1.0), (76, 1.0),
            // 第 8 小节
            (72, 1.0), (69, 1.0), (69, 1.5), (0, 0.5)
        ]

        var cursor = 0.0
        for (midi, beats) in melody {
            let duration = beats * beat
            if midi > 0 {
                addTone(into: &samples, midi: midi, start: cursor, duration: duration * 0.92, amp: 0.19, duty: 0.5)
            }
            cursor += duration
        }

        // 低音声部：每小节根音 + 五度，八分音符脉冲
        let bassRoots = [40, 45, 40, 45, 38, 36, 35, 45]   // E2 A2 E2 A2 D2 C2 B1 A2
        for (bar, root) in bassRoots.enumerated() {
            let barStart = Double(bar) * 4.0 * beat
            for step in 0..<8 {
                let note = (step % 2 == 0) ? root : root + 7
                let start = barStart + Double(step) * 0.5 * beat
                addTone(into: &samples, midi: note, start: start, duration: 0.5 * beat * 0.8, amp: 0.13, duty: 0.25)
            }
        }

        return samples
    }

    /// 优先用后台预热好的 buffer；没预热完就回退到原来的同步合成，保证不会静音。
    private func musicLoopBuffer() -> AVAudioPCMBuffer? {
        if let musicBuffer { return musicBuffer }
        if let prewarmed = takePrewarmedMusic() {
            musicBuffer = prewarmed
            return prewarmed
        }
        guard format != nil else { return nil }
        musicBuffer = makeBuffer(from: renderMusicSamples())
        return musicBuffer
    }

    private static let allSFX: [SFX] = [
        .lock, .clear(1), .clear(2), .clear(3), .clear(4), .levelUp, .gameOver, .win
    ]

    private static func key(for sfx: SFX) -> String {
        switch sfx {
        case .lock: return "lock"
        case .clear(let n): return "clear\(n)"
        case .levelUp: return "level"
        case .gameOver: return "over"
        case .win: return "win"
        }
    }

    private func buffer(for sfx: SFX) -> AVAudioPCMBuffer? {
        let key = Self.key(for: sfx)
        if let cached = sfxCache[key] { return cached }
        if let prewarmed = takePrewarmedSFX(key) {
            sfxCache[key] = prewarmed
            return prewarmed
        }
        guard let buffer = makeBuffer(from: renderSFXSamples(for: sfx)) else { return nil }
        sfxCache[key] = buffer
        return buffer
    }

    /// 纯 PCM 计算：不读取可变共享状态，可在后台线程跑
    private func renderSFXSamples(for sfx: SFX) -> [Float] {
        var samples: [Float] = []
        switch sfx {
        case .lock:
            samples = [Float](repeating: 0, count: Int(0.055 * sampleRate))
            addTone(into: &samples, midi: 45, start: 0, duration: 0.05, amp: 0.16, duty: 0.5)
        case .clear(let count):
            let notes = count >= 4 ? [76, 81, 84, 88, 91] : [76, 81, 84]
            samples = [Float](repeating: 0, count: Int(0.4 * sampleRate))
            for (i, note) in notes.enumerated() {
                addTone(into: &samples, midi: note, start: Double(i) * 0.055, duration: 0.1, amp: 0.17, duty: 0.5)
            }
        case .levelUp:
            samples = [Float](repeating: 0, count: Int(0.36 * sampleRate))
            for (i, note) in [72, 76, 79, 84].enumerated() {
                addTone(into: &samples, midi: note, start: Double(i) * 0.075, duration: 0.14, amp: 0.16, duty: 0.5)
            }
        case .gameOver:
            samples = [Float](repeating: 0, count: Int(0.95 * sampleRate))
            for (i, note) in [69, 65, 62, 57].enumerated() {
                addTone(into: &samples, midi: note, start: Double(i) * 0.17, duration: 0.24, amp: 0.17, duty: 0.5)
            }
        case .win:
            samples = [Float](repeating: 0, count: Int(1.1 * sampleRate))
            for (i, note) in [72, 76, 79, 84, 88].enumerated() {
                addTone(into: &samples, midi: note, start: Double(i) * 0.11, duration: 0.26, amp: 0.16, duty: 0.5)
            }
        }

        return samples
    }
}
