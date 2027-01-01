import AVKit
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
            } footer: { Text("音は出ません。文字で説明します。") }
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
                help("iCloudがいっぱいにならないか", "届けたものは、1週間たつと自動で消えます。早く消したいときは、ご家族の画面の「届けたもの」から消せます。")
                help("つながらない", "2台が、それぞれ別のiCloudに入っているか、インターネットにつながっているかを確かめてください。")
                help("自動で流れない", "\(parent)のiPhoneで、アプリが開いたままになっているか、音が小さくなっていないかを確かめてください。")
            }
        }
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

/// 全画面のビデオ。指で止めたり、もどしたりできる
struct GuideMovie: View {
    let close: () -> Void
    @State private var player = Bundle.main.url(forResource: "guide", withExtension: "mp4").map { AVPlayer(url: $0) }
    var body: some View {
        VStack(spacing: 10) {
            VideoPlayer(player: player).accessibilityLabel("使い方のビデオ")
            Button(action: close) { BigLabel(title: "おわる", size: 24, height: 58) }.accessibilityLabel("おわる").buttonStyle(Press()).padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
        .background(Color.wall.ignoresSafeArea())
        .onAppear { player?.play() }
        .onDisappear { player?.pause() }
    }
}
