# No.001-G 実機検証引継ぎ（内部QA）
状態：ローカル実装・679自動項目・25画面・4 PCK合格。Android APK失敗・iOS環境ゲート停止。実端末未接続。正式公開禁止。

## A. 初回ビルド前の環境
- Android: Godot 4.8と同版の公式export templates、OpenJDK 17推奨・Android SDK/build-tools/platform-tools、Godot Editor SettingsのJava/Android SDK paths・debug keystore設定、apksigner。SDKの必要バージョンはインストール時の公式Godot 4.8ドキュメントを確認。https://docs.godotengine.org/en/latest/tutorials/export/exporting_for_android.html
- iOS: macOS/Xcode・同版Godot公式テンプレート・Apple Developer Teamの開発署名／プロビジョニング・承認済みQA Bundle ID・登録済み実機。https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html
- 正式名称・アイコン・正式ID未決定。内部検証用は別の `*.qa` IDを使い、既存アプリIDを上書きしない。Team ID等は担当者判断で承認済みの値のみ設定し、秘密鍵・パスワード・証明書をZIPへ追加しない。
- `python tools/device_preflight.py` の結果は存在チェックのみ。Android用Java/SDKが実際にエクスポートで正しく認識されるかを初回エクスポートログで確認する。
- `python tools/build_device_qa.py android --out /absolute/new-directory --id APPROVED.QA.ID.qa` でdebug APK（上記APPROVED...は実QA IDへ置き換える）。SDKが認識されれば署名検証を試行。build-result.jsonのapk SHA-256・署名検証を確認。端末接続・ユーザー承認後に `adb devices` で対象シリアルを自分で確認し、`adb -s SERIAL install /path/TiltQA.apk`。既存QA版の上書きは同一署名・承認のもとで行い、本番アプリへの置換・データ消去を行わない。
- iOSヘルパーはMac上で `python tools/build_device_qa.py ios --out /absolute/new-directory --id APPROVED.QA.ID.qa --team TEAMID`。Xcode project only設定でXcodeプロジェクト生成を確認。Xcodeで開きチーム・署名・実機を選びDebug Run。実機上の起動を確認。プロジェクト生成成功とIPA/実機起動成功は別。リリース署名・TestFlightはこの段階で実行しない。

## B. 補正・操作方向（両OS別、対応機種別）
安全な静止場所で実施（歩行中・運転中禁止）。QA版Tセット「実機検証（内部版）」を開く。縦画面→横画面、それぞれ画面を上に向けて静止基準を取る。右辺、左辺、画面上辺、下辺を順番に低くする。各指示後に元の基準位置に戻る。ゲームの途中のタップ操作は一切追加していない。
- 成功: mode 0..7の補正値を保存し、QA画面に「補正済み」。レポートのfit.ok=trueとsaved=trueを確認。成功は入力データが整合したことの証拠であり物理的な指示順の遵守は人間が再確認。
- 曖昧／弱い傾き／順序誤操作／途中方向変更／OSセンサー源切替／背景化／タイムアウトで以前の補正値維持、または基準から取り直し。
- QA版で全10作品の上下左右が期待通りか、横向きのノッチ側・端末の縦横・持ち姿勢・Tセット左右前後反転も確認。Godot APIのOS座標系差・実物理方向対応は未確定。通常版には実測結果を検証してから反映。
- センサー欠落の単発は出力ゼロ、連続0.35秒で休止。OSが同一の有効値を古いまま返すことの検出は現在未対応。入力の新規時刻がない場合は別途OS連携が必要。ゲーム途中の通知・アプリ切替・画面ロック・回転から復帰する際は必ず再調整。

## C. 全10作品の実機確認と測定方法
Fの docs/DEVICE-CHECKLIST-No001F-ja.md にある10作品のルールチェックを維持。各OS、各作品でLow/Medium/High/Autoのプレイ、通常・成功/失敗・休止→再開・retry・homeを試す。
1. 内部QAビルドでゲームを選択し、静止補正後に開始。ゲームの操作は傾きのみ。8秒以上・100フレーム以上を目安にプレイ、結果またはゲーム選択へ戻りレポート保存。短い結果はinsufficientのまま。
2. Tセットから「実機検証（内部版）」で作品ごとの計測済み／全回数を確認。「検証記録をコピー」でJSONを本人の判断で共有。端末内データを勝手に送信しない。生のセンサー時系列は記録しない。
3. 各端末ごとにモデル（手動記入）、OS版、GPU、解像度、平均fps/p95/100ms超、エンジンメモリ、実OSメモリ、温度、電池変化、APK/IPAとインストール容量を測る。QAの描画時間はCPU/GPU内訳ではない。Godotのvideo memoryモニタが利用不可の場合null。温度／電池／OSメモリは別途端末計測。
4. 目標：機種に応じ60fpsを目指し、p95≦20msを目安。重いシーンで持続的30fps割れなし、入力取りこぼし・不自然挙動なし。目標であり達成値ではない。Autoで2回安定完走すると次回Medium・stall時は次回Lowの判定。明示設定を優先。ゲーム中に品質を変更しない。
5. BGM/SFX独立音量、振動設定、音声割込み／着信など、OS背景化・復帰、連続切替で音響・メモリ解放。要求カウンタは実物の発音や振動を保証しないので聴感・振動を確認。OS強制終了時に実行中の診断記録が残らない場合がある。設定記録のバックアップ回復はF維持。
6. 最終資料：各OSのアプリ起動画面、全10作品の実プレイ画像/動画、QA JSON、SDK/署名ビルドのログ、容量と端末計測結果。必要に応じ不具合修正。PC描画だけで実機合格にはしない。

## D. 正式版ゲート
内部QA補正・10作品の機種別結果を確認→製品版でコピー・診断メニュー非表示→最終名称/アイコン/正式IDを友聡さんが決定→製品用署名・プライバシー記載・TestFlight/Play内部配布。今回、アカウント変更・ストアアップロード・有償CI実行は一切なし。
