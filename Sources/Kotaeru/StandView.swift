import SwiftUI

/// ふだんの画面。時計と写真立て
struct StandView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store

    var body: some View {
        ZStack {
            Split {
                VStack(spacing: 10) {
                    Frame(photo: store.face).layoutPriority(-1)
                    ForEach(router.trouble, id: \.self) { t in
                        Text(t).font(.system(size: 18, weight: .bold)).padding(.horizontal, 14).padding(.vertical, 6)
                            .background(Capsule().fill(Color.cream))
                    }
                }
            } b: {
                VStack(spacing: 12) {
                    VStack(spacing: 0) {
                        Text(Plan.time(Plan.minutes(router.now))).font(.system(size: 92, weight: .black)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5)
                        Text(day).font(.system(size: 27, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .accessibilityElement(children: .combine)
                    if let w = router.waiting {
                        Button { router.play(w) } label: { BigLabel(title: "\(store.data.childName)から\nビデオが来ています", icon: "play.fill", fill: .go, ink: .white, size: 25) }
                    } else {
                        asks
                    }
                    if !store.data.digits.isEmpty { CallButton() }
                    SettingsKey()
                }
            }
            // 暗くしていても、ボタンは1回で押せる
            Color.black.opacity(router.dark ? 0.72 : 0).ignoresSafeArea().allowsHitTesting(false)
                .animation(.easeInOut(duration: 1), value: router.dark)
        }
        .background(Color.wall.ignoresSafeArea().onTapGesture { router.touch() })
        .buttonStyle(Press())
    }

    private var asks: some View {
        let list = Array(store.data.asks.prefix(3))
        return LazyVGrid(columns: [GridItem(spacing: 12), GridItem()], spacing: 12) {
            ForEach(list) { a in Button { router.ask(a) } label: { BigLabel(title: a.question, size: 22, height: 74) } }
            Button { router.askDay() } label: { BigLabel(title: "今日は何曜日？", size: 22, height: 74) }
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
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store
    var body: some View {
        Button { router.call() } label: { BigLabel(title: "\(store.data.childName)に電話する", icon: "phone.fill", fill: .phone, ink: .white) }
    }
}

/// 親がまちがえて設定に入らないよう、2秒押し続けると開く
struct SettingsKey: View {
    @EnvironmentObject var router: Router
    @State private var holding = false
    var body: some View {
        Text(holding ? "そのまま押し続けてください" : "家族の設定(2秒 押し続ける)")
            .font(.system(size: 16, weight: .bold)).foregroundColor(.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 2, maximumDistance: 40) { holding = false; router.settings = true } onPressingChanged: { holding = $0; router.touch() }
            .accessibilityElement().accessibilityLabel("家族の設定").accessibilityAddTraits(.isButton)
            .accessibilityAction { router.settings = true }
    }
}
