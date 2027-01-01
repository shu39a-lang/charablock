import SwiftUI

extension Color {
    static let brick = Color(red: 0.722, green: 0.224, blue: 0.102)
    static let shelf = Color(red: 0.604, green: 0.322, blue: 0.157)
}

/// 娘さんのiPhoneのトップ画面。お母さんの部屋の絵の中に、最後に届けたものを飾る
struct ChildHome: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sync: Sync
    @EnvironmentObject var router: Router
    @ObservedObject private var purchases = PurchaseStore.shared
    @State private var path = NavigationPath()
    @State private var solo = false
    @State private var show: Message?
    private var parent: String { store.data.parent.isEmpty ? "親御さん" : store.data.parent }
    private var last: SentItem? { store.data.sent?.first }
    private var live: Bool { store.data.status.map { Date().timeIntervalSince($0.seen) < 2700 } ?? false }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 0) {
                    Text("\(parent)に届ける").font(.system(size: 29, weight: .black)).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.top, 10)
                        .accessibilityAddTraits(.isHeader)
                    room
                    VStack(spacing: 14) {
                        state
                        if store.data.status != nil {
                            send
                            if let t = purchases.homeText {
                                Button { purchases.openPaywall() } label: { BigLabel(title: t, icon: "gift.fill", fill: .wall, size: 17, height: 50) }.accessibilityLabel(t)
                            }
                        } else { link }
                        rows
                        Text("\(parent)のiPhoneは、置いたままでも、ふだん使いながらでも大丈夫です。アプリを閉じているときは、お知らせで届きます。")
                            .font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
                        Text("毎日の声かけのためのアプリです。急な病気や事故を見つけたり、知らせたりするものではありません。")
                            .font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 28)
                    .background(Color.cream)
                }
            }
            .background(VStack(spacing: 0) { Color.wall; Color.cream }.ignoresSafeArea())
            .overlay(alignment: .top) { Color.wall.frame(height: 0).background(Color.wall.ignoresSafeArea(edges: .top)) }
            .buttonStyle(Press())
            .refreshable { await sync.run() }
            .alert("この1台だけで使いますか？", isPresented: $solo) {
                Button("はい") { Task { await sync.leave() } }
                Button("やめる", role: .cancel) {}
            } message: { Text("入れた時間やビデオは残ります。送った招待は使えなくなります。") }
            .fullScreenCover(isPresented: Binding(get: { show != nil }, set: { if !$0 { show = nil } })) {
                if let m = show { PlayView(message: m) { show = nil }.environmentObject(store).foregroundColor(.ink) }
            }
            .navigationTitle("トップ画面").navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Page.self) { PageView(page: $0) { path.append($0) } }
            .navigationDestination(for: UUID.self) { EditPage(id: $0) }
        }
        .tint(.phone)
        #if DEBUG
        .onAppear { if path.isEmpty, let p = ProcessInfo.processInfo.arguments.compactMap({ Page(rawValue: $0) }).first { path.append(p) } }
        #endif
    }

    // MARK: 部屋の絵

    private var room: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 8) {
                Vase().frame(width: 54, height: 118)
                picture.zIndex(1)      // 明かりは額の後ろを通す
                Lamp(on: live).frame(width: 64, height: 206)
            }
            .padding(.top, 14)
            .frame(maxWidth: .infinity)
            ZStack(alignment: .top) {
                Color.wood
                Color.shelf.frame(height: 9)
                Button { router.look(true) } label: {
                    Label("\(parent)の画面を見る", systemImage: "eye.fill").font(.system(size: 17, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 20).frame(minHeight: 44).background(Capsule().fill(Color.cream)).contentShape(Capsule())
                }
                .padding(.top, 19).padding(.horizontal, 20)
            }
            .frame(height: 74)
        }
        .clipped()
    }

    /// 木の額。最後に届けたものと、その返事
    private var picture: some View {
        Button { if let x = last { show = Message(text: x.text, clip: x.clip) } } label: {
            VStack(spacing: 0) {
                Snap(clip: last?.clip).frame(width: 206, height: 138).clipped()
                    .overlay {
                        if last != nil { Image(systemName: "play.fill").font(.title2).foregroundColor(.white).frame(width: 52, height: 52).background(Circle().fill(Color.ink.opacity(0.78))) }
                    }
                VStack(spacing: 1) {
                    Text(caption).font(.system(size: 18, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    if let x = last { Text(stamp(x.date) + "に届けたもの").font(.system(size: 13, weight: .bold)).foregroundColor(.wood) }
                }
                .padding(.horizontal, 8).frame(width: 206, height: 54).background(Color.cream)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.wood))
        }
        .disabled(last == nil || gone)
        .accessibilityLabel(last.map { "最後に届けたもの。\($0.state)" } ?? "まだ何も届けていません")
    }
    private var gone: Bool { last?.clip.map { !FileManager.default.fileExists(atPath: Store.url($0).path) } ?? false }
    private var caption: String {
        guard let s = last?.state else { return "ここに飾られます" }
        return s.hasPrefix("「わかったよ」") ? "「わかったよ」" : s
    }

    // MARK: ようす・届ける

    @ViewBuilder private var state: some View {
        if let s = store.data.status {
            HStack(spacing: 10) {
                Circle().fill(live ? Color.go : Color.gray).frame(width: 12, height: 12).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(live ? "\(parent)のアプリは動いています" : "\(parent)のアプリは閉じています").font(.headline)
                    Text(live ? (s.charging ? "充電しながら置いてあります" : "充電器からはずれています") : "最後に動いていたのは \(stamp(s.seen))。届けると、お知らせが出ます。").font(.subheadline)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
        }
        if let p = sync.problem { Text(p).font(.subheadline).foregroundColor(.erase).frame(maxWidth: .infinity, alignment: .leading) }
    }

    private var send: some View {
        VStack(spacing: 10) {
            Button { paid(.send) } label: { BigLabel(title: "ビデオを届ける", icon: "video.fill", fill: .brick, ink: .white, size: 26, height: 82) }.accessibilityLabel("ビデオを届ける")
            HStack(spacing: 10) {
                Button { paid(.photo) } label: { BigLabel(title: "写真", icon: "photo.fill", fill: .white, size: 19, height: 58) }.accessibilityLabel("写真を届ける")
                Button { paid(.words) } label: { BigLabel(title: "ことば", icon: "text.bubble.fill", fill: .white, size: 19, height: 58) }.accessibilityLabel("ことばを届ける")
            }
        }
    }

    private var link: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("まず、\(parent)のiPhoneとつなぎます").font(.headline)
            Button { path.append(Page.invite) } label: { BigLabel(title: "つなぐ", icon: "link", fill: .brick, ink: .white, size: 26, height: 82) }.accessibilityLabel("つなぐ")
            Button { solo = true } label: { BigLabel(title: "つながずに、この1台だけで使う", fill: .white, size: 17, height: 52) }.accessibilityLabel("つながずに、この1台だけで使う")
        }
    }

    /// 届けることと、変えることは、無料体験中か、買ったあとだけ
    private func paid(_ p: Page) { purchases.use { path.append(p) } }

    private var rows: some View {
        VStack(spacing: 0) {
            row(.calls, "clock.fill", "毎日の声かけ", "1日\(store.data.calls.filter(\.on).count)回")
            Divider().padding(.leading, 62)
            row(.asks, "questionmark.bubble.fill", "\(parent)が押すボタン", store.data.asks.map(\.question).filter { !$0.isEmpty }.joined(separator: "、"))
            if store.data.status != nil {
                Divider().padding(.leading, 62)
                row(.sent, "paperplane.fill", "届けたもの", "\(store.data.sent?.count ?? 0)件")
                Divider().padding(.leading, 62)
                row(.log, "list.bullet.clipboard.fill", "\(parent)のようす", store.data.log.last.map { stamp($0.date) + "　" + $0.text } ?? "まだありません")
            }
            Divider().padding(.leading, 62)
            row(.guide, "play.rectangle.fill", "使い方", "ビデオと文の説明")
            Divider().padding(.leading, 62)
            row(.setup, "gearshape.fill", "設定", "名前・つなぐ・置き方・料金")
        }
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.white))
    }

    private func row(_ p: Page, _ icon: String, _ title: String, _ sub: String) -> some View {
        Button { if p == .calls || p == .asks { paid(p) } else { path.append(p) } } label: {
            HStack {
                RowLabel(icon: icon, title: title, sub: sub)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.subheadline.bold()).foregroundColor(.wood).accessibilityHidden(true)
            }
            .padding(.horizontal, 14).frame(minHeight: 60).contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
    }
}

/// 額に入れる絵。まだなければ、娘さんの絵
private struct Snap: View {
    let clip: String?
    @State private var image: UIImage?
    var body: some View {
        Color(red: 1, green: 0.89, blue: 0.66)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Image("FaceA").resizable().scaledToFit().padding(.top, 8) } }
            .task(id: clip) { 
                guard let clip else { image = nil; return }
                let i = await Store.picture(clip, 700)
                if !Task.isCancelled { image = i }      // 先に読み始めた古い絵で、上書きしない
            }
    }
}

struct Vase: View {
    var body: some View {
        Canvas { c, s in
            func stem(_ x: CGFloat, _ y: CGFloat) -> Path { Path { $0.move(to: CGPoint(x: 27, y: 74)); $0.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: 27, y: y + 20)) } }
            func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ k: Color) { c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(k)) }
            for p in [(27.0, 16.0), (10, 36), (45, 34)] { c.stroke(stem(p.0, p.1), with: .color(.go), style: StrokeStyle(lineWidth: 4, lineCap: .round)) }
            dot(27, 14, 12, Color(red: 0.85, green: 0.29, blue: 0.23)); dot(11, 36, 10, .white); dot(44, 34, 10, Color(red: 0.97, green: 0.79, blue: 0.28))
            c.fill(Path { $0.addLines([CGPoint(x: 8, y: 68), CGPoint(x: 46, y: 68), CGPoint(x: 40, y: s.height), CGPoint(x: 14, y: s.height)]) }, with: .color(.cream))
        }
        .accessibilityHidden(true)
    }
}

/// アプリが動いている間だけ、明かりがつく
struct Lamp: View {
    let on: Bool
    var body: some View {
        Canvas { c, s in
            c.fill(Path(CGRect(x: 29, y: 50, width: 6, height: s.height - 50)), with: .color(.ink))
            c.fill(Path(roundedRect: CGRect(x: 10, y: s.height - 7, width: 44, height: 7), cornerRadius: 3.5), with: .color(.ink))
            c.fill(Path { $0.addLines([CGPoint(x: 16, y: 0), CGPoint(x: 48, y: 0), CGPoint(x: 63, y: 54), CGPoint(x: 1, y: 54)]) }, with: .color(on ? Color(red: 1, green: 0.95, blue: 0.8) : Color(red: 0.62, green: 0.45, blue: 0.34)))
        }
        .background(alignment: .bottom) {
            if on {
                Path { $0.addLines([CGPoint(x: 51, y: 0), CGPoint(x: 109, y: 0), CGPoint(x: 160, y: 152), CGPoint(x: 0, y: 152)]) }
                    .fill(Color(red: 1, green: 0.89, blue: 0.66).opacity(0.6)).frame(width: 160, height: 152)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 届けたものの一覧。見返す・消す
struct SentPage: View {
    @EnvironmentObject var store: Store
    @State private var show: Message?
    @State private var doomed: [UUID] = []
    @State private var asking = false
    private var parent: String { store.data.parent.isEmpty ? "親御さん" : store.data.parent }
    private var list: [SentItem] { store.data.sent ?? [] }
    var body: some View {
        List {
            Section {
                if list.isEmpty { Text("まだありません") }
                ForEach(list) { x in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Thumb(clip: x.clip, side: 60)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(x.state).font(.headline).foregroundColor(x.done ? .go : .ink)
                                Text(stamp(x.date) + "に送信").font(.subheadline).foregroundColor(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        HStack(spacing: 10) {
                            Button { show = Message(text: x.text, clip: x.clip) } label: { Act(title: "見る", icon: "play.fill") }.accessibilityLabel(stamp(x.date) + "のものを見る")
                            Button { ask([x.id]) } label: { Act(title: "消す", icon: "trash.fill", fill: .erase) }.accessibilityLabel(stamp(x.date) + "のものを消す")
                        }
                        .buttonStyle(Press())
                    }
                    .padding(.vertical, 4)
                }
            } footer: { Text("1週間たったものは、自動で消えます。消すと、あなたのiCloudの空きも増えます。") }
            if list.count > 1 {
                Section { Button { ask(list.map(\.id)) } label: { Act(title: "全部消す", icon: "trash.fill", fill: .erase, tall: 56) }.buttonStyle(Press()).accessibilityLabel("全部消す") }
            }
        }
        .alert(doomed.count > 1 ? "届けたものを、全部消しますか？" : "これを消しますか？", isPresented: $asking) {
            Button("はい、消します", role: .destructive) { Sync.shared.erase(doomed) }
            Button("やめる", role: .cancel) {}
        } message: { Text("このアプリとiCloudから消えます。\(parent)がまだ見ていないものは、届かなくなることがあります。もう届いたものは、\(parent)のiPhoneに残ります。") }
        .fullScreenCover(isPresented: Binding(get: { show != nil }, set: { if !$0 { show = nil } })) {
            if let m = show { PlayView(message: m) { show = nil }.environmentObject(store).foregroundColor(.ink) }
        }
        .navigationTitle("届けたもの").navigationBarTitleDisplayMode(.inline)
    }
    private func ask(_ ids: [UUID]) { doomed = ids; asking = true }
}

struct ChildSetup: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var purchases = PurchaseStore.shared
    private var parent: String { store.data.parent.isEmpty ? "親御さん" : store.data.parent }
    var body: some View {
        List {
            NavigationLink(value: Page.people) { RowLabel(icon: "person.fill", title: "名前と電話番号", sub: store.data.childName) }
            NavigationLink(value: Page.invite) { RowLabel(icon: "link", title: "つなぐ", sub: store.data.status == nil ? "まだつながっていません" : "つながっています") }
            NavigationLink(value: Page.place) { RowLabel(icon: "powerplug.fill", title: "\(parent)のiPhoneの置き方", sub: "置いたままでも、ふだん使いでも") }
            Button { purchases.openPaywall() } label: { RowLabel(icon: "yensign.circle.fill", title: "料金", sub: purchases.planText) }.foregroundColor(.ink)
        }
        .navigationTitle("設定").navigationBarTitleDisplayMode(.inline)
    }
}
