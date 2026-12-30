import SwiftUI
import AVFoundation

@main
struct EnnichiApp: App {
    @StateObject private var purchases = PurchaseStore.shared

    init() { Self.openSound() }

    /// 消音スイッチが入っていても、ゲームの音を鳴らす
    static func openSound() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            GameWebView()
                .ignoresSafeArea()
                .background(Color.black.ignoresSafeArea())
                .preferredColorScheme(.dark)
                .task { purchases.start() }
                .sheet(isPresented: $purchases.showPaywall, onDismiss: { purchases.paywallClosed() }) {
                    PaywallView().environmentObject(purchases)
                }
        }
    }
}
