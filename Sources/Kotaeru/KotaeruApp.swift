import CloudKit
import SwiftUI
import UserNotifications

final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    // アプリを開いている間は、アプリの着信の画面が出るので、お知らせは出さない
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in
            await Sync.shared.run()
            done(Store.shared.data.kind == .child ? [.banner, .sound] : [])
        }
    }
    func application(_ a: UIApplication, didReceiveRemoteNotification u: [AnyHashable: Any], fetchCompletionHandler done: @escaping (UIBackgroundFetchResult) -> Void) {
        Task { @MainActor in await Sync.shared.run(); done(.newData) }
    }
    // 招待のリンクを押して開いたとき
    func application(_ a: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: s.role)
        c.delegateClass = SceneHook.self
        return c
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let id = r.notification.request.content.userInfo["id"] as? String
        Task { @MainActor in Router.shared.opened(id); done() }
    }
}

final class SceneHook: NSObject, UIWindowSceneDelegate {
    func scene(_ s: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let m = options.cloudKitShareMetadata { Task { @MainActor in await Sync.shared.join(m) } }
    }
    func windowScene(_ w: UIWindowScene, userDidAcceptCloudKitShareWith m: CKShare.Metadata) {
        Task { @MainActor in await Sync.shared.join(m) }
    }
}

@main
struct KotaeruApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @StateObject private var router = Router.shared
    @StateObject private var store = Store.shared
    @StateObject private var sync = Sync.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if !store.data.ready { FirstView() } else if store.data.kind == .child {
                    if router.peek {
                        VStack(spacing: 0) {
                            Button { router.look(false) } label: { BigLabel(title: "見本です。もとの画面にもどる", icon: "chevron.left", fill: .phone, ink: .white, size: 20, height: 54) }
                                .buttonStyle(Press()).padding(.horizontal, 16).padding(.vertical, 6)
                            stage
                        }
                        .background(Color.wall.ignoresSafeArea())
                    } else { ChildHome() }
                } else { stage }
            }
            .foregroundColor(.ink)
            .statusBarHidden(store.data.ready && store.data.kind != .child)
            .persistentSystemOverlays(store.data.ready && store.data.kind != .child ? .hidden : .automatic)
            .fullScreenCover(isPresented: $router.settings) { SettingsView().environmentObject(router).environmentObject(store).environmentObject(sync) }
            .modifier(PaywallHost(inSettings: false))
            .environmentObject(router)
            .environmentObject(store)
            .environmentObject(sync)
            .environment(\.locale, Locale(identifier: "ja_JP"))
            .preferredColorScheme(.light)
            .onChange(of: phase) { router.phase($0) }
            .onAppear {
                #if DEBUG
                demo()
                #endif
                router.start()
                PurchaseStore.shared.start()
                sync.wake()
            }
        }
    }

    /// 親御さんの画面
    @ViewBuilder private var stage: some View {
        switch router.screen {
        case .stand: StandView()
        case .past: PastView()
        case .ring(let c): RingView(item: c)
        case .play(let m, let c): PlayView(message: m) { router.played(c) }.id(c?.id)
        case .done(let c): DoneView(item: c)
        }
    }

    #if DEBUG
    /// 自動検査で画面の写真をとるため
    private func demo() {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-demo"), a.count > i + 1 else { return }
        let mode = a[i + 1]
        if let p = a.firstIndex(of: "-plan"), a.count > p + 1 {
            PurchaseStore.demoPlan = ["new": .notStarted, "trial": .trial(daysLeft: 3), "expired": .expired, "bought": .unlocked][a[p + 1]]
            if a.contains("-paywall") { PurchaseStore.shared.openPaywall() }
        }
        if mode == "first" { store.data = AppData(); return }
        if mode == "keep" { return }
        var d = AppData()
        d.ready = true; d.parent = "お母さん"; d.child = "さちこ"; d.phone = "090-0000-0000"
        (d.calls, d.asks) = Plan.samples(parent: d.parent, child: d.child)
        d.log = [LogItem(text: "8:00のビデオ：「わかったよ」を押しました"), LogItem(text: "12:00のビデオ：流れたけれど、返事なし")]
        if let v = a.firstIndex(of: "-video"), a.count > v + 1, let n = try? store.keep(URL(fileURLWithPath: a[v + 1])) { d.calls[0].clips = [n] }
        if a.contains("-many") {
            d.asks += [AskItem(question: "ごはんはどこ？", text: "冷蔵庫だよ。"), AskItem(question: "", text: ""), AskItem(question: "今どこにいるの？", text: "仕事だよ。"), AskItem(question: "めがねはどこ？", text: "机の上だよ。")]
        }
        // 時刻が来たら本当に鳴るかの検査。次の「分」に予定を入れて待つ
        if mode == "live" { d.calls[0].minutes = (Plan.minutes(Date()) + 1) % 1440; d.dim = .never }
        if a.contains("-child") {
            d.role = .child; d.log = []
            if a.contains("-linked") {
                d.status = ParentStatus(seen: Date().addingTimeInterval(a.contains("-asleep") ? -7200 : 0))
                d.sent = [SentItem(state: "届けました。返事を待っています"), SentItem(date: Date().addingTimeInterval(-90_000), state: "「わかったよ」と返事がありました", done: true)]
                if let v = d.calls[0].clips.first { d.sent?.remove(at: 0); d.sent?[0].clip = v }
                d.log = [LogItem(text: "届いたビデオ：「わかったよ」を押しました")]
            }
        }
        if a.contains("-got") || a.contains("-gotwords") {
            func item(_ h: Double, _ t: String, _ c: String?) -> CallItem { CallItem(minutes: 0, text: t, clips: c.map { [$0] } ?? [], changed: Date().addingTimeInterval(-h * 3600), sent: true) }
            let pic = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1200)).image { c in
                UIColor(red: 0.55, green: 0.8, blue: 0.93, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 900, height: 1200))
                UIColor(red: 1, green: 0.93, blue: 0.7, alpha: 1).setFill(); c.cgContext.fillEllipse(in: CGRect(x: 560, y: 330, width: 190, height: 190))
                UIColor(red: 0.45, green: 0.7, blue: 0.47, alpha: 1).setFill(); c.cgContext.fillEllipse(in: CGRect(x: -300, y: 700, width: 1100, height: 900))
                UIColor(red: 0.25, green: 0.52, blue: 0.35, alpha: 1).setFill(); c.cgContext.fillEllipse(in: CGRect(x: 200, y: 820, width: 1200, height: 900))
            }
            let words = item(a.contains("-gotwords") ? 0.2 : 5, "お母さん、今日は寒いから、あたたかくしてね。夕方に電話するよ。", nil)
            d.role = .parent
            d.kept = [item(50, "", d.calls[0].clips.first), item(26, "公園の写真だよ。", try? store.keepPhoto(pic)), words, item(1, "散歩で見つけた景色だよ。", try? store.keepPhoto(pic))].sorted { $0.at < $1.at }
        }
        store.data = d
        if a.contains("-land"), let w = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            w.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        }
        let c = d.calls[0], m = Message(text: c.text, clip: c.clips.first)
        switch mode {
        case "ui": break
        case "stand": router.show(.stand)
        case "past": router.show(.past)
        case "waiting": router.show(.stand, waiting: c)
        case "dark": router.show(.stand, dark: true)
        case "ring": router.show(.ring(c))
        case "play": router.show(.play(m, c))
        case "done": router.show(.done(c))
        case "settings", "calls", "edit", "asks", "place", "log": router.frozen = true; router.settings = true
        default: break
        }
    }
    #endif
}
