import Foundation
import Combine
import StoreKit

/// 料金。一〜三の屋台は無料。四〜十の屋台は買い切り(1回だけの支払い)で開く
@MainActor
final class PurchaseStore: ObservableObject {
    static let shared = PurchaseStore()

    /// App Store Connect の「アプリ内購入」で作る製品ID(非消耗型)
    nonisolated static let unlockID = "com.shu39a.ennichi.unlock"

    @Published private(set) var unlocked: Bool
    @Published private(set) var product: Product?
    @Published private(set) var productsTried = false
    @Published private(set) var isLoading = false
    @Published private(set) var isBuying = false
    @Published var message: String?
    @Published var showPaywall = false

    private let d = UserDefaults.standard
    private var checked = false
    private var pending: (@MainActor () -> Void)?   // 購入したあとに続ける操作
    private var updates: Task<Void, Never>?
    /// TestFlight(テスト用の配布)で動いているか。App Store から入れたアプリでは false
    private let isTestFlight = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"

    private init() {
        // 開いた直後だけ前回の状態を使い、すぐ App Store の記録で確かめ直す
        unlocked = d.bool(forKey: "plan.unlocked")
    }

    /// TestFlight で、まだ商品が App Store Connect にないときは、全部の屋台を試せるようにする
    private var testFree: Bool { isTestFlight && productsTried && product == nil }

    var canUse: Bool {
        #if DEBUG
        return true   // 開発用の自動テストでは商品を読み込めない
        #else
        return unlocked || testFree
        #endif
    }

    /// 買い切りの値段(App Store の表示どおり)。読み込む前は nil
    var priceText: String? { product?.displayPrice }

    /// ゲームの画面(WebView)へ渡す、いまの状態
    var pageState: [String: Any] { ["locked": !canUse, "price": priceText ?? ""] }

    /// 使えるならそのまま動かす。使えないなら料金の画面を出し、買ったあとに続きを動かす
    func use(_ action: @escaping @MainActor () -> Void) {
        if canUse { action(); return }
        Task {
            // 購入の記録の確認が終わるのを待つ。長くても1.5秒まで
            for _ in 0..<15 where !checked { try? await Task.sleep(nanoseconds: 100_000_000) }
            if canUse {
                action()
            } else {
                pending = action
                message = nil
                showPaywall = true
            }
        }
    }

    func openPaywall() {
        pending = nil
        message = nil
        showPaywall = true
    }

    /// 料金の画面が閉じたとき
    func paywallClosed() {
        let next = pending
        pending = nil
        guard canUse, let next else { return }
        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            next()
        }
    }

    // MARK: - App Store

    /// アプリの起動時に1回呼ぶ
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await loadProducts()
        }
    }

    /// 購入の記録を読み直す
    func refresh() async {
        var bought = false
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil else { continue }
            if t.productID == Self.unlockID { bought = true }
        }
        apply(bought)
        if canUse && pending != nil && !isBuying { showPaywall = false }
    }

    private func apply(_ bought: Bool) {
        unlocked = bought
        checked = true
        d.set(bought, forKey: "plan.unlocked")
    }

    func loadProducts() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        product = try? await Product.products(for: [Self.unlockID]).first
        productsTried = true
    }

    func buy() async {
        guard let product, !isBuying else { return }
        isBuying = true
        message = nil
        defer { isBuying = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let t) = result else {
                    message = "購入を確認できませんでした。「購入を復元」を押してください。"
                    return
                }
                await t.finish()
                apply(true)
                showPaywall = false
            case .pending:
                message = "承認を待っています。承認されると遊べるようになります。"
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "手続きができませんでした。通信の状態を確かめて、もう一度お試しください。"
        }
    }

    /// 購入を復元(機種変更・入れ直しのとき)
    func restore() async {
        guard !isBuying else { return }
        isBuying = true
        message = nil
        defer { isBuying = false }
        do {
            try await AppStore.sync()
        } catch {
            message = "復元できませんでした。通信の状態を確かめて、もう一度お試しください。"
            return
        }
        await refresh()
        if unlocked {
            showPaywall = false
        } else {
            message = "復元できる購入が見つかりませんでした。"
        }
    }
}
