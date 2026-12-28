import AVFoundation
import UIKit
import os

/// 1つの音(高さ・長さ・波の形・大きさ・何秒後に鳴らすか)
private struct Tone {
    var active = false
    var start: Double = 0
    var length: Double = 0
    var frequency: Double = 0
    var volume: Double = 0
    var shape: Int = 0
}

/// 鳴らす音を入れておく棚。音を作る処理は別の流れで動くため、鍵をかけて使う
private final class ToneBank {
    private let count = 64
    private let tones: UnsafeMutablePointer<Tone>
    private let lock: UnsafeMutablePointer<os_unfair_lock>
    private var position: Double = 0
    private var renderedAt: Double = 0
    private let rate: Double

    init(rate: Double) {
        self.rate = rate
        tones = UnsafeMutablePointer<Tone>.allocate(capacity: 64)
        tones.initialize(repeating: Tone(), count: 64)
        lock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
    }

    deinit {
        tones.deinitialize(count: 64)
        tones.deallocate()
        lock.deinitialize(count: 1)
        lock.deallocate()
    }

    func add(frequency: Double, length: Double, shape: Int, volume: Double, delay: Double) {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        let passed = min(max(CACurrentMediaTime() - renderedAt, 0), 0.05)
        let start = position + (passed + delay) * rate
        var slot = 0
        var oldest = Double.greatestFiniteMagnitude
        for i in 0..<count {
            if !tones[i].active {
                slot = i
                break
            }
            if tones[i].start < oldest {
                oldest = tones[i].start
                slot = i
            }
        }
        tones[slot] = Tone(active: true, start: start, length: length * rate,
                           frequency: frequency, volume: volume, shape: shape)
    }

    func clear() {
        os_unfair_lock_lock(lock)
        for i in 0..<count { tones[i].active = false }
        os_unfair_lock_unlock(lock)
    }

    func render(_ out: UnsafeMutablePointer<Float>, frames: Int) {
        for n in 0..<frames { out[n] = 0 }
        os_unfair_lock_lock(lock)
        for i in 0..<count where tones[i].active {
            let tone = tones[i]
            if position >= tone.start + tone.length {
                tones[i].active = false
                continue
            }
            let step = tone.frequency / rate
            let fall = log(0.0001 / tone.volume) / tone.length
            for n in 0..<frames {
                let age = position + Double(n) - tone.start
                if age < 0 { continue }
                if age >= tone.length { break }
                let turns = age * step
                let phase = turns - floor(turns)
                var wave: Double
                switch tone.shape {
                case 1: wave = phase < 0.5 ? 1 : -1
                case 2: wave = 2 * phase - 1
                case 3: wave = sin(phase * 2 * Double.pi)
                default:
                    wave = 4 * phase
                    if phase >= 0.75 { wave -= 4 } else if phase >= 0.25 { wave = 2 - wave }
                }
                let attack = min(age / (rate * 0.002), 1)
                out[n] += Float(wave * tone.volume * exp(fall * age) * attack)
            }
        }
        position += Double(frames)
        renderedAt = CACurrentMediaTime()
        os_unfair_lock_unlock(lock)
        // 少し大きめにし、音が重なっても割れないように丸める
        for n in 0..<frames { out[n] = tanhf(out[n] * 1.6) }
    }
}

/// ゲームの音と音楽。着信・ほかのアプリ・イヤホンの抜き差しで止まっても、自分で鳴り直す
final class SoundPlayer: NSObject {
    static let shared = SoundPlayer()

    private var engine = AVAudioEngine()
    private var bank: ToneBank?
    private var observers: [NSObjectProtocol] = []
    private var lastTry: Double = 0
    private var inBackground = false

    override private init() {
        super.init()
        let center = NotificationCenter.default
        let watch: (Notification.Name, @escaping (Notification) -> Void) -> Void = { [weak self] name, work in
            let token = center.addObserver(forName: name, object: nil, queue: .main, using: work)
            self?.observers.append(token)
        }
        watch(AVAudioSession.interruptionNotification) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.ended.rawValue { self?.wake(force: true) }
        }
        watch(.AVAudioEngineConfigurationChange) { [weak self] _ in
            guard let self = self, !self.engine.isRunning else { return }
            self.rebuild()
        }
        watch(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in self?.rebuild() }
        watch(UIApplication.didBecomeActiveNotification) { [weak self] _ in
            self?.inBackground = false
            self?.wake(force: true)
        }
        watch(UIApplication.didEnterBackgroundNotification) { [weak self] _ in
            self?.inBackground = true
            self?.bank?.clear()
        }
    }

    /// 音の出口を開く。マナーモードでも鳴り、ほかのアプリの音楽は止めない
    func openSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setPreferredIOBufferDuration(0.01)
        try? session.setActive(true)
    }

    func start() {
        wake(force: true)
    }

    func play(_ body: [String: Any]) {
        func number(_ key: String, _ normal: Double) -> Double {
            (body[key] as? NSNumber)?.doubleValue ?? normal
        }
        let frequency = min(max(number("f", 440), 20), 8000)
        let length = min(max(number("d", 0.12), 0.01), 4)
        let volume = min(max(number("v", 0.1), 0.001), 0.5)
        let delay = min(max(number("t", 0), 0), 4)
        let shape: Int
        switch body["k"] as? String {
        case "square": shape = 1
        case "sawtooth": shape = 2
        case "sine": shape = 3
        default: shape = 0
        }
        wake(force: false)
        bank?.add(frequency: frequency, length: length, shape: shape, volume: volume, delay: delay)
    }

    /// 止まっていたら動かす。音を鳴らすたびに確かめる
    private func wake(force: Bool) {
        if inBackground { return }
        if !force && engine.isRunning && bank != nil { return }
        let now = CACurrentMediaTime()
        if !force && now - lastTry < 0.5 { return }
        lastTry = now
        openSession()
        if engine.isRunning && bank != nil { return }
        if bank == nil {
            build()
            return
        }
        do {
            try engine.start()
        } catch {
            build()
        }
    }

    private func rebuild() {
        bank = nil
        wake(force: true)
    }

    private func build() {
        engine.stop()
        engine = AVAudioEngine()
        let found = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let rate = found > 0 ? found : 48000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return }
        let tones = ToneBank(rate: rate)
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, list -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard let first = buffers.first, let data = first.mData else { return noErr }
            tones.render(data.assumingMemoryBound(to: Float.self), frames: Int(frameCount))
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do {
            try engine.start()
            bank = tones
        } catch {
            bank = nil
        }
    }
}
