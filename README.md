# 何度でも答えるよ (iPhone)

決まった時間に電話のように鳴り、家族のビデオが流れる、親御さん向けの置き型アプリ。
- `Sources/Kotaeru/Model.swift` 時間の計算(`tests/main.swift` で検査)
- `Router.swift` 画面の流れ / `Store.swift` 保存とお知らせ
- 料金は `PurchaseStore.swift`。ビデオを届ける側だけ、7日間無料→480円の買い切り。見る側はずっと無料
