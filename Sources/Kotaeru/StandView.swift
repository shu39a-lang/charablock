import SwiftUI

/// ふだんの画面。時計と写真立て
struct StandView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store
    @Environment(\.verticalSizeClass) private var tall
    private var low: Bool { tall == .compact }      // よこ向き
    /// 暗いときも、時計だけは読めるようにする
    private var glow: Color { router.dark ? Color(red: 0.93, green: 0.72, blue: 0.5) : .ink }

    var body: some View {
            Split {
                VStack(spacing: 10) {
                    Frame(photo: store.face).layoutPriority(-1)
                    ForEach(router.trouble, id: \.self) { t in
                        Text(t).font(.system(size: 18, weight: .bold)).padding(.horizontal, 14).padding(.vertical, 6)
                            .background(Capsule().fill(Color.cream))
                    }
                    if low { SettingsKey(color: glow) }
                }
                .opacity(router.dark ? 0.35 : 1)
            } b: {
                VStack(spacing: 12) {
                    VStack(spacing: 0) {
                        Text(Plan.time(Plan.minutes(router.now))).font(.system(size: low ? 64 : 92, weight: .black)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5)
                        Text(day).font(.system(size: 27, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .foregroundColor(glow)
                    .accessibilityElement(children: .combine)
                    Group {
                    if let w = router.waiting {
                        Button { router.play(w) } label: { BigLabel(title: "\(store.data.childName)から\nビデオが来ています", icon: "play.fill", fill: .go, ink: .white, size: 25) }
                    } else {
                        asks
                    }
                    if !store.data.digits.isEmpty { CallButton() }
                    if !low { SettingsKey(color: glow) }
                    }
                    .opacity(router.dark ? 0.4 : 1)
                }
            }
        .background((router.dark ? Color(red: 0.09, green: 0.045, blue: 0.025) : Color.wall).ignoresSafeArea().onTapGesture { router.touch() })
        .animation(.easeInOut(duration: 1), value: router.dark)
        .buttonStyle(Press())
    }

    private var asks: some View {
        let list = Array(store.data.asks.prefix(3))
        // 少ないときは1列にして、言葉を大きく1行で見せる
        let one = list.count <= 1 && !low
        let h: CGFloat = low ? 52 : one ? 62 : 74
        return LazyVGrid(columns: one ? [GridItem()] : [GridItem(spacing: 12), GridItem()], spacing: 12) {
            ForEach(list) { a in Button { router.ask(a) } label: { BigLabel(title: a.question, size: one ? 26 : 22, height: h) } }
            Button { router.askDay() } label: { BigLabel(title: "今日は何曜日？", size: one ? 26 : 22, height: h) }
        }
    }

    private var day: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: router.now)
    }
}

struct CallButton: View {
    @Environment(\.verticalSizeClass) private var tall
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store
    var body: some View {
        Button { router.call() } label: { BigLabel(title: "\(store.data.childName)に電話する", icon: "phone.fill", fill: .phone, ink: .white, height: tall == .compact ? 60 : 84) }
    }
}

/// 親がまちがえて設定に入らないよう、2秒押し続けると開く
struct SettingsKey: View {
    var color = Color.ink
    @EnvironmentObject var router: Router
    @State private var holding = false
    var body: some View {
        Text(holding ? "そのまま押し続けてください" : "家族の設定(2秒 押し続ける)")
            .font(.system(size: 16, weight: .bold)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 2, maximumDistance: 40) { holding = false; router.settings = true } onPressingChanged: { holding = $0; router.touch() }
            .accessibilityElement().accessibilityLabel("家族の設定").accessibilityAddTraits(.isButton)
            .accessibilityAction { router.settings = true }
    }
}
