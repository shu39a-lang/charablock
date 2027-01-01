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
        sleep(1)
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
        sleep(1)
        if !b.isHittable { app.swipeUp() }
        b.tap()
    }
    func settings() {
        let k = app.buttons["家族の設定"].firstMatch
        XCTAssert(k.waitForExistence(timeout: 12))
        k.tap()
        see("準備")
    }

    func test1_はじめの画面() {
        open("first")
        tap("はじめに、使い方を見る"); see("2台とも"); snap("guide_page")
        tap("使い方のビデオを見る"); see("2台とも、このアプリを入れます", 25); snap("guide_movie")
        tap("止める"); see("つづける"); tap("つづける"); tap("次"); see("つなぐ、を押します"); tap("前"); see("2台とも、このアプリを入れます")
        tap("おわる")
        app.swipeUp(); app.swipeUp(); snap("guide_page2"); app.navigationBars.buttons.firstMatch.tap(); snap("guide_first")
        tap("つながずに、この1台だけで使う")
        let f = app.textFields["さちこ"]
        XCTAssert(f.waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["はじめる"].isEnabled)
        f.tap(); f.typeText("Yumi")
        tap("はじめる")
        let ok = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if ok.waitForExistence(timeout: 8) { ok.tap() }
        see("準備")
        tap("できた")
        row("いつ帰ってくる"); see("録画です"); tap("おわる")
        XCTAssertFalse(app.buttons["今日は何曜日？"].exists, "入れていないボタンが出ている")
    }

    func erase(_ t: String) { tap(t); tap("はい、消します") }

    func test2_ビデオと写真をとって見て消す() {
        open("ui"); settings()
        row("声をかける時間とビデオ・写真"); tap("12:00を変える")
        tap("声を聞く"); see("録画です"); tap("おわる")
        tap("ビデオをとる"); tap("とり終わった")
        see("ビデオ1を見る")
        XCTAssertFalse(app.buttons["ビデオ2を見る"].exists, "1回で2本入った")
        tap("ビデオ1を見る"); see("録画です"); tap("おわる")
        tap("写真をとる"); tap("とり終わった")
        see("写真2を見る"); snap("edit_media")
        tap("写真2を見る"); see("からの写真"); snap("play_photo"); tap("おわる")
        tap("ビデオ1を消す"); see("写真1を見る"); tap("写真1を消す")
        XCTAssert(app.buttons["写真1を見る"].waitForNonExistence(timeout: 5))
    }

    func pick(_ b: String) {
        tap(b)
        let pic = app.images.matching(NSPredicate(format: "identifier CONTAINS 'PXGGridLayout' OR label CONTAINS[c] 'video' OR label CONTAINS[c] 'photo'")).firstMatch
        XCTAssert(pic.waitForExistence(timeout: 25), "写真の一覧が出ない")
        sleep(3)
        pic.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        for t in ["Add", "追加", "Done"] where app.buttons[t].waitForExistence(timeout: 2) && app.buttons[t].isHittable { app.buttons[t].tap(); break }
    }
    func test3_写真アプリから選ぶ() {
        open("ui"); settings()
        row("声をかける時間とビデオ・写真"); tap("12:00を変える")
        pick("ビデオを選ぶ"); see("ビデオ1を見る", 25)
        pick("写真を選ぶ"); see("写真2を見る", 25)
        XCTAssertFalse(app.buttons["写真3を見る"].exists, "1回で2枚入った")
    }

    func test4_足す変える消す() {
        open("ui"); settings()
        row("声をかける時間とビデオ・写真"); snap("calls_list")
        tap("新しい時間を足す"); tap("月曜日"); erase("この時間を消す")
        see("新しい時間を足す")
        XCTAssert(app.buttons["15:00を変える"].waitForNonExistence(timeout: 5))
        erase("17:00を消す")
        XCTAssert(app.buttons["17:00を変える"].waitForNonExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        row("聞きたいときに押すボタン")
        row("新しいボタンを足す"); tap("自分で言葉を決める")
        let f = app.textFields["例：めがねはどこ？"]
        XCTAssert(f.waitForExistence(timeout: 8)); snap("ask_new")
        tap("できた")
        see("言葉がまだありません"); snap("asks_list")
        erase("(言葉がまだありません)を消す")
        XCTAssert(app.buttons["(言葉がまだありません)を変える"].waitForNonExistence(timeout: 5))
        row("新しいボタンを足す"); tap("ごはんはどこ？"); tap("できた")
        see("ごはんはどこ？を変える")
        row("新しいボタンを足す"); tap("今日は何曜日？"); see("日付と曜日を答えます"); XCTAssertFalse(app.buttons["今日は何曜日？を変える"].exists); snap("asks_day")
        app.navigationBars.buttons.firstMatch.tap()
        see("準備"); tap("できた")
        XCTAssert(app.buttons["できた"].waitForNonExistence(timeout: 8), "設定が閉じない")
        snap("asks4")
        row("今日は何曜日"); see("曜日だよ"); tap("おわる")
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

    /// 娘さん役とお母さん役を行き来して、ビデオが届き、返事が返るまで
    func test7_離れた2台でやりとりする() {
        let cloud = "/tmp/kensa-" + UUID().uuidString
        func run(_ who: String, _ mode: String) {
            app.terminate()
            app.launchArguments = ["-demo", mode, "-slot", who, "-fakecloud", cloud, "-fakecam", video]
            app.launch()
        }
        // 娘さん：役目を決めて、招待を出す
        run("musume", "first")
        tap("家族(ビデオを送る人)")
        let f = app.textFields["さちこ"]
        XCTAssert(f.waitForExistence(timeout: 12)); f.tap(); f.typeText("Yumi")
        tap("はじめる")
        let ok = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if ok.waitForExistence(timeout: 8) { ok.tap() }
        see("つなぎます"); tap("つなぐ")
        see("招待のリンクを送る"); snap("link1_invite")
        sleep(5)
        // お母さん：つなぐと、娘さんの決めたボタンが出る
        run("haha", "first")
        tap("親御さん(ビデオを見る人)"); snap("link2_join"); tap("つなぐ")
        see("いつ帰ってくる"); snap("link3_haha")
        sleep(5)
        // 娘さん：今すぐ届ける
        run("musume", "keep")
        see("アプリは動いています")
        tap("ビデオを届ける")
        tap("ビデオをとる"); tap("とり終わった"); see("ビデオ1を見る"); snap("link4_send")
        tap("今すぐ届ける")
        see("届けました"); snap("link5_sent")
        // 質問のボタンも足しておく
        row("が押すボタン"); row("新しいボタンを足す"); tap("ごはんはどこ？"); tap("できた")
        sleep(6)
        // お母さん：何もしなくても鳴って流れる
        run("haha", "keep")
        see("自動で始まります", 20); snap("link6_ring")
        see("録画です", 20); tap("おわる"); tap("わかったよ")
        see("から届いたビデオ"); snap("haha_after")
        tap("これまでに届いたもの"); see("もどる"); snap("haha_past")
        row("から届いたビデオ"); see("録画です"); tap("おわる"); tap("もどる")
        see("ごはんはどこ"); sleep(5)
        // 娘さん：返事が届く
        run("musume", "keep")
        see("「わかったよ」と返事", 20); snap("link7_answer")
        // 写真・ことば・届けたもの・設定も開ける
        func back() { app.navigationBars.buttons.firstMatch.tap(); see("の画面を見る") }
        tap("写真を届ける"); see("写真をとる"); XCTAssertFalse(app.buttons["ビデオをとる"].exists); snap("home_photo"); back()
        tap("ことばを届ける"); see("届ける言葉"); snap("home_words"); back()
        row("件"); see("「わかったよ」と返事"); snap("home_sent")
        row("のものを見る"); see("録画です"); tap("おわる")
        row("のものを消す"); tap("やめる"); see("「わかったよ」と返事")
        row("のものを消す"); tap("はい、消します"); see("まだありません"); sleep(5); see("まだありません"); back()
        row("名前・つなぐ・置き方・料金"); see("名前と電話番号"); snap("home_setup"); back()
        app.swipeDown()
        // お母さんの画面を見本で見て、もどれる
        row("の画面を見る"); see("見本です"); snap("link8_peek")
        row("ごはんはどこ"); see("冷蔵庫"); tap("おわる")
        row("もとの画面にもどる"); see("ビデオを届ける"); snap("link9_back")
        // 娘さんが消したボタンは、お母さんの画面からも消える
        row("が押すボタン"); tap("ごはんはどこ？を消す"); tap("はい、消します"); sleep(6)
        run("haha", "keep")
        see("いつ帰ってくる")
        XCTAssert(app.buttons["ごはんはどこ？"].waitForNonExistence(timeout: 20), "消したボタンが残っている"); snap("haha_erased")
    }

    func test8_つなぐ前に1台の形へ戻せる() {
        let cloud = "/tmp/kensa-" + UUID().uuidString
        app.launchArguments = ["-demo", "ui", "-child", "-slot", "modoru", "-fakecloud", cloud]
        app.launch()
        see("つなぎます"); snap("child_first")
        tap("つながずに、この1台だけで使う"); tap("はい")
        see("いつ帰ってくる"); see("家族の設定"); snap("child_solo")
    }

    func test9_無料体験が終わると届けることだけ止まる() {
        let cloud = "/tmp/kensa-" + UUID().uuidString
        func go(_ x: [String]) { app.terminate(); app.launchArguments = ["-demo", "ui", "-slot", "ryokin", "-fakecloud", cloud] + x; app.launch() }
        go(["-child", "-linked", "-plan", "new"])
        see("7日間、無料で使い始める"); tap("ビデオを届ける"); see("7日間、無料で始める"); see("¥480"); tap("閉じる")
        see("の画面を見る"); XCTAssertFalse(app.buttons["今すぐ届ける"].exists)
        go(["-child", "-linked", "-plan", "expired"])
        for b in ["写真を届ける", "ことばを届ける"] { tap(b); see("買わなかったときは"); tap("閉じる") }
        row("毎日の声かけ"); see("無料体験が終わりました"); tap("閉じる")
        app.swipeDown(); row("の画面を見る"); see("見本です"); row("もとの画面にもどる")
        go(["-child", "-linked", "-plan", "bought"])
        tap("写真を届ける"); see("今すぐ届ける")
        // 1台だけで使うとき：流れるのはそのまま、変えるのだけ止まる
        go(["-plan", "expired"])
        row("いつ帰ってくる"); see("録画です"); tap("おわる")
        settings(); row("声をかける時間とビデオ・写真"); see("無料体験が終わりました"); tap("閉じる"); see("準備")
    }
}
