import AppIntents
import AVFoundation
import SwiftUI
import UserNotifications

enum Screen: Equatable { case home, ask, stop(Int), clear }

@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var screen = Screen.home
    @Published var practice = false
    @Published var settings = false
    @Published var question = 0
    @Published var praised = false

    func start(practice: Bool = false) {
        settings = false
        praised = false
        self.practice = practice
        question = 0
        screen = .ask
    }
    func home() {
        if practice { praised = true }
        practice = false
        screen = .home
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
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                switch router.screen {
                case .home: HomeView()
                case .ask: AskView()
                case .stop(let i): StopView(reason: i)
                case .clear: StopView(reason: nil)
                }
            }
            .environmentObject(router)
            .environmentObject(family)
            .environmentObject(call)
            .preferredColorScheme(.light)
            .sheet(isPresented: $router.settings) {
                SettingsView().environmentObject(router).environmentObject(family)
            }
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
        case "call": call.demoCall(); router.screen = .stop(0)
        case "clear": router.screen = .clear
        case "practice": router.start(practice: true); router.screen = .stop(0)
        case "settings", "poster": router.settings = true
        default: break
        }
    }
    #endif
}
