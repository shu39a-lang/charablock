import AVFoundation
import MessageUI
import SwiftUI

/// 家族の動画(なければ見本の絵と声)を流す
@MainActor
final class FacePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var talking = false
    private(set) var player: AVPlayer?
    private var voice: AVAudioPlayer?

    func load(_ video: URL?) {
        guard player == nil, voice == nil else { return }
        if let video {
            player = AVPlayer(url: video)
        } else if let u = Bundle.main.url(forResource: "voice", withExtension: "mp3") {
            voice = try? AVAudioPlayer(contentsOf: u)
            voice?.delegate = self
        }
    }
    func play() {
        // 消音スイッチが入っていても鳴らす。電話中はiPhoneの決まりで鳴らない
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default)
        try? s.setActive(true)
        if let player {
            player.seek(to: .zero)
            player.play()
        } else {
            voice?.currentTime = 0
            talking = voice?.play() ?? false
        }
    }
    func stop() {
        player?.pause()
        voice?.stop()
        talking = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.talking = false }
    }
}

struct VideoLayer: UIViewRepresentable {
    let player: AVPlayer
    final class V: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    }
    func makeUIView(context: Context) -> V {
        let v = V()
        let l = v.layer as! AVPlayerLayer
        l.player = player
        l.videoGravity = .resizeAspectFill
        return v
    }
    func updateUIView(_ v: V, context: Context) {}
}

struct FaceView: View {
    @ObservedObject var face: FacePlayer
    @State private var open = false
    private let tick = Timer.publish(every: 0.13, on: .main, in: .common).autoconnect()

    var body: some View {
        Color.clear
            .aspectRatio(4 / 3.1, contentMode: .fit)
            .overlay {
                if let p = face.player {
                    VideoLayer(player: p).accessibilityLabel("家族の動画")
                } else {
                    Image(open ? "Man1" : "Man2").resizable().scaledToFill()
                        .accessibilityLabel("手のひらを前に出して止める男性の絵")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(.white, lineWidth: 6))
            .overlay(alignment: .bottomTrailing) {
                Button { face.play() } label: {
                    Text("もう一度聞く").font(.system(size: 18, weight: .black)).foregroundColor(.ink)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(Capsule().fill(.white))
                }
                .padding(12)
            }
            .onReceive(tick) { _ in open = face.talking ? !open : false }
    }
}

struct MessageSheet: UIViewControllerRepresentable {
    let to: [String]
    let text: String
    @Environment(\.dismiss) private var dismiss

    final class C: NSObject, MFMessageComposeViewControllerDelegate {
        let done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }
        func messageComposeViewController(_ c: MFMessageComposeViewController, didFinishWith r: MessageComposeResult) { done() }
    }
    func makeCoordinator() -> C { C { dismiss() } }
    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let c = MFMessageComposeViewController()
        c.recipients = to
        c.body = text
        c.messageComposeDelegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: MFMessageComposeViewController, context: Context) {}
}

struct StopView: View {
    /// 当てはまった質問の番号。nil なら、全部「いいえ」だった
    let reason: Int?
    @EnvironmentObject var router: Router
    @EnvironmentObject var family: Family
    @EnvironmentObject var call: CallWatch
    @StateObject private var face = FacePlayer()
    @State private var next = 0          // つぎに電話する人
    @State private var tried = false     // 1回はかけた
    @State private var paid = false
    @State private var message = false
    @State private var note: String?

    private var soft: Bool { reason == nil }
    private var onPhone: Bool { call.active && !call.ours }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if router.practice { PracticeBand() }
                if onPhone && !soft {
                    Phrase("今すぐ|電話を|切って！").font(.system(size: 58, weight: .black)).multilineTextAlignment(.center)
                } else if soft {
                    Phrase("当てはまる|ものは、|ありません|でした。|でも、|安全とは|言えません").font(.system(size: 31, weight: .black))
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text("待って！").font(.system(size: 76, weight: .black)).lineLimit(1).minimumScaleFactor(0.6)
                }
                FaceView(face: face)
                Phrase(reason.map { questions[$0].why } ?? "お金を|払う前に、|必ず|家族に|電話して|ください。")
                    .font(.system(size: 22, weight: .heavy))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !soft {
                    Text(onPhone ? "切っても失礼ではありません" : "相手との電話は、すぐ切る")
                        .font(.system(size: 21, weight: .black)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(12)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.ink))
                }
                calls
                Button { dial("#9110", "警察の相談") } label: {
                    BigLabel(title: "警察に相談する", small: "#9110（夜や休みの日、急ぐときは110番）", size: 24)
                }
                paidPart
                Phrase("警察庁は、|警察官が|メールや|電話で|お金を|求めることは|一切ないと|知らせています。").font(.system(size: 16))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("最初の画面へ") { router.home() }
                    .font(.system(size: 18, weight: .bold)).underline().frame(minHeight: 44)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
        }
        .buttonStyle(Press())
        .foregroundColor(soft ? .ink : .white)
        .background((soft ? Color.signYellow : Color.signRed).ignoresSafeArea())
        .onAppear {
            face.load(family.video)
            face.play()
            if !soft { UINotificationFeedbackGenerator().notificationOccurred(.error) }
        }
        .onDisappear { face.stop() }
        .onChange(of: call.active) { now in
            // 相手の電話を切った瞬間に、家族の声を流す
            if now { face.stop() } else if !tried { face.play() }
        }
        .sheet(isPresented: $message) {
            MessageSheet(to: family.callable.map(\.digits), text: "お金の話が来ました。電話をください。").ignoresSafeArea()
        }
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) {
            Button("わかりました") { note = nil }
        }
    }

    @ViewBuilder private var calls: some View {
        let list = family.callable
        if !list.isEmpty {
            let m = list[next % list.count]
            if tried && list.count > 1 {
                Text("出なかったら、次の人へ").font(.system(size: 21, weight: .black)).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                dial(m.digits, m.label)
                if !router.practice { tried = true; next += 1 }
            } label: {
                BigLabel(title: "\(m.label)に電話する", small: m.phone, fill: soft ? .signRed : .signYellow, ink: soft ? .white : .ink, size: 30, height: 92)
            }
            ForEach(Array(list.enumerated()).filter { $0.offset != next % list.count }, id: \.offset) { i, o in
                Button {
                    dial(o.digits, o.label)
                    if !router.practice { tried = true; next = i + 1 }
                } label: { BigLabel(title: "\(o.label)に電話する", size: 22, height: 60) }
            }
            Button {
                if router.practice { note = "本番では、ここで家族へのメッセージの画面が出ます。" }
                else if MFMessageComposeViewController.canSendText() { message = true }
                else { note = "このiPhoneでは、メッセージを送れません。電話をかけてください。" }
            } label: { BigLabel(title: "家族にメッセージで知らせる", size: 22, height: 60) }
        }
    }

    private var paidPart: some View {
        VStack(spacing: 12) {
            Button { paid.toggle() } label: {
                Text("もう払ってしまった").font(.system(size: 21, weight: .black))
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(lineWidth: 3))
                    .contentShape(Rectangle())
            }
            if paid {
                Phrase("すぐ|110番に|電話して|ください。|そのあと、|振り込んだ|銀行にも|電話して|「振り込みを|止めたい」と|伝えます。|あなたは|悪く|ありません。")
                    .font(.system(size: 21, weight: .bold)).frame(maxWidth: .infinity, alignment: .leading)
                Button { dial("110", "110番") } label: { BigLabel(title: "110番に電話する", fill: .ink, ink: .white) }
            }
        }
    }

    private func dial(_ digits: String, _ name: String) {
        if router.practice { note = "本番では、ここで\(name)に電話がかかります。" } else { face.stop(); call.dial(digits) }
    }
}
