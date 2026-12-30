import SwiftUI

/// 料金の画面(四〜十の屋台を開く・購入を復元)
struct PaywallView: View {
    @EnvironmentObject var purchases: PurchaseStore
    @Environment(\.dismiss) private var dismiss

    private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    private static let privacyURL = URL(string: "https://github.com/shu39a-lang/charablock/blob/feature/ennichi-1.0/PRIVACY.md")!
    private static let back = Color(red: 0x3a / 255.0, green: 0x08 / 255.0, blue: 0x12 / 255.0)
    private static let paper = Color(red: 0xff / 255.0, green: 0xf3 / 255.0, blue: 0xdc / 255.0)
    private static let ink = Color(red: 0x3a / 255.0, green: 0x12 / 255.0, blue: 0x14 / 255.0)
    private static let red = Color(red: 0xc8 / 255.0, green: 0x24 / 255.0, blue: 0x2c / 255.0)
    private static let gold = Color(red: 0xff / 255.0, green: 0xd0 / 255.0, blue: 0x5e / 255.0)

    private let stalls = ["四　金魚の橋", "五　影ふみ鬼", "六　福笑い", "七　椅子取り",
                          "八　射的の裏切り", "九　暗闇迷路", "十　大だるま落とし"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(purchases.unlocked ? "購入済みです" : "四〜十の屋台を開く")
                        .font(.system(size: 28, weight: .black))
                        .foregroundStyle(Self.gold)
                    if !purchases.unlocked {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(stalls, id: \.self) { Text($0).font(.system(size: 17, weight: .bold)) }
                            Divider().padding(.vertical, 4)
                            Text("1回だけのお支払いで、ずっと遊べます。自動で続けて請求されることはありません。")
                                .font(.system(size: 14, weight: .medium))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(Self.ink)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Self.paper))
                        buyButton
                    }
                    if let m = purchases.message {
                        Text(m)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Self.gold)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button { Task { await purchases.restore() } } label: {
                        Text("購入を復元")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Self.paper)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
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
                ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } }
            }
            .task { if purchases.product == nil { await purchases.loadProducts() } }
        }
        .tint(Self.gold)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var buyButton: some View {
        if let price = purchases.priceText {
            big(purchases.isBuying ? "手続き中…" : "\(price) で開く") { await purchases.buy() }
        } else if purchases.isLoading || !purchases.productsTried {
            ProgressView().frame(maxWidth: .infinity, minHeight: 56)
        } else {
            Text("料金を読み込めませんでした。通信の状態を確かめてください。")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Self.paper)
            big("もう一度読み込む") { await purchases.loadProducts() }
        }
    }

    private func big(_ text: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Text(text)
                .font(.system(size: 19, weight: .black))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Self.red))
        }
        .buttonStyle(.plain)
        .disabled(purchases.isBuying)
    }
}
