import SwiftUI

/// はじめて開いたとき。家族が入れる
struct FirstView: View {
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
                        d.ready = true
                        store.data = d
                        Router.shared.settings = true
                        Task { await store.askNotify() }
                    } label: { Text("はじめる").font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 44) }
                    .disabled(name.isEmpty)
                } footer: { Text("名前も番号もビデオも、このiPhoneの中だけに残ります。次に出る「通知」は「許可」を押してください。") }
            }
            .navigationTitle("何度でも答えるよ")
        }
        .tint(.phone)
    }
}

enum Page: String, Hashable { case people, calls, asks, place, log }

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("準備　上から順に") {
                    row(.people, "person.fill", "名前と電話番号", store.data.digits.isEmpty ? "電話番号がまだです" : store.data.childName)
                    row(.calls, "clock.fill", "声をかける時間とビデオ", "1日\(store.data.calls.filter(\.on).count)回")
                    row(.asks, "questionmark.bubble.fill", "聞きたいときに押すボタン", store.data.asks.map(\.question).joined(separator: "、"))
                    row(.place, "powerplug.fill", "置き方と充電", "つけたままにする方法")
                    Button { if let c = store.data.calls.first { router.ring(c, test: true) } } label: {
                        Label("今すぐ鳴らして試す", systemImage: "bell.fill").font(.headline)
                    }.disabled(store.data.calls.isEmpty)
                }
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
                Section {
                    Link("プライバシーポリシー", destination: URL(string: "https://github.com/shu39a-lang/charablock/blob/feature/kotaeru-1.0/PRIVACY.md")!)
                } footer: { Text("毎日の声かけのためのアプリです。急な病気や事故を見つけたり、知らせたりするものではありません。") }
            }
            .navigationTitle("家族の設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("できた") { router.settings = false }.bold() } }
            .navigationDestination(for: Page.self) { p in
                switch p {
                case .people: PeoplePage()
                case .calls: CallsPage()
                case .asks: AsksPage()
                case .place: PlacePage()
                case .log: LogPage()
                }
            }
            .navigationDestination(for: UUID.self) { id in
                if store.data.calls.contains(where: { $0.id == id }) { CallPage(id: id) } else { AskPage(id: id) }
            }
        }
        .tint(.phone)
        .onAppear {
            #if DEBUG
            let a = ProcessInfo.processInfo.arguments
            if let p = a.compactMap({ Page(rawValue: $0) }).first { path.append(p) }
            if a.contains("edit"), let c = store.data.calls.first { path.append(Page.calls); path.append(c.id) }
            #endif
        }
    }

    private func row(_ p: Page, _ icon: String, _ title: String, _ sub: String) -> some View {
        NavigationLink(value: p) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).foregroundColor(.wood).frame(width: 34).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    if !sub.isEmpty { Text(sub).font(.subheadline).foregroundColor(.secondary).lineLimit(1) }
                }
            }
            .padding(.vertical, 5)
        }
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

struct CallsPage: View {
    @EnvironmentObject var store: Store
    static let limit = 8      // iPhoneのお知らせは64件まで。8回×7曜日で収まる
    var body: some View {
        List {
            ForEach(store.data.calls.sorted { $0.minutes < $1.minutes }) { c in
                NavigationLink(value: c.id) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(Plan.time(c.minutes)).font(.title2.bold()).monospacedDigit()
                            Spacer()
                            Text(c.on ? days(c.days) : "お休み中").font(.subheadline)
                        }
                        Text(c.clips.isEmpty ? "絵と機械の声" : "ビデオ \(c.clips.count)本").font(.subheadline).foregroundColor(.secondary)
                    }
                }
            }
            if store.data.calls.count < Self.limit {
                Button { store.data.calls.append(CallItem(minutes: 15 * 60, text: "\(store.data.parent.isEmpty ? "" : store.data.parent + "、")これはビデオだよ。お茶の時間だよ。")) } label: { Label("時間を足す", systemImage: "plus.circle.fill") }
            }
        }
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

struct CallPage: View {
    @StateObject private var clips = ClipsModel()
    let id: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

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
            Section {
                Toggle("この時間に声をかける", isOn: item.on)
                DatePicker("時間", selection: clockBinding(item.minutes), displayedComponents: .hourAndMinute)
                DayPicker(days: item.days)
            }
            ClipsEditor(clips: item.clips, text: item.wrappedValue.text, model: clips)
            Section { TextField("言葉", text: item.text, axis: .vertical).lineLimit(3...8) } header: { Text("ビデオがないときの言葉") }
            Section {
                Button("この時間を消す", role: .destructive) {
                    let clips = item.wrappedValue.clips
                    dismiss()
                    store.data.calls.removeAll { $0.id == id }
                    store.drop(clips)
                }
            }
        }
        .modifier(ClipsHost(clips: item.clips, model: clips))
        .navigationTitle(Plan.time(item.wrappedValue.minutes)).navigationBarTitleDisplayMode(.inline)
    }
}

struct AsksPage: View {
    @EnvironmentObject var store: Store
    var body: some View {
        List {
            Section {
                ForEach(store.data.asks) { a in
                    NavigationLink(value: a.id) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(a.question).font(.headline)
                            Text(a.clips.isEmpty ? "絵と機械の声" : "ビデオ \(a.clips.count)本").font(.subheadline).foregroundColor(.secondary)
                        }
                    }
                }
                if store.data.asks.count < 3 {
                    Button { store.data.asks.append(AskItem(question: "ごはんはどこ？", text: "冷蔵庫に入っているよ。温めて食べてね。")) } label: { Label("ボタンを足す", systemImage: "plus.circle.fill") }
                }
            } footer: { Text("親御さんがよく聞くことを、3つまで入れられます。「今日は何曜日？」は、いつも出ます。") }
        }
        .navigationTitle("押すボタン").navigationBarTitleDisplayMode(.inline)
    }
}

struct AskPage: View {
    @StateObject private var clips = ClipsModel()
    let id: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    private var item: Binding<AskItem> {
        Binding(get: { store.data.asks.first { $0.id == id } ?? AskItem(question: "", text: "") },
                set: { n in if let i = store.data.asks.firstIndex(where: { $0.id == id }) { store.data.asks[i] = n } })
    }
    private var until: Binding<Int> { Binding(get: { item.wrappedValue.until ?? 18 * 60 }, set: { item.wrappedValue.until = $0 }) }
    var body: some View {
        Form {
            Section("ボタンの言葉") { TextField("いつ帰ってくる？", text: item.question) }
            ClipsEditor(clips: item.clips, text: item.wrappedValue.text, model: clips)
            Section("ビデオがないときの言葉") { TextField("言葉", text: item.text, axis: .vertical).lineLimit(2...8) }
            Section {
                Toggle("時間を過ぎたら、答えを変える", isOn: Binding(get: { item.wrappedValue.until != nil }, set: { item.wrappedValue.until = $0 ? 18 * 60 : nil }))
                if item.wrappedValue.until != nil {
                    DatePicker("変える時間", selection: clockBinding(until), displayedComponents: .hourAndMinute)
                    TextField("過ぎたあとの言葉", text: item.after, axis: .vertical).lineLimit(2...6)
                }
            } footer: { Text("「6時に帰るよ」のビデオが、6時を過ぎてからも流れるのを防ぎます。") }
            Section {
                Button("このボタンを消す", role: .destructive) {
                    let clips = item.wrappedValue.clips
                    dismiss()
                    store.data.asks.removeAll { $0.id == id }
                    store.drop(clips)
                }
            }
        }
        .modifier(ClipsHost(clips: item.clips, model: clips))
        .navigationTitle("押すボタン").navigationBarTitleDisplayMode(.inline)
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
