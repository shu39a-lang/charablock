import AppIntents
import SwiftUI

/// 赤いボタンから「すぐ質問を始める」ための合図
enum Launch {
    static let url = URL(string: "shu39amatte://start")!
    static let note = Notification.Name("matte.start")
    static var pending = false
}

/// ロック画面・コントロールセンターのボタン、Siri から、質問を始める
@available(iOS 16.0, *)
struct StartIntent: AppIntent {
    static var title: LocalizedStringResource = "お金の話が来た"
    static var description = IntentDescription("アプリを開いて、すぐに質問を始めます。")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Launch.pending = true
        NotificationCenter.default.post(name: Launch.note, object: nil)
        return .result()
    }
}

extension Color {
    static let signRed = Color(red: 211 / 255, green: 0, blue: 15 / 255)
    static let signYellow = Color(red: 1, green: 217 / 255, blue: 26 / 255)
    static let ink = Color(red: 26 / 255, green: 18 / 255, blue: 6 / 255)
}
