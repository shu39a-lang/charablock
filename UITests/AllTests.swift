import XCTest

/// 画面のボタンを実際に押して、全部の機能を確かめる
final class AllTests: XCTestCase {
    let app = XCUIApplication()
    var video: String { Bundle(for: AllTests.self).path(forResource: "video", ofType: "mp4") ?? "" }
    override func setUp() { continueAfterFailure = false }

    override func tearDown() {
        if (testRun?.failureCount ?? 0) > 0 { snap("fail") }
    }
    func snap(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/uishots/\(n).png")) }

    func open(_ mode: String) { app.launchArguments = ["-demo", mode, "-fakecam", video]; app.launch() }
    func tap(_ t: String, _ line: UInt = #line) {
        let b = app.buttons[t].firstMatch
        XCTAssert(b.waitForExistence(timeout: 12), "ボタンがない: " + t, line: line)
        if !b.isHittable { app.swipeUp() }
        b.tap()
    }
    func see(_ t: String, _ sec: Double = 12, _ line: UInt = #line) {
        let e = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch
        XCTAssert(e.waitForExistence(timeout: sec), "見えない: " + t, line: line)
    }
    func row(_ t: String, _ line: UInt = #line) {
        let b = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch
        XCTAssert(b.waitForExistence(timeout: 12), "行がない: " + t, line: line)
        if !b.isHittable { app.swipeUp() }
        b.tap()
    }
    func settings() {
        let k = app.buttons["家族の設定"].firstMatch
        XCTAssert(k.waitForExistence(timeout: 12))
        k.press(forDuration: 2.8)
        see("準備")
    }

    func test1_はじめの画面() {
        open("first")
        let f = app.textFields["さちこ"]
        XCTAssert(f.waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["はじめる"].isEnabled)
        f.tap(); f.typeText("Yumi")
        tap("はじめる")
        let ok = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if ok.waitForExistence(timeout: 8) { ok.tap() }
        see("準備")
        tap("できた")
        row("今日は何曜日")
        see("曜日だよ")
    }

    func test2_ビデオをとって見て消す() {
        open("ui"); settings()
        row("声をかける時間とビデオ"); row("12:00")
        tap("今の声(機械の声)を聞く"); see("録画です"); tap("おわる")
        tap("ビデオをとる"); tap("とり終わった")
        see("ビデオ1を見る")
        XCTAssertFalse(app.buttons["ビデオ2を見る"].exists, "1回で2本入った")
        tap("ビデオ1を見る"); see("録画です"); tap("おわる")
        tap("ビデオをとる"); tap("とり終わった")
        see("ビデオ2を見る")
        tap("ビデオ2を消す"); tap("ビデオ1を消す")
        see("今の声(機械の声)を聞く")
    }

    func test3_写真アプリから選ぶ() {
        open("ui"); settings()
        row("声をかける時間とビデオ"); row("12:00")
        tap("写真アプリから選ぶ")
        let pic = app.images.matching(NSPredicate(format: "identifier CONTAINS 'PXGGridLayout' OR label CONTAINS[c] 'video' OR label CONTAINS 'ビデオ'")).firstMatch
        XCTAssert(pic.waitForExistence(timeout: 25), "写真の一覧が出ない")
        pic.tap()
        for t in ["Add", "追加", "Done"] where app.buttons[t].waitForExistence(timeout: 2) && app.buttons[t].isHittable { app.buttons[t].tap(); break }
        see("ビデオ1を見る", 25)
        XCTAssertFalse(app.buttons["ビデオ2を見る"].exists, "1回で2本入った")
    }

    func test4_時間とボタンを足して消す() {
        open("ui"); settings()
        row("声をかける時間とビデオ")
        tap("時間を足す"); row("15:00")
        tap("月曜日")
        tap("この時間を消す")
        see("時間を足す")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS '15:00'")).firstMatch.waitForExistence(timeout: 2))
        app.navigationBars.buttons.firstMatch.tap()
        row("聞きたいときに押すボタン")
        tap("ボタンを足す"); row("ごはんはどこ")
        see("ごはんはどこ")
        app.navigationBars.buttons.firstMatch.tap()
        tap("ボタンを足す")
        app.navigationBars.buttons.firstMatch.tap()
        see("準備")
        tap("できた")
        XCTAssert(app.buttons["できた"].waitForNonExistence(timeout: 8), "設定が閉じない")
        snap("asks4")
        row("ごはんはどこ"); see("冷蔵庫")
        tap("おわる"); see("さちこに電話する")
    }

    func test5_鳴らして返事をして記録に残る() {
        open("ui"); settings()
        tap("今すぐ鳴らして試す")
        see("自動で始まります"); tap("見る")
        see("録画です"); tap("おわる")
        tap("もう一度見る"); see("録画です"); tap("おわる")
        tap("わかったよ"); see("さちこに電話する")
        row("いつ帰ってくる"); tap("おわる")
        settings()
        row("見た記録")
        see("練習 8:00のビデオ：「わかったよ」"); see("「いつ帰ってくる？」を押しました")
    }

    func test6_押さなくても流れる() {
        open("ui"); settings()
        tap("今すぐ鳴らして試す")
        see("録画です", 20)
        see("見てくれてありがとう", 60)
    }
}
