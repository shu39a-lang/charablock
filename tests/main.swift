import Foundation
func rings(_ lines: [String]) -> Bool { var d = Detector(); return lines.map { d.feed($0) }.last! }
var bad = 0
func check(_ want: Bool, _ lines: String...) {
    let got = rings(lines); if got != want { bad += 1 }
    print(got == want ? "OK" : "NG", want ? "鳴る" : "鳴らない", lines.joined(separator: " / "))
}
check(true, "警視庁の田中と申します", "あなたの口座が犯罪に使われています")
check(true, "大阪府警察ですが", "あなたに逮捕状が出ています")
check(true, "市役所の医療費の係です", "還付金がございます")
check(true, "母さん俺だけど", "会社のお金をなくして", "今日中に必要なんだ")
check(true, "キャッシュカードを交換しますので", "暗証番号を教えてください")
check(true, "捜査の 秘密 ですので 誰にも 言わないで ください", "預金を確認します")
check(false, "もしもし元気にしてる", "お正月は何時ごろ来るの")
check(false, "お金はもう払ったから大丈夫よ")
check(false, "歯医者の予約の確認です", "明日の十時でよろしいですか")
check(false, "警察署の前のパン屋さんがおいしいのよ")
var d = Detector(); _ = d.feed("警察です"); _ = d.feed("お金を振り込んでください"); print(d.shown)
if d.shown.count != 2 { bad += 1 }
exit(bad == 0 ? 0 : 1)
