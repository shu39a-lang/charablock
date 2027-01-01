import AVFoundation
import SwiftUI

struct RingView: View {
    let item: CallItem
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var tilt = false
    var body: some View {
        Split {
            Group { if item.sent == true { GiftFrame(item: item) } else { Frame(photo: store.face) } }.rotationEffect(.degrees(still ? 0 : tilt ? 2.5 : -2.5))
                .onAppear { withAnimation(.easeInOut(duration: 0.4).repeatForever(autoreverses: true)) { tilt = true } }
        } b: {
            VStack(spacing: 16) {
                Text("\(store.data.childName)から\n\(item.sent == true ? item.kindName : "ビデオ")です").font(.system(size: 42, weight: .black)).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                Button { router.play(item) } label: { BigLabel(title: "見る", icon: "play.fill", fill: .go, ink: .white, size: 40, height: 112) }
                if store.data.autoPlay { Text("あと\(router.left)秒で、自動で始まります").font(.system(size: 20, weight: .bold)).monospacedDigit() }
            }
        }
        .background(Color.wall.ignoresSafeArea())
        .buttonStyle(Press())
        .onAppear { let m = Message(text: item.text, clip: Plan.clip(item.clips, on: Date())); if m.clip == nil || m.isPhoto { VoiceBox.shared.prepare([m.words]) } }
    }
}

final class PlayerBox: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    var player: AVPlayer? {
        get { (layer as? AVPlayerLayer)?.player }
        set { (layer as? AVPlayerLayer)?.player = newValue; (layer as? AVPlayerLayer)?.videoGravity = .resizeAspect }
    }
}
struct VideoLayer: UIViewRepresentable {
    let player: AVPlayer
    func makeUIView(context: Context) -> PlayerBox { let v = PlayerBox(); v.player = player; return v }
    func updateUIView(_ v: PlayerBox, context: Context) { v.player = player }
}

struct PlayView: View {
    let message: Message
    let ended: () -> Void
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var phase
    @State private var player: AVPlayer?
    @State private var photo: UIImage?
    @State private var talker = Talker()
    @State private var over = false

    var body: some View {
        VStack(spacing: 14) {
            if message.recorded {
                Text("\(store.data.childName)からの\(message.isPhoto ? "写真" : message.clip == nil && !message.text.contains("ビデオ") ? "ことば" : "ビデオ(録画です)")").font(.system(size: 21, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 44).background(RoundedRectangle(cornerRadius: 14).fill(Color.cream))
            }
            if let player {
                VideoLayer(player: player).clipShape(RoundedRectangle(cornerRadius: 18)).frame(maxHeight: .infinity)
                    .accessibilityLabel("ビデオ")
            } else if let photo {
                VStack(spacing: 12) {
                    Image(uiImage: photo).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 18)).frame(maxHeight: .infinity)
                        .accessibilityLabel("写真")
                    if !message.words.isEmpty {
                        Text(message.words).font(.system(size: 24, weight: .heavy)).lineLimit(5).minimumScaleFactor(0.5).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                Split { Face(talking: !over).clipShape(RoundedRectangle(cornerRadius: 18)) } b: {
                    Text(message.words).font(.system(size: 28, weight: .heavy)).lineSpacing(5).minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Button(action: finish) { BigLabel(title: "おわる", size: 24, height: 60) }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Color.wall.ignoresSafeArea())
        .buttonStyle(Press())
        .onAppear(perform: begin)
        .onDisappear { over = true; player?.pause(); talker.stop() }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { n in
            if let p = player, (n.object as? AVPlayerItem) === p.currentItem { finish() }
        }
        .onChange(of: phase) { if $0 == .active, !over { Speaker.open(); player?.play() } }
    }

    private func begin() {
        guard let c = message.clip, FileManager.default.fileExists(atPath: Store.url(c).path) else { speak(); return }
        if message.isPhoto {
            photo = UIImage(contentsOfFile: Store.url(c).path)
            speak()
            return
        }
        Speaker.open()
        let p = AVPlayer(url: Store.url(c))
        p.automaticallyWaitsToMinimizeStalling = false
        player = p
        p.play()
        Task {
            // 開けないビデオのときは、言葉で答える
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if over || p.currentItem?.status == .readyToPlay || p.currentItem?.status == .failed { break }
            }
            if !over, p.currentItem?.status != .readyToPlay { player = nil; speak() }
        }
    }
    private func speak() {
        if message.words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // 言葉のない写真は、10秒見せる
            Task { try? await Task.sleep(nanoseconds: 10_000_000_000); finish() }
        } else {
            talker.say(message.words) { Task { if photo != nil { try? await Task.sleep(nanoseconds: 3_000_000_000) }; finish() } }
        }
    }
    private func finish() {
        guard !over else { return }
        over = true
        ended()
    }
}

struct DoneView: View {
    let item: CallItem
    @EnvironmentObject var router: Router
    @EnvironmentObject var store: Store
    var body: some View {
        Split { if item.sent == true { GiftFrame(item: item) } else { Frame(photo: store.face) } } b: {
            VStack(spacing: 14) {
                Text("見てくれてありがとう").font(.system(size: 32, weight: .black)).lineLimit(1).minimumScaleFactor(0.6)
                Button { router.ok(item) } label: { BigLabel(title: "わかったよ", icon: "checkmark", fill: .go, ink: .white, size: 34, height: 96) }
                if !store.data.digits.isEmpty { CallButton() }
                Button { router.play(item) } label: { BigLabel(title: "もう一度見る", size: 22, height: 60) }
            }
        }
        .background(Color.wall.ignoresSafeArea())
        .buttonStyle(Press())
    }
}
