import AVFoundation
import CryptoKit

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

/// 機械の声を、先に音のファイルにしておく。押してから声を作ると、出だしが何秒も遅れるため
@MainActor
final class VoiceBox {
    static let shared = VoiceBox()
    nonisolated static let voice = AVSpeechSynthesisVoice(language: "ja-JP")
    private let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("voice", isDirectory: true)
    private var line: [String] = []
    private var busy = false

    nonisolated static func words(_ t: String) -> AVSpeechUtterance {
        let u = AVSpeechUtterance(string: t)
        u.voice = voice
        u.rate = 0.43
        u.pitchMultiplier = 1.1
        return u
    }
    private func url(_ t: String) -> URL {
        let h = SHA256.hash(data: Data(((Self.voice?.identifier ?? "") + "|" + t).utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent(h + ".caf")
    }
    /// 用意できていれば、そのファイル
    func ready(_ t: String) -> URL? { let u = url(t); return FileManager.default.fileExists(atPath: u.path) ? u : nil }

    /// 読みそうな言葉を、順に用意する
    func prepare(_ texts: [String]) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for t in texts where !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && ready(t) == nil && !line.contains(t) { line.append(t) }
        guard !busy else { return }
        busy = true
        let keep = Set(texts.map { url($0).lastPathComponent })
        Task {
            for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where !keep.contains(f.lastPathComponent) {
                let t = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
                if Date().timeIntervalSince(t) > 3 * 86_400 { try? FileManager.default.removeItem(at: f) }
            }
            while let t = line.first {
                if ready(t) == nil {
                    let from = Date(), ok = await VoiceMaker().make(t, to: url(t))
                    Self.note("用意 \(ok ? "できた" : "だめ") \(Int(Date().timeIntervalSince(from) * 1000))ms \(t.prefix(12))")
                }
                line.removeAll { $0 == t }
            }
            busy = false
        }
    }
    /// 検査のとき、どれだけ早く出たかを残す
    nonisolated static func note(_ s: String) {
        #if DEBUG && targetEnvironment(simulator)
        let u = URL(fileURLWithPath: "/tmp/voice.log")
        if !FileManager.default.fileExists(atPath: u.path) { FileManager.default.createFile(atPath: u.path, contents: nil) }
        if let h = try? FileHandle(forWritingTo: u) { h.seekToEndOfFile(); h.write(Data((s + "\n").utf8)); try? h.close() }
        #endif
    }
}

/// 言葉1つ分の声を、ファイルに書く
final class VoiceMaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var bad = false
    private var wait: CheckedContinuation<Bool, Never>?
    private let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf")

    func make(_ text: String, to: URL) async -> Bool {
        synth.delegate = self
        let ok = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            wait = c
            synth.write(VoiceBox.words(text)) { [self] b in
                guard let b = b as? AVAudioPCMBuffer else { return }
                if b.frameLength == 0 { if lock.withLock({ file != nil }) { finish(true) }; return }
                lock.withLock {
                    guard wait != nil else { return }
                    do {
                        if file == nil { file = try AVAudioFile(forWriting: tmp, settings: b.format.settings, commonFormat: b.format.commonFormat, interleaved: b.format.isInterleaved) }
                        try file?.write(from: b)
                    } catch { bad = true }
                }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 30) { [weak self] in self?.finish(false) }
        }
        defer { try? FileManager.default.removeItem(at: tmp) }
        guard ok, let f = try? AVAudioFile(forReading: tmp), Double(f.length) / f.fileFormat.sampleRate > 0.2 else { return false }
        try? FileManager.default.moveItem(at: tmp, to: to)
        return FileManager.default.fileExists(atPath: to.path)
    }
    private func finish(_ ok: Bool) {
        let c: CheckedContinuation<Bool, Never>? = lock.withLock { let c = wait; wait = nil; if c != nil { file = nil }; return c }
        c?.resume(returning: ok && !bad)
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        // 最後の音が書き終わるのを少し待つ
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.finish(true) }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { finish(false) }
}

@MainActor
final class Talker: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    /// 使い回す。作り直すと、声の読み込みからやり直しになる
    private static let synth = AVSpeechSynthesizer()
    private var ended: (() -> Void)?
    private var now: AVSpeechUtterance?
    private var player: AVAudioPlayer?
    private var from = Date()

    func say(_ text: String, then: @escaping () -> Void) {
        stop()
        from = Date()
        Speaker.open()
        ended = then
        if let f = VoiceBox.shared.ready(text), let p = try? AVAudioPlayer(contentsOf: f) {
            p.delegate = self
            player = p
            if p.play() { VoiceBox.note("再生 用意した声 \(Int(Date().timeIntervalSince(from) * 1000))ms"); return }
            player = nil
        }
        let u = VoiceBox.words(text)
        now = u
        Self.synth.delegate = self
        Self.synth.speak(u)
    }
    func hold(_ on: Bool) {
        if let player { if on { player.pause() } else { player.play() } } else if now != nil { if on { Self.synth.pauseSpeaking(at: .immediate) } else { Self.synth.continueSpeaking() } }
    }
    func stop() {
        ended = nil
        player?.stop(); player = nil
        if now != nil { now = nil; Self.synth.stopSpeaking(at: .immediate) }
    }
    private func finish() {
        let f = ended
        ended = nil; now = nil; player = nil
        // 言い終わってすぐ画面が変わらないよう、少し間をあける
        Task { try? await Task.sleep(nanoseconds: 600_000_000); f?() }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) {
        Task { @MainActor in VoiceBox.note("再生 その場の声 \(Int(Date().timeIntervalSince(self.from) * 1000))ms") }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in if self.now === u { self.finish() } }
    }
    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) {
        Task { @MainActor in if self.player === p { self.finish() } }
    }
}
