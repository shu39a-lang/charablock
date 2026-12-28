import SwiftUI
import WebKit
import AVFoundation
import Combine

struct GameWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "speak")
        controller.add(context.coordinator, name: "share")
        controller.add(context.coordinator, name: "plan")
        controller.add(context.coordinator, name: "sound")
        if let state = Coordinator.planJSON() {
            controller.addUserScript(WKUserScript(source: "window.__plan=" + state,
                                                  injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        config.userContentController = controller

        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.scrollView.isScrollEnabled = false

        context.coordinator.web = web
        context.coordinator.watchPlan()

        if let url = Bundle.main.url(forResource: "index", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    // ゲームからの「声」の依頼を、iPhone標準の読み上げ(AVSpeechSynthesizer)で話す
    final class Coordinator: NSObject, WKScriptMessageHandler {
        private let synth = AVSpeechSynthesizer()
        weak var web: WKWebView?
        private var planWatch: AnyCancellable?

        @MainActor static func planJSON() -> String? {
            guard let data = try? JSONSerialization.data(withJSONObject: PurchaseStore.shared.pageState) else { return nil }
            return String(data: data, encoding: .utf8)
        }

        /// 無料体験・購入の状態が変わるたびに、ゲームの画面へ知らせる
        @MainActor func watchPlan() {
            planWatch = PurchaseStore.shared.objectWillChange
                .merge(with: NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification).map { _ in () })
                .debounce(for: .milliseconds(50), scheduler: DispatchQueue.main)
                .sink { [weak self] _ in
                    Task { @MainActor in self?.sendPlan() }
                }
        }

        @MainActor private func sendPlan() {
            guard let state = Self.planJSON() else { return }
            web?.evaluateJavaScript("window.gamePlan&&window.gamePlan(" + state + ")", completionHandler: nil)
        }

        /// 使えるならすぐ続きへ。使えないなら料金の画面を出し、始めた・買ったあとに続ける
        private func plan(_ action: String?) {
            Task { @MainActor [weak self] in
                if action == "open" {
                    PurchaseStore.shared.openPaywall()
                } else {
                    PurchaseStore.shared.use {
                        self?.sendPlan()
                        self?.web?.evaluateJavaScript("window.gameResume()", completionHandler: nil)
                    }
                }
            }
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            if message.name == "sound" {
                if let tone = message.body as? [String: Any] { SoundPlayer.shared.play(tone) }
                return
            }
            if message.name == "plan" {
                plan(message.body as? String)
                return
            }
            if message.name == "share" {
                share(message.body as? [String: Any])
                return
            }
            guard message.name == "speak",
                  let body = message.body as? [String: Any],
                  let text = body["t"] as? String else { return }
            let pitch = (body["p"] as? Double) ?? 1.0

            if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
            utterance.pitchMultiplier = Float(min(max(pitch, 0.5), 2.0))
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
            synth.speak(utterance)
        }

        // 塔の記念写真を、LINEへ送る・「写真」に保存する
        private func share(_ body: [String: Any]?) {
            guard let base64 = body?["img"] as? String,
                  let data = Data(base64Encoded: base64),
                  let image = UIImage(data: data) else { return }
            if body?["to"] as? String == "save" {
                UIImageWriteToSavedPhotosAlbum(image, self, #selector(saved(_:error:context:)), nil)
            } else {
                sendToLine(image)
            }
        }

        @objc private func saved(_ image: UIImage, error: Error?, context: UnsafeMutableRawPointer?) {
            note(error == nil ? "saved" : "denied")
        }

        private func note(_ key: String) {
            DispatchQueue.main.async { [weak self] in
                self?.web?.evaluateJavaScript("window.nativeNote('" + key + "')", completionHandler: nil)
            }
        }

        // LINEには、ほかのアプリから写真を直接渡す公式の入口がない。
        // iPhone標準の共有画面から、ほかの標準の送り先を外して出す。
        private func sendToLine(_ image: UIImage) {
            guard let line = URL(string: "line://"), UIApplication.shared.canOpenURL(line) else {
                note("noline")
                return
            }
            guard let web = web, var top = web.window?.rootViewController else { return }
            while let next = top.presentedViewController { top = next }
            guard !(top is UIActivityViewController) else { return }
            // 文章を一緒に渡すとLINEが候補に出ないことがあるため、写真だけを渡す
            let sheet = UIActivityViewController(activityItems: [image], applicationActivities: nil)
            sheet.excludedActivityTypes = [.airDrop, .message, .mail, .copyToPasteboard, .saveToCameraRoll,
                                           .print, .assignToContact, .addToReadingList, .markupAsPDF, .openInIBooks]
            sheet.popoverPresentationController?.sourceView = web
            sheet.popoverPresentationController?.sourceRect = CGRect(x: web.bounds.midX, y: web.bounds.midY, width: 1, height: 1)
            top.present(sheet, animated: true)
        }
    }
}
