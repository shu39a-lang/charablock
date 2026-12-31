import AVFoundation
import SwiftUI

/// 家の電話の話を、聞かせておく画面
struct ListenView: View {
    @EnvironmentObject var router: Router
    @ObservedObject private var listener = Listener.shared
    @State private var failed = false
    @State private var beat = false

    var body: some View {
        VStack(spacing: 18) {
            if failed {
                Spacer(minLength: 0)
                Phrase("聞き取りを|始められ|ません|でした").font(.system(size: 38, weight: .black)).multilineTextAlignment(.center)
                Phrase("「家族の|設定」の|「家の電話の|話を|聞かせる」を、|「使う」に|してください。|怪しいと|思ったら、|下の赤い|ボタンを|押して|ください。")
                    .font(.system(size: 22, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "ear.fill").font(.system(size: 32, weight: .black)).foregroundColor(.signRed)
                        .scaleEffect(beat ? 1.12 : 1)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: beat)
                        .accessibilityHidden(true)
                    Text("話を聞いています").font(.system(size: 29, weight: .black)).lineLimit(1).minimumScaleFactor(0.7)
                }
                SpeakerSign(asking: listener.silent)
                Text(listener.heard.isEmpty ? (listener.silent ? "声が聞こえてきません" : "聞こえた言葉が、ここに出ます") : listener.heard)
                    .font(.system(size: 17, weight: listener.silent ? .bold : .regular)).lineLimit(2)
                    .foregroundColor(listener.silent ? .signRed : .ink)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.6)))
                Spacer(minLength: 0)
            }
            Button { listener.stop(); router.stopNow() } label: { BigLabel(title: "怪しい！すぐ止める", fill: .signRed, ink: .white, size: 30, height: 92) }
            Button { listener.stop(); router.home() } label: { BigLabel(title: "話は終わった", size: 25, height: 68) }
        }
        .buttonStyle(Press())
        .foregroundColor(.ink)
        .padding(20)
        .background(Color.signYellow.ignoresSafeArea())
        .onAppear {
            failed = !listener.start { router.alarm($0) }
            beat = !failed
        }
        .onChange(of: listener.running) { on in
            // 電話の着信などで止まったとき
            if !on && router.screen == .listen { failed = true; beat = false }
        }
        .onDisappear { listener.stop() }
    }
}

/// 「スピーカーにする」を忘れないための、大きな印
struct SpeakerSign: View {
    /// 声が聞こえてこないので、もう一度たずねる
    var asking = false
    @State private var on = false
    var body: some View {
        VStack(spacing: 0) {
            Text("家の電話を").font(.system(size: 27, weight: .black)).foregroundColor(.white)
            HStack(spacing: 8) {
                Image(systemName: "speaker.wave.3.fill").font(.system(size: 36, weight: .black))
                Text("スピーカー").font(.system(size: 50, weight: .black)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundColor(.signYellow)
            .scaleEffect(on ? 1.05 : 0.97)
            .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: on)
            Text(asking ? "にしましたか？" : "にしてください").font(.system(size: 27, weight: .black)).foregroundColor(.white)
        }
        .padding(.vertical, 18).padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(asking ? Color.signRed : .ink))
        .onAppear { on = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(asking ? "家の電話をスピーカーにしましたか？" : "家の電話をスピーカーにしてください")
    }
}

struct RecordingsView: View {
    @State private var list = Recordings.all()
    @State private var player: AVAudioPlayer?
    @State private var playing: URL?

    var body: some View {
        List {
            if list.isEmpty { Text("録音はまだありません").foregroundColor(.secondary) }
            ForEach(list, id: \.self) { u in
                HStack {
                    Button { toggle(u) } label: {
                        Label(Recordings.title(u), systemImage: playing == u ? "stop.circle.fill" : "play.circle.fill")
                    }
                    Spacer()
                    ShareLink(item: u) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("送る")
                }
                .buttonStyle(.borderless)
            }
            .onDelete { rows in
                player?.stop(); playing = nil
                rows.forEach { try? FileManager.default.removeItem(at: list[$0]) }
                list = Recordings.all()
            }
            Section {} footer: { Text("新しいものから10件だけ残ります。左へずらすと消せます。警察に相談するときの手がかりになります。") }
        }
        .navigationTitle("録音")
        .onDisappear { player?.stop() }
    }
    private func toggle(_ u: URL) {
        player?.stop()
        if playing == u { playing = nil; return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(contentsOf: u)
        playing = player?.play() == true ? u : nil
    }
}
