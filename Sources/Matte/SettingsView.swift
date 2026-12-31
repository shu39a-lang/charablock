import AVFoundation
import CoreTransferable
import PhotosUI
import SwiftUI
import UserNotifications
import WidgetKit

struct Movie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { got in
            // 受け取ったファイルはすぐ消えるので、写しを取る
            let to = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + got.file.pathExtension)
            try FileManager.default.copyItem(at: got.file, to: to)
            return Movie(url: to)
        }
    }
}

struct CameraSheet: UIViewControllerRepresentable {
    let done: (URL?) -> Void
    final class C: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (URL?) -> Void
        init(done: @escaping (URL?) -> Void) { self.done = done }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done(info[.mediaURL] as? URL)
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { done(nil) }
    }
    func makeCoordinator() -> C { C(done: done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.mediaTypes = [UTType.movie.identifier]
        p.cameraCaptureMode = .video
        p.videoQuality = .typeHigh
        p.videoMaximumDuration = 20
        if UIImagePickerController.isCameraDeviceAvailable(.front) { p.cameraDevice = .front }
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ p: UIImagePickerController, context: Context) {}
}

enum Practice {
    static let id = "practice"
    /// 毎月、設定した日と同じ日の午前10時に知らせる
    static func turnOn() async -> Bool {
        let c = UNUserNotificationCenter.current()
        guard (try? await c.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let n = UNMutableNotificationContent()
        n.title = "1分だけ、練習しましょう"
        n.body = "お金の話が来たときの、赤いボタンの練習です。ここを押してください。"
        n.sound = .default
        var when = DateComponents()
        when.day = min(Calendar.current.component(.day, from: Date()), 28)
        when.hour = 10
        do {
            try await c.add(UNNotificationRequest(identifier: id, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
            return true
        } catch { return false }
    }
    static func turnOff() { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id]) }
}


/// 設定の各画面。1つの画面では、することを1つだけにする
enum Page: String, Hashable { case guide, movie, people, face, widget, landline, poster, fewer, machine }

struct SettingsView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var family: Family
    @EnvironmentObject var purchases: PurchaseStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @AppStorage("practiceDone") private var practiceDone = false
    @State private var path: [Page] = []
    @State private var hasWidget = false

    private static let privacy = URL(string: "https://github.com/shu39a-lang/charablock/blob/feature/matte-1.0/PRIVACY.md")!

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    row(.guide, "book.fill", "説明書を読む", "親御さんへの話し方がわかります")
                    row(.movie, "play.rectangle.fill", "動画を見る", "親御さんと一緒に、1分半")
                } header: { head("まず、ご家族の方へ") }
                Section {
                    step(1, .people, "電話番号を入れる", done: !family.callable.isEmpty)
                    step(2, .face, "顔と声の動画をとる", done: family.video != nil)
                    step(3, .widget, "赤いボタンを置く", done: hasWidget)
                    Button { if purchases.canUse { practiceDone = true }; router.start(practice: true) } label: { stepLabel(4, "練習する", done: practiceDone) }
                } header: { head("準備　上から順に") }
                Section {
                    row(.landline, "ear.fill", "家の電話の話を聞かせる", "怪しい言葉が出たら、ブザーが鳴る")
                    row(.poster, "printer.fill", "電話のそばに貼る紙", "印刷して貼る")
                    row(.fewer, "phone.down.fill", "知らない番号の電話を減らす", "iPhoneの設定のしかた")
                    row(.machine, "shield.fill", "家の電話に付ける機械", "無料で借りられる町もある")
                } header: { head("使いたいお宅だけ") }
                Section {
                    PracticeToggle()
                    Button(purchases.plan == .unlocked ? "購入済み" : "料金・購入を復元") { purchases.openPaywall() }.disabled(purchases.plan == .unlocked)
                    Link("プライバシーポリシー", destination: Self.privacy)
                    Text("声：VOICEVOX Nemo").foregroundColor(.secondary)
                }
            }
            .navigationTitle("家族の設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("できた") { dismiss() }.bold() } }
            .navigationDestination(for: Page.self) { p in
                switch p {
                case .guide: GuideView()
                case .movie: GuideMovie()
                case .people: PeoplePage()
                case .face: FacePage()
                case .widget: WidgetPage()
                case .landline: LandlinePage()
                case .poster: PosterPage()
                case .fewer: FewerPage()
                case .machine: MachinePage()
                }
            }
        }
        .tint(.signRed)
        .onAppear {
            look()
            #if DEBUG
            if let p = ProcessInfo.processInfo.arguments.compactMap({ Page(rawValue: $0) }).first { path = [p] }
            #endif
        }
        .onChange(of: phase) { if $0 == .active { look() } }
    }

    /// 赤いボタンが、もうホーム画面に置いてあるか
    private func look() {
        WidgetCenter.shared.getCurrentConfigurations { r in
            let on = ((try? r.get()) ?? []).isEmpty == false
            Task { @MainActor in hasWidget = on }
        }
    }

    private func head(_ t: String) -> some View { Text(t).font(.headline).foregroundColor(.ink).textCase(nil) }

    private func row(_ p: Page, _ icon: String, _ title: String, _ sub: String) -> some View {
        NavigationLink(value: p) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).foregroundColor(.signRed).frame(width: 36).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title3.bold())
                    Text(sub).font(.subheadline).foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 6)
        }
    }
    private func step(_ n: Int, _ p: Page, _ title: String, done: Bool) -> some View {
        NavigationLink(value: p) { stepLabel(n, title, done: done) }
    }
    private func stepLabel(_ n: Int, _ title: String, done: Bool) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(done ? Color(red: 0.1, green: 0.55, blue: 0.25) : .signRed)
                if done { Image(systemName: "checkmark").font(.headline.bold()) } else { Text("\(n)").font(.title3.bold()) }
            }
            .foregroundColor(.white).frame(width: 36, height: 36)
            Text(title).font(.title3.bold()).foregroundColor(.ink)
            Spacer()
            if done { Text("済み").font(.subheadline.bold()).foregroundColor(Color(red: 0.1, green: 0.45, blue: 0.2)) }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// 説明の画面の形。大きな字で、絵と短い文を上から順に並べる
struct HowTo<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) { content }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundColor(.ink)
        .background(Color.white)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct Lead: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Phrase(text).font(.system(size: 24, weight: .black)).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }
}

struct HowStep<Picture: View>: View {
    let n: Int
    let text: String
    @ViewBuilder let picture: Picture
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Text("\(n)").font(.system(size: 22, weight: .black)).foregroundColor(.white)
                    .frame(width: 38, height: 38).background(Circle().fill(Color.signRed))
                Phrase(text).font(.system(size: 21, weight: .bold)).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            }
            picture.frame(maxWidth: .infinity)
        }
    }
}
extension HowStep where Picture == EmptyView {
    init(n: Int, text: String) { self.init(n: n, text: text) { EmptyView() } }
}

struct MiniIcon: View {
    var size: CGFloat = 64
    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous).fill(Color.signYellow)
            SignShape().fill(.white).frame(width: size * 0.84, height: size * 0.76).padding(.top, size * 0.14)
            SignShape().fill(Color.signRed).frame(width: size * 0.74, height: size * 0.66).padding(.top, size * 0.175)
            Text("待って").font(.system(size: size * 0.17, weight: .black)).foregroundColor(.white).padding(.top, size * 0.24)
        }
        .frame(width: size, height: size)
    }
}

struct WidgetPage: View {
    private var finger: some View { Image(systemName: "hand.point.up.left.fill").font(.system(size: 44)).foregroundColor(.ink).shadow(color: .white, radius: 2) }
    private var gray: some View { RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.black.opacity(0.12)).frame(width: 64, height: 64) }

    var body: some View {
        HowTo(title: "赤いボタンを置く") {
            Lead("iPhoneの|最初の|画面に、|大きな|赤い|ボタンを|出します。")
            HowStep(n: 1, text: "この|アプリを|閉じて、|アプリの|絵が|並ぶ|画面に|戻る")
            HowStep(n: 2, text: "この|絵を、|指で|押した|ままに|する") {
                HStack(spacing: 18) {
                    gray
                    VStack(spacing: 4) { MiniIcon(); Text("払う前に待って").font(.system(size: 12, weight: .medium)).fixedSize() }
                        .overlay(alignment: .bottomTrailing) { finger.offset(x: 24, y: 14) }
                    gray
                }
                .padding(20).frame(maxWidth: .infinity).background(RoundedRectangle(cornerRadius: 18).fill(Color(red: 0.85, green: 0.92, blue: 0.98)))
            }
            HowStep(n: 3, text: "四角い|印が|並んで|出たら、|いちばん|右を|押す") {
                HStack(spacing: 20) {
                    glyph(18, 18); glyph(30, 30); glyph(46, 24)
                    glyph(46, 46, on: true).overlay(alignment: .bottomTrailing) { finger.offset(x: 28, y: 26) }
                }
                .padding(.vertical, 24).padding(.horizontal, 30)
                .background(RoundedRectangle(cornerRadius: 24).fill(.white).shadow(color: .black.opacity(0.2), radius: 8))
                .padding(16).frame(maxWidth: .infinity).background(RoundedRectangle(cornerRadius: 18).fill(Color(red: 0.85, green: 0.92, blue: 0.98)))
            }
            Lead("これが|出たら|完成|です")
            VStack(spacing: 6) {
                Text("お金の話が").font(.system(size: 40, weight: .black))
                Text("来た！").font(.system(size: 64, weight: .black))
                Text("ここを押す").font(.system(size: 20, weight: .black)).foregroundColor(.ink)
                    .padding(.horizontal, 12).padding(.vertical, 3).background(Capsule().fill(Color.signYellow))
            }
            .foregroundColor(.white).padding(24).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.signRed))
            Text("四角い印が出ないとき：絵のない所を押したままにして、左上の「編集」→「ウィジェットを追加」から「払う前に待って」を選びます。")
                .font(.body).foregroundColor(.secondary)
        }
    }
    private func glyph(_ w: CGFloat, _ h: CGFloat, on: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 6).fill(on ? Color.signRed : Color.black.opacity(0.3)).frame(width: w, height: h).frame(width: 46, height: 46)
    }
}

struct PeoplePage: View {
    @EnvironmentObject var family: Family
    var body: some View {
        Form {
            Section {
                HStack {
                    Text("親の呼び方")
                    TextField("お母さん", text: $family.parent).multilineTextAlignment(.trailing)
                }
            }
            ForEach(0..<Family.slots, id: \.self) { i in
                Section {
                    TextField("名前", text: $family.members[i].name)
                    TextField("電話番号", text: $family.members[i].phone).keyboardType(.phonePad)
                } header: { Text(["最初に電話する人", "出ないとき、次の人", "それでも出ないとき"][i]).font(.headline).foregroundColor(.ink).textCase(nil) }
            }
        }
        .font(.title3)
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle("電話番号を入れる")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FacePage: View {
    @EnvironmentObject var family: Family
    @State private var picked: PhotosPickerItem?
    @State private var camera = false
    @State private var busy = false
    @State private var note: String?

    var body: some View {
        HowTo(title: "顔と声の動画をとる") {
            Lead("赤い|画面で|流れる|動画です。|iPhoneに|向かって、|こう|話して|ください。")
            Phrase("「ちょっと|待って。|電話を|切って、|お金を|払う前に、|私に|電話して」").font(.system(size: 26, weight: .black)).lineSpacing(6)
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.signYellow.opacity(0.4)))
            if family.video != nil {
                Label("動画が入っています", systemImage: "checkmark.circle.fill").font(.title3.bold()).foregroundColor(Color(red: 0.1, green: 0.45, blue: 0.2))
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button {
                    AVCaptureDevice.requestAccess(for: .video) { ok in
                        DispatchQueue.main.async {
                            if ok { camera = true } else { note = "カメラを使えません。設定アプリで、このアプリのカメラをオンにしてください。" }
                        }
                    }
                } label: { BigLabel(title: family.video == nil ? "動画をとる" : "とり直す", fill: .signRed, ink: .white) }
            }
            PhotosPicker(selection: $picked, matching: .videos) {
                BigLabel(title: busy ? "読み込んでいます…" : "写真アプリから選ぶ", fill: Color.black.opacity(0.08), size: 22, height: 60)
            }
            .disabled(busy)
            Text("離れて住んでいるときは、自分のiPhoneでとった動画をLINEなどで送り、親御さんのiPhoneの写真アプリに保存してから選びます。").font(.body).foregroundColor(.secondary)
            if family.video != nil { Button("動画を消す", role: .destructive) { family.removeVideo() }.font(.body).frame(minHeight: 44) }
        }
        .buttonStyle(Press())
        .fullScreenCover(isPresented: $camera) {
            CameraSheet { url in camera = false; if let url { save(url) } }.ignoresSafeArea()
        }
        .onChange(of: picked) { item in
            guard let item else { return }
            busy = true
            Task {
                let m = try? await item.loadTransferable(type: Movie.self)
                busy = false
                picked = nil
                if let m { save(m.url); try? FileManager.default.removeItem(at: m.url) }
                else { note = "動画を読み込めませんでした。もう一度お試しください。" }
            }
        }
        .noteAlert($note)
    }
    private func save(_ url: URL) {
        do { try family.setVideo(from: url); note = "動画が入りました。" }
        catch { note = "動画を保存できませんでした。空き容量を確かめてください。" }
    }
}

struct LandlinePage: View {
    @AppStorage("listenOn") private var listenOn = false
    @State private var note: String?

    var body: some View {
        HowTo(title: "家の電話の話を聞かせる") {
            Lead("家の|電話に|怪しい|話が|来たら、|iPhoneが|横で|聞いて、|ブザーで|教えます。")
            Toggle(isOn: Binding(get: { listenOn }, set: { on in
                if on {
                    Task {
                        do { try await Listener.shared.prepare(); listenOn = true }
                        catch { listenOn = false; note = (error as? Listener.Problem)?.rawValue ?? "聞き取りを使えません。" }
                    }
                } else { listenOn = false }
            })) { Text(listenOn ? "使う" : "使わない").font(.system(size: 26, weight: .black)) }
            .padding(18).background(RoundedRectangle(cornerRadius: 16).fill(Color.signYellow.opacity(0.4)))
            Lead("使い方")
            HowStep(n: 1, text: "家の|電話の|「スピーカー」の|ボタンを|押す") { SpeakerSign() }
            HowStep(n: 2, text: "iPhoneを|電話の|そばに|置く")
            HowStep(n: 3, text: "iPhoneの|赤い|ボタンを|押す")
            Lead("ブザーが|鳴ったら、|すぐ|電話を|切る")
            NavigationLink { RecordingsView() } label: { BigLabel(title: "録音を聞く", fill: Color.black.opacity(0.08), size: 22, height: 60) }
            Text("鳴らなくても、安全とは言えません。お金の話なら、家族に電話してください。声と録音は、このiPhoneの外へ送りません。iPhoneにかかってきた電話には使えません。").font(.body).foregroundColor(.secondary)
        }
        .buttonStyle(Press())
        .noteAlert($note)
    }
}

struct PosterPage: View {
    @EnvironmentObject var family: Family
    @State private var note: String?
    var body: some View {
        HowTo(title: "電話のそばに貼る紙") {
            PosterView(members: family.callable)
                .scaleEffect(0.42, anchor: .topLeading)
                .frame(width: 250, height: 354, alignment: .topLeading)
                .clipped()
                .border(Color.gray.opacity(0.4))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("電話のそばに貼る紙の見本")
            Button { PosterView.printOut(family.callable) } label: { BigLabel(title: "印刷する", fill: .signRed, ink: .white) }
            Button { share() } label: { BigLabel(title: "ほかの人に送る", small: "プリンターがないとき", fill: Color.black.opacity(0.08), size: 22, height: 64) }
        }
        .buttonStyle(Press())
        .noteAlert($note)
    }
    private func share() {
        guard let url = PosterView.pdf(family.callable) else { note = "紙を作れませんでした。"; return }
        let v = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        var top = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        while let p = top?.presentedViewController { top = p }
        top?.present(v, animated: true)
    }
}

struct FewerPage: View {
    var body: some View {
        HowTo(title: "知らない番号の電話を減らす") {
            Lead("知らない|番号には、|iPhoneが|先に|名前と|用件を|聞いて|くれます。")
            HowStep(n: 1, text: "iPhoneの|「設定」を|開く")
            HowStep(n: 2, text: "いちばん|下の|「アプリ」→|「電話」を|押す")
            HowStep(n: 3, text: "「不明な|発信者を|スクリーニング」で、|「通話の|理由を|尋ねる」を|選ぶ")
            Text("病院や役所など、大事な番号は、先に連絡先へ入れておいてください。iOS 26より前のiPhoneには、この機能はありません。").font(.body).foregroundColor(.secondary)
        }
    }
}

struct MachinePage: View {
    var body: some View {
        HowTo(title: "家の電話に付ける機械") {
            Lead("電話が|鳴る前に、|相手へ|「録音します」と|伝える|機械です。|だます|人は、|録音を|いやがります。")
            Lead("高齢の|方が|いる|家に、|無料で|貸す|町や|警察が|あります。")
            Phrase("役所か、|近くの|警察署で、|こう|聞いて|ください。").font(.system(size: 21, weight: .bold))
            Phrase("「自動通話|録音機を|借りられ|ますか」").font(.system(size: 26, weight: .black))
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.signYellow.opacity(0.4)))
        }
    }
}

struct PracticeToggle: View {
    @AppStorage("practiceOn") private var practiceOn = false
    @State private var note: String?
    var body: some View {
        Toggle("月に1回、練習を知らせる", isOn: Binding(get: { practiceOn }, set: { on in
            if on {
                Task {
                    practiceOn = await Practice.turnOn()
                    if !practiceOn { note = "お知らせを出せません。設定アプリで、このアプリの通知をオンにしてください。" }
                }
            } else { Practice.turnOff(); practiceOn = false }
        }))
        .noteAlert($note)
    }
}

extension View {
    func noteAlert(_ note: Binding<String?>) -> some View {
        alert(note.wrappedValue ?? "", isPresented: Binding(get: { note.wrappedValue != nil }, set: { if !$0 { note.wrappedValue = nil } })) {
            Button("OK") { note.wrappedValue = nil }
        }
    }
}
