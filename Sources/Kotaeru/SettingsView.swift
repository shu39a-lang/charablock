import SwiftUI

/// はじめて開いたとき。家族が入れる
struct FirstView: View {
    @State private var role: Role?
    var body: some View {
        if role == nil {
            NavigationStack {
                RolePage(child: { role = .child }, parent: { role = .parent }, solo: { role = .solo }).navigationTitle("何度でも答えるよ")
            }
        } else if role == .parent {
            NavigationStack { JoinPage().toolbar { ToolbarItem(placement: .cancellationAction) { Button("もどる") { role = nil } } } }.tint(.phone)
        } else { NamesFirst(far: role == .child) { role = nil } }
    }
}

struct NamesFirst: View {
    let far: Bool
    let back: () -> Void
    @EnvironmentObject var store: Store
    @State private var parent = "お母さん"
    @State private var child = ""
    @State private var phone = ""
    private var name: String { child.trimmingCharacters(in: .whitespaces) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("決まった時間に、家族の顔と声で親御さんに話しかけるアプリです。まず、ご家族の方が入れてください。")
                }
                Section("親御さんを、いつも何と呼びますか") { TextField("お母さん", text: $parent) }
                Section("親御さんは、あなたを何と呼びますか") { TextField("さちこ", text: $child) }
                Section {
                    TextField("090-0000-0000", text: $phone).keyboardType(.phonePad)
                } header: { Text("あなたの電話番号") } footer: { Text("親御さんが「電話する」を押したときにかかる番号です。あとからでも入れられます。") }
                Section {
                    Button {
                        var d = store.data
                        d.parent = parent.trimmingCharacters(in: .whitespaces); d.child = name; d.phone = phone
                        (d.calls, d.asks) = Plan.samples(parent: d.parent, child: name)
                        if far {
                            store.data = d
                            Sync.shared.startChild()
                        } else {
                            d.ready = true
                            store.data = d
                            Router.shared.settings = true
                            Task { await store.askNotify() }
                        }
                    } label: { Text("はじめる").font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 44) }
                    .disabled(name.isEmpty)
                } footer: { Text((far ? "名前や番号やビデオは、あなたのiCloudに置き、つないだ親御さんのiPhoneにだけ届きます。" : "名前も番号もビデオも、このiPhoneの中だけに残ります。") + "次に出る「通知」は「許可」を押してください。") }
            }
            .navigationTitle("はじめの準備")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("もどる", action: back) } }
        }
        .tint(.phone)
    }
}

enum Page: String, Hashable { case people, calls, asks, place, log, invite, send, photo, words, sent, setup, join, role, guide }

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @EnvironmentObject var sync: Sync
    @ObservedObject private var purchases = PurchaseStore.shared
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section { row(.guide, "play.rectangle.fill", "使い方", "ビデオと文で、順番に説明します") }
                Section {
                    if store.data.kind == .parent {
                        RowLabel(icon: "link", title: "\(store.data.childName)とつながっています", sub: "中身は、ご家族のiPhoneから変えられます")
                        if let p = sync.problem { Text(p).foregroundColor(.erase) }
                    } else {
                    row(.role, "link", "離れたiPhoneとつなぐ", "遠くからビデオを届けられます")
                    row(.people, "person.fill", "名前と電話番号", store.data.digits.isEmpty ? "電話番号がまだです" : store.data.childName)
                    row(.calls, "clock.fill", "声をかける時間とビデオ・写真", "1日\(store.data.calls.filter(\.on).count)回")
                    row(.asks, "questionmark.bubble.fill", "聞きたいときに押すボタン", store.data.asks.map(\.question).filter { !$0.isEmpty }.joined(separator: "、"))
                    }
                    row(.place, "powerplug.fill", "置き方と充電", "つけたままにする方法")
                    Button { if let c = store.data.calls.first { router.ring(c, test: true) } } label: {
                        Label("今すぐ鳴らして試す", systemImage: "bell.fill").font(.headline)
                    }.disabled(store.data.calls.isEmpty)
                } header: { Text("準備　上から順に") }
                Section("ようす") { row(.log, "list.bullet.clipboard.fill", "見た記録", store.data.log.last?.text ?? "まだありません") }
                Section("動き") {
                    Toggle("押さなくても、10秒で流す", isOn: $store.data.autoPlay)
                    Picker("画面を暗くする", selection: $store.data.dim) { ForEach(Dim.allCases, id: \.self) { Text($0.rawValue) } }
                }
                if store.notifyOff {
                    Section {
                        Button("通知を許可する") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                    } footer: { Text("通知が切れています。アプリを閉じているときに、お知らせが出ません。") }
                }
                if store.data.kind != .parent {
                    Section { Button { purchases.openPaywall() } label: { RowLabel(icon: "yensign.circle.fill", title: "料金", sub: purchases.planText) }.foregroundColor(.ink) }
                }
                Section {
                    Link("プライバシーポリシー", destination: URL(string: "https://github.com/shu39a-lang/charablock/blob/feature/kotaeru-link/PRIVACY.md")!)
                } footer: { Text("毎日の声かけのためのアプリです。急な病気や事故を見つけたり、知らせたりするものではありません。") }
            }
            .navigationTitle("家族の設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("できた") { router.settings = false }.bold() } }
            .navigationDestination(for: Page.self) { PageView(page: $0) { path.append($0) } }
            .navigationDestination(for: UUID.self) { EditPage(id: $0) }
        }
        .tint(.phone)
        .modifier(PaywallHost(inSettings: true))
        .onAppear {
            #if DEBUG
            let a = ProcessInfo.processInfo.arguments
            if let p = a.compactMap({ Page(rawValue: $0) }).first { path.append(p) }
            if a.contains("edit"), let c = store.data.calls.first { path.append(Page.calls); path.append(c.id) }
            #endif
        }
    }

    private func row(_ p: Page, _ icon: String, _ title: String, _ sub: String) -> some View {
        Button { if p == .calls || p == .asks { purchases.use { path.append(p) } } else { path.append(p) } } label: {
            HStack {
                RowLabel(icon: icon, title: title, sub: sub)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.subheadline.bold()).foregroundColor(.secondary).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .foregroundColor(.ink)
    }
}

struct PeoplePage: View {
    @EnvironmentObject var store: Store
    @State private var parent = ""
    @State private var child = ""
    var body: some View {
        Form {
            Section("親御さんの呼び方") { TextField("お母さん", text: $parent) }
            Section("親御さんから見た、あなたの呼び名") { TextField("さちこ", text: $child) }
            Section {
                TextField("090-0000-0000", text: $store.data.phone).keyboardType(.phonePad)
                Picker("かけ方", selection: $store.data.faceTime) { Text("電話").tag(false); Text("FaceTime").tag(true) }
            } header: { Text("折り返しの電話") } footer: {
                Text("電話の回線がないiPhoneを置くときは、FaceTimeを選んでください。ボタンを押したあと、iPhoneの確認がもう1回出ます。")
            }
        }
        .navigationTitle("名前と電話番号").navigationBarTitleDisplayMode(.inline)
        .onAppear { parent = store.data.parent; child = store.data.child }
        .onDisappear { store.rename(parent: parent.trimmingCharacters(in: .whitespaces), child: child.trimmingCharacters(in: .whitespaces)) }
    }
}

/// 一覧の1枚。中身と、「変える」「消す」のボタン
struct Card: View {
    let title: String
    let sub: String
    let clip: String?
    /// 中身を変えられないもの
    var fixed = false
    let change: () -> Void
    let erase: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            Button(action: change) {
                HStack(spacing: 14) {
                    Thumb(clip: clip)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.title3.bold()).foregroundColor(.ink).multilineTextAlignment(.leading)
                        Text(sub).font(.subheadline).foregroundColor(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .disabled(fixed)
            .accessibilityLabel(title + "、" + sub)
            HStack(spacing: 10) {
                if !fixed { Button(action: change) { Act(title: "変える", icon: "pencil") }.accessibilityLabel(title + "を変える") }
                Button(action: erase) { Act(title: "消す", icon: "trash.fill", fill: .erase) }.accessibilityLabel(title + "を消す")
            }
        }
        .buttonStyle(Press())
        .padding(.vertical, 6)
    }
}

func inside(_ clips: [String]) -> String {
    let p = clips.filter(Store.isPhoto).count, v = clips.count - p
    if clips.isEmpty { return "絵と機械の声" }
    return [v > 0 ? "ビデオ \(v)本" : nil, p > 0 ? "写真 \(p)枚" : nil].compactMap { $0 }.joined(separator: "、")
}

/// 「消しますか？」の確認
struct EraseAsk: ViewModifier {
    @Binding var id: UUID?
    let done: (UUID) -> Void
    func body(content: Content) -> some View {
        content.alert("消しますか？", isPresented: Binding(get: { id != nil }, set: { if !$0 { id = nil } }), presenting: id) { x in
            Button("はい、消します", role: .destructive) { done(x) }
            Button("やめる", role: .cancel) {}
        } message: { _ in Text("入れたビデオや写真も、いっしょに消えます。") }
    }
}

struct CallsPage: View {
    let open: (UUID) -> Void
    @EnvironmentObject var store: Store
    @State private var doomed: UUID?
    static let limit = 8      // iPhoneのお知らせは64件まで。8回×7曜日で収まる
    var body: some View {
        List {
            if store.data.calls.count < Self.limit {
                Section {
                    Button {
                        let c = CallItem(minutes: 15 * 60, text: "\(store.data.parent.isEmpty ? "" : store.data.parent + "、")これはビデオだよ。お茶の時間だよ。")
                        store.data.calls.append(c)
                        open(c.id)
                    } label: { Act(title: "新しい時間を足す", icon: "plus.circle.fill", fill: .go, tall: 58) }
                    .buttonStyle(Press())
                }
            }
            ForEach(store.data.calls.sorted { $0.minutes < $1.minutes }) { c in
                Section {
                    Card(title: Plan.time(c.minutes), sub: (c.on ? days(c.days) : "お休み中") + "　" + inside(c.clips), clip: c.clips.first) { open(c.id) } erase: { doomed = c.id }
                }
            }
        }
        .modifier(EraseAsk(id: $doomed) { store.remove($0) })
        .navigationTitle("声をかける時間").navigationBarTitleDisplayMode(.inline)
    }
    private func days(_ d: Set<Int>) -> String {
        if d.count == 7 { return "毎日" }
        if d == Set(2...6) { return "平日" }
        return d.sorted().map { DayPicker.names[$0 - 1] }.joined(separator: "・")
    }
}

struct DayPicker: View {
    static let names = ["日", "月", "火", "水", "木", "金", "土"]
    @Binding var days: Set<Int>
    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...7, id: \.self) { d in
                let on = days.contains(d)
                Button {
                    if on { if days.count > 1 { days.remove(d) } } else { days.insert(d) }
                } label: {
                    Text(Self.names[d - 1]).font(.headline).foregroundColor(on ? .white : .ink)
                        .frame(maxWidth: .infinity, minHeight: 44).background(RoundedRectangle(cornerRadius: 10).fill(on ? Color.phone : Color(.systemGray5)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.names[d - 1] + "曜日").accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

func clockBinding(_ m: Binding<Int>) -> Binding<Date> {
    Binding(get: { Calendar.current.date(bySettingHour: m.wrappedValue / 60, minute: m.wrappedValue % 60, second: 0, of: Date()) ?? Date() },
            set: { m.wrappedValue = Plan.minutes($0) })
}

/// 編集のページに共通の、「できた」「消す」と、文字入力を閉じるボタン
struct EditFrame: ViewModifier {
    let id: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var doomed: UUID?
    @Binding var asking: Bool
    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: asking) { if $0 { asking = false; doomed = id } }
            .modifier(EraseAsk(id: $doomed) { x in
                dismiss()
                // 前の画面に戻ってから消す
                Task { try? await Task.sleep(nanoseconds: 450_000_000); store.remove(x) }
            })
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("できた") { dismiss() }.bold() }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("入力を終える") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }.bold()
                }
            }
    }
}

struct CallPage: View {
    @StateObject private var clips = ClipsModel()
    let id: UUID
    @EnvironmentObject var store: Store
    @State private var asking = false

    private var item: Binding<CallItem> {
        Binding(get: { store.data.calls.first { $0.id == id } ?? CallItem(minutes: 0, text: "") }, set: { n in
            guard let i = store.data.calls.firstIndex(where: { $0.id == id }) else { return }
            var n = n
            let old = store.data.calls[i]
            if old.minutes != n.minutes || old.days != n.days || old.on != n.on { n.changed = Date() }
            store.data.calls[i] = n
        })
    }
    var body: some View {
        Form {
            Section("時間") {
                DatePicker("鳴らす時間", selection: clockBinding(item.minutes), displayedComponents: .hourAndMinute)
                DayPicker(days: item.days)
                Toggle("この時間に声をかける", isOn: item.on)
            }
            ClipsEditor(clips: item.clips, text: item.wrappedValue.text, model: clips)
            Words(title: "言葉(ビデオがないときと、写真のとき)", text: item.text, clips: item.wrappedValue.clips, model: clips)
            Section { Button { asking = true } label: { Act(title: "この時間を消す", icon: "trash.fill", fill: .erase, tall: 54) }.buttonStyle(Press()) }
        }
        .modifier(ClipsHost(clips: item.clips, model: clips))
        .modifier(EditFrame(id: id, asking: $asking))
        .navigationTitle(Plan.time(item.wrappedValue.minutes)).navigationBarTitleDisplayMode(.inline)
    }
}

/// 機械の声で読む言葉
struct Words: View {
    let title: String
    @Binding var text: String
    let clips: [String]
    @ObservedObject var model: ClipsModel
    var body: some View {
        Section(title) {
            TextField("ここに言葉を入れます", text: $text, axis: .vertical).lineLimit(2...8)
            HStack(spacing: 10) {
                Button { model.show = Message(text: text, clip: clips.first(where: Store.isPhoto)) } label: { Act(title: "声を聞く", icon: "speaker.wave.2.fill") }.disabled(text.isEmpty)
                Button { text = "" } label: { Act(title: "全部消す", icon: "xmark", fill: Color(.systemGray5), ink: .ink) }.disabled(text.isEmpty).accessibilityLabel("言葉を全部消す")
            }
            .buttonStyle(Press())
        }
    }
}

struct AsksPage: View {
    let open: (UUID) -> Void
    @EnvironmentObject var store: Store
    @State private var doomed: UUID?
    static let limit = 5
    private let samples = [
        ("ごはんはどこ？", "冷蔵庫に入っているよ。温めて食べてね。"),
        ("今どこにいるの？", "仕事に行っているよ。心配しないでね。"),
        ("テレビのつけ方は？", "リモコンの、左上の赤いボタンを押してね。"),
        ("ごみの日はいつ？", "ごみは私が出すから、そのままで大丈夫だよ。"),
    ]
    var body: some View {
        List {
            Section {
                if store.data.asks.count < Self.limit {
                    Menu {
                        ForEach(samples, id: \.0) { x in Button(x.0) { add(x.0, x.1) } }
                        if !store.data.asks.contains(where: { $0.day == true }) {
                            Button("今日は何曜日？") { store.data.asks.append(AskItem(question: "今日は何曜日？", text: "", day: true)) }
                        }
                        Button { add("", "") } label: { Label("自分で言葉を決める", systemImage: "pencil") }
                    } label: { Act(title: "新しいボタンを足す", icon: "plus.circle.fill", fill: .go, tall: 58) }
                }
            } footer: { Text("親御さんがよく聞くことを、5つまで入れられます。ここにあるボタンだけが、親御さんの画面に出ます。変えてから出るまで、1分ほどかかることがあります。") }
            ForEach(store.data.asks) { a in
                Section {
                    Card(title: a.question.isEmpty ? "(言葉がまだありません)" : a.question, sub: a.day == true ? "機械の声が、日付と曜日を答えます" : inside(a.clips), clip: a.clips.first, fixed: a.day == true) { open(a.id) } erase: { doomed = a.id }
                }
            }
        }
        .modifier(EraseAsk(id: $doomed) { store.remove($0) })
        .navigationTitle("押すボタン").navigationBarTitleDisplayMode(.inline)
    }
    private func add(_ q: String, _ t: String) {
        let a = AskItem(question: q, text: t)
        store.data.asks.append(a)
        open(a.id)
    }
}

struct AskPage: View {
    @StateObject private var clips = ClipsModel()
    let id: UUID
    @EnvironmentObject var store: Store
    @State private var asking = false
    private var item: Binding<AskItem> {
        Binding(get: { store.data.asks.first { $0.id == id } ?? AskItem(question: "", text: "") },
                set: { n in if let i = store.data.asks.firstIndex(where: { $0.id == id }) { store.data.asks[i] = n } })
    }
    private var until: Binding<Int> { Binding(get: { item.wrappedValue.until ?? 18 * 60 }, set: { item.wrappedValue.until = $0 }) }
    var body: some View {
        Form {
            Section {
                HStack {
                    TextField("例：めがねはどこ？", text: item.question).font(.title3.bold())
                    if !item.wrappedValue.question.isEmpty {
                        Button { item.wrappedValue.question = "" } label: { Image(systemName: "xmark.circle.fill").font(.title2).foregroundColor(.secondary).frame(width: 44, height: 44) }
                            .buttonStyle(.plain).accessibilityLabel("ボタンの言葉を消す")
                    }
                }
            } header: { Text("ボタンに出す言葉") } footer: { if item.wrappedValue.question.isEmpty { Text("言葉を入れるまで、親御さんの画面には出ません。") } }
            ClipsEditor(clips: item.clips, text: item.wrappedValue.text, model: clips)
            Words(title: "答えの言葉(ビデオがないときと、写真のとき)", text: item.text, clips: item.wrappedValue.clips, model: clips)
            Section {
                Toggle("時間を過ぎたら、答えを変える", isOn: Binding(get: { item.wrappedValue.until != nil }, set: { item.wrappedValue.until = $0 ? 18 * 60 : nil }))
                if item.wrappedValue.until != nil {
                    DatePicker("変える時間", selection: clockBinding(until), displayedComponents: .hourAndMinute)
                    TextField("過ぎたあとの言葉", text: item.after, axis: .vertical).lineLimit(2...6)
                }
            } footer: { Text("「6時に帰るよ」のビデオが、6時を過ぎてからも流れるのを防ぎます。") }
            Section { Button { asking = true } label: { Act(title: "このボタンを消す", icon: "trash.fill", fill: .erase, tall: 54) }.buttonStyle(Press()) }
        }
        .modifier(ClipsHost(clips: item.clips, model: clips))
        .modifier(EditFrame(id: id, asking: $asking))
        .navigationTitle("ボタンを変える").navigationBarTitleDisplayMode(.inline)
    }
}

struct LogPage: View {
    @EnvironmentObject var store: Store
    var body: some View {
        List {
            if store.data.log.isEmpty { Text("まだ記録はありません") }
            ForEach(groups, id: \.0) { g in
                Section(g.0) {
                    ForEach(g.1) { l in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(Plan.time(Plan.minutes(l.date))).monospacedDigit().bold()
                            Text(l.text)
                        }
                    }
                }
            }
        }
        .navigationTitle("見た記録").navigationBarTitleDisplayMode(.inline)
    }
    private var groups: [(String, [LogItem])] {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M月d日 EEEE"
        return Dictionary(grouping: store.data.log) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }.map { (f.string(from: $0.key), $0.value.reversed()) }
    }
}

struct PlacePage: View {
    private let list: [(String, String, String)] = [
        ("1.circle.fill", "充電しながら立てて置く", "置くだけで充電できる台か、充電の線をつないだ台に立てます。たてでも、よこでも使えます。"),
        ("2.circle.fill", "アプリを開いたままにする", "このアプリを開いている間は、画面が消えません。閉じているときは、ビデオは自動で流れず、お知らせだけが出ます。"),
        ("3.circle.fill", "ほかのアプリに移らないようにする", "iPhoneの「設定」→「アクセシビリティ」→「アクセスガイド」を入れます。このアプリに戻り、横のボタンを3回続けて押すと、このアプリだけが使える形になります。"),
        ("4.circle.fill", "音量を大きめにする", "前の画面の「今すぐ鳴らして試す」で、離れた所から聞こえるか確かめてください。"),
        ("5.circle.fill", "電池を傷めない", "iPhone 15以降は、「設定」→「バッテリー」で、充電を80%で止められます。日なたや暖房のそばには置かないでください。画面が浮いたり、本体がふくらんだりしたら、使うのをやめてください。"),
        ("6.circle.fill", "ふだん使っているiPhoneでもよい", "置いたままにしなくても使えます。アプリを閉じている間に届いたものは、お知らせが出て、アプリを開くと流れます。3日より前のものは、鳴らずに「これまでに届いたもの」に入ります。"),
    ]
    var body: some View {
        List(list, id: \.1) { x in
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: x.0).font(.title).foregroundColor(.wood).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) { Text(x.1).font(.headline); Text(x.2) }
            }
            .padding(.vertical, 6)
        }
        .navigationTitle("置き方と充電").navigationBarTitleDisplayMode(.inline)
    }
}
