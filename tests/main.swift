import Foundation
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
func d(_ day: Int, _ h: Int, _ m: Int, _ s: Int = 0) -> Date { cal.date(from: DateComponents(year: 2027, month: 1, day: day, hour: h, minute: m, second: s))! }
func check(_ ok: Bool, _ t: String) { print(ok ? "ok" : "NG", t); if !ok { exit(1) } }
// 2027年1月4日は月曜日
var a = CallItem(minutes: 480, text: "朝"); a.changed = d(1, 0, 0)
check(Plan.due([a], now: d(4, 7, 59, 59), cal: cal).isEmpty, "前は鳴らない")
check(Plan.due([a], now: d(4, 8, 0), cal: cal).count == 1, "時刻で鳴る")
check(Plan.due([a], now: d(4, 10, 59), cal: cal).count == 1, "3時間以内は残る")
check(Plan.due([a], now: d(4, 11, 0), cal: cal).isEmpty, "3時間で消える")
a.handled = d(4, 8, 0)
check(Plan.due([a], now: d(4, 8, 0, 30), cal: cal).isEmpty, "2回鳴らない")
check(Plan.due([a], now: d(5, 8, 0), cal: cal).count == 1, "翌日また鳴る")
check(Plan.next([a], now: d(4, 8, 0), cal: cal)?.at == d(5, 8, 0), "次は明日")
a.days = [2]
check(Plan.due([a], now: d(5, 8, 0), cal: cal).isEmpty, "火曜は鳴らない")
check(Plan.next([a], now: d(4, 9, 0), cal: cal)?.at == d(11, 8, 0), "次の月曜")
var b = CallItem(minutes: 485, text: "新"); b.changed = d(4, 8, 10)
check(Plan.due([b], now: d(4, 8, 11), cal: cal).isEmpty, "設定した直後の過去は鳴らない")
b.changed = d(1, 0, 0); b.on = false
check(Plan.next([b], now: d(4, 0, 0), cal: cal) == nil, "切ると鳴らない")
let c = ["x", "y", "z"]
check(Set((4...6).map { Plan.clip(c, on: d($0, 8, 0), cal: cal)! }).count == 3, "日替わり")
check(Plan.clip([], on: d(4, 0, 0), cal: cal) == nil, "ビデオなし")
var f = AppData(); f.phone = "０９０-1234-5678"; check(f.digits == "09012345678", "全角の番号")

// 離れたiPhoneとのやりとり
var m = AppData(); m.calls = [a]
var s = m.setup; check(s.calls[0].handled == nil, "鳴らした印は送らない")
s.child = "さちこ"; s.calls[0].text = "変更"; m.take(s)
check(m.calls[0].text == "変更" && m.calls[0].handled == a.handled && m.ready, "設定が届き、印は残る")
let one = SendBody(id: UUID(), date: d(4, 9, 0), due: nil, text: "今", clip: nil), late = SendBody(id: UUID(), date: d(4, 9, 0), due: d(5, 8, 0), text: "明日", clip: "x.mov")
m.take(one, now: d(4, 9, 1)); m.take(one, now: d(4, 9, 1)); m.take(late, now: d(4, 9, 1))
check(m.inbox?.count == 2, "同じものは1回だけ")
check(Plan.arrived(m.inbox!, now: d(4, 9, 1))?.text == "今", "すぐ流す")
m.inbox![0].handled = d(4, 9, 1)
check(Plan.arrived(m.inbox!, now: d(4, 9, 1)) == nil && Plan.arrived(m.inbox!, now: d(5, 8, 0))?.text == "明日", "決めた時刻に流す")
m.record(m.inbox![0]); m.record(m.inbox![0]); m.record(m.inbox![1])
check(m.received().map(\.text) == ["明日", "今"], "届いたものが、新しい順に1つずつ残る")
m.take(SendBody(id: UUID(), date: d(1, 9, 0), due: nil, text: "古い", clip: nil), now: d(6, 9, 0))
check(m.inbox?.count == 2 && m.received().last?.text == "古い", "3日より前のものは、鳴らずに残る")
var z = AppData(); z.role = .child; z.sent = [SentItem(date: d(4, 9, 0), text: "あ"), SentItem(date: d(4, 9, 0), due: d(5, 9, 0), text: "い")]
check(z.received(now: d(4, 10, 0)).map(\.text) == ["あ"], "見本には、まだ流していないものを出さない")
var q = AppData(); q.role = .child
q.sent = [SentItem(date: d(8, 9, 0), text: "新"), SentItem(date: d(1, 9, 0), text: "古"), SentItem(date: d(1, 9, 0), due: d(6, 9, 0), text: "予約")]
check(q.expired(now: d(8, 8, 59)).isEmpty && q.expired(now: d(8, 9, 1)) == [q.sent![1].id], "1週間たったものだけ消える")
let gone = q.sent![2].cloudName; q.outbox = [OutItem(type: "Item", name: gone, body: "", clip: nil)]
q.erase(sent: [q.sent![2].id]); q.erase(sent: [UUID()])
check(q.sent!.count == 2 && q.outbox!.isEmpty && q.trash! == [gone], "消すと、送るのもやめて、iCloudから消す印が残る")
var y = AppData(), w = AppData(); y.asks = [AskItem(question: "今日は何曜日？", text: "", day: true)]; w.take(y.setup); check(w.asks.first?.day == true, "曜日のボタンも届く")
y.asks = []; w.take(y.setup); check(w.asks.isEmpty, "消すと、親御さん側からも消える")
var k = AppData(); k.sent = [SentItem(id: one.id)]
let e = EventBody(text: "見た", ref: one.id, answer: "「わかったよ」と返事"); k.take(e); k.take(e)
check(k.log.count == 1 && k.sent![0].done, "返事が1回だけ届く")
let old = #"{"ready":true,"parent":"母","child":"子","phone":"","faceTime":false,"autoPlay":true,"dim":"夜だけ","calls":[],"asks":[],"log":[]}"#
check((try? JSONDecoder().decode(AppData.self, from: Data(old.utf8)))?.kind == .solo, "前のデータが読める")
