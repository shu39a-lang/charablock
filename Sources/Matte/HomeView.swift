import SwiftUI

struct HomeView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var family: Family
    @EnvironmentObject var call: CallWatch
    @EnvironmentObject var purchases: PurchaseStore
    @AppStorage("listenOn") private var listenOn = false

    var body: some View {
        VStack(spacing: 14) {
            if router.praised {
                Text("練習できました。その調子です！")
                    .font(.system(size: 22, weight: .black))
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16).fill(.white))
            }
            Phrase((family.parent.isEmpty ? "" : family.parent + "、|") + "お金の話が|来たら、|これを|押してね")
                .font(.system(size: 31, weight: .black))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { router.start() } label: { SignView() }
                .buttonStyle(Press())
                .accessibilityLabel("お金の話が来た。押して確かめる")
            Spacer(minLength: 0)
            if let t = purchases.homeText {
                Button { purchases.openPaywall() } label: { BigLabel(title: t, small: purchases.plan == .expired ? "2週間の無料期間が終わりました" : nil, fill: .ink, ink: .signYellow, size: 22, height: 56) }
                    .buttonStyle(Press())
            }
            if listenOn {
                Button { purchases.use { router.practice = false; router.praised = false; router.screen = .listen } } label: { BigLabel(title: "家の電話の話を聞かせる", fill: .ink, ink: .white, size: 24, height: 64) }
                    .buttonStyle(Press())
            }
            if let m = family.callable.first {
                Button { call.dial(m.digits) } label: { BigLabel(title: "\(m.label)に電話する") }
                    .buttonStyle(Press())
                Button("家族の設定") { router.settings = true }
                    .font(.system(size: 18, weight: .bold))
                    .underline()
                    .frame(minHeight: 44)
            } else {
                Button { router.settings = true } label: {
                    BigLabel(title: "はじめに、家族の設定", small: "お子さんが入れてください", fill: .ink, ink: .white)
                }
                .buttonStyle(Press())
            }
        }
        .foregroundColor(.ink)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.signYellow.ignoresSafeArea())
    }
}

struct Question { let ask: String; let why: String }

let questions = [
    Question(ask: "警察、|役所、|銀行の|人だと|名乗って|いますか？", why: "警察や銀行を|名乗って、|お金の話を|するのは、|詐欺に|よくある|手口です。"),
    Question(ask: "お金を|振り込む、|手渡す、|カードや|番号を|教えるように|言われましたか？", why: "お金や|カードを|渡す前に、|家族と|話してください。"),
    Question(ask: "「今日中に」|「急いで」と、|せかされて|いますか？", why: "考える時間を|くれないのは、|詐欺に|よくある|手口です。"),
    Question(ask: "「誰にも|言わないで」と|言われましたか？", why: "家族に|言わせないのは、|詐欺に|よくある|手口です。"),
    Question(ask: "LINEや|ビデオ通話に|変えるように|言われましたか？", why: "LINEや|ビデオ通話に|誘うのは、|ニセ警察の|手口です。")
]

struct AskView: View {
    @EnvironmentObject var router: Router
    @ObservedObject private var listener = Listener.shared
    @AppStorage("listenOn") private var listenOn = false

    var body: some View {
        VStack(spacing: 16) {
            if router.practice { PracticeBand() }
            if listener.running {
                HStack(spacing: 8) {
                    Image(systemName: "speaker.wave.3.fill").font(.system(size: 24, weight: .black)).foregroundColor(.signYellow)
                    (Text("家の電話を ").font(.system(size: 18, weight: .black)).foregroundColor(.white)
                        + Text("スピーカー").font(.system(size: 27, weight: .black)).foregroundColor(.signYellow)
                        + Text(" に！").font(.system(size: 18, weight: .black)).foregroundColor(.white))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8).padding(.horizontal, 8)
                .background(RoundedRectangle(cornerRadius: 12).fill(listener.silent ? Color.signRed : .ink))
            }
            HStack(spacing: 8) {
                ForEach(0..<questions.count, id: \.self) { i in
                    Capsule().fill(i <= router.question ? Color.ink : Color.black.opacity(0.13)).frame(height: 12)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(questions.count)つのうち\(router.question + 1)つ目")
            Phrase(questions[router.question].ask)
                .font(.system(size: 37, weight: .black))
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            Button { router.screen = .stop(router.question) } label: {
                BigLabel(title: "はい", fill: .signRed, ink: .white, size: 36, height: 96)
            }
            Button {
                if router.question + 1 < questions.count { router.question += 1 } else { router.screen = .clear }
            } label: { BigLabel(title: "いいえ", size: 36, height: 96) }
            Button { router.screen = .stop(router.question) } label: { BigLabel(title: "わからない", size: 25, height: 64) }
            Button("もどる") {
                if router.question > 0 { router.question -= 1 } else { router.practice = false; router.home() }
            }
            .font(.system(size: 18, weight: .bold)).underline().frame(minHeight: 44)
        }
        .buttonStyle(Press())
        .foregroundColor(.ink)
        .padding(20)
        .background(Color.signYellow.ignoresSafeArea())
        .onAppear {
            // iPhoneで電話中のときは、決まりで聞き取れないので始まらない
            if listenOn && !router.practice { listener.start { router.alarm($0) } }
        }
        .onDisappear { listener.stop() }
    }
}
