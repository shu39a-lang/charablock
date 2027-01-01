import SwiftUI

extension CallItem {
    var kindName: String { clips.first.map { Store.isPhoto($0) ? "写真" : "ビデオ" } ?? "ことば" }
    /// 機械の声で読むときと同じ言葉
    var words: String { Message(text: text, clip: clips.first).words }
}

/// ふだんの画面。時計と、最後に届いたものを飾った部屋
struct StandView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store
    @Environment(\.verticalSizeClass) private var tall
    private var low: Bool { tall == .compact }      // よこ向き
    /// 暗いときも、時計だけは読めるようにする
    private var glow: Color { router.dark ? Color(red: 0.93, green: 0.72, blue: 0.5) : .ink }
    private var night: Color { Color(red: 0.09, green: 0.045, blue: 0.025) }
    private var latest: CallItem? { store.data.received(now: router.now).first }

    var body: some View {
        Group { if low { wide } else { high } }
            .background((router.dark ? night : Color.wall).ignoresSafeArea().onTapGesture { router.touch() })
            .animation(.easeInOut(duration: 1), value: router.dark)
            .buttonStyle(Press())
            .task(id: router.likely) { VoiceBox.shared.prepare(router.likely) }
    }

    private var high: some View {
        VStack(spacing: 0) {
            clock.padding(.top, 2)
            trouble.padding(.top, 4)
            HStack(alignment: .bottom, spacing: 6) {
                Vase().frame(width: 54, height: 118)
                GiftFrame(item: latest, caption: true).frame(maxWidth: 260).zIndex(1)
                Lamp(on: !router.dark).frame(width: 64).frame(maxHeight: 206)
            }
            .padding(.top, 10).padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .clipped()
            .opacity(router.dark ? 0.35 : 1)
            .layoutPriority(-1)
            ZStack(alignment: .top) {
                Color.wood
                Color.shelf.frame(height: 8)
                if store.data.kind != .solo { past(23).padding(.top, 17).padding(.horizontal, 18) }
            }
            .frame(height: store.data.kind == .solo ? 20 : 84)
            .opacity(router.dark ? 0.4 : 1)
            VStack(spacing: 10) {
                keys
                if store.data.kind != .child { SettingsKey() }
            }
            .opacity(router.dark ? 0.4 : 1)
            .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 8)
            .background((router.dark ? night : Color.cream).ignoresSafeArea(edges: .bottom))
        }
    }

    private var wide: some View {
        Split {
            VStack(spacing: 10) {
                GiftFrame(item: latest, caption: true).layoutPriority(-1)
                trouble
                if store.data.kind != .solo { past(20) }
                if store.data.kind != .child { SettingsKey() }
            }
            .opacity(router.dark ? 0.35 : 1)
        } b: {
            VStack(spacing: 12) {
                clock
                keys.opacity(router.dark ? 0.4 : 1)
            }
        }
    }

    private var clock: some View {
        VStack(spacing: 0) {
            Text(Plan.time(Plan.minutes(router.now))).font(.system(size: low ? 64 : 84, weight: .black)).monospacedDigit().fixedSize()
                .padding(.vertical, low ? 0 : -8)
            Text(day).font(.system(size: 27, weight: .heavy)).fixedSize()
        }
        .foregroundColor(glow)
        .accessibilityElement(children: .combine)
    }

    private var trouble: some View {
        ForEach(router.trouble, id: \.self) { t in
            Text(t).font(.system(size: 18, weight: .bold)).padding(.horizontal, 14).padding(.vertical, 5)
                .background(Capsule().fill(Color.cream)).opacity(router.dark ? 0.35 : 1)
        }
    }

    private func past(_ size: CGFloat) -> some View {
        Button { router.past(true) } label: { BigLabel(title: "これまでに届いたもの", icon: "photo.on.rectangle.angled", size: size, height: low ? 46 : 56) }
            .accessibilityLabel("これまでに届いたもの")
    }

    @ViewBuilder private var keys: some View {
        if let w = router.pending {
            Button { router.play(w) } label: { BigLabel(title: "\(store.data.childName)から\n\(w.sent == true ? w.kindName : "ビデオ")が来ています", icon: "play.fill", fill: .go, ink: .white, size: 25) }
        } else {
            asks
        }
        if !store.data.digits.isEmpty { CallButton() }
    }

    private var asks: some View {
        let list = store.data.asks.filter { !$0.question.trimmingCharacters(in: .whitespaces).isEmpty }
        let day = store.data.askDay != false, n = list.count + (day ? 1 : 0)
        // 少ないときは1列にして、言葉を大きく1行で見せる
        let one = n <= 2 && !low
        let many = n > 4
        let h: CGFloat = low ? (many ? 42 : 52) : one || many ? 58 : 70
        return LazyVGrid(columns: one ? [GridItem()] : [GridItem(spacing: 10), GridItem()], spacing: 10) {
            ForEach(list) { a in Button { router.ask(a) } label: { BigLabel(title: a.question, fill: .white, size: one ? 26 : 20, height: h, edge: true) } }
            if day { Button { router.askDay() } label: { BigLabel(title: "今日は何曜日？", fill: .white, size: one ? 26 : 20, height: h, edge: true) } }
        }
    }

    private var day: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: router.now)
    }
}

/// 届いたビデオの場面・写真・ことば
struct Gift: View {
    let item: CallItem?
    var words: CGFloat = 32
    @EnvironmentObject var store: Store
    @State private var image: UIImage?
    var body: some View {
        Color(red: 1, green: 0.95, blue: 0.82)
            .overlay {
                if let item, item.clips.isEmpty {
                    Text(item.words).font(.system(size: words, weight: .heavy)).foregroundColor(.ink).minimumScaleFactor(0.4).padding(10)
                } else if let i = item == nil ? store.face : image {
                    Image(uiImage: i).resizable().scaledToFill()
                } else {
                    Image("FaceA").resizable().scaledToFill()
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .task(id: item?.clips.first) {
                guard let c = item?.clips.first else { image = nil; return }
                let i = await Store.picture(c, 1000)
                if !Task.isCancelled { image = i }
            }
    }
}

/// 木の額。最後に届いたものを入れる。押すと、もう一度見られる
struct GiftFrame: View {
    let item: CallItem?
    var caption = false
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store
    var body: some View {
        if caption, let item {
            Button { router.again(item) } label: { frame }
                .accessibilityLabel("\(store.data.childName)から届いた\(item.kindName)を見る。\(item.clips.isEmpty ? item.words : "")")
        } else { frame.accessibilityHidden(true) }
    }
    private var frame: some View {
        VStack(spacing: 0) {
            Gift(item: item)
                .overlay {
                    if caption, item?.kindName == "ビデオ" {
                        Image(systemName: "play.fill").font(.system(size: 28)).foregroundColor(.white).frame(width: 64, height: 64).background(Circle().fill(Color.ink.opacity(0.75)))
                    }
                }
            if caption, store.data.kind != .solo {
                Text(item.map { "\(store.data.childName)から　\(stamp($0.at))" } ?? "ここに届きます").font(.system(size: 19, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundColor(.ink).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 36).background(Color.cream)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.wood))
        .contentShape(Rectangle())
    }
}

/// これまでに届いたもの
struct PastView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store
    var body: some View {
        let list = store.data.received(now: router.now)
        VStack(spacing: 0) {
            Text("これまでに届いたもの").font(.system(size: 30, weight: .black)).lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 18).padding(.vertical, 12).accessibilityAddTraits(.isHeader)
            ScrollView {
                LazyVStack(spacing: 14) {
                    if list.isEmpty { Text("まだ、届いていません").font(.system(size: 26, weight: .heavy)).padding(.top, 60) }
                    ForEach(list) { x in Button { router.again(x) } label: { card(x) }.accessibilityLabel("\(stamp(x.at))、\(store.data.childName)から届いた\(x.kindName)を見る。\(x.words)") }
                }
                .padding(18)
            }
            .frame(maxWidth: .infinity)
            .background(Color.cream)
            Button { router.past(false) } label: { BigLabel(title: "もどる", icon: "chevron.left", fill: .phone, ink: .white, size: 28, height: 68) }
                .accessibilityLabel("もどる")
                .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 8)
                .background(Color.wood.ignoresSafeArea(edges: [.bottom, .horizontal]))
        }
        .background(Color.wall.ignoresSafeArea())
        .buttonStyle(Press())
    }

    private func card(_ x: CallItem) -> some View {
        HStack(spacing: 14) {
            if !x.clips.isEmpty {
                Gift(item: x).frame(width: 118, height: 118).clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay { if x.kindName == "ビデオ" { Image(systemName: "play.circle.fill").font(.system(size: 46)).foregroundStyle(.white, Color.ink.opacity(0.75)) } }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(stamp(x.at)).font(.system(size: 24, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                Text(x.kindName).font(.system(size: 20, weight: .bold)).foregroundColor(.wood)
                if x.kindName != "ビデオ", !x.words.isEmpty {
                    Text(x.words).font(.system(size: 22, weight: .bold)).lineLimit(x.clips.isEmpty ? 5 : 2).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundColor(.ink).padding(14)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.wood.opacity(0.45), lineWidth: 2))
        .contentShape(Rectangle())
    }
}

struct CallButton: View {
    @Environment(\.verticalSizeClass) private var tall
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store
    var body: some View {
        Button { router.call() } label: { BigLabel(title: "\(store.data.childName)に電話する", icon: "phone.fill", fill: .phone, ink: .white, height: tall == .compact ? 58 : 74) }
    }
}

/// 押すだけで設定が開く
struct SettingsKey: View {
    @EnvironmentObject var router: Router
    var body: some View {
        Button { router.settings = true } label: { BigLabel(title: "家族の設定", icon: "gearshape.fill", fill: .white, size: 19, height: 46, edge: true) }
    }
}
