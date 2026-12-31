import UIKit
import UIKit.UIGestureRecognizerSubclass

/// 画面のどこかにさわったことだけを知る。ボタンの動きには関わらない
final class TouchWatch: UIGestureRecognizer {
    static func attach() {
        for case let s as UIWindowScene in UIApplication.shared.connectedScenes {
            for w in s.windows where !(w.gestureRecognizers ?? []).contains(where: { $0 is TouchWatch }) {
                let t = TouchWatch()
                t.cancelsTouchesInView = false
                t.delaysTouchesBegan = false
                t.delaysTouchesEnded = false
                w.addGestureRecognizer(t)
            }
        }
    }
    /// 設定の上に、カメラや写真の一覧が開いているか
    static var somethingOpen: Bool {
        let w = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first { $0.isKeyWindow } }.first
        return w?.rootViewController?.presentedViewController?.presentedViewController != nil
    }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) {
        Task { @MainActor in Router.shared.touch() }
        state = .failed
    }
}
