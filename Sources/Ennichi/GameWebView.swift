import SwiftUI
import WebKit
import Combine

struct GameWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let controller = WKUserContentController()
        for name in ["plan", "share", "buzz"] { controller.add(context.coordinator, name: name) }
        if let state = Coordinator.planJSON() {
            controller.addUserScript(WKUserScript(source: "window.__plan=" + state,
                                                  injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        config.userContentController = controller

        let web = WKWebView(frame: .zero, configuration: config)
        let back = UIColor(red: 0x25 / 255, green: 0x05 / 255, blue: 0x0c / 255, alpha: 1)
        web.isOpaque = false
        web.backgroundColor = back
        web.scrollView.backgroundColor = back
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.scrollView.isScrollEnabled = false
        web.navigationDelegate = context.coordinator

        context.coordinator.web = web
        context.coordinator.watch()
        context.coordinator.load()
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        weak var web: WKWebView?
        private var watches: Set<AnyCancellable> = []
        private let haptic = UIImpactFeedbackGenerator(style: .medium)

        func load() {
            guard let url = Bundle.main.url(forResource: "index", withExtension: "html") else { return }
            web?.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }

        @MainActor static func planJSON() -> String? {
            guard let data = try? JSONSerialization.data(withJSONObject: PurchaseStore.shared.pageState) else { return nil }
            return String(data: data, encoding: .utf8)
        }

        /// 購入の状態が変わったとき・アプリに戻ってきたときに、ゲームの画面へ知らせる
        @MainActor func watch() {
            PurchaseStore.shared.objectWillChange
                .debounce(for: .milliseconds(50), scheduler: DispatchQueue.main)
                .sink { [weak self] _ in Task { @MainActor in self?.sendPlan() } }
                .store(in: &watches)
            NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
                .sink { [weak self] _ in
                    EnnichiApp.openSound()
                    self?.run("window.gameSound&&window.gameSound()")
                }
                .store(in: &watches)
        }

        private func run(_ script: String) {
            web?.evaluateJavaScript(script, completionHandler: nil)
        }

        @MainActor private func sendPlan() {
            guard let state = Self.planJSON() else { return }
            run("window.gamePlan&&window.gamePlan(" + state + ")")
        }

        // iPhoneのメモリが足りずに画面が止められたときは、読み込み直す
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { load() }

        // 読み込みが終わったあとの、最新の購入の状態を渡す
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor [weak self] in self?.sendPlan() }
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            switch message.name {
            case "plan": plan(message.body as? String)
            case "share": share(message.body as? [String: Any])
            case "buzz": haptic.impactOccurred()
            default: break
            }
        }

        private func plan(_ action: String?) {
            Task { @MainActor [weak self] in
                if action == "open" {
                    PurchaseStore.shared.openPaywall()
                } else {
                    // 買ったあと、選んだ屋台の続きから始める
                    PurchaseStore.shared.use {
                        self?.sendPlan()
                        self?.run("window.gameResume&&window.gameResume()")
                    }
                }
            }
        }

        /// 賞状を、iPhone標準の共有画面(LINE・写真に保存など)へ渡す
        private func share(_ body: [String: Any]?) {
            guard let base64 = body?["img"] as? String,
                  let data = Data(base64Encoded: base64),
                  let image = UIImage(data: data),
                  let web, var top = web.window?.rootViewController else { return }
            while let next = top.presentedViewController { top = next }
            guard !(top is UIActivityViewController) else { return }
            // 文章を一緒に渡すとLINEが候補に出ないことがあるため、写真だけを渡す
            let sheet = UIActivityViewController(activityItems: [image], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = web
            sheet.popoverPresentationController?.sourceRect = CGRect(x: web.bounds.midX, y: web.bounds.midY, width: 1, height: 1)
            top.present(sheet, animated: true)
        }
    }
}
