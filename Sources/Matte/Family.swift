import Foundation
import UIKit

struct Member: Codable, Equatable {
    var name = ""
    var phone = ""

    /// 電話をかけるための番号。全角の数字やハイフンが入っていてもよい
    var digits: String {
        let half = phone.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? phone
        return half.filter { ("0"..."9").contains($0) || $0 == "+" }
    }
    var label: String {
        let n = name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "家族" : n
    }
}

/// 家族の設定。すべてこのiPhoneの中だけに置く
@MainActor
final class Family: ObservableObject {
    static let shared = Family()
    static let slots = 3

    @Published var parent: String { didSet { d.set(parent, forKey: "parent") } }
    @Published var members: [Member] { didSet { d.set(try? JSONEncoder().encode(members), forKey: "members") } }
    @Published private(set) var video: URL?

    private let d = UserDefaults.standard
    private static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    private init() {
        parent = d.string(forKey: "parent") ?? ""
        var list = d.data(forKey: "members").flatMap { try? JSONDecoder().decode([Member].self, from: $0) } ?? []
        while list.count < Self.slots { list.append(Member()) }
        members = list
        if let name = d.string(forKey: "video") {
            let u = Self.folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: u.path) { video = u }
        }
    }

    /// 番号が入っている人だけ。上から順に電話する
    var callable: [Member] { members.filter { !$0.digits.isEmpty } }

    func setVideo(from source: URL) throws {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        let to = Self.folder.appendingPathComponent("family-\(Int(Date().timeIntervalSince1970)).\(ext)")
        try FileManager.default.copyItem(at: source, to: to)
        let old = video
        video = to
        d.set(to.lastPathComponent, forKey: "video")
        if let old { try? FileManager.default.removeItem(at: old) }
    }

    func removeVideo() {
        if let video { try? FileManager.default.removeItem(at: video) }
        video = nil
        d.removeObject(forKey: "video")
    }

    #if DEBUG
    func demo() {
        parent = "お母さん"
        members = [Member(name: "たけし", phone: "090-0000-0001"), Member(name: "ゆみ", phone: "090-0000-0002"), Member()]
    }
    #endif
}
