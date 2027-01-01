import AVFoundation
import SwiftUI

/// 使い方。短いビデオと、順番の説明
struct GuidePage: View {
    @EnvironmentObject var store: Store
    @State private var movie = false
    private var parent: String { store.data.parent.isEmpty ? "お母さん" : store.data.parent }

    var body: some View {
        List {
            Section {
                Button { movie = true } label: {
                    VStack(spacing: 0) {
                        Image("GuidePoster").resizable().scaledToFit()
                            .overlay { Image(systemName: "play.fill").font(.system(size: 34)).foregroundColor(.white).frame(width: 78, height: 78).background(Circle().fill(Color.brick)) }
                        Text("使い方のビデオを見る(約1分)").font(.headline).foregroundColor(.ink).padding(.vertical, 14).frame(maxWidth: .infinity).background(Color.cream)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(Press()).accessibilityLabel("使い方のビデオを見る")
                .listRowInsets(EdgeInsets())
            } footer: { Text("機械の声と、大きな文字で説明します。音が小さいときは、iPhoneの横のボタンで大きくしてください。") }
            Section("はじめの準備(1回だけ)") {
                step(1, "2台とも、このアプリを入れます", "ご家族のiPhoneと、\(parent)のiPhoneの両方に必要です。\(parent)がむずかしいときは、ご家族が入れてあげてください。")
                step(2, "使う人を選びます", "ご家族のiPhoneは「家族(ビデオを送る人)」、\(parent)のiPhoneは「親御さん(ビデオを見る人)」を押します。")
                step(3, "2台をつなぎます", "ご家族の画面で「つなぐ」を押すと、四角い模様が出ます。\(parent)のiPhoneの「カメラ」アプリで写して、出てきた黄色い文字を押します。")
            }
            Section("毎日の使い方") {
                step(4, "ご家族が届けます", "「ビデオを届ける」「写真」「ことば」から選んで、「今すぐ届ける」を押します。離れた所からできます。")
                step(5, "\(parent)のiPhoneで流れます", "アプリを開いたままなら、鳴ったあと、押さなくても10秒で流れます。閉じているときは、お知らせが出ます。")
                step(6, "「わかったよ」で返事をします", "\(parent)が押すと、ご家族に知らせが届きます。前のものは「これまでに届いたもの」で見返せます。")
            }
            Section("こまったとき") {
                help("アプリを入れるとき、パスワードを聞かれた", "\(parent)のApple Accountのパスワードです。会いに行く前に、確かめておくと安心です。")
                help("すぐに会いに行けない", "「つなぐ」の画面の「招待のリンクを送る」で、つなぐこともできます。先に、\(parent)のiPhoneにアプリを入れてもらってください。")
                help("お金は、2人とも払うのか", "払うのは、ビデオを届けるご家族だけです。\(parent)のiPhoneは、ずっと無料です。")
                help("iCloudがいっぱいにならないか", "届けたものは、1週間たつと自動で消えます。早く消したいときは、ご家族の画面の「届けたもの」から消せます。")
                help("つながらない", "2台が、それぞれ別のiCloudに入っているか、インターネットにつながっているかを確かめてください。")
                help("自動で流れない", "\(parent)のiPhoneで、アプリが開いたままになっているか、音が小さくなっていないかを確かめてください。")
            }
        }
        .onAppear { VoiceBox.shared.prepare(GuideShow.scenes.map(\.words)) }
        .navigationTitle("使い方").navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $movie) { GuideMovie { movie = false } }
    }

    private func step(_ n: Int, _ t: String, _ s: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(n)").font(.title3.bold()).foregroundColor(.white).frame(width: 36, height: 36).background(Circle().fill(Color.brick)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) { Text(t).font(.headline); Text(s) }
        }
        .padding(.vertical, 6).accessibilityElement(children: .combine)
    }
    private func help(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(t).font(.headline); Text(s) }.padding(.vertical, 6).accessibilityElement(children: .combine)
    }
}

/// 場面ごとに、機械の声で読みながらビデオを進める。声が長いときは、ビデオが待つ
@MainActor
final class GuideShow: ObservableObject {
    /// 場面の終わりの秒と、読む言葉。guide.mp4 の場面と同じ順
    static let scenes: [(end: Double, words: String)] = [
        (3.5, "はじめての使い方です。準備は、ご家族が、最初の1回だけ行います。"),
        (10.5, "まず、2台とも、このアプリを入れます。むずかしいときは、ご家族が入れてあげてください。"),
        (16, "ご家族のiPhoneで、つなぐ、を押します。"),
        (23, "四角い模様が出たら、お母さんのiPhoneのカメラで写します。出てきた黄色い文字を押すと、つながります。"),
        (28.5, "ビデオを送るときは、ビデオを届ける、を押します。写真や、ことばだけでも届けられます。"),
        (34.5, "ビデオをとったら、今すぐ届ける、を押します。離れた所からできます。"),
        (41, "お母さんのiPhoneが鳴ります。アプリを開いたままなら、押さなくても10秒で流れます。"),
        (47, "お母さんが、わかったよ、を押すと、ご家族に知らせが届きます。"),
        (53, "前に届いたものは、これまでに届いたもの、を押すと、もう一度見られます。"),
        (59.5, "お母さんのiPhoneは、充電しながら、アプリを開いたままにしておきます。閉じているときは、お知らせで届きます。"),
    ]
    let player: AVPlayer
    @Published private(set) var at = 0
    @Published private(set) var paused = false
    private let talker = Talker()
    private var watch: Any?
    private var turn = 0
    private var spoke = false, filmed = false
    var last: Bool { at == Self.scenes.count - 1 }
    private var over: Bool { last && spoke && filmed }

    init() {
        player = Bundle.main.url(forResource: "guide", withExtension: "mp4").map { AVPlayer(url: $0) } ?? AVPlayer()
        player.actionAtItemEnd = .pause
    }
    func begin() {
        watch = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { [weak self] t in
            MainActor.assumeIsolated { self?.tick(t.seconds) }
        }
        go(0, jump: true)
    }
    func end() {
        turn += 1
        talker.stop()
        player.pause()
        if let w = watch { player.removeTimeObserver(w); watch = nil }
    }
    func go(_ k: Int, jump: Bool) {
        guard Self.scenes.indices.contains(k) else { return }
        turn += 1
        let mine = turn
        talker.stop()
        at = k; paused = false; spoke = false; filmed = false
        talker.say(Self.scenes[k].words) { [weak self] in
            guard let self, self.turn == mine else { return }
            self.spoke = true
            self.next()
        }
        // 場面の変わり目は重なって動くので、少し先から始める
        if jump {
            player.pause()
            player.seek(to: CMTime(seconds: k == 0 ? 0 : Self.scenes[k - 1].end + 0.4, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                Task { @MainActor in if let self, self.turn == mine, !self.paused { self.player.play() } }
            }
        } else { player.play() }
    }
    func toggle() {
        if over { go(0, jump: true); return }
        paused.toggle()
        talker.hold(paused)
        if paused { player.pause() } else if !filmed { player.play() }
    }
    var title: String { over ? "もう一度見る" : paused ? "つづける" : "止める" }
    var icon: String { over ? "arrow.counterclockwise" : paused ? "play.fill" : "pause.fill" }
    private func tick(_ t: Double) {
        guard !filmed, !paused, player.rate > 0, t >= Self.scenes[at].end - 0.1, t < Self.scenes[at].end + 1 else { return }
        player.pause()
        filmed = true
        next()
    }
    private func next() {
        guard spoke, filmed else { return }
        if last { objectWillChange.send() } else { go(at + 1, jump: false) }
    }
}

/// 全画面のビデオ
struct GuideMovie: View {
    let close: () -> Void
    @StateObject private var show = GuideShow()
    @Environment(\.scenePhase) private var phase
    var body: some View {
        VStack(spacing: 10) {
            VideoLayer(player: show.player).clipShape(RoundedRectangle(cornerRadius: 18))
                .accessibilityElement().accessibilityLabel(GuideShow.scenes[show.at].words)
            HStack(spacing: 10) {
                Button { show.go(show.at - 1, jump: true) } label: { BigLabel(title: "前", icon: "backward.fill", fill: .white, size: 19, height: 54) }.accessibilityLabel("前").disabled(show.at == 0).opacity(show.at == 0 ? 0.4 : 1)
                Button { show.toggle() } label: { BigLabel(title: show.title, icon: show.icon, fill: .white, size: 19, height: 54) }.accessibilityLabel(show.title)
                Button { show.go(show.at + 1, jump: true) } label: { BigLabel(title: "次", icon: "forward.fill", fill: .white, size: 19, height: 54) }.accessibilityLabel("次").disabled(show.last).opacity(show.last ? 0.4 : 1)
            }
            Button(action: close) { BigLabel(title: "おわる", size: 24, height: 56) }.accessibilityLabel("おわる")
        }
        .buttonStyle(Press())
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Color.wall.ignoresSafeArea())
        .onAppear { show.begin() }
        .onDisappear { show.end() }
        .onChange(of: phase) { if $0 != .active, !show.paused, show.title == "止める" { show.toggle() } }
    }
}
