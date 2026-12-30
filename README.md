# 払う前に、待って

お金を払う前に、家族の顔と声で止める iPhone アプリ。
サーバーもAIも使わない。組み立ては Codemagic、ブランチは `feature/matte-1.0`。

- `Sources/Matte` アプリ本体
- `Sources/MatteWidget` ホーム画面・ロック画面の赤いボタン
- `scripts/signing.py` 本体とボタンの登録・署名の準備(Codemagic の中で動く)
