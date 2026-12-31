import AVFoundation
import Speech
import UIKit

/// 音を取り込む部分。音の処理は画面とは別の流れで動く
private final class Tape {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var file: AVAudioFile?

    func start(saveTo url: URL) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw CocoaError(.featureUnsupported) }
        file = try? AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount, AVEncoderBitRateKey: 48_000 * Int(format.channelCount)
        ])
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.lock.lock()
            defer { self.lock.unlock() }
            self.request?.append(buffer)
            try? self.file?.write(from: buffer)
        }
        engine.prepare()
        try engine.start()
    }
    func use(_ new: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock()
        defer { lock.unlock() }
        request?.endAudio()
        request = new
    }
    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        use(nil)
        lock.lock()
        file = nil      // ここで録音のファイルが閉じる
        lock.unlock()
    }
}

/// 家の電話の話を聞き取る。声も文字も、このiPhoneの外へ出さない
@MainActor
final class Listener: ObservableObject {
    static let shared = Listener()

    @Published private(set) var running = false
    @Published private(set) var heard = ""
    /// 10秒たっても声が聞こえてこない(スピーカーにし忘れているかもしれない)
    @Published private(set) var silent = false
    private var lastVoice = Date()
    private var watch: Timer?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))
    private var tape: Tape?
    private var task: SFSpeechRecognitionTask?
    private var detector = Detector()
    private var turn = 0
    private var onAlarm: (([String]) -> Void)?
    private var observers: [NSObjectProtocol] = []

    enum Problem: String, Error {
        case mic = "マイクを使えません。設定アプリで、このアプリのマイクをオンにしてください。"
        case speech = "音声認識を使えません。設定アプリで、このアプリの音声認識をオンにしてください。"
        case device = "このiPhoneでは、日本語の聞き取りをiPhoneの中だけで行えないため、使えません。"
    }

    /// 設定でオンにするとき、先に許可をもらっておく(電話の最中に許可の画面を出さないため)
    func prepare() async throws {
        let mic = await withCheckedContinuation { c in AVAudioSession.sharedInstance().requestRecordPermission { c.resume(returning: $0) } }
        guard mic else { throw Problem.mic }
        let speech = await Self.askSpeech()
        guard speech else { throw Problem.speech }
        guard recognizer?.supportsOnDeviceRecognition == true else { throw Problem.device }
    }
    nonisolated private static func askSpeech() async -> Bool {
        await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) } }
    }

    private var ready: Bool {
        AVAudioSession.sharedInstance().recordPermission == .granted && SFSpeechRecognizer.authorizationStatus() == .authorized
            && recognizer?.supportsOnDeviceRecognition == true
    }

    @discardableResult
    func start(onAlarm: @escaping ([String]) -> Void) -> Bool {
        guard !running, ready, !CallWatch.shared.active else { return running }
        let s = AVAudioSession.sharedInstance()
        let t = Tape()
        do {
            try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try s.setActive(true)
            try t.start(saveTo: Recordings.newURL())
        } catch {
            t.stop()
            return false
        }
        tape = t
        detector = Detector()
        heard = ""
        self.onAlarm = onAlarm
        running = true
        UIApplication.shared.isIdleTimerDisabled = true
        let n = NotificationCenter.default
        observers = [AVAudioSession.interruptionNotification, UIApplication.didEnterBackgroundNotification].map {
            n.addObserver(forName: $0, object: nil, queue: .main) { _ in Task { @MainActor in Listener.shared.stop() } }
        }
        lastVoice = Date()
        silent = false
        watch = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in Task { @MainActor in Listener.shared.checkSilence() } }
        recognize()
        return true
    }

    private func checkSilence() {
        guard running, !silent, Date().timeIntervalSince(lastVoice) > 10 else { return }
        silent = true
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func recognize() {
        guard running, let recognizer else { return }
        turn += 1
        let mine = turn
        let r = SFSpeechAudioBufferRecognitionRequest()
        r.requiresOnDeviceRecognition = true
        r.shouldReportPartialResults = true
        r.taskHint = .dictation
        r.contextualStrings = Detector.alone + Detector.who + Detector.money
        tape?.use(r)
        task = recognizer.recognitionTask(with: r) { result, error in
            let text = result?.bestTranscription.formattedString
            let ended = error != nil || result?.isFinal == true
            Task { @MainActor in Listener.shared.got(text, ended: ended, turn: mine) }
        }
    }

    private func got(_ text: String?, ended: Bool, turn mine: Int) {
        guard running, mine == turn else { return }
        if let text, !text.isEmpty {
            heard = String(text.suffix(60))
            lastVoice = Date()
            if silent { silent = false }
            if detector.feed(text) {
                let words = detector.shown, alarm = onAlarm
                stop()
                alarm?(words)
                return
            }
        }
        if ended {
            // 話が途切れると区切りがつくので、すぐ続きを聞き始める
            Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                if self.running && mine == self.turn { self.recognize() }
            }
        }
    }

    func stop() {
        guard running else { return }
        running = false
        watch?.invalidate()
        watch = nil
        silent = false
        turn += 1
        task?.cancel()
        task = nil
        tape?.stop()
        tape = nil
        onAlarm = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        UIApplication.shared.isIdleTimerDisabled = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        Recordings.tidy()
    }

    #if DEBUG
    func demoSilent() { running = true; silent = true }
    func demo() { running = true; heard = "警視庁の田中と申します。あなたの名前で" }
    #endif
}

/// 録音。新しいものから10件だけ残す
enum Recordings {
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("recordings")
    }
    private static let format: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return f
    }()
    static func newURL() -> URL {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(format.string(from: Date()) + ".m4a")
    }
    static func all() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "m4a" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    static func tidy() { all().dropFirst(10).forEach { try? FileManager.default.removeItem(at: $0) } }
    static func title(_ u: URL) -> String {
        guard let d = format.date(from: u.deletingPathExtension().lastPathComponent) else { return u.lastPathComponent }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M月d日(E) H:mm"
        return f.string(from: d)
    }
}
