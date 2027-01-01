import SwiftUI
import UserNotifications

/// 流す中身。ビデオがなければ、絵と機械の声で話す
struct Message: Equatable {
    var text: String
    var clip: String?
    var recorded = true
    /// 写真のときは「これはビデオだよ」を読まない
    var words: String { isPhoto ? text.replacingOccurrences(of: "これはビデオだよ。", with: "") : text }
    var isPhoto: Bool { clip.map(Store.isPhoto) ?? false }
}

enum Screen: Equatable { case stand, past, ring(CallItem), play(Message, CallItem?), done(CallItem) }

@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published private(set) var screen = Screen.stand
    @Published var settings = false { didSet { touch() } }
    @Published private(set) var now = Date()
    /// 家族のiPhoneで、親御さんの画面を見本として見ているとき
    @Published private(set) var peek = false
    /// 鳴ったのに、まだ見ていないもの
    @Published private(set) var waiting: CallItem?
    @Published private(set) var dark = false
    @Published private(set) var trouble: [String] = []

    private let ringer = Ringer()
    private var clock: Timer?
    private var touched = Date()
    private var since = Date()
    private var bright: CGFloat?
    private var active = true
    private var isTest = false
    private var fromPast = false
    private var store: Store { .shared }
    private var name: String { store.data.childName }
    var frozen = false     // 画面写真をとるとき

    /// 着信の画面で、自動で始まるまでの秒
    var left: Int { max(0, (store.data.autoPlay ? 10 : 60) - Int(now.timeIntervalSince(since))) }

    func start() {
        guard clock == nil else { return }
        UIDevice.current.isBatteryMonitoringEnabled = true
        let t = Timer(timeInterval: 0.5, repeats: true) { _ in Task { @MainActor in Router.shared.tick() } }
        RunLoop.main.add(t, forMode: .common)
        clock = t
        DispatchQueue.main.async { TouchWatch.attach() }
        tick()
    }

    func touch() { touched = Date(); light() }

    private func go(_ s: Screen) {
        ringer.stop()
        if s == .stand { isTest = false }
        since = Date()
        now = Date()
        touch()
        screen = s
    }

    /// 親御さんの画面を、見本として出す・閉じる。鳴らしたり、記録を残したりはしない
    func look(_ on: Bool) { peek = on; go(.stand) }

    // MARK: 時計

    func tick() {
        guard active, !frozen else { return }
        if store.data.ready { Sync.shared.poll() }
        guard store.data.kind != .child else {
            UIApplication.shared.isIdleTimerDisabled = false
            if peek { now = Date() }
            return
        }
        // 設定の途中では画面を描き直さない(文字の変換や、カメラの画面のじゃまをしないため)
        UIApplication.shared.isIdleTimerDisabled = store.data.ready && !settings
        guard store.data.ready else { return }
        if settings {
            // 親御さんが設定を開いたままにしても、声かけが止まらないよう、5分さわらなければ時計に戻る
            if TouchWatch.somethingOpen { touched = Date() }
            if Date().timeIntervalSince(touched) > 300 { settings = false }
            return
        }
        now = Date()
        switch screen {
        case .stand, .past:
            if let c = Plan.arrived(store.data.inbox ?? [], now: now), let i = store.data.inbox?.firstIndex(where: { $0.id == c.id }) {
                store.data.inbox?[i].handled = now
                store.data.record(c)
                ring(c)
                return
            }
            let due = Plan.due(store.data.calls, now: now)
            if let first = due.first {
                for x in due { if let i = store.data.calls.firstIndex(where: { $0.id == x.item.id }) { store.data.calls[i].handled = x.at } }
                if now.timeIntervalSince(first.at) < 90 { ring(first.item) } else { waiting = first.item }
                return
            }
            if screen == .past {
                // 見終わって、そのまま置いたときは、時計に戻す
                if now.timeIntervalSince(touched) > 120 { go(.stand) }
                return
            }
            check()
            let idle = now.timeIntervalSince(touched) > 30
            let want = store.data.dim == .idle || (store.data.dim == .night && Plan.isNight(now))
            if idle && want && !dark { darken() } else if !want && dark { light() }
        case .ring(let c) where left == 0:
            if store.data.autoPlay { play(c) } else { missed(c) }
        case .done(let c) where now.timeIntervalSince(since) > 90:
            write("\(c.label)：流れたけれど、返事なし", c, "流れました。返事なし")
            go(.stand)
        default: break
        }
    }

    private func check() {
        var t: [String] = []
        #if !targetEnvironment(simulator)
        if UIDevice.current.batteryState == .unplugged { t.append("充電がはずれています") }
        if Speaker.volume < 0.25 { t.append("音が小さくなっています") }
        #endif
        if t != trouble { trouble = t }
    }

    private func darken() {
        dark = true
        bright = UIScreen.main.brightness
        UIScreen.main.brightness = min(UIScreen.main.brightness, 0.15)
    }
    private func light() {
        if let b = bright { UIScreen.main.brightness = b; bright = nil }
        if dark { dark = false }
    }

    // MARK: 声かけ

    func ring(_ c: CallItem, test: Bool = false) {
        settings = false
        isTest = test
        waiting = nil
        go(.ring(c))
        ringer.start()
    }
    private func missed(_ c: CallItem) {
        write("\(c.label)：まだ見ていません", c, "まだ見ていません")
        go(.stand)
        if c.sent != true { waiting = c }
    }
    func play(_ c: CallItem) {
        waiting = nil
        store.data.record(c)
        store.data.inbox?.removeAll { $0.id == c.id }
        go(.play(Message(text: c.text, clip: Plan.clip(c.clips, on: Date())), c))
    }
    func ask(_ a: AskItem) {
        write("「\(a.question)」を押しました")
        if a.day == true { go(.play(Message(text: dayWords(Date()), recorded: false), nil)); return }
        guard !(a.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && a.clips.isEmpty) else {
            go(.play(Message(text: "ごめんね、まだ答えを入れていないよ。電話で聞いてね。", recorded: false), nil))
            return
        }
        if let u = a.until, Plan.minutes(Date()) >= u, !a.after.isEmpty {
            go(.play(Message(text: a.after, recorded: false), nil))
        } else {
            go(.play(Message(text: a.text, clip: Plan.clip(a.clips, on: Date())), nil))
        }
    }
    private func dayWords(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M月d日、EEEE"
        return "今日は、\(f.string(from: d))だよ。"
    }
    /// 押したらすぐ声が出るよう、先に用意しておく言葉。よく押すものから
    var likely: [String] {
        let d = store.data
        func say(_ t: String, _ c: [String]) -> [String] { c.isEmpty ? [t] : c.contains(where: Store.isPhoto) ? [Message(text: t, clip: c.first(where: Store.isPhoto)).words] : [] }
        var out: [String] = []
        if d.asks.contains(where: { $0.day == true }) { out.append(dayWords(now)) }
        for a in d.asks where a.day != true { out += say(a.text, a.clips); if a.until != nil { out.append(a.after) } }
        for c in d.received(now: now).prefix(5) { out += say(c.text, c.clips) }
        for c in d.calls where c.on { out += say(c.text, c.clips) }
        return out
    }
    func played(_ c: CallItem?) {
        let back = fromPast
        fromPast = false
        if let c { go(.done(c)) } else { go(back ? .past : .stand) }
    }
    /// 届いたものの一覧を開く・閉じる
    func past(_ on: Bool) { go(on ? .past : .stand) }
    /// 前に届いたものを、もう一度見る。まだ見ていないものなら、返事もできる形で始める
    func again(_ c: CallItem) {
        if let p = pending, p.id == c.id { play(p); return }
        fromPast = screen == .past
        go(.play(Message(text: c.text, clip: c.clips.first), nil))
    }
    func ok(_ c: CallItem) {
        write("\(c.label)：「わかったよ」を押しました", c, "「わかったよ」と返事がありました")
        go(.stand)
    }
    func call() {
        guard store.data.kind != .child else { return }   // 見本では、かけない
        write("\(name)への電話のボタンを押しました", nil, "電話")
        go(.stand)
        let d = store.data
        if let u = URL(string: (d.faceTime ? "facetime://" : "tel:") + d.digits) { UIApplication.shared.open(u) }
    }
    /// 見ていないものがあれば、時計の画面に出す
    var pending: CallItem? { waiting ?? store.data.inbox?.last { $0.handled != nil } }

    private func write(_ t: String, _ c: CallItem? = nil, _ answer: String? = nil) {
        guard store.data.kind != .child else { return }   // 見本の分は、親御さんのようすに混ぜない
        store.log(isTest ? "練習 " + t : t)
        if !isTest { Sync.shared.event(t, ref: c?.id, answer: answer) }
    }

    // MARK: アプリの出入り

    func phase(_ p: ScenePhase) {
        switch p {
        case .active:
            active = true
            store.replan()
            Sync.shared.wake()
            tick()
        case .inactive:
            light()
        case .background:
            active = false
            light()
            if case .ring(let c) = screen { missed(c) }
        @unknown default: break
        }
    }

    /// お知らせを押して開いたとき。すぐ始める
    func opened(_ id: String?) {
        if let c = store.data.inbox?.first(where: { $0.id.uuidString == id }) { settings = false; isTest = false; play(c); return }
        guard let c = store.data.calls.first(where: { $0.id.uuidString == id }) else { return }
        if let i = store.data.calls.firstIndex(of: c) { store.data.calls[i].handled = Date() }
        isTest = false
        settings = false
        play(c)
    }

    #if DEBUG
    func show(_ s: Screen, waiting w: CallItem? = nil, dark k: Bool = false) { screen = s; waiting = w; dark = k; since = Date(); frozen = true }
    #endif
}
