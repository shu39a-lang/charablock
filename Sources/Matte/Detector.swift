import Foundation

/// 聞き取った文から、詐欺でよく使われる言葉を探す。
/// 1つの言葉だけでは鳴らさず、「名乗り」「お金」「脅し・口止め」の組み合わせで判断する
struct Detector {
    static let who = ["警察", "警視庁", "刑事", "検察", "検事", "裁判所", "金融庁", "総務省", "銀行協会", "年金事務所", "市役所", "区役所", "役場", "弁護士"]
    static let money = ["口座", "振り込", "振込", "ふりこ", "キャッシュカード", "通帳", "現金", "お金", "ATM", "送金", "資産", "預金"]
    static let threat = ["逮捕", "捜査", "犯罪", "誰にも言わ", "だれにも言わ", "内緒", "秘密", "今日中", "至急", "ビデオ通話"]
    /// これだけで鳴らす言葉
    static let alone = ["暗証番号", "保釈金", "示談金", "還付金", "逮捕状", "電子マネー", "ギフトカード", "カードを預か", "カードをお預か", "資金洗浄", "マネーロンダリング", "口座が犯罪", "口座が不正", "優先調査"]

    private(set) var hits: [String] = []
    private var groups = Set<Int>()

    /// 文を渡す。鳴らすべきなら true
    mutating func feed(_ raw: String) -> Bool {
        let text = raw.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "、", with: "").uppercased()
        for (i, words) in [Self.who, Self.money, Self.threat, Self.alone].enumerated() {
            for w in words where text.contains(w) {
                groups.insert(i)
                if !hits.contains(w) { hits.append(w) }
            }
        }
        return groups.contains(3) || groups.intersection([0, 1, 2]).count >= 2
    }

    /// 画面に出す言葉(長いものを優先して2つまで)
    var shown: [String] {
        let names = ["振り込": "振り込み", "振込": "振り込み", "ふりこ": "振り込み", "誰にも言わ": "誰にも言わないで", "だれにも言わ": "誰にも言わないで",
                     "カードを預か": "カードを預かる", "カードをお預か": "カードを預かる"]
        var out: [String] = []
        for h in hits.reversed() {
            let n = names[h] ?? h
            if !out.contains(where: { $0.contains(n) || n.contains($0) }) { out.append(n) }
        }
        return Array(out.prefix(2).reversed())
    }
}
