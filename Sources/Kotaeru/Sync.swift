import AVFoundation
import CloudKit
import UIKit

/// 娘さんと親御さんのiPhoneの間で、設定・ビデオ・返事をやりとりする
@MainActor
final class Sync: ObservableObject {
    static let shared = Sync()
    @Published private(set) var problem: String?
    /// 画面には出さない。知らせると、通信のたびに開いているメニューが閉じてしまう
    private(set) var working = false
    /// 招待を受けている途中・終わりの案内
    @Published var notice: String?

    private var again = false
    private var soon: Task<Void, Never>?
    private var polled = Date.distantPast
    private var beat = Date.distantPast
    private var charging: Bool?
    private var store: Store { .shared }
    private let box = UserDefaults.standard

    private var tokenKey: String { "token" + Store.slot }
    private var ownerKey: String { "owner" + Store.slot }

    static var fake: String? {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-fakecloud"), a.count > i + 1 { return a[i + 1] }
        #endif
        return nil
    }

    private func link() -> CloudLink? {
        let d = store.data
        guard d.kind != .solo else { return nil }
        #if DEBUG
        if let f = Self.fake { return FakeLink(dir: URL(fileURLWithPath: f)) }
        #endif
        if d.kind == .parent, box.string(forKey: ownerKey) == nil { return nil }
        return CloudKitLink(role: d.kind, owner: d.kind == .parent ? box.string(forKey: ownerKey) : nil, names: (d.parent, d.child))
    }

    // MARK: きっかけ

    /// アプリを開いたとき・役目を決めたとき
    func wake() {
        guard store.data.kind != .solo else { return }
        if Self.fake == nil { UIApplication.shared.registerForRemoteNotifications() }
        store.sweep()
        Task { await run() }
    }
    /// 知らせが届かなかったときのため、開いている間は時々見に行く
    func poll() {
        guard store.data.kind != .solo, Date().timeIntervalSince(polled) > (Self.fake == nil ? 45 : 2) else { return }
        polled = Date()
        Task { await run() }
    }
    func touch() {
        guard store.data.kind != .solo else { return }
        soon?.cancel()
        soon = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if !Task.isCancelled { await run() }
        }
    }

    func run() async {
        guard let link = link() else { return }
        if working { again = true; return }
        working = true
        let bg = UIApplication.shared.beginBackgroundTask()
        repeat {
            again = false
            do {
                try await link.prepare()
                try await pull(link)
                try await push(link)
                if problem != nil { problem = nil }
            } catch { let p = say(error); if p != problem { problem = p } }
        } while again
        working = false
        UIApplication.shared.endBackgroundTask(bg)
    }

    private func say(_ e: Error) -> String {
        switch e {
        case LinkError.noAccount: return "iCloudが使えません。iPhoneの「設定」のいちばん上で、サインインと、iCloudがオンになっているかを確かめてください。"
        case LinkError.ended: return "つながりが切れています。もう一度、招待からやり直してください。"
        case LinkError.own: return "これは、このiPhoneで作った招待です。親御さんのiPhoneで開いてください。"
        case let c as CKError where c.code == .quotaExceeded: return "iCloudの空きが足りません。いらないビデオを消すか、iCloudの容量を確かめてください。"
        case let c as CKError where c.code == .networkUnavailable || c.code == .networkFailure: return "インターネットにつながっていません。つながると、自動で送ります。"
        case let c as CKError: return "うまく通信できませんでした。しばらくして、もう一度試します。\n\(CloudKitLink.step)：\(CloudKitLink.detail(c))"
        default: return "うまく通信できませんでした。しばらくして、もう一度試します。"
        }
    }

    // MARK: 受け取る

    private func pull(_ link: CloudLink) async throws {
        var more = true
        while more {
            let c = try await link.changes(since: box.data(forKey: tokenKey))
            try apply(c)
            box.set(c.token, forKey: tokenKey)
            more = c.more
        }
    }

    private func decode<T: Decodable>(_ t: T.Type, _ s: String) -> T? { try? JSONDecoder().decode(t, from: Data(s.utf8)) }
    private func encode<T: Encodable>(_ v: T) -> String { (try? JSONEncoder().encode(v)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }

    private func apply(_ c: CloudChanges) throws {
        var d = store.data
        if d.kind == .parent {
            // 先にビデオを置いてから、設定や届いたものを入れる
            for i in c.changed where i.file != nil {
                let name = decode(SendBody.self, i.body)?.clip ?? i.name
                let to = Store.url(name)
                if !FileManager.default.fileExists(atPath: to.path) { try FileManager.default.copyItem(at: i.file!, to: to) }
            }
            for i in c.changed {
                if i.name == "setup", let s = decode(Setup.self, i.body) { d.take(s) }
                if i.type == "Send" || i.name.hasPrefix("later-"), let b = decode(SendBody.self, i.body) { d.take(b) }
            }
            for n in c.deleted {
                if let id = UUID(uuidString: n.replacingOccurrences(of: "later-", with: "")) { d.inbox?.removeAll { $0.id == id && $0.handled == nil } }
            }
        } else {
            for i in c.changed {
                if i.name == "status", let s = decode(ParentStatus.self, i.body) { d.status = s }
                if i.type == "Event" || i.name.hasPrefix("log-"), let e = decode(EventBody.self, i.body) { d.take(e) }
            }
        }
        if d != store.data { store.data = d; store.replan() }
    }

    // MARK: 送る

    private func push(_ link: CloudLink) async throws {
        if store.data.kind == .child {
            let d = store.data
            let want = d.calls.flatMap(\.clips) + d.asks.flatMap(\.clips)
            for n in want where !(store.data.uploaded ?? []).contains(n) {
                guard let f = await Self.small(n) else { continue }
                try await link.save(CloudItem(type: "Item", name: n, file: f))
                store.data.uploaded = (store.data.uploaded ?? []) + [n]
            }
            let now = store.data.setup
            if now != store.data.lastSetup {
                try await link.save(CloudItem(type: "Item", name: "setup", body: encode(now)))
                store.data.lastSetup = now
                let used = Set(now.calls.flatMap(\.clips) + now.asks.flatMap(\.clips))
                let stale = (store.data.uploaded ?? []).filter { !used.contains($0) }
                if !stale.isEmpty { try await link.delete(stale); store.data.uploaded?.removeAll { stale.contains($0) } }
            }
        } else {
            let c = UIDevice.current.batteryState != .unplugged
            if Date().timeIntervalSince(beat) > 1800 || c != charging {
                try await link.save(CloudItem(type: "Item", name: "status", body: encode(ParentStatus(charging: c))))
                beat = Date()
                charging = c
            }
        }
        while let o = store.data.outbox?.first {
            var f: URL?
            if let n = o.clip { f = await Self.small(n) }
            try await link.save(CloudItem(type: o.type, name: o.name, body: o.body, file: f))
            store.data.outbox?.removeAll { $0.name == o.name }
            if let i = store.data.sent?.firstIndex(where: { $0.cloudName == o.name }), store.data.sent?[i].state == "届けています" {
                store.data.sent?[i].state = store.data.sent?[i].due.map { stamp($0) + "に流れます" } ?? "届けました。返事を待っています"
            }
        }
        // 1週間たったものと、消したものを、iCloudからも消して空きを増やす
        if store.data.kind == .child {
            let old = store.data.expired()
            if !old.isEmpty { store.data.erase(sent: old) }
            if let t = store.data.trash, !t.isEmpty {
                try await link.delete(t)
                store.data.trash?.removeAll { t.contains($0) }
            }
        }
    }

    /// 送る前に小さくする。写真はそのまま
    private nonisolated static func small(_ name: String) async -> URL? {
        let from = Store.url(name)
        guard FileManager.default.fileExists(atPath: from.path) else { return nil }
        if Store.isPhoto(name) { return from }
        guard let x = AVAssetExportSession(asset: AVURLAsset(url: from), presetName: AVAssetExportPreset960x540) else { return from }
        let mp4 = name.lowercased().hasSuffix("mp4") || name.lowercased().hasSuffix("m4v")
        let to = FileManager.default.temporaryDirectory.appendingPathComponent("small-" + name)
        try? FileManager.default.removeItem(at: to)
        x.outputURL = to
        x.outputFileType = mp4 ? .mp4 : .mov
        x.shouldOptimizeForNetworkUse = true
        await x.export()
        return x.status == .completed ? to : from
    }

    /// 娘さんから、1回だけのものを送る
    func send(text: String, clip: String?, due: Date?) {
        let s = SentItem(due: due, text: text, clip: clip)
        var d = store.data
        d.sent = [s] + (d.sent ?? [])
        d.outbox = (d.outbox ?? []) + [OutItem(type: due == nil ? "Send" : "Item", name: s.cloudName, body: encode(SendBody(id: s.id, date: s.date, due: due, text: text, clip: clip)), clip: clip)]
        store.data = d
        Task { await run() }
    }

    /// 届けたものを消す
    func erase(_ ids: [UUID]) {
        store.data.erase(sent: ids)
        Task { await run() }
    }

    /// 親御さんの側で起きたことを知らせる。answer があるときだけ、娘さんに音で知らせる
    func event(_ text: String, ref: UUID? = nil, answer: String? = nil) {
        guard store.data.kind == .parent else { return }
        let e = EventBody(text: text, ref: ref, answer: answer)
        store.data.outbox = (store.data.outbox ?? []) + [OutItem(type: answer == nil ? "Item" : "Event", name: (answer == nil ? "log-" : "") + e.id.uuidString, body: encode(e), clip: nil)]
        Task { await run() }
    }

    // MARK: つなぐ・切る

    func invite() async -> URL? {
        guard let link = link() else { return nil }
        do { let u = try await link.invite(); problem = nil; return u } catch { problem = say(error); return nil }
    }

    /// 貼り付けた文から、招待のリンクを見つけてつなぐ
    func join(text: String) async {
        if Self.fake != nil { enter(owner: "kensa"); return }
        let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let urls = d?.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url) ?? []
        guard let u = urls.first(where: { ($0.host ?? "").hasSuffix("icloud.com") }) else {
            notice = "招待のリンクが見つかりません。ご家族から届いた文を、もう一度コピーしてください。"
            return
        }
        notice = "つないでいます。少しお待ちください"
        do { await join(try await CloudKitLink.container.shareMetadata(for: u)) } catch { notice = say(error) }
    }

    func join(_ m: CKShare.Metadata) async {
        notice = "つないでいます。少しお待ちください"
        do {
            guard m.participantRole != .owner else { throw LinkError.own }
            guard m.containerIdentifier == CloudKitLink.containerID else { throw LinkError.ended }
            if m.participantStatus != .accepted { _ = try await CloudKitLink.container.accept(m) }
            enter(owner: m.share.recordID.zoneID.ownerName)
        } catch let e as CKError where e.code == .notAuthenticated { notice = say(LinkError.noAccount) } catch { notice = say(error) }
    }

    private func enter(owner: String) {
        box.set(owner, forKey: ownerKey)
        box.removeObject(forKey: tokenKey)
        box.removeObject(forKey: "prepared")
        CloudKitLink.tried = nil
        beat = .distantPast
        var d = store.data
        d.role = .parent
        d.ready = true
        d.calls = []; d.asks = []; d.inbox = nil; d.got = nil; d.sent = nil; d.trash = nil; d.outbox = nil; d.uploaded = nil; d.lastSetup = nil
        store.data = d
        notice = nil
        Router.shared.settings = false
        Task { await store.askNotify() }
        wake()
    }

    func startChild() {
        box.removeObject(forKey: tokenKey)
        box.removeObject(forKey: "prepared")
        CloudKitLink.tried = nil
        var d = store.data
        d.role = .child
        d.ready = true
        d.uploaded = nil; d.lastSetup = nil; d.status = nil
        store.data = d
        Router.shared.settings = false
        Task { await store.askNotify() }
        wake()
    }

    func leave() async {
        guard let link = link() else { return }
        do {
            try await link.leave()
        } catch LinkError.ended {} catch LinkError.noAccount where store.data.status == nil {} catch { problem = say(error); return }
        box.removeObject(forKey: tokenKey)
        box.removeObject(forKey: ownerKey)
        var d = store.data
        d.role = .solo
        d.sent = nil; d.trash = nil; d.outbox = nil; d.uploaded = nil; d.lastSetup = nil; d.status = nil; d.inbox = nil
        store.data = d
        problem = nil
        store.replan()
    }
}

func stamp(_ d: Date) -> String {
    let c = Calendar.current, t = Plan.time(Plan.minutes(d))
    if c.isDateInToday(d) { return "今日 " + t }
    if c.isDateInYesterday(d) { return "昨日 " + t }
    if c.isDateInTomorrow(d) { return "明日 " + t }
    return "\(c.component(.month, from: d))月\(c.component(.day, from: d))日 " + t
}
