import AVFoundation
import CoreTransferable
import PhotosUI
import SwiftUI
import UserNotifications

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

struct SettingsView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var family: Family
    @Environment(\.dismiss) private var dismiss
    @AppStorage("practiceOn") private var practiceOn = false
    @AppStorage("listenOn") private var listenOn = false
    #if DEBUG
    @State private var demoGuide = false
    @State private var demoMovie = false
    #endif
    @State private var picked: PhotosPickerItem?
    @State private var camera = false
    @State private var busy = false
    @State private var note: String?

    private static let privacy = URL(string: "https://github.com/shu39a-lang/charablock/blob/feature/matte-1.0/PRIVACY.md")!

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                Form {
                    guide
                    people
                    movie
                    button
                    listening.id("machine")
                    machine
                    poster.id("poster")
                    practice
                    fewer
                    Section {
                        Link("プライバシーポリシー", destination: Self.privacy)
                        Text("見本の声：VOICEVOX Nemo").foregroundColor(.secondary)
                    }
                }
                #if DEBUG
                .onAppear {
                    for id in ["poster", "machine"] where ProcessInfo.processInfo.arguments.contains(id) {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { scroll.scrollTo(id, anchor: .top) }
                    }
                }
                #endif
            }
            .navigationTitle("家族の設定")
            #if DEBUG
            .navigationDestination(isPresented: $demoGuide) { GuideView() }
            .navigationDestination(isPresented: $demoMovie) { GuideMovie() }
            .onAppear {
                demoGuide = ProcessInfo.processInfo.arguments.contains("guide")
                demoMovie = ProcessInfo.processInfo.arguments.contains("movie")
            }
            #endif
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("できた") { dismiss() }.bold() } }
        }
        .tint(.signRed)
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
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) {
            Button("OK") { note = nil }
        }
    }

    private func save(_ url: URL) {
        do { try family.setVideo(from: url); note = "動画が入りました。赤い画面で流れます。" }
        catch { note = "動画を保存できませんでした。空き容量を確かめてください。" }
    }

    private var guide: some View {
        Section {
            NavigationLink { GuideView() } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Label("まず、これを読んでください", systemImage: "book.fill").font(.headline)
                    Text("親御さんへの説明のしかた").font(.subheadline).foregroundColor(.secondary)
                }
                .padding(.vertical, 6)
            }
            NavigationLink { GuideMovie() } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Label("親御さんと一緒に見る動画", systemImage: "play.rectangle.fill").font(.headline)
                    Text("使い方を1分半で説明します").font(.subheadline).foregroundColor(.secondary)
                }
                .padding(.vertical, 6)
            }
        } header: { Text("ご家族の方へ") }
    }

    private var people: some View {
        Section {
            HStack {
                Text("親の呼び方")
                TextField("お母さん", text: $family.parent).multilineTextAlignment(.trailing)
            }
            ForEach(0..<Family.slots, id: \.self) { i in
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(i + 1)番目に電話する人").font(.subheadline.bold())
                    TextField("名前", text: $family.members[i].name)
                    TextField("電話番号", text: $family.members[i].phone).keyboardType(.phonePad)
                }
                .padding(.vertical, 4)
            }
        } header: { Text("電話する相手") } footer: {
            Text("ここは、お子さんが入れるところです。出ないときは、次の人にかけられます。")
        }
    }

    private var movie: some View {
        Section {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("このiPhoneでとる") {
                    AVCaptureDevice.requestAccess(for: .video) { ok in
                        DispatchQueue.main.async {
                            if ok { camera = true } else { note = "カメラを使えません。設定アプリで、このアプリのカメラをオンにしてください。" }
                        }
                    }
                }
            }
            PhotosPicker(selection: $picked, matching: .videos) { Text(busy ? "読み込んでいます…" : "写真アプリの動画を選ぶ") }.disabled(busy)
            if family.video != nil {
                Text("動画が入っています").foregroundColor(.secondary)
                Button("動画を消す", role: .destructive) { family.removeVideo() }
            }
        } header: { Text("顔と声の動画") } footer: {
            Text("10秒くらいで「ちょっと待って。電話を切って、お金を払う前に、私に電話して」と話してください。離れて住むときは、とった動画を送って、写真アプリに保存してから選びます。動画と番号は、このiPhoneの外へ送りません。")
        }
    }

    private var button: some View {
        Section {
            step(1, "ホーム画面の、何もない所を長く押す")
            step(2, "左上の「編集」→「ウィジェットを追加」を押す")
            step(3, "「払う前に待って」を探し、いちばん大きい形を選ぶ")
        } header: { Text("ホーム画面に赤いボタンを置く") } footer: {
            Text("大事な準備です。押すと、すぐ質問が始まります。ロック画面にも置けます。")
        }
    }

    private func step(_ n: Int, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline) { Text("\(n)").bold().foregroundColor(.signRed); Text(t) }
    }

    private var listening: some View {
        Section {
            Toggle("固定電話の話を聞き取る", isOn: Binding(get: { listenOn }, set: { on in
                if on {
                    Task {
                        do { try await Listener.shared.prepare(); listenOn = true }
                        catch { listenOn = false; note = (error as? Listener.Problem)?.rawValue ?? "聞き取りを使えません。" }
                    }
                } else { listenOn = false }
            }))
            NavigationLink("録音を聞く") { RecordingsView() }
        } header: { Text("固定電話の話を聞いて、ブザーで知らせる") } footer: {
            Text("固定電話をスピーカーにして、近くで赤いボタンを押すと、話を聞き取って録音します。「警察」と「口座」など、詐欺でよく使われる言葉がそろうと、ブザーが鳴ります。声も録音も、このiPhoneの外へ送りません。聞き逃すこともあるので、鳴らなくても安全とは言えません。iPhoneにかかってきた電話は、iPhoneの決まりで聞き取れません。")
        }
    }

    private var machine: some View {
        Section {
            Text("自動通話録音機を付けると、固定電話が鳴る前に「録音します」と相手に伝え、自動で録音します。")
            Text("高齢の方がいる家に、無料で貸す市区町村や警察があります。役所か、近くの警察署に「自動通話録音機を借りられますか」と聞いてください。")
        } header: { Text("固定電話に付ける機械") }
    }

    private var poster: some View {
        Section {
            PosterView(members: family.callable)
                .scaleEffect(0.42, anchor: .topLeading)
                .frame(width: 250, height: 354, alignment: .topLeading)
                .clipped()
                .border(Color.gray.opacity(0.4))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("電話のそばに貼る紙の見本")
            Button("プリンターで印刷する") { PosterView.printOut(family.callable) }
            Button("コンビニなどで印刷するために送る") { share() }
        } header: { Text("固定電話のそばに貼る紙") }
    }

    private func share() {
        guard let url = PosterView.pdf(family.callable) else { note = "紙を作れませんでした。"; return }
        let v = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        var top = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        while let p = top?.presentedViewController { top = p }
        top?.present(v, animated: true)
    }

    private var practice: some View {
        Section {
            Toggle("月に1回、練習を知らせる", isOn: Binding(get: { practiceOn }, set: { on in
                if on {
                    Task {
                        practiceOn = await Practice.turnOn()
                        if !practiceOn { note = "お知らせを出せません。設定アプリで、このアプリの通知をオンにしてください。" }
                    }
                } else { Practice.turnOff(); practiceOn = false }
            }))
            Button("いま練習する") { router.start(practice: true) }
        } header: { Text("練習") } footer: { Text("練習では、電話はかかりません。") }
    }

    private var fewer: some View {
        Section {
            step(1, "iPhoneの「設定」→「アプリ」→「電話」を開く")
            step(2, "「不明な発信者をスクリーニング」で「通話の理由を尋ねる」を選ぶ")
        } header: { Text("知らない番号の電話を減らす") } footer: {
            Text("iOS 26以降のiPhoneの機能です。連絡先にない番号には、出る前にiPhoneが名前と用件をたずねます。病院や役所など、大事な番号は先に連絡先へ入れておいてください。")
        }
    }
}
