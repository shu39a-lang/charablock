import CallKit
import UIKit

/// いま電話中かどうかを見る。番号や相手は分からない(iPhoneの決まり)
@MainActor
final class CallWatch: NSObject, ObservableObject, CXCallObserverDelegate {
    static let shared = CallWatch()

    @Published private(set) var active = false
    /// アプリのボタンから家族などにかけた電話か
    @Published private(set) var ours = false
    private let observer = CXCallObserver()

    private override init() {
        super.init()
        observer.setDelegate(self, queue: .main)
        refresh()
    }

    func refresh() {
        #if DEBUG
        if demoing { return }
        #endif
        let now = observer.calls.contains { !$0.hasEnded }
        if active && !now { ours = false }
        if active != now { active = now }
    }

    nonisolated func callObserver(_ callObserver: CXCallObserver, callChanged call: CXCall) {
        Task { @MainActor in
            if call.isOutgoing && !call.hasEnded && self.dialed { self.ours = true; self.dialed = false }
            self.refresh()
        }
    }

    private var dialed = false

    func dial(_ digits: String) {
        let code = digits.replacingOccurrences(of: "#", with: "%23")
        guard let url = URL(string: "tel:\(code)") else { return }
        dialed = true
        UIApplication.shared.open(url)
    }

    #if DEBUG
    private var demoing = false
    func demoCall() { demoing = true; active = true }
    #endif
}
