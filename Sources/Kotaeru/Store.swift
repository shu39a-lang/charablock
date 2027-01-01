import AVFoundation
import UIKit
import UserNotifications

/// 設定・ビデオ・記録。すべてこのiPhoneの中だけに置く
@MainActor
final class Store: ObservableObject {
    static let shared = Store()
    @Published var data: AppData { didSet { if data != oldValue { save(); if data.calls != oldValue.calls || data.child != oldValue.child { replan() }; if data.kind == .child, data.setup != oldValue.setup { Sync.shared.touch() } } } }
    /// 写真立てに出す家族の顔。ビデオの最初の場面から取る
    @Published private(set) var face: UIImage?
    @Published private(set) var notifyOff = false

    nonisolated static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("clips" + slot, isDirectory: true)
    }
    /// 検査で、1台の中に「娘さん」と「お母さん」を別々に持つための印。ふだんは空
    nonisolated static let slot: String = {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-slot"), a.count > i + 1 { return a[i + 1] }
        #endif
        return ""
    }()
    private let key = "data1" + Store.slot
    private var planTask: Task<Void, Never>?
    private var faceName: String?

    private init() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        data = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(AppData.self, from: $0) } ?? AppData()
        loadFace()
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(data), forKey: key); loadFace() }

    // MARK: ビデオ

    nonisolated static func url(_ name: String) -> URL { folder.appendingPathComponent(name) }

    func keep(_ source: URL) throws -> String {
        let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        let name = UUID().uuidString + "." + ext
        try FileManager.default.copyItem(at: source, to: Self.url(name))
        return name
    }
    nonisolated static func isPhoto(_ name: String) -> Bool { name.hasSuffix(".jpg") }
    func keepPhoto(_ image: UIImage) throws -> String {
        let k = min(1, 1600 / max(image.size.width, image.size.height, 1))
        let size = CGSize(width: image.size.width * k, height: image.size.height * k)
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: f).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let d = small.jpegData(compressionQuality: 0.85) else { throw CocoaError(.fileWriteUnknown) }
        let name = UUID().uuidString + ".jpg"
        try d.write(to: Self.url(name))
        return name
    }
    nonisolated static func picture(_ name: String, _ side: CGFloat) async -> UIImage? {
        if isPhoto(name) { return UIImage(contentsOfFile: url(name).path) }
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: url(name)))
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: side, height: side)
        return (try? await g.image(at: CMTime(seconds: 0.6, preferredTimescale: 600)).image).map { UIImage(cgImage: $0) }
    }
    /// 声かけ・質問ボタンを、入っているビデオや写真ごと消す
    func remove(_ id: UUID) {
        let c = data.calls.first { $0.id == id }?.clips ?? data.asks.first { $0.id == id }?.clips ?? []
        var d = data
        d.calls.removeAll { $0.id == id }
        d.asks.removeAll { $0.id == id }
        data = d
        drop(c)
    }
    /// どこからも使われていない、1日以上前のファイルを片付ける
    func sweep() {
        let d = data
        let used = Set(d.calls.flatMap(\.clips) + d.asks.flatMap(\.clips) + (d.inbox ?? []).flatMap(\.clips) + (d.kept ?? []).flatMap(\.clips) + (d.sent ?? []).compactMap(\.clip) + (d.outbox ?? []).compactMap(\.clip))
        let all = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for f in all where !used.contains(f.lastPathComponent) {
            let t = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            if Date().timeIntervalSince(t) > 86_400 { try? FileManager.default.removeItem(at: f) }
        }
    }
    func drop(_ names: [String]) { for n in names { try? FileManager.default.removeItem(at: Self.url(n)) } }

    private func loadFace() {
        let name = data.calls.flatMap(\.clips).first ?? data.asks.flatMap(\.clips).first
        guard name != faceName else { return }
        faceName = name
        guard let name else { face = nil; return }
        Task {
            let i = await Self.picture(name, 1000)
            if faceName == name { face = i }
        }
    }

    // MARK: 記録

    func log(_ text: String) {
        let from = Date().addingTimeInterval(-14 * 86_400)
        data.log = data.log.filter { $0.date > from } + [LogItem(text: text)]
    }

    // MARK: 名前

    /// 呼び名を変えたら、声の言葉に入っている名前も直す
    func rename(parent: String, child: String) {
        var d = data
        func fix(_ s: String) -> String {
            var s = s
            if !d.parent.isEmpty, !parent.isEmpty, s.hasPrefix(d.parent + "、") { s = parent + "、" + s.dropFirst(d.parent.count + 1) }
            if !d.child.isEmpty, !child.isEmpty { s = s.replacingOccurrences(of: d.child + "だよ", with: child + "だよ") }
            return s
        }
        for i in d.calls.indices { d.calls[i].text = fix(d.calls[i].text) }
        for i in d.asks.indices { d.asks[i].text = fix(d.asks[i].text); d.asks[i].after = fix(d.asks[i].after) }
        d.parent = parent
        d.child = child
        data = d
    }

    // MARK: アプリを閉じているときの、お知らせ

    func askNotify() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        replan()
    }

    func replan() {
        guard data.ready else { return }
        planTask?.cancel()
        planTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            let c = UNUserNotificationCenter.current()
            let s = await c.notificationSettings().authorizationStatus
            notifyOff = s != .authorized && s != .provisional
            c.removeAllPendingNotificationRequests()
            guard data.kind != .child else { return }
            let n = UNMutableNotificationContent()
            n.title = "\(data.childName)から ビデオです"
            n.body = "ここを押すと、始まります"
            n.sound = UNNotificationSound(named: UNNotificationSoundName("ring.wav"))
            for x in data.inbox ?? [] {
                guard let due = x.due, due > Date() else { continue }
                n.userInfo = ["id": x.id.uuidString]
                let w = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
                try? await c.add(UNNotificationRequest(identifier: x.id.uuidString, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: w, repeats: false)))
            }
            for item in data.calls where item.on {
                var when = DateComponents()
                when.hour = item.minutes / 60
                when.minute = item.minutes % 60
                n.userInfo = ["id": item.id.uuidString]
                for day in item.days.count == 7 ? [0] : item.days.sorted() {
                    when.weekday = day == 0 ? nil : day
                    try? await c.add(UNNotificationRequest(identifier: "\(item.id)-\(day)", content: n, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
                }
            }
        }
    }
}
