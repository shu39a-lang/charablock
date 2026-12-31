import AppIntents
import AVFoundation
import SwiftUI
import UserNotifications

enum Screen: Equatable { case home, ask, listen, stop(Int), clear, basic }

@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var screen = Screen.home {
        // 次の画面の声を止めてしまわないよう、画面が変わる前に聞き取りを終える
        willSet { if newValue != .ask && newValue != .listen { Listener.shared.stop() } }
    }
    @Published var practice = false
    @Published var settings = false
    @Published var question = 0
    @Published var praised = false
    /// 聞き取りで見つけた言葉。空なら、質問の答えで止まった
    @Published var heard: [String] = []

    func start(practice: Bool = false) {
        guard PurchaseStore.shared.canUse else {
            if practice { PurchaseStore.shared.use { self.start(practice: true) }; return }
            // 無料期間が終わっていても、「電話を切る→家族に電話」の案内だけは必ず出す
            PurchaseStore.shared.showPaywall = false
            settings = false
            praised = false
            self.practice = false
            heard = []
            screen = .basic
            return
        }
        PurchaseStore.shared.showPaywall = false
        settings = false
        praised = false
        self.practice = practice
        heard = []
        question = 0
        screen = .ask
    }
    func home() {
        if practice { praised = true }
        practice = false
        screen = .home
    }
    /// 聞き取りで怪しい言葉が見つかったとき
    func alarm(_ words: [String]) {
        settings = false
        heard = words
        screen = .stop(0)
    }
    /// 聞き取りの途中で、本人が怪しいと思ったとき
    func stopNow() {
        heard = []
        screen = .stop(1)
    }
    func takePending() {
        guard Launch.pending else { return }
        Launch.pending = false
        start()
    }
}

final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        Task { @MainActor in
            // 本番の途中なら、練習に切り替えない
            if Router.shared.screen == .home { Router.shared.start(practice: true) }
            done()
        }
    }
}

struct Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartIntent(), phrases: ["\(.applicationName)", "\(.applicationName)を開始"],
                    shortTitle: "お金の話が来た", systemImageName: "hand.raised.fill")
    }
}

@main
struct MatteApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @StateObject private var router = Router.shared
    @StateObject private var family = Family.shared
    @StateObject private var call = CallWatch.shared
    @StateObject private var purchases = PurchaseStore.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                switch router.screen {
                case .home: HomeView()
                case .ask: AskView()
                case .listen: ListenView()
                case .stop(let i): StopView(reason: i)
                case .clear: StopView(reason: nil)
                case .basic: StopView(reason: 1, basic: true)
                }
            }
            .environmentObject(router)
            .environmentObject(family)
            .environmentObject(call)
            .environmentObject(purchases)
            .task { purchases.start() }
            .preferredColorScheme(.light)
            .sheet(isPresented: $router.settings) {
                SettingsView().environmentObject(router).environmentObject(family).environmentObject(purchases)
            }
            .background(Color.clear.sheet(isPresented: $purchases.showPaywall, onDismiss: { purchases.paywallClosed() }) {
                PaywallView().environmentObject(purchases)
            })
            .onOpenURL { if $0.host == "start" { router.start() } }
            .onReceive(NotificationCenter.default.publisher(for: Launch.note)) { _ in router.takePending() }
            .onChange(of: phase) { if $0 == .active { call.refresh(); router.takePending() } }
            .onAppear {
                router.takePending()
                #if DEBUG
                demo()
                #endif
            }
        }
    }

    #if DEBUG
    /// 自動検査で画面の写真をとるため
    private func demo() {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-demo"), a.count > i + 1 else { return }
        if a[i + 1] != "first" { family.demo() }
        if let v = a.firstIndex(of: "-video"), a.count > v + 1 { try? family.setVideo(from: URL(fileURLWithPath: a[v + 1])) }
        switch a[i + 1] {
        case "ask": router.start()
        case "ask2": router.start(); router.question = 1
        case "stop": router.screen = .stop(1)
        case "step2": StopView.demoStep2 = true; router.screen = .stop(1)
        case "heard": router.alarm(["警察", "口座"])
        case "silent": Listener.shared.demoSilent(); router.screen = .listen
        case "asklisten": Listener.shared.demo(); router.screen = .ask
        case "listen": Listener.shared.demo(); router.screen = .listen
        case "call": call.demoCall(); router.screen = .stop(0)
        case "paywall": PurchaseStore.demoPlan = .notStarted; purchases.openPaywall()
        case "new": PurchaseStore.demoPlan = .notStarted; router.praised = false
        case "expired": PurchaseStore.demoPlan = .expired; router.praised = false
        case "basic": PurchaseStore.demoPlan = .expired; router.start()
        case "clear": router.screen = .clear
        case "practice": router.start(practice: true); router.screen = .stop(0)
        case "settings", "poster", "machine", "guide", "movie", "people", "face", "widget", "landline", "fewer": router.settings = true
        default: break
        }
    }
    #endif
}
