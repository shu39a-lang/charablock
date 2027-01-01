import AVFoundation

enum Speaker {
    /// 消音のスイッチが入っていても鳴るようにする
    static func open() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default)
        try? s.setActive(true)
    }
    /// ビデオをとる前。鳴らすだけの状態のままだと、声をとれない
    static func record() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker])
        try? s.setActive(true)
    }
    static var volume: Float { AVAudioSession.sharedInstance().outputVolume }
}

@MainActor
final class Ringer {
    private var player: AVAudioPlayer?
    func start() {
        Speaker.open()
        guard let u = Bundle.main.url(forResource: "ring", withExtension: "wav") else { return }
        player = try? AVAudioPlayer(contentsOf: u)
        player?.numberOfLoops = -1
        player?.volume = 0.35             // 驚かせないよう、だんだん大きくする
        player?.play()
        player?.setVolume(1, fadeDuration: 6)
    }
    func stop() { player?.stop(); player = nil }
}

@MainActor
final class Talker: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var ended: (() -> Void)?
    private var now: AVSpeechUtterance?
    override init() { super.init(); synth.delegate = self }

    func say(_ text: String, then: @escaping () -> Void) {
        Speaker.open()
        ended = then
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        u.rate = 0.43
        u.pitchMultiplier = 1.1
        u.postUtteranceDelay = 0.6
        now = u
        synth.speak(u)
    }
    func hold(_ on: Bool) { if on { synth.pauseSpeaking(at: .immediate) } else { synth.continueSpeaking() } }
    func stop() { ended = nil; now = nil; synth.stopSpeaking(at: .immediate) }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in guard self.now === u else { return }; let f = self.ended; self.ended = nil; f?() }
    }
}
