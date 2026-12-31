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
