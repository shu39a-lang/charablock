import SwiftUI
import UserNotifications

final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    // アプリを開いている間は、アプリの着信の画面が出るので、お知らせは出さない
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) { done([]) }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let id = r.notification.request.content.userInfo["id"] as? String
        Task { @MainActor in Router.shared.opened(id); done() }
    }
}

@main
struct KotaeruApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @StateObject private var router = Router.shared
    @StateObject private var store = Store.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if !store.data.ready { FirstView() } else {
                    switch router.screen {
                    case .stand: StandView()
                    case .ring(let c): RingView(item: c)
                    case .play(let m, let c): PlayView(message: m) { router.played(c) }.id(c?.id)
                    case .done(let c): DoneView(item: c)
                    }
                }
            }
            .foregroundColor(.ink)
            .statusBarHidden(store.data.ready)
            .persistentSystemOverlays(store.data.ready ? .hidden : .automatic)
            .fullScreenCover(isPresented: $router.settings) { SettingsView().environmentObject(router).environmentObject(store) }
            .environmentObject(router)
            .environmentObject(store)
            .environment(\.locale, Locale(identifier: "ja_JP"))
            .preferredColorScheme(.light)
            .onChange(of: phase) { router.phase($0) }
            .onAppear {
                #if DEBUG
                demo()
                #endif
                router.start()
            }
        }
    }

    #if DEBUG
    /// 自動検査で画面の写真をとるため
    private func demo() {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-demo"), a.count > i + 1 else { return }
        let mode = a[i + 1]
        if mode == "first" { store.data = AppData(); return }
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
        store.data = d
        if a.contains("-land"), let w = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            w.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        }
        let c = d.calls[0], m = Message(text: c.text, clip: c.clips.first)
        switch mode {
        case "ui": break
        case "stand": router.show(.stand)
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
