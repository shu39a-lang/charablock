import SwiftUI
import WebKit
import AVFoundation

struct GameWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "speak")
        controller.add(context.coordinator, name: "share")
        config.userContentController = controller

        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.scrollView.isScrollEnabled = false

        context.coordinator.web = web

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

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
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

        // 塔の記念写真を、iPhone標準の「共有」で保存・送信する
        private func share(_ body: [String: Any]?) {
            guard let base64 = body?["img"] as? String,
                  let data = Data(base64Encoded: base64),
                  let image = UIImage(data: data),
                  let web = web,
                  var top = web.window?.rootViewController else { return }
            while let next = top.presentedViewController { top = next }
            guard !(top is UIActivityViewController) else { return }
            let sheet = UIActivityViewController(activityItems: [image, (body?["t"] as? String) ?? ""],
                                                 applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = web
            sheet.popoverPresentationController?.sourceRect = CGRect(x: web.bounds.midX, y: web.bounds.midY, width: 1, height: 1)
            top.present(sheet, animated: true)
        }
    }
}
