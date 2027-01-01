import CloudKit
import Foundation

/// iCloudに置く1件。type は Item / Send / Event の3つだけ
struct CloudItem {
    var type: String
    var name: String
    var body = ""
    var file: URL?
}
struct CloudChanges {
    var changed: [CloudItem] = []
    var deleted: [String] = []
    var token: Data?
    var more = false
}
enum LinkError: Error { case noAccount, ended, own }

protocol CloudLink {
    func prepare() async throws
    func save(_ i: CloudItem) async throws
    func delete(_ names: [String]) async throws
    func changes(since: Data?) async throws -> CloudChanges
    func invite() async throws -> URL
    func leave() async throws
}

/// 本物のiCloud。娘さんのiCloudに置き場所を1つ作り、招待した親御さんとだけ共有する
final class CloudKitLink: CloudLink {
    static let containerID = "iCloud.com.shu39a.kotaeru"
    static var container: CKContainer { CKContainer(identifier: containerID) }
    static let zoneName = "family"
    /// どこで止まったか。うまくいかないときの原因を、画面に出すため
    static var step = ""
    /// お知らせ(プッシュ通知)の準備ができなかった理由。なくても、開いている間は時々見に行くので届く
    static var pushNote: String?
    /// お知らせの準備に失敗した組み合わせ。アプリを開き直すまでは、くり返さない
    static var tried: String?

    static func detail(_ e: Error) -> String {
        guard let c = e as? CKError else { return e.localizedDescription }
        return "番号 \(c.code.rawValue) " + (c.errorUserInfo["ServerErrorDescription"] as? String ?? c.localizedDescription)
    }

    private let role: Role
    private let zone: CKRecordZone.ID
    private let names: (parent: String, child: String)
    private let db: CKDatabase

    init(role: Role, owner: String?, names: (parent: String, child: String)) {
        self.role = role
        self.names = names
        zone = CKRecordZone.ID(zoneName: Self.zoneName, ownerName: owner ?? CKCurrentUserDefaultName)
        db = role == .child ? Self.container.privateCloudDatabase : Self.container.sharedCloudDatabase
    }

    private func run<T>(_ work: (CKDatabase) async throws -> T) async throws -> T {
        let c = CKOperation.Configuration()
        c.qualityOfService = .userInitiated
        c.timeoutIntervalForRequest = 60
        c.timeoutIntervalForResource = 900
        do { return try await db.configuredWith(configuration: c) { try await work($0) } } catch let e as CKError {
            switch e.code {
            case .notAuthenticated: throw LinkError.noAccount
            case .zoneNotFound, .userDeletedZone: throw LinkError.ended
            default: throw e
            }
        }
    }

    func prepare() async throws {
        guard try await Self.container.accountStatus() == .available else { throw LinkError.noAccount }
        let key = "prepared-\(role.rawValue)-\(zone.ownerName)-\(names.parent)-\(names.child)"
        guard UserDefaults.standard.string(forKey: "prepared") != key, Self.tried != key else { return }
        let zone = self.zone, role = self.role, names = self.names
        Self.step = "置き場所"
        if role == .child { try await run { db in _ = try await db.save(CKRecordZone(zoneID: zone)) } }
        do {
            // 中身が変わったことを、音を出さずに知らせる
            let quiet = CKDatabaseSubscription(subscriptionID: "quiet-\(role.rawValue)")
            let q = CKSubscription.NotificationInfo()
            q.shouldSendContentAvailable = true
            quiet.notificationInfo = q
            // ビデオ・返事が届いたことを、音で知らせる
            let loud = CKDatabaseSubscription(subscriptionID: "loud-\(role.rawValue)")
            loud.recordType = role == .child ? "Event" : "Send"
            let l = CKSubscription.NotificationInfo()
            l.shouldSendContentAvailable = true
            if role == .child {
                l.title = "\(names.parent.isEmpty ? "親御さん" : names.parent)のiPhoneから"
                l.alertBody = "ようすが届きました。ここを押すと見られます"
                l.soundName = "default"
            } else {
                l.title = "\(names.child.isEmpty ? "家族" : names.child)から 届きました"
                l.alertBody = "ここを押すと、始まります"
                l.soundName = "ring.wav"
            }
            loud.notificationInfo = l
            // お知らせが作れなくても、つなぐことは止めない
            var failed: String?
            for s in [quiet, loud] {
                do {
                    try await run { db in for r in try await db.modifySubscriptions(saving: [s], deleting: []).saveResults.values { _ = try r.get() } }
                } catch { failed = failed ?? Self.detail(error) }
            }
            Self.pushNote = failed
            if failed != nil { Self.tried = key; return }
        }
        UserDefaults.standard.set(key, forKey: "prepared")
    }

    func save(_ i: CloudItem) async throws {
        Self.step = "送る"
        let r = CKRecord(recordType: i.type, recordID: CKRecord.ID(recordName: i.name, zoneID: zone))
        r["body"] = i.body as CKRecordValue
        if let f = i.file { r["file"] = CKAsset(fileURL: f) }
        try await run { db in
            for x in try await db.modifyRecords(saving: [r], deleting: [], savePolicy: .allKeys, atomically: false).saveResults.values { _ = try x.get() }
        }
    }

    func delete(_ names: [String]) async throws {
        let ids = names.map { CKRecord.ID(recordName: $0, zoneID: zone) }
        try await run { db in
            let r = try await db.modifyRecords(saving: [], deleting: ids, savePolicy: .allKeys, atomically: false)
            // もう無いものは、消せたのと同じ
            for (_, x) in r.deleteResults { if case .failure(let e) = x, (e as? CKError)?.code != .unknownItem { throw e } }
        }
    }

    func changes(since: Data?) async throws -> CloudChanges {
        Self.step = "受け取る"
        let token = since.flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0) }
        do { return try await fetch(token) } catch let e as CKError where e.code == .changeTokenExpired { return try await fetch(nil) }
    }
    private func fetch(_ token: CKServerChangeToken?) async throws -> CloudChanges {
        let zone = self.zone
        return try await run { db in
            let r = try await db.recordZoneChanges(inZoneWith: zone, since: token)
            var c = CloudChanges()
            for x in r.modificationResultsByID.values {
                let rec = try x.get().record
                guard ["Item", "Send", "Event"].contains(rec.recordType) else { continue }
                c.changed.append(CloudItem(type: rec.recordType, name: rec.recordID.recordName, body: rec["body"] as? String ?? "", file: (rec["file"] as? CKAsset)?.fileURL))
            }
            c.deleted = r.deletions.map(\.recordID.recordName)
            c.token = try? NSKeyedArchiver.archivedData(withRootObject: r.changeToken, requiringSecureCoding: true)
            c.more = r.moreComing
            return c
        }
    }

    /// 招待のリンク。前に作ったものがあれば、それを使う
    func invite() async throws -> URL {
        try await prepare()
        Self.step = "招待"
        let zone = self.zone
        return try await run { db in
            let id = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zone)
            if let old = try? await db.record(for: id) as? CKShare, let u = old.url { return u }
            let s = CKShare(recordZoneID: zone)
            s[CKShare.SystemFieldKey.title] = "何度でも答えるよ" as CKRecordValue
            s.publicPermission = .readWrite
            for x in try await db.modifyRecords(saving: [s], deleting: []).saveResults.values {
                if let u = (try x.get() as? CKShare)?.url { return u }
            }
            throw LinkError.ended
        }
    }

    func leave() async throws {
        let zone = self.zone
        UserDefaults.standard.removeObject(forKey: "prepared")
        Self.tried = nil
        try await run { db in _ = try await db.deleteRecordZone(withID: zone) }
    }
}

#if DEBUG
/// 検査用。iCloudのかわりに、Macのフォルダでやりとりする
struct FakeLink: CloudLink {
    struct Row: Codable { var type: String, name: String, body: String, file: String?, gone: Bool }
    let dir: URL
    func prepare() async throws { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
    private func rows() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted() }
    private func write(_ r: Row) throws {
        try JSONEncoder().encode(r).write(to: dir.appendingPathComponent(String(format: "%06d.json", rows().count + 1)))
    }
    func save(_ i: CloudItem) async throws {
        var f: String?
        if let u = i.file { f = UUID().uuidString; try FileManager.default.copyItem(at: u, to: dir.appendingPathComponent(f!)) }
        try write(Row(type: i.type, name: i.name, body: i.body, file: f, gone: false))
    }
    func delete(_ names: [String]) async throws { for n in names { try write(Row(type: "", name: n, body: "", file: nil, gone: true)) } }
    func changes(since: Data?) async throws -> CloudChanges {
        let from = since.flatMap { String(data: $0, encoding: .utf8) } ?? "", new = rows().filter { $0 > from }
        var c = CloudChanges()
        for n in new {
            let r = try JSONDecoder().decode(Row.self, from: Data(contentsOf: dir.appendingPathComponent(n)))
            if r.gone { c.deleted.append(r.name) } else { c.changed.append(CloudItem(type: r.type, name: r.name, body: r.body, file: r.file.map { dir.appendingPathComponent($0) })) }
        }
        c.token = Data((new.last ?? from).utf8)
        return c
    }
    func invite() async throws -> URL { URL(string: "https://www.icloud.com/share/kensa#test")! }
    func leave() async throws {}
}
#endif
