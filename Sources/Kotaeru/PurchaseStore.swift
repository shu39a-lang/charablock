import Foundation
import Combine
import StoreKit

/// 料金。ダウンロードは無料 → 7日間は全部の機能を無料で使える → その後は買い切り(1回だけの支払い)。
/// ・無料体験も App Store の「0円のアプリ内購入」で始める(Appleの審査ガイドライン 3.1.1 の決まり)。
///   始めた日は App Store が覚えているので、アプリを入れ直しても日数は変わらない
/// ・払うのは、ビデオを届ける家族だけ。親御さんの側は、ずっと無料で、料金の画面も出さない
/// ・期限が切れても、入れてある声かけや、届いたものは、そのまま流れる。止まるのは、新しく届けることと、変えることだけ
/// ・7日たっても自動で請求されることはない
@MainActor
final class PurchaseStore: ObservableObject {
    static let shared = PurchaseStore()

    /// App Store Connect の「アプリ内購入」で作る製品ID(どちらも「非消耗型」)
    nonisolated static let trialID = "com.shu39a.kotaeru.trial7"
    nonisolated static let unlockID = "com.shu39a.kotaeru.unlock"
    nonisolated static let trialDays = 7

    enum Plan: Equatable {
        case notStarted
        case trial(daysLeft: Int)
        case expired
        case unlocked
    }

    @Published private(set) var unlocked: Bool
    @Published private(set) var trialStart: Date?
    @Published private(set) var trialProduct: Product?
    @Published private(set) var unlockProduct: Product?
    @Published private(set) var productsTried = false
    @Published private(set) var isLoading = false
    @Published private(set) var isBuying = false
    @Published var message: String?
    @Published var showPaywall = false

    private let d = UserDefaults.standard
    private var checked = false
    private var pending: (@MainActor () -> Void)?   // 無料体験を始めた・購入したあとに続ける操作
    private var updates: Task<Void, Never>?
    /// TestFlight(テスト用の配布)で動いているか。App Store から入れたアプリでは false
    private let isTestFlight = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"

    private init() {
        // 開いた直後だけ前回の状態を使い、すぐ App Store の記録で確かめ直す
        unlocked = d.bool(forKey: "plan.unlocked")
        trialStart = d.object(forKey: "plan.trialStart") as? Date
    }

    // MARK: - いまの状態

    private var trialEnd: Date? {
        trialStart.flatMap { Calendar.current.date(byAdding: .day, value: Self.trialDays, to: $0) }
    }

    #if DEBUG
    static var demoPlan: Plan?
    #endif

    var plan: Plan {
        #if DEBUG
        if let p = Self.demoPlan { return p }
        #endif
        if unlocked { return .unlocked }
        guard let end = trialEnd else { return .notStarted }
        let left = end.timeIntervalSinceNow
        return left > 0 ? .trial(daysLeft: Int((left / 86_400).rounded(.up))) : .expired
    }

    /// TestFlight で、まだ商品が App Store Connect にないときは、アプリを試せるようにする
    private var testFree: Bool {
        isTestFlight && productsTried && trialProduct == nil && unlockProduct == nil
    }

    var canUse: Bool {
        #if DEBUG
        // 開発用の自動テストでは商品を読み込めないので、ふだんはいつでも使える
        switch Self.demoPlan {
        case .notStarted, .expired: return false
        default: return true
        }
        #else
        if testFree { return true }
        switch plan {
        case .unlocked, .trial: return true
        case .notStarted, .expired: return false
        }
        #endif
    }

    /// 買い切りの値段(App Store の表示どおり)。読み込む前は nil
    var priceText: String? {
        #if DEBUG
        if Self.demoPlan != nil { return "¥480" }
        #endif
        return unlockProduct?.displayPrice
    }
    var canStartTrial: Bool {
        #if DEBUG
        if Self.demoPlan != nil { return true }
        #endif
        return trialProduct != nil
    }

    /// 最初の画面の案内に出す文。出さなくてよいときは nil
    var homeText: String? {
        if testFree { return nil }
        switch plan {
        case .unlocked: return nil
        case .notStarted: return "7日間、無料で使い始める"
        case .trial(let n): return n <= 3 ? "無料で使えるのは、あと\(n)日です" : nil
        case .expired: return "無料体験が終わりました。続けて使う"
        }
    }

    // MARK: - 使えるときだけ動かす

    /// 使えるならそのまま動かす。使えないなら料金の画面を出し、始めた・買ったあとに続きを動かす
    func use(_ action: @escaping @MainActor () -> Void) {
        if canUse { action(); return }
        Task {
            // 購入の記録の確認が終わるのを待つ。返ってこないこともあるので、長くても1.5秒まで
            for _ in 0..<15 where !checked { try? await Task.sleep(nanoseconds: 100_000_000) }
            if canUse {
                action()
            } else {
                pending = action
                present()
            }
        }
    }

    func openPaywall() {
        pending = nil
        present()
    }

    private func present() {
        message = nil
        showPaywall = true
    }

    /// 設定の一覧に出す、今の状態
    var planText: String {
        if testFree { return "テスト版なので、無料で使えます" }
        switch plan {
        case .unlocked: return "購入済み"
        case .notStarted: return "7日間、無料で試せます"
        case .trial(let n): return "無料体験中(あと\(n)日)"
        case .expired: return "無料体験が終わりました"
        }
    }

    /// 料金の画面が閉じたとき
    func paywallClosed() {
        let next = pending
        pending = nil
        guard canUse, let next else { return }
        // 画面が閉じきってから次の画面を出す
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
        var started: Date?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil else { continue }
            if t.productID == Self.unlockID { bought = true }
            if t.productID == Self.trialID { started = t.originalPurchaseDate }
        }
        apply(bought: bought, started: started)
        // 確認が遅れて終わり、もう使えると分かったら、出していた料金の画面を閉じて続きへ進む
        if canUse && pending != nil && !isBuying { showPaywall = false }
    }

    private func apply(bought: Bool, started: Date?) {
        unlocked = bought
        trialStart = started
        checked = true
        d.set(bought, forKey: "plan.unlocked")
        if let started {
            d.set(started, forKey: "plan.trialStart")
        } else {
            d.removeObject(forKey: "plan.trialStart")
        }
    }

    func loadProducts() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let list = try await Product.products(for: [Self.trialID, Self.unlockID])
            trialProduct = list.first { $0.id == Self.trialID }
            unlockProduct = list.first { $0.id == Self.unlockID }
        } catch {
            // 画面には「読み込めませんでした」と「もう一度」を出す
            trialProduct = nil
            unlockProduct = nil
        }
        productsTried = true
    }

    func startTrial() async { await buy(trialProduct) }
    func buyUnlock() async { await buy(unlockProduct) }

    private func buy(_ product: Product?) async {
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
                // 買った記録をそのまま使う(読み直しを待たない)
                apply(bought: unlocked || t.productID == Self.unlockID,
                      started: t.productID == Self.trialID ? t.originalPurchaseDate : trialStart)
                if canUse {
                    showPaywall = false
                } else {
                    message = "この Apple アカウントの無料体験は終わっています。"
                }
            case .pending:
                message = "承認を待っています。承認されると使えるようになります。"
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
            message = "購入を復元しました。"
            showPaywall = false
        } else {
            message = "復元できる購入が見つかりませんでした。"
        }
    }
}
