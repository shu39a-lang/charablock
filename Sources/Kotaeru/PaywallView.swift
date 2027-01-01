import SwiftUI

/// 料金の画面(無料体験を始める・買い切りを購入する・購入を復元)
struct PaywallView: View {
    @EnvironmentObject var purchases: PurchaseStore
    @Environment(\.dismiss) private var dismiss

    private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    private static let privacyURL = URL(string: "https://github.com/shu39a-lang/charablock/blob/feature/kotaeru-link/PRIVACY.md")!
    private static let back = Color.cream
    private static let panel = Color.white
    private static let ink = Color.ink

    private var title: String {
        switch purchases.plan {
        case .notStarted: return "7日間、無料で使えます"
        case .trial(let n): return "無料体験中(あと\(n)日)"
        case .expired: return "無料体験が終わりました"
        case .unlocked: return "購入済みです"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(title)
                        .font(.system(size: 30, weight: .black))
                        .foregroundStyle(Color.brick)
                        .fixedSize(horizontal: false, vertical: true)
                    if purchases.plan != .unlocked {
                        terms
                        buttons
                    }
                    if let m = purchases.message {
                        Text(m)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Color.brick)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button { Task { await purchases.restore() } } label: {
                        Text("購入を復元")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Self.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(purchases.isBuying)
                    HStack(spacing: 20) {
                        Link("利用規約", destination: Self.termsURL)
                        Link("プライバシーポリシー", destination: Self.privacyURL)
                    }
                    .font(.system(size: 13))
                    .frame(maxWidth: .infinity)
                }
                .padding(20)
            }
            .background(Self.back.ignoresSafeArea())
            .navigationTitle("料金")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
            .task {
                if purchases.unlockProduct == nil || purchases.trialProduct == nil {
                    await purchases.loadProducts()
                }
            }
        }
        .tint(Color.brick)
        .preferredColorScheme(.light)
    }

    /// 始める前に、日数・終わると使えなくなる機能・そのあとの料金をはっきり書く(Appleの決まり)
    private var terms: some View {
        VStack(alignment: .leading, spacing: 12) {
            if purchases.plan == .notStarted { line("始めてから7日間、すべての機能を無料で使えます。") }
            if let price = purchases.priceText { line("そのあとも使うときは \(price) です。1回だけのお支払いで、ずっと使えます。") }
            line("お支払いは、ビデオを届けるご家族だけです。見る側のiPhoneは、ずっと無料です。")
            line("7日間が過ぎても、自動で請求されることはありません。")
            line("買わなかったときは、新しく届けることと、毎日の声かけやボタンを変えることが、できなくなります。")
            line("もう入れてある声かけや、届いたビデオは、買わなくても、そのまま流れます。")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Self.panel))
    }

    private func line(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("・")
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(Self.ink)
    }

    private func big(_ text: String, fill: Color, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Text(text)
                .font(.system(size: 21, weight: .black))
                .foregroundStyle(fill == Color.brick ? Color.white : Self.ink)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
        }
        .buttonStyle(.plain)
        .disabled(purchases.isBuying)
    }

    @ViewBuilder
    private var buttons: some View {
        // 値段を読み込めるまでは、無料体験も始められないようにする(料金を見てから始めてもらうため)
        if let price = purchases.priceText, purchases.canStartTrial || purchases.plan != .notStarted {
            if purchases.plan == .notStarted {
                big("7日間、無料で始める", fill: Color.brick) { await purchases.startTrial() }
                Text("次に App Store の確認画面が出ます。無料体験の料金は0円です。")
                    .font(.system(size: 15))
                    .foregroundStyle(Self.ink)
                    .fixedSize(horizontal: false, vertical: true)
                big("いま購入する(\(price)・買い切り)", fill: Self.panel) { await purchases.buyUnlock() }
            } else {
                big("購入する(\(price)・買い切り)", fill: Color.brick) { await purchases.buyUnlock() }
            }
            if purchases.isBuying { ProgressView().frame(maxWidth: .infinity) }
        } else if purchases.isLoading {
            ProgressView("料金を読み込んでいます…").frame(maxWidth: .infinity)
        } else {
            Text("料金を読み込めませんでした。通信の状態を確かめてください。")
                .font(.system(size: 14))
                .foregroundStyle(Self.ink)
                .fixedSize(horizontal: false, vertical: true)
            big("もう一度読み込む", fill: Self.panel) { await purchases.loadProducts() }
        }
    }
}

/// 料金の画面を出す場所。設定を開いているときは、設定の上に出す
struct PaywallHost: ViewModifier {
    let inSettings: Bool
    @EnvironmentObject var router: Router
    @ObservedObject private var purchases = PurchaseStore.shared
    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { purchases.showPaywall && router.settings == inSettings }, set: { if !$0 { purchases.showPaywall = false } }),
                      onDismiss: { purchases.paywallClosed() }) { PaywallView().environmentObject(purchases) }
    }
}
