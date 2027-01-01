import Foundation

/// 決まった時間の声かけ
struct CallItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var minutes: Int                       // 0時からの分
    var days: Set<Int> = Set(1...7)        // 1=日曜 … 7=土曜
    var text: String
    var clips: [String] = []
    var on = true
    /// 時間や曜日を変えた時。これより前の時刻では鳴らさない(設定した直後に鳴らないように)
    var changed = Date()
    /// 最後に鳴らした予定の時刻
    var handled: Date?
    /// 離れた家族から届いた、1回だけのもの
    var sent: Bool?
    /// 届いたものを流す時刻。なければ、すぐ流す
    var due: Date?

    /// 届いた日時(時刻を決めて流すものは、その時刻)
    var at: Date { due ?? changed }

    var label: String { sent == true ? "届いたビデオ" : "\(Plan.time(minutes))のビデオ" }
}

/// 親が押して聞くボタン
struct AskItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var question: String
    var text: String
    var clips: [String] = []
    /// この時刻を過ぎたら、ビデオではなく after の言葉で答える
    var until: Int?
    var after = ""
}

/// このiPhoneの役目
enum Role: String, Codable { case solo, child, parent }

/// 娘さん側に残す、送ったものの一覧
struct SentItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var due: Date?
    var text = ""
    var clip: String?
    var state = "届けています"
    var done = false
    /// iCloudに置いたときの名前
    var cloudName: String { (due == nil ? "" : "later-") + id.uuidString }
}
/// まだiCloudに置けていないもの。通信が切れていても、あとで送る
struct OutItem: Codable, Equatable {
    var type: String
    var name: String
    var body: String
    var clip: String?
}
struct ParentStatus: Codable, Equatable {
    var seen = Date()
    var charging = true
}
/// 両方のiPhoneで同じにする設定
struct Setup: Codable, Equatable {
    var parent: String
    var child: String
    var phone: String
    var faceTime: Bool
    var calls: [CallItem]
    var asks: [AskItem]
    var askDay: Bool?
}
struct SendBody: Codable, Equatable {
    var id: UUID
    var date: Date
    var due: Date?
    var text: String
    var clip: String?
}
struct EventBody: Codable, Equatable {
    var id = UUID()
    var date = Date()
    var text: String
    var ref: UUID?
    var answer: String?
}

struct LogItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var text: String
}

enum Dim: String, Codable, CaseIterable { case night = "夜だけ", idle = "使わないとき", never = "しない" }

struct AppData: Codable, Equatable {
    var ready = false
    var parent = ""
    var child = ""
    var phone = ""
    var faceTime = false
    var autoPlay = true
    var dim = Dim.night
    var calls: [CallItem] = []
    var asks: [AskItem] = []
    var log: [LogItem] = []
    // ここから下は、離れたiPhoneとつなぐため。前からのデータも読めるよう、全部「なくてもよい」形にする
    /// 「今日は何曜日？」のボタンを出すか。なければ、出す
    var askDay: Bool?
    var role: Role?
    var inbox: [CallItem]?
    /// 届いて、もう出したもの。あとから見返せるように残す。古い順
    var kept: [CallItem]?
    var got: [UUID]?
    var sent: [SentItem]?
    var outbox: [OutItem]?
    /// 消したもののうち、iCloudからまだ消せていない名前。通信が切れていても、あとで消す
    var trash: [String]?
    var uploaded: [String]?
    var lastSetup: Setup?
    var status: ParentStatus?

    var kind: Role { role ?? .solo }
    var setup: Setup {
        Setup(parent: parent, child: child, phone: phone, faceTime: faceTime,
              calls: calls.map { var c = $0; c.handled = nil; return c }, asks: asks, askDay: askDay)
    }
    /// 届いた設定を入れる。鳴らし終わった印は、こちらのものを残す
    mutating func take(_ s: Setup) {
        let old = Dictionary(calls.map { ($0.id, $0.handled) }, uniquingKeysWith: { a, _ in a })
        parent = s.parent; child = s.child; phone = s.phone; faceTime = s.faceTime; asks = s.asks; askDay = s.askDay
        calls = s.calls.map { var c = $0; c.handled = old[c.id] ?? nil; return c }
        ready = true
    }
    /// 届いたものを受け取る。同じものが2回来ても、1回だけ
    mutating func take(_ b: SendBody, now: Date = Date()) {
        guard !(got ?? []).contains(b.id) else { return }
        got = (got ?? []).suffix(200) + [b.id]
        let c = CallItem(id: b.id, minutes: Plan.minutes(b.due ?? b.date), text: b.text, clips: b.clip.map { [$0] } ?? [], changed: b.date, sent: true, due: b.due)
        // 3日より前のものは、鳴らさずに「届いたもの」へ入れる
        guard now.timeIntervalSince(c.at) < 3 * 86_400 else { record(c); return }
        inbox = (inbox ?? []) + [c]
    }
    /// 届けたものを消す。まだ送っていなければ、送るのもやめる
    mutating func erase(sent ids: [UUID]) {
        let names = (sent ?? []).filter { ids.contains($0.id) }.map(\.cloudName)
        guard !names.isEmpty else { return }
        sent?.removeAll { ids.contains($0.id) }
        outbox?.removeAll { names.contains($0.name) }
        trash = (trash ?? []) + names
    }
    /// 1週間たったもの。時刻を決めたものは、その時刻から数える
    func expired(now: Date = Date()) -> [UUID] {
        (sent ?? []).filter { now.timeIntervalSince($0.due ?? $0.date) > 7 * 86_400 }.map(\.id)
    }
    /// 「届いたもの」に残す。新しい30個まで
    mutating func record(_ c: CallItem) {
        guard c.sent == true, !(kept ?? []).contains(where: { $0.id == c.id }) else { return }
        kept = ((kept ?? []) + [c]).sorted { $0.at < $1.at }.suffix(30)
    }
    /// 届いたもの。新しい順。家族のiPhoneで見本を見るときは、届けたものから作る
    func received(now: Date = Date()) -> [CallItem] {
        guard kind == .child else { return (kept ?? []).reversed() }
        return (sent ?? []).filter { ($0.due ?? .distantPast) <= now }.map {
            CallItem(id: $0.id, minutes: 0, text: $0.text, clips: $0.clip.map { [$0] } ?? [], changed: $0.date, sent: true, due: $0.due)
        }.sorted { $0.at > $1.at }
    }
    /// 返事を受け取る
    mutating func take(_ e: EventBody) {
        guard !log.contains(where: { $0.id == e.id }) else { return }
        log = (log + [LogItem(id: e.id, date: e.date, text: e.text)]).sorted { $0.date < $1.date }.suffix(400)
        if let r = e.ref, let a = e.answer, let i = sent?.firstIndex(where: { $0.id == r }) {
            sent?[i].state = a
            if a.contains("わかったよ") || a.contains("返事なし") { sent?[i].done = true }
        }
    }

    var childName: String { child.trimmingCharacters(in: .whitespaces).isEmpty ? "家族" : child.trimmingCharacters(in: .whitespaces) }
    var digits: String {
        let half = phone.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? phone
        return half.filter { ("0"..."9").contains($0) || $0 == "+" }
    }
}

enum Plan {
    static let late: TimeInterval = 3 * 3600   // 3時間を過ぎた声かけは、もう出さない

    static func time(_ m: Int) -> String { String(format: "%d:%02d", m / 60, m % 60) }

    static func minutes(_ d: Date, _ cal: Calendar = .current) -> Int {
        cal.component(.hour, from: d) * 60 + cal.component(.minute, from: d)
    }

    private static func at(_ c: CallItem, _ day: Date, _ cal: Calendar) -> Date? {
        guard c.on, c.days.contains(cal.component(.weekday, from: day)) else { return nil }
        return cal.date(bySettingHour: c.minutes / 60, minute: c.minutes % 60, second: 0, of: day)
    }

    /// 時刻が来ていて、まだ鳴らしていないもの。新しい順
    static func due(_ calls: [CallItem], now: Date, cal: Calendar = .current) -> [(item: CallItem, at: Date)] {
        calls.compactMap { c in
            guard let t = at(c, now, cal), t <= now, now.timeIntervalSince(t) < late,
                  t > c.changed, t > (c.handled ?? .distantPast) else { return nil }
            return (c, t)
        }.sorted { $0.at > $1.at }
    }

    /// 届いたもののうち、今流すもの
    static func arrived(_ inbox: [CallItem], now: Date) -> CallItem? {
        inbox.first { $0.handled == nil && ($0.due ?? .distantPast) <= now }
    }

    static func next(_ calls: [CallItem], now: Date, cal: Calendar = .current) -> (item: CallItem, at: Date)? {
        (0...7).lazy.compactMap { n -> (item: CallItem, at: Date)? in
            guard let day = cal.date(byAdding: .day, value: n, to: now) else { return nil }
            return calls.compactMap { c in at(c, day, cal).map { (item: c, at: $0) } }.filter { $0.at > now }.min { $0.at < $1.at }
        }.first
    }

    /// ビデオが2本以上あるときは、日ごとに順番に流す
    static func clip(_ clips: [String], on day: Date, cal: Calendar = .current) -> String? {
        guard !clips.isEmpty, let n = cal.dateComponents([.day], from: Date(timeIntervalSince1970: 0), to: cal.startOfDay(for: day)).day else { return clips.first }
        return clips[((n % clips.count) + clips.count) % clips.count]
    }

    static func isNight(_ d: Date, _ cal: Calendar = .current) -> Bool {
        let h = cal.component(.hour, from: d)
        return h >= 21 || h < 6
    }

    static func samples(parent: String, child: String) -> ([CallItem], [AskItem]) {
        let p = parent.isEmpty ? "" : parent + "、", me = child.isEmpty ? "" : child + "だよ。"
        return ([
            CallItem(minutes: 8 * 60, text: "\(p)おはよう。\(me)これはビデオだよ。朝ごはんは食べた？今日もいい一日にしようね。"),
            CallItem(minutes: 12 * 60, text: "\(p)お昼だよ。\(me)これはビデオだよ。ごはんとお水を忘れないでね。"),
            CallItem(minutes: 17 * 60, text: "\(p)夕方だよ。\(me)これはビデオだよ。何かあったら、青いボタンで電話してね。"),
        ], [
            AskItem(question: "いつ帰ってくる？", text: "\(p)これはビデオだよ。夕方6時ごろに帰るよ。心配しないで待っていてね。",
                    until: 18 * 60, after: "\(p)もうすぐ帰るよ。遅いなと思ったら、青いボタンで電話してね。"),
        ])
    }
}
