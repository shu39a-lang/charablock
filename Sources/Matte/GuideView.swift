import AVKit
import SwiftUI

/// ご家族が読んで、親御さんに説明するための文章
struct GuideView: View {
    @EnvironmentObject var router: Router

    private struct Line: Identifiable { let id: Int; let mark: String; let text: String }
    private static let lines: [Line] = {
        guard let u = Bundle.main.url(forResource: "guide", withExtension: "txt"), let s = try? String(contentsOf: u, encoding: .utf8) else { return [] }
        return s.split(separator: "\n").enumerated().map { i, raw in
            let l = String(raw)
            for m in ["## ", "# ", "> ", "- ", "1. ", "2. ", "3. "] where l.hasPrefix(m) {
                return Line(id: i, mark: m.trimmingCharacters(in: .whitespaces), text: String(l.dropFirst(m.count)))
            }
            return Line(id: i, mark: "", text: l)
        }
    }()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(Self.lines) { row($0) }
                NavigationLink { GuideMovie() } label: { BigLabel(title: "動画を一緒に見る", fill: .ink, ink: .white, size: 22, height: 64) }
                    .padding(.top, 12)
                Button { router.start(practice: true) } label: { BigLabel(title: "いま練習する", fill: .signRed, ink: .white, size: 24, height: 72) }
            }
            .buttonStyle(Press())
            .padding(20)
        }
        .foregroundColor(.ink)
        .background(Color.white)
        .navigationTitle("ご家族のための説明書")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func rich(_ s: String) -> Text {
        Text((try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s))
    }

    @ViewBuilder private func row(_ l: Line) -> some View {
        switch l.mark {
        case "#":
            rich(l.text).font(.title2.weight(.black)).padding(.top, 20).accessibilityAddTraits(.isHeader)
        case "##":
            rich(l.text).font(.headline).padding(.top, 6).accessibilityAddTraits(.isHeader)
        case ">":
            rich(l.text).font(.title3.weight(.semibold)).lineSpacing(5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.signYellow.opacity(0.35)))
        case "-", "1.", "2.", "3.":
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(l.mark == "-" ? "●" : l.mark).font(l.mark == "-" ? .caption2 : .body.bold()).foregroundColor(.signRed)
                rich(l.text).font(.body).lineSpacing(4)
            }
        default:
            rich(l.text).font(.body).lineSpacing(5)
        }
    }
}

/// 親御さんと一緒に見る動画
struct GuideMovie: View {
    private static let url = Bundle.main.url(forResource: "guide", withExtension: "mp4")
    @State private var player = GuideMovie.url.map { AVPlayer(url: $0) }

    var body: some View {
        VStack(spacing: 12) {
            if let player { VideoPlayer(player: player) }
            if let u = Self.url {
                ShareLink(item: u) { Label("離れて住むご家族に送る", systemImage: "square.and.arrow.up").font(.headline).frame(minHeight: 44) }
            }
        }
        .padding(.bottom, 8)
        .background(Color.white)
        .navigationTitle("一緒に見る動画")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            try? AVAudioSession.sharedInstance().setActive(true)
            player?.play()
        }
        .onDisappear { player?.pause() }
    }
}
