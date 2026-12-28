# キャラブロック

## 1.1（2026-12-28）「天国までのぼれ!」
- `Resources/index.html` を新しいゲームに作り替え。5つの画面（地上・塔・雲ジャンプ・ねこパチンコ・だるまさんがころんだ）を行き来して、1000m上の天国までの時間を競う。1.0のゲームは main の 0433bf8 に残っている
- 文字は Mochiy Pop One（SIL Open Font License 1.1、`Resources/OFL.txt`）の使う字だけを index.html に埋め込み。文章に新しい漢字を足したら埋め込み直しが必要
- 途中で閉じても続きから遊べる（端末内に保存）
- メダルの時間は `MEDALS`、衣装の条件は `DRESS`。記念写真は `photo()` で作り、`share` で iPhone の共有画面へ渡す
- 料金：ダウンロード無料 → 3日間無料 → 380円の買い切り。App Store Connect の「非消耗型」2つ `com.shu39a.charablock.trial3`(0円) / `com.shu39a.charablock.unlock`(380円)。有料のころ(最初のビルド番号が100000未満)に買った人はそのまま遊べる。アプリ本体の値段は、審査に出す直前に0円へ変える
- 難しさの数字：`GOAL`（段数）、`toMini`（雲と風船）、`stepGate`（門番）

---


元ZIPに入っていたゲーム処理（index.html）を変更せず、**ビルドのための設定とアイコン**を追加しました。

## このパッケージの内容
- `Resources/index.html` : ゲーム本体。ネット接続不要。
- `Sources/CharaBlock/*.swift` : ゲームのiOSラッパー。
- `Sources/CharaBlock/Info.plist` : 表示名、縦画面、プライバシー関連設定。
- `Resources/Assets.xcassets/AppIcon.appiconset/` : ストア/ホーム画面用アイコン。
- `project.yml` : XcodeGenで生成するiOSプロジェクトの設定。
- `codemagic.yaml` : iOS署名・IPAビルド・TestFlightアップロード。
- `.github/workflows/ios-check.yml` : GitHub ActionsのiOSコンパイル検査。
- `PRIVACY.md` : プライバシーポリシー。
- `AppStore_登録文章.txt` : アプリ紹介文、審査メモ。

## ① GitHubに新規プロジェクトを用意
- リポジトリ名を `charablock` として新規作成。既存のアプリを壊さないよう、既存リポジトリを使い回さない。
- リポジトリを **Public** とすれば `PRIVACY.md` を外部から読めます。
- ZIPを解凍し、フォルダ `CharaBlock_AppStore_Ready` **の中身**をすべてコミット。ZIPそのものだけをアップロードしない。
- 隠しフォルダ `.github` も含める。`main` ブランチで作業。

## ② GitHub Actions検査
- 「キャラブロック iOS 動作検査」を実行またはpush時の自動実行結果を確認。
- グリーンになれば、無署名のiOSシミュレーター用コンパイルは成功。

## ③ Codemagic
- 新規レポジトリ `shu39a-lang/charablock` をCodemagicの**既存のApple連携があるチーム**に新規アプリとして追加。
- `codemagic.yaml` を使用、workflow `charablock-ios` を選択。
- 新しいBundle ID `com.shu39a.charablock` に合うApp Storeプロビジョニングプロファイルを作成・登録。
- Apple DeveloperのApp IDとApp Store Connectの新しいアプリのバンドルIDを一致させる。
- 既存連携名 `codemagic7` を参照する構成です。別チームへ追加した場合はキー名が違う可能性があります。
- ビルド番号はCodemagicの `$PROJECT_BUILD_NUMBER + 100` を使う方式です。
- 署名済みIPAを生成できた場合にTestFlightへ送ります。自動でApp Storeの審査に提出はしません。

## ④ App Store Connect
- 新規Appを作成、名前「キャラブロック」、Bundle ID `com.shu39a.charablock`、SKUは任意の固有文字列（例 CHARABLOCK-IOS-001）。
- アプリ情報を `AppStore_登録文章.txt` から入力。
- プライバシーポリシーURLはPublicで公開した `PRIVACY.md` のURLを利用できます。
- iPhoneから**実際にアプリを操作した画面**のスクリーンショットを撮影して登録（本ZIPに公式審査用スクリーンショットは含まれていません）。
- TestFlightで動作を確認してからiOS 1.0の審査に提出。

## 現在の検証状況
- `index.html` はChromeのモバイル画面でスタート・落下・表示とJavaScript例外なしを確認。
- Swiftコードは元のファイルを使用。Xcodeの実機ビルドや署名、TestFlightへの送信は未実行です。GitHub ActionsとCodemagicで確認してください。
- プライバシー分類/年齢区分/暗号化は最終的にAppleの質問票に正確に回答してください。
