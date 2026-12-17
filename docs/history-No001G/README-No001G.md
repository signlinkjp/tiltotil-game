# モーションゲーム10作品（仮称） No.001-G
**iOS／Android初回実機ビルド・全10作品の実機品質集中開発** / 2026-12-18 JST

## 結論と現状
No.001-F ZIP SHA-256: `975998c43c680cba261d9807922653f94ca024faa76ddd785eed434a02e6229d` を検証して別ディレクトリに展開し開発。Fの10作品・ルール・3D・得点・傾けるだけの操作を維持。
Gのローカル実装・回帰・画面描画・両OS向け通常／内部検証PCKは合格。**端末インストール可能なAPK／IPA、署名付き実機ビルド、スマホでのセンサー／性能測定は未完了。**
- Android: QAデバッグエクスポートを実際に試行。公式debug/releaseテンプレート、Java SDK設定、Android SDK platform-tools、デバッグ署名設定がなく失敗（docs/native-android-export-No001G.log）。APKなし。
- iOS: Linuxホスト、Mac/Xcodeなし。安全なビルドヘルパーが事前チェックで停止（docs/native-ios-build-attempt-No001G.log）。Xcodeプロジェクト/IPAなし。
- 接続済みGitHub内でtilt名のリポジトリを検索したが該当なし。既存プロジェクトやリポジトリは変更せず、CI利用枠消費・署名・配布なし。
- 正式名称、正式アイコン、正式配布ID、価格は決めていない。内部検証用だけ仮称「Tilt Collection QA」、別ID `com.example.tiltcollection.qa`、開発バージョン0.0.7 / build 7。iOSでは承認済みの固有QA IDとTeam IDを指定。仮IDで配布しない。

## Gの実装
- `motion_axis.gd`: 画面を上に向けた安定姿勢で基準調整後、右・左・画面上辺・下辺をそれぞれ低くする実測姿勢。各姿勢間の基準復帰0.45秒、安定保持0.65秒、90秒タイムアウト。従来の2軸の入替と符号の8通りから最も整合する候補を推定する。弱い値・対角・反対関係不成立・曖昧な測定を拒否。入力源の変化・画面方向不整合・背景化で収集を取り直し。不成功・保存失敗では旧補正値維持。縦／横を別保存。内部QAビルドだけに適用し、正式版には未実機検証の補正を押し付けない。補正後もTセットの反転は独立して効く。あくまで離散軸補正であり連続的な姿勢推定器の全再実装ではない。テスターが指示された物理方向を正しく傾けたことを実機で確認する必要がある。
- `device_report.gd`: 内部QAのみ。10作品ごとの起動準備時間、描画フレームの単調時計による実間隔、平均FPS、p95フレーム時間推定、100ms超、エンジンメモリ・draw calls・primitives・利用可能なvideo memoryモニター、センサーポーリング（重力／加速度／欠落）、休止回数、SFX／振動要求回数を端末内に集計。開始直後／再開直後の1秒を除外。背景待機時間は測定しない。8秒かつ100フレーム以上を計測済み、未満をinsufficientと判定。エンジンメモリはOS RSSではなく、GPU用メモリが得られなければnull。p95の1msビンは500msで上限ビン（500msの場合は下限）。温度と電池は外部計測。センサーポーリングは新規OSサンプル数ではない。音と振動は要求回数、物理出力は実機目視/聴感。
- QAレポートは `user://tilt_device_qa.json`、最大60プレイ＋12軸検証、256KiB上限、同一ディレクトリ一時ファイル経由で保存、Tセット内の明示的なコピー操作のみで共有。実機名・シリアル・アカウント・位置情報・生の時系列センサー値は採取しない。OS版・GPU・表示サイズを含むため共有は本人が確認して行う。実行中のプレイは結果到達・ゲーム退出・正常終了時に保存。OSによる強制終了で進行中の未確定記録が残らないことがある。
- `quality_policy.gd`: モバイルで描画間隔を単調時計で測定してauto判断。0.5秒超の長いカクつきも無視せず、100ms超はstallとして扱い、複数stallで次回Low、stallがあれば昇格不可。実プレイ中に品質変更しない。HUD更新を約10Hzに制限（物理60Hz、入力サンプリングは従来通り）。
- デスクトップの通常終了で音声プレーヤーの停止・参照解放を先に行って0.35秒待機。Fでの強制終了警告のうち、正常なウィンドウ終了時の停止を改善。OSによる強制killは制御できず未検証。モバイルの音声割込・復帰は実機確認待ち。
- QA機能はexport presetのcustom feature `device_qa` で隔離。通常ビルドでは内部QAの入口、補正保存適用、診断取得は停止。PCK単体からこのfeature挙動を4パック実測確認。QAの設定ページ・調整画面以外に新規プレイボタンなし。

## ローカル検証結果
- Godot 4.8.stable.official.6b1d9928d: A95 + B69 + C81 + D118 + E66 + F136 + G114 = **679 PASS / 0 FAIL**。docs/regression-No001G.log。模擬入力による全10作品既存回帰とQAライフサイクル。実機デバイス測定ではない。
- Mesa llvmpipe / OpenGL 4.5 Compatibilityで25画像（通常20＋内部QA5）。docs/previews-No001G。横960×540、縦540×960・540×1150。内部QAの成功例は模擬入力の描画例、端末センサー校正の証拠ではない。V-Sync変更非対応のドライバ警告のみ。
- 全4 PCKの独立マウント・ホーム起動・フォント/OFL/10プレビュー・資料/テスト/ツール除外・停止確認。通常版と内部QA版がTセットで正しく分離することを別パックから確認。PCKはエンジン・署名を含まないコンテンツのみ、インストール不可。
|PCK|Bytes|
|---|---:|
|Android 通常|985652|
|iOS 通常|985700|
|Android 内部QA|985684|
|iOS 内部QA|985748|
通常版はF比+31,920 bytesずつ。約0.986MB、1MB未満。最終アプリ容量とは異なる。

## 再現と実機への引継ぎ
1. Godot 4.8で開く。 `bash tests/run.sh`（7スイート）。
2. `python tools/device_preflight.py` はSDK等の読取チェック。 `python tools/build_device_qa.py --help`。Android: SDK/JDK、公式テンプレート、Godotのdebug keystore設定、apksigner。iOS: macOS/Xcode、公式テンプレート、承認済みQA Bundle ID/Team ID。
3. `python tools/build_device_qa.py android --out /absolute/new-empty-output --id com.example.tiltcollection.qa`。別IDのdebug APKを生成し、apksignerで署名確認する。出力しない場合はログを修正。署名やインストールの手動操作はdocs/DEVICE-CHECKLIST-No001G-ja.md。
4. Mac: `python tools/build_device_qa.py ios --out /absolute/new-empty-output --id APPROVED.QA.ID.qa --team APPROVEDTEAM`（両値を実値へ置き換える）。QA Xcodeプロジェクトのみ生成。Xcodeで開発署名と端末を選びRun。ヘルパーは自動アップロードやApp Store署名を行わない。Android/iOSヘルパーの成功ルートは各SDKの環境で未実施。
5. `godot --headless --path . --export-pack "Android Device QA" /tmp/TiltQA.pck` 等でパックを再生成。通常版は `Android` または `iOS`、iOS検証版は `iOS Device QA`。 `bash tools/verify_packs.sh normal.pck qa.pck` および `bash tools/verify_qa_features.sh normal.pck qa.pck`。
6. 実機の検証・端末内レポート・実機スクリーンショットを受領して補正と描画品質を最終調整する。PC結果をモバイルfps、GPU、電池・発熱数値として外挿しない。

詳細: docs/DEVICE-CHECKLIST-No001G-ja.md・docs/HANDOFF-No001G-ja.md。
