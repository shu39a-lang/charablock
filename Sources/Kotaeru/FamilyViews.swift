import CoreImage.CIFilterBuiltins
import SwiftUI

/// このiPhoneの役目を選ぶ
struct RolePage: View {
    let child: () -> Void
    let parent: () -> Void
    let solo: (() -> Void)?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("このiPhoneを使うのは、どちらですか").font(.title.bold())
                NavigationLink { GuidePage() } label: { BigLabel(title: "はじめに、使い方を見る", icon: "play.rectangle.fill", fill: .brick, ink: .white, size: 20, height: 58) }.accessibilityLabel("はじめに、使い方を見る")
                Button(action: child) { choice("video.fill", "家族(ビデオを送る人)", "離れた所から、ビデオや声かけを届けます") }.accessibilityLabel("家族(ビデオを送る人)")
                Button(action: parent) { choice("house.fill", "親御さん(ビデオを見る人)", "置いたままでも、ふだんのiPhoneでも使えます") }.accessibilityLabel("親御さん(ビデオを見る人)")
                if let solo {
                    Button("つながずに、この1台だけで使う", action: solo).font(.headline).foregroundColor(.phone).frame(maxWidth: .infinity, minHeight: 48)
                }
                Text("離れてつなぐときは、2台ともiPhoneで、それぞれ自分のiCloudに入っている必要があります。").font(.subheadline)
            }
            .padding(20)
        }
        .background(Color.wall.ignoresSafeArea())
        .buttonStyle(Press())
    }
    private func choice(_ icon: String, _ t: String, _ s: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 32)).foregroundColor(.wood).frame(width: 46)
            VStack(alignment: .leading, spacing: 4) { Text(t).font(.title3.bold()); Text(s).font(.subheadline) }
            Spacer(minLength: 0)
        }
        .foregroundColor(.ink).multilineTextAlignment(.leading).padding(18)
        .frame(maxWidth: .infinity, minHeight: 104).background(RoundedRectangle(cornerRadius: 22).fill(Color.cream))
    }
}

/// 親御さんのiPhoneで、招待を受ける
struct JoinPage: View {
    @EnvironmentObject var sync: Sync
    var body: some View {
        List {
            Section("つなぎ方") {
                Label("ご家族のiPhoneで、このアプリの「つなぐ」を開いてもらいます", systemImage: "1.circle.fill")
                Label("近くにいるとき：このiPhoneの「カメラ」アプリで、ご家族の画面の四角い模様を写し、出てきた黄色い文字を押します", systemImage: "2.circle.fill")
                Label("離れているとき：届いた招待のリンクを、長く押して「コピー」します。そのあと、下の「ペースト」を押します", systemImage: "3.circle.fill")
            }
            Section {
                HStack {
                    Text("コピーした招待を入れる")
                    Spacer()
                    if Sync.fake != nil { Button("つなぐ") { Task { await sync.join(text: "") } } } else {
                        PasteButton(payloadType: String.self) { x in Task { @MainActor in await sync.join(text: x.first ?? "") } }
                    }
                }
                if let n = sync.notice { Text(n).font(.headline).foregroundColor(.erase) }
            } footer: { Text("つなぐと、時間や質問のボタンは、ご家族が決めたものに入れ替わります。") }
        }
        .navigationTitle("ご家族とつなぐ").navigationBarTitleDisplayMode(.inline)
    }
}

/// 娘さんのiPhoneで、招待を出す
struct InvitePage: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sync: Sync
    @State private var url: URL?
    @State private var busy = true
    @State private var leaving = false
    private var parent: String { store.data.parent.isEmpty ? "親御さん" : store.data.parent }

    var body: some View {
        List {
            if let url {
                Section("近くにいるとき") {
                    Text("\(parent)のiPhoneの「カメラ」アプリで、この四角い模様を写してもらい、出てきた黄色い文字を押します。")
                    if let q = qr(url) { Image(uiImage: q).interpolation(.none).resizable().scaledToFit().frame(maxWidth: 230).frame(maxWidth: .infinity).accessibilityLabel("招待の四角い模様") }
                }
                Section {
                    ShareLink(item: url, message: Text("「何度でも答えるよ」の招待です。アプリを入れてから、このリンクを押してください。")) { Act(title: "招待のリンクを送る", icon: "square.and.arrow.up", tall: 58) }.buttonStyle(Press())
                } header: { Text("離れているとき") } footer: {
                    Text("「メッセージ」で送るのがおすすめです。LINEで送ってアプリが開かないときは、リンクをコピーして、\(parent)のアプリの「ペースト」を押してもらいます。このリンクを知っている人は中身を見られるので、\(parent)だけに送ってください。")
                }
            } else if busy {
                Section { HStack { ProgressView(); Text("招待を用意しています") } }
            }
            if let p = sync.problem { Section { Text(p).foregroundColor(.erase); Button("もう一度試す") { Task { await load() } } } }
            Section {
                Button { leaving = true } label: { Act(title: "つながりを切る", icon: "xmark", fill: .erase) }.buttonStyle(Press())
            } footer: { Text("iCloudに置いた、送ったビデオと設定も消えます。") }
            if let n = CloudKitLink.pushNote { Section { Text("お知らせの音は、まだ使えません。アプリを開いている間は届きます。\n" + n).font(.footnote).foregroundColor(.secondary) } }
        }
        .navigationTitle("つなぐ").navigationBarTitleDisplayMode(.inline)
        .alert("つながりを切りますか？", isPresented: $leaving) {
            Button("はい、切ります", role: .destructive) { Task { await sync.leave() } }
            Button("やめる", role: .cancel) {}
        }
        .task { await load() }
    }
    private func load() async { busy = true; url = await sync.invite(); busy = false }
    private func qr(_ u: URL) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(u.absoluteString.utf8)
        guard let o = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)), let c = CIContext().createCGImage(o, from: o.extent) else { return nil }
        return UIImage(cgImage: c)
    }
}

struct RowLabel: View {
    let icon: String, title: String, sub: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title2).foregroundColor(.wood).frame(width: 34).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if !sub.isEmpty { Text(sub).font(.subheadline).foregroundColor(.secondary).lineLimit(1) }
            }
        }
        .padding(.vertical, 5)
    }
}

/// 1回だけのビデオ・写真・ことばを届ける
struct SendPage: View {
    var kind = SendKind.video
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = ClipsModel()
    @State private var clips: [String] = []
    @State private var text = ""
    @State private var later = false
    @State private var due = Date().addingTimeInterval(3600)
    @State private var sent = false
    private var empty: Bool { clips.isEmpty && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var parent: String { store.data.parent.isEmpty ? "親御さん" : store.data.parent }

    var body: some View {
        Form {
            if kind != .words { ClipsEditor(clips: $clips, text: text, model: model, limit: 1, only: kind) }
            if kind != .video {
                Words(title: kind == .photo ? "写真といっしょに読む言葉(なくてもよい)" : "届ける言葉(機械の声で読みます)", text: $text, clips: clips, model: model)
            }
            Section {
                Toggle("時間を決めて流す", isOn: $later)
                if later { DatePicker("流す時間", selection: $due, in: Date()..., displayedComponents: [.date, .hourAndMinute]) }
            }
            Section {
                Button {
                    sent = true
                    Sync.shared.send(text: text, clip: clips.first, due: later ? due : nil)
                    dismiss()
                } label: { Act(title: later ? "この時間に届ける" : "今すぐ届ける", icon: "paperplane.fill", fill: empty || model.busy ? .gray : .go, tall: 66) }
                .buttonStyle(Press()).disabled(empty || model.busy)
            } footer: { Text("\(parent)のアプリが開いていれば、届いたときに鳴って、自動で流れます。閉じているときは、お知らせが出ます。届くまで少しかかることがあります。") }
        }
        .modifier(ClipsHost(clips: $clips, model: model))
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle(kind.rawValue + "を届ける").navigationBarTitleDisplayMode(.inline)
        .onDisappear { if !sent, !model.camera, model.show == nil { store.drop(clips) } }
    }
}

enum SendKind: String { case video = "ビデオ", photo = "写真", words = "ことば" }

struct PageView: View {
    let page: Page
    let open: (UUID) -> Void
    var body: some View {
        switch page {
        case .people: PeoplePage()
        case .calls: CallsPage(open: open)
        case .asks: AsksPage(open: open)
        case .place: PlacePage()
        case .log: LogPage()
        case .invite: InvitePage()
        case .send: SendPage()
        case .photo: SendPage(kind: .photo)
        case .words: SendPage(kind: .words)
        case .sent: SentPage()
        case .setup: ChildSetup()
        case .guide: GuidePage()
        case .join: JoinPage()
        case .role: RoleSwitch()
        }
    }
}
struct EditPage: View {
    let id: UUID
    @EnvironmentObject var store: Store
    var body: some View { if store.data.calls.contains(where: { $0.id == id }) { CallPage(id: id) } else { AskPage(id: id) } }
}
/// 1台だけで使っていた人が、あとからつなぐとき
struct RoleSwitch: View {
    @State private var join = false
    var body: some View {
        RolePage(child: { Sync.shared.startChild() }, parent: { join = true }, solo: nil)
            .navigationDestination(isPresented: $join) { JoinPage() }
            .navigationBarTitleDisplayMode(.inline)
    }
}
