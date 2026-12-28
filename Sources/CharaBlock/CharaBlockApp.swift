import SwiftUI

@main
struct CharaBlockApp: App {
    init() {
        // ゲームの音・音楽・声を、iPhone側の1つの出口にまとめて鳴らす
        SoundPlayer.shared.openSession()
    }

    @StateObject private var purchases = PurchaseStore.shared

    var body: some Scene {
        WindowGroup {
            GameWebView()
                .ignoresSafeArea()
                .background(Color.black)
                .preferredColorScheme(.dark)
                .task {
                    purchases.start()
                    SoundPlayer.shared.start()
                }
                .sheet(isPresented: $purchases.showPaywall, onDismiss: { purchases.paywallClosed() }) {
                    PaywallView().environmentObject(purchases)
                }
        }
    }
}
