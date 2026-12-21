# TILTOTIL!! — No.001-I 全10作品のプレイ実況・グラフィック強化・微難化

2026-12-19の提供ソース（コミット 51cdcd830160805b7d82f4b7a897a62256c606d2）を更新しています。
最新の実装・テスト・実機未検証事項は [No.001-I引継ぎ](docs/HANDOFF-No001I-ja.md) を先に確認してください。
このソースで次回の内部テスト配布を準備できます。**ビルド番号8は入力ソースの設定値のまま**です。実際の配布済みBuild番号を確認し、必要な新番号を指定してください。署名・アップロードはしていません。
以下は No.001-H からの引継ぎ資料です。ゲーム内容・検証数については最新の No.001-I 資料が優先されます。

---

## 既存No.001-H引継ぎ（履歴と配布手順）
友聡さんの決定：正式名称 **TILTOTIL!!（チルトチル）**、アイコンはB案（右側、傾いたスマートフォンと球、青とオレンジの光）。
No.001-Hは No.001-G のソースを基に、名前・アイコン・配布設定を更新した工程です。全10作品・傾き操作・設定・画面回転・3D物理・音響・振動・軽量化・内部QA機能は維持。価格の変更、新機能、外部サービス連携は行っていません。

## 次のAIへの依頼
**このZIPを展開し、TILTOTIL!! の次回iOS TestFlight内部配布に必要な作業だけを行ってください。**
ゲーム内容や採用済みアイコンの再生成、価格設定、本番公開、別アプリの更新は不要・禁止。未承認の有償実行やアカウント・署名情報の変更も行わないでください。
- ソース: `project.godot`、Godot 4.8.stable.official.6b1d9928d、GL Compatibility。
- アイコン本体: `assets/branding/TILTOTIL-icon-1024.png`（1024×1024、RGB、不透明）。B案の右側のみを切り出し、サイズ調整。iOSのbase icon・App Store iconとGodot Project iconを設定済み。Android用192×192も同梱。
- ホーム画面、エンジン設定、Android/iOSの配布名に TILTOTIL!! を設定済み。iOS実際の表示名は生成したXcode/Info.plistと実機で確認すること。
- 仮のリリース候補は version 1.0、build 8（Gは未配布の0.0.7 / build 7）。App Store Connectで同じアプリの登録/既存Buildを照合し、実在する配布版より大きい番号を採用。必要なら変更する。
- 正式なBundle ID、Apple Team ID、App Store Connectの対象アプリ、署名は未確定。仮ID `com.example.tiltotil` で配布してはならない。承認済みの本アプリ固有IDを取得し、既存の他アプリIDや署名を転用しない。ASCに登録がない場合はユーザー承認の上で新規作成。秘密鍵・証明書・APIキー等はこのZIPには含めない。

## 作業順序
1. Mac/Xcodeと現在Appleが要求するSDK・提出条件を公式情報で確認。Godot 4.8の**同一ビルドに対応する公式iOSエクスポートテンプレート**をインストールする。
2. 本アプリの承認済みBundle ID、Team ID、App Store Connectアプリ、その最新version/buildを確認する。公開名・商標の最終確認は未完了。別アプリに配布しない。
3. `python3 tools/prepare_testflight.py --check-only`、`bash tests/run.sh` を実行。現行の8テスト系統の合格を再確認。
4. 次のコマンドの実値に置き換え、**通常版iOS preset** からXcodeプロジェクトを新規フォルダーへ出力する。内部QA版とは別。出力先はソース外の空ディレクトリ。

```bash
python3 tools/prepare_testflight.py --id APPROVED.BUNDLE.ID --team APPROVEDID --version 1.0 --build 8 --out /absolute/new-ios-output
```

Team IDはAppleの実際の10文字値、Bundle IDは承認済みの値に置き換える。実行環境のGodotが別名なら `--godot /path/to/Godot` を追加。これはXcodeソースだけを生成するヘルパーで、署名・アップロードを行わない。環境が異なる場合は Godot > Project > Export > iOS のGUIで同じ条件（Export Project Only、通常版、正式ID/Team、version/build、iOSアイコン）を設定して出力してもよい。
5. Xcodeで出力された `TILTOTIL.xcodeproj` を開き、Team、Bundle Identifier、Build/Version、Release署名、AppIconとアプリの表示名（CFBundleDisplayNameまたはCFBundleName）を確認する。必要なら生成側の表示名を TILTOTIL!! に設定する。モーション操作に必要なOS設定、縦横画面対応、アプリのPrivacy Manifest、署名と実際の使用APIに対応したプライバシー情報を公式要件に照らし確認する。不要な権限や外部送信を追加しない。
6. 可能なら登録済みiPhoneに開発署名でインストールし、アイコン、起動、センサー軸、設定、全10作品、BGM/SFX/振動、休止復帰を確認。別IDのDevice QA版は実機軸検証を行うときにのみ使用（履歴資料参照）。通常TestFlight版に内部QAメニューが表示されないことを確認。手元に実機がなければ実機検証は未完と明記し、内部テスターに委ねる。
7. XcodeでRelease Archive、Validate App、App Store Connectにアップロード。配布済み版を上書きしない。Organizerの検証・アップロードエラーは修正し、実際の成功ログを確認する。
8. App Store Connectで処理完了を確認し、必要な輸出コンプライアンス・テスト情報を事実に基づいて回答。承認済みの内部テスターグループに追加。App Store本審査提出・一般公開はしない。
9. 友聡さんに、実際のversion/build、Bundle ID、アーカイブと検証・アップロード結果、TestFlight処理状態、内部テスターの利用可否、IPA容量（取得できた場合のみ）、実機検証の状態、未解決課題を報告。未完の項目を完了と記載しない。

## このフォルダーで既に確認済み／未確認
- No.001-Gのソースから UI のタイトル/フッターのみ変更。ゲームシミュレーション・物理・センサー・カタログ・設定・音響・QAの実装は不変。
- 既存679テスト（7スイート）を変更後に実行し、合格。詳細 `docs/regression-No001H.log`。
- `tools/prepare_testflight.py --check-only` で名称・iOSアイコンのPNG条件・通常版presetを確認。
- Android/iOSの通常版・内部QA版の4 PCKを再生成、独立起動・10プレビュー・QA機能分離を確認。PCKはアイコン追加後約2.8 MiB。インストール可能なアプリ容量ではない。実測値は `docs/verification-No001H.json` に記録。PCK自体はZIPには含めず、ソースから再生成する。
- **この環境はLinuxでmacOS/Xcode・iOS用公式テンプレートがなく、ネイティブXcodeプロジェクト生成、IPA作成、署名、インストール、TestFlight配布は未実施。** 署名付きIPAではなく全ソースとアイコンの引継ぎZIPです。
- `docs/history-No001G/` はG工程の過去の記録。そこに書かれた仮名称・仮ID・バージョン・未決定状態は歴史資料であり、今回の配布指示はこのREADMEを優先する。過去のPCKや画面画像を配布物として再利用しない。

## 参考
- Godot iOS export: https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_ios.html
- Apple TestFlight: https://developer.apple.com/testflight/
- Apple App Store Connect: https://appstoreconnect.apple.com/

## iOS 配信（2026-12-18 設定済み）

- Bundle ID `jp.signlink.Tiltotil` / Team `TGBNH8WJV6` / version `1.0` / build `8`。配布プロファイルは `TILTOTIL App Store CI`（既存の Apple Distribution 証明書 1枚のみ、新規証明書なし）。
- ビルドは `.github/workflows/ios-testflight.yml`（手動のみ）。Godot 4.8 stable と公式 iOS エクスポートテンプレートを runner 上で取得し、`tools/prepare_testflight.py` で Xcode プロジェクトを生成 → 署名 → IPA → 必要時のみ TestFlight 内部へアップロード。
- `project.godot` の `textures/vram_compression/import_etc2_astc=true` は iOS エクスポートに必須（無いと Godot が拒否する）。
- 詳しい値と残作業は `docs/ios-setup.md`。

## v2 クオリティアップ（2026-12-18）

- ホームを **「縦画面で遊ぶゲーム」/「横画面で遊ぶゲーム」** の2セクションに分け、各カードに持ち方（縦画面・横画面）を表記。
- 「T セット」表記を全て **「設定 / Settings」** に変更し、設定画面をカード型レイアウトへ刷新。
- 全画面のスクロールを `scripts/scroll_view.gd`（タッチドラッグ対応・カード上でもドラッグでスクロール、ドラッグ後の誤タップ防止）へ統一。
- 各ゲームにプレイ中の傾け操作ガイド（描画矢印＋短い指示、日英）と、進行バー付き HUD カード、固定フレームを追加。
- `scripts/motion.gd`: 応答フィルタ・感度・デッドゾーン（ヒステリシス付き）を再調整し、画面方向に応じた軸変換（縦＝端末X / 横＝端末Y）を追加。
- `scripts/sound.gd`: BGMを4コード進行・パッド・ベース・アルペジオ・メロディ・軽打楽器の多層ループへ刷新（8秒・16bit・シームレス）。
- 全10作品の 3D 背景・小物・ライティング・シェーダ・ボード/フレームを強化し、傾きに連動しない固定フレームと固定 HUD で画面酔いを抑える設計に。
- テストは679件から825件へ拡充（応答速度・軸変換・スクロール操作・ガイド表記・フォント収録字形・BGM品質・カメラ水平維持を含む）。

## v3 MAXクオリティ（2026-12-19 No.001-K）

- `main`（No.001-I）の滑らかな3Dメッシュ＋HDテクスチャ路線をベースに、全10作品を MAX クオリティへ強化（ボクセル化は不採用）。
- 実況中継ガイドを3段階大型化：安定 27px シアン → 注意 32px 太字 黄色「もう少し右へ！」 → 危険 40px 極太 赤「右！！」＋描画の特大矢印・`!!`（絵文字不使用）。
- ホーム／設定を端末回転に追従するレスポンシブ2カラム化（横画面は2カラム＋縦スクロール、回転時自動再構築）。
- 空・フォグ・主光源・リムライト・4分割ソフトシャドウの作品別シネマティックライティング、水面・キッチン・雪山・宇宙・鳥・重力迷路（真鍮インレー／金具／エメラルドゴール／鉄球）の質感強化、湯気・煙・花びら・ホタル・紙吹雪などの固定プール3Dパーティクル。
- ホームのサムネイル10枚を MAX 版の実画面から更新。カメラ水平維持（ロールなし）・シェイク／フラッシュなしを全10作品でテスト。
- テストは975件から **1208件** へ拡充（新規 `tests/test_v3_max.gd` 233件）。詳細は [No.001-K引継ぎ](docs/HANDOFF-No001K-ja.md)。

## v5 実機フィードバック改善（2026-12-19 feat/v5-feedback-upgrade）

- **Safari 重力迷路チューナー公開**：`https://signlinkjp.github.io/tiltotil-game/maze-tuner/`（`docs/maze-tuner/index.html`、GitHub Pages main /docs）。iPhone Safari のジャイロ許可（`DeviceOrientationEvent.requestPermission`）／画面タッチ傾けの両対応。`TILT_LIMIT_DEG`・`sensitivity`・`MAX_ANGLE`・`MAX_SPEED`・`ROLL_RESIST`・`tilt_response`・`linear_damp`・`angular_damp`・`friction`・`bounce` をスライダーでリアルタイム調整し、「初期設定」「標準バランス」「キビキビ（案）」プリセットを切替。「💾 保存・呼び出し」で調整値＋コースを保存スロットに保存（無料2枠まで、`?dev=1`／PRO解放時は無制限。3枠目はPRO案内を表示）。📋数値を1タップでコピー。落とし穴・真ん中の丸穴（広めの部屋）・壁なし崖・ゴール入りの5×8迷路を本体と同じ物理式で再現。
- **水運び**：縁（リム）近くまで満たし、少しの揺れでもこぼれる難易度に（`GLASS_FULL_DEPTH` 0.96→1.06、スロッシュばね・レートキック強化、溢れ速度 60→95）。大きく傾ける／急に振るとコップが倒れて逆さまになり（`glass_tipped` / `glass_tip` / `glass_tip_dir`）、水が一気にドバっと出て終了。
- **動物の向き**：グラス運びの小動物（ウサギ・リス・子犬）が進行方向を頭に向けるよう `rotation.y` を修正（`-dir*PI/2`）。スキーの野生動物（キツネ・ウサギ・シカ）は向きを検証のうえテストで固定。
- **傾け案内**：プレイ中の「実況ガイド」枠を撤去し、画面内に浮かぶ枠なしの大きな3D矢印（`scripts/guide_arrow_3d.gd`）だけに。安定=🟢 / 警告=🟡 / 危険（デタラメな傾き）=🔴。
- **重力迷路**：壁なしゾーンを赤いガードレールから、床がスパッと切れて漆黒の奈落へ落ちる見た目に一新（明るい切断エッジ・黄黒ハザード帯・外へ向かう矢印）。通路を広げた部屋（膨らみ）の真ん中に丸い落とし穴（中央ホール）を追加。
- **重力迷路・確定チューニング（2026-12-19 Safariチューナー確定値）**：`MAX_ANGLE` 0.76→1.30、`MAX_SPEED` 7.4→12.0、`ROLL_RESIST` 0.12→0.16、`TILT_RESPONSE` 22→40、`linear_damp` 0.07→0.12、`angular_damp` 0.04→0.085、ボール material `friction` 0.96→1.2・`bounce` 0.16→0.4、迷路床 `friction` 0.82→1.2。Godot は両コライダーの bounce を加算するため床・壁の bounce は 0 にし、ボール 0.4 との合計で実効 0.4（チューナー値）に一致させた。傾き入力は迷路専用プロファイル（`motion.set_maze_profile`：`TILT_LIMIT_DEG` 30 / `sensitivity` 1.5）で、他の9ゲーム（水運び等）は従来の 16°・設定感度のまま。
- テスト **1652件** 全PASS（`tests/test_v5.gd` 184→196件、`tests/test_maze.gd` 物理リファレンスパイロット12シード 11.417–19.883 s、`tests/render_v5_preview.gd`）。

## v6 Build 13実機フィードバック改修（2026-12-19 feat/v6-hints-rules-log-fix）

- **ボール運び（重力迷路）は3D矢印ガイドなし**：`guide_arrow_3d.gd` にゲーム別モード `off` を追加し、迷路ではヒントONでも矢印を一切表示しない（盤面・落とし穴・奈落の見た目は不変）。
- **設定に「ヒント（傾きガイド）」ON/OFF**：`settings.gd` の `DEFAULTS.hints=true`（旧設定ファイルは自動でON）。設定「操作」カードにトグルを追加し、保存・復元。OFFで全ゲームの3D矢印（丸太の文字含む）を非表示。
- **丸太バランスの矢印反転を根本修正**：Godot 4.8 は iOS/Android で加速度・重力を**画面座標系（x=画面右, y=画面上, z=画面手前）**へ回転して渡すため、`motion.gd` の `set_screen_orientation` による横画面の追加回転（`screen_right=(0,-1,0)`）が二重回転になり、横画面で左右軸が奥行き軸に潰れていた（右矢印→右へ傾けると逆/別方向へ動く）。画面座標系をそのまま使うよう修正し、全10作品の左右操作を総点検。
- **丸太バランスは「左/右」1本の3D矢印＋色付き大文字**：v4の川面・上空の複数矢印を撤去し、`live_coach.gd` の丸太キューを左右（ロール）補正のみに限定。カメラ空間の大型3D矢印（左/右のみ）＋黒縁＋段階色の大文字「左!! / 右!!」（英語 LEFT!! / RIGHT!!）。緑=安定・黄=警告・赤=危険。中央でバランス時は非表示。
- **3D矢印に黒縁（アウトライン）**：全ゲームの矢印メッシュ（シャフト＋矢尻）に、法線方向へ膨張させた黒・裏面カリングの反転ハル（`outline_mat`）を追加し、背景を問わず立体感と視認性を向上。
- **全10作品のルール・遊び方（日英）**：`catalog.gd` に目的／操作／クリア条件／失敗条件を追加。ホーム「遊び方・ルール（全10ゲーム）」→一覧→各ゲームのルール画面、キャリブレーション画面の短いルールカード＋「？ ルール」ボタン、一時停止画面の「遊び方・ルール」から確認可能。フォント `TiltUIJP.otf` を新字形込みで再サブセット。
- **難易度・物理は不変**：水こぼれ・迷路物理・丸太物理の定数は変更なし。
- テスト **1866件** 全PASS（`tests/test_v6.gd` 207件を新規追加、既存テストはv6仕様へ更新）。プレビュー：`tests/render_v6_preview.gd`。

## v7 PRO ¥200・2人通信対戦・Tセット総仕上げ（2026-12-19 feat/v7-pro-versus-tset）

- **無料4本＋PRO ¥200（買い切り）構成**：無料は縦画面2本（`maze` 重力迷路・`glass` グラス運び）と横画面2本（`log` 丸太バランス・`surf` 巨大波サーフィン）。PRO（`jp.signlink.Tiltotil.pro`・¥200 買い切り）で残り6本（`ski` `pan` `tower` / `bird` `space` `sky`）＋2人通信対戦を解放。未購入時はカード・対戦ボタンにロックアイコン＋`PRO` バッジを表示し、タップで PRO 購入モーダル（特典一覧・¥200・購入・購入を復元）を開く。
  - `scripts/pro_store.gd`: StoreKit（Godot iOS `InAppStore` シングルトン）接続層＋ローカル永続化（`Settings` の `pro_owned`）。テスト・デスクトップでは注入可能なモックバックエンドで idle → purchasing → owned / cancelled / failed / unavailable、restore → owned / not_found、pending（非同期 StoreKit）→ complete を全遷移検証。
- **2台で遊べるリアルタイム2人通信対戦（QR＋ルーム）**：
  - `scripts/versus_protocol.gd`: ルームコード（6文字・紛らわしい文字なし）・QRペイロード `tiltotil://versus?room=<CODE>`・ホスト/ゲストのセッション状態機械（待機→種目選択→準備完了→3秒カウントダウン→同時スタート→進捗交換→勝敗→再戦、退出不戦勝）。
  - `scripts/versus_transport.gd`: 実通信は Supabase `games-realtime` プロジェクトの Realtime（Phoenix channels over WebSocket、broadcast＋presence のみ、SHOOTOUT 4 等と同じ実績構成、wss://…/realtime/v1/websocket?apikey=…&vsn=1.0.0、heartbeat・再接続・phx_close 再join）。headless テスト用に `LoopbackBroker`/`LoopbackTransport`。`tools/versus_live_smoke.gd` で実 Supabase 上の2クライアント握手（join→paired→select→ready→countdown）を確認済み。
  - `scripts/qr_code.gd`: 外部プラグインなしの QR エンコーダ（byte モード・ECC L・v1〜v4）。`tiltotil://versus?room=XXXXXX` は 25×25 の実 QR としてロビーに表示（OpenCV でデコード一致を確認済み）。
  - `scripts/versus_controller.gd`: 対戦ロビー（「QRコードで対戦（QR表示／QR読み取り・コード入力）」と「ルームで対戦（ルーム作成／ルームコード参加）」）、ホスト待機（コード＋QR）、参加画面（コード/QR内容入力）、ホスト種目選択（全10ゲーム）、準備完了、カウントダウン（既存のキャリブレーション画面を再利用）、対戦中HUD（コンパクトな対戦バー：あなた/相手のスコア・生存時間・状態・進捗バー）、相手結果待ち、リザルト（勝敗・両者の記録・再戦・シェア）、2人対戦ルール画面。
- **Tセット17項目**：起動オープニング（演出OFFで短縮/スキップ）、ホーム（縦横セクション維持・無料/PROバッジ・対戦導線・ルール導線・シェア）、設定（各主要画面から開ける）、遊び方（全10ゲーム＋2人対戦ルール）、プライバシーポリシー（アプリ内画面＋`docs/privacy.html` 外部URL）、スタートボタン、BGM（ON/OFF・音量）、バイブ（振動）、効果音（ON/OFF・音量）、多言語（日英）、文字サイズ（標準／大／特大・全UIへ即時反映）、プロモード（購入・復元・案内）、演出オンオフ（全作品のパーティクル/演出を停止＋起動演出スキップ）、戻る・設定ボタン（各主要画面）、シェア（ホーム/リザルト/対戦リザルト）、ホーム導線、問い合わせ `t.maks.ts@gmail.com`（タップでコピー＋メール起動）。
- フォント `TiltUIJP.otf` を再サブセット（453→541 codepoints）。Android プリセットの internet 権限を有効化（対戦通信用）。
- テスト **2097件 全PASS**（新規 `tests/test_v7.gd` 230件。既存12スイートは v7 仕様に合わせ `test_all.gd` の起動オープニング確認のみ更新）。プレビュー：`tests/render_v7_preview.gd`（25枚）。

## v8 迷路コース変化・黒縁修正・12言語・UI刷新（2026-12-19 feat/v8-maze-courses-12lang-rich-ui）

- **重力迷路：毎回コース変化＋必ず穴・崖を通る**：`scripts/maze_layout.gd` に厳選コース `COURSE_SEEDS`（8コース、`COURSE_COUNT=8`）を追加。`MazeLayout.next_course_seed()` が連続で同じコースにならないよう切り替え、`main.start_game()` が迷路のたびに次コースを読み込む（2人対戦はセッション seed から両者が同じコースを選ぶ）。
  - 全コース（および通常生成の200シード）で、スタート→ゴール最短経路（正規ルート）上に **「落とし穴のすぐ脇を通る区間」**（`path_pit_cells` / `hole_beside_path`、`hole_lane_width` ≥ ボール直径+0.15）と **「壁なし崖のすぐ横を通る区間」**（`path_cliff_cells` / `cliff_beside_path`、`cliff_lane_width` ≥ ボール直径+0.50）がどちらも含まれることを `path_has_required_hazards()` で保証。条件を満たさない seed はループ開口を追加して再配置。
  - 8コースすべて、ネイティブ物理の参照パイロットで35秒以内にクリア（13.68〜18.40秒）。ボール物理定数（v5チューナー値）は不変。
- **3D矢印の黒縁を根本修正**：`scripts/guide_arrow_3d.gd` の法線膨張（grow）反転ハルを廃止。矢印専用の連続7頂点シルエット（シャフト＋矢尻が1枚の多角形）を押し出した閉じたメッシュと、同じシルエットを均一マージン（`OUTLINE_MARGIN=0.075`）で外側へオフセットした **閉じた黒フレームメッシュ**（前面・背面・内外壁）の2層に刷新。両メッシュとも watertight（辺の共有数テスト）で、正面・斜め・左右どの角度でも角が割れず均一な黒縁。板厚を薄くして斜め視点でも黒縁がズレて見えないようにした。ログの「右!! / 左!!」3Dラベルも同じフォールバックフォントチェーンで12言語表示。
- **12言語対応**：`scripts/i18n.gd` + `scripts/i18n_data.gd`（328キー×10言語、`assets/i18n/*.json` から `tools/build_i18n_data.py` で生成）。`ja / en / ko / zh-Hans / zh-Hant / es / fr / de / pt / vi / id / th` を設定の言語ドロップダウン（12言語・母語表記）から切替。ホーム・ルール・PRO・対戦・設定・リザルト・一時停止・キャリブレーション・ログの右!!/左!! まで全UIとカタログ（10ゲームの名前・説明・ガイド・ルール）を翻訳。
  - フォントは `assets/fonts/TiltUIJP.otf` を主に、`TiltUIFallbackCJK.otf`（Noto Sans CJK KR サブセット：韓国語・簡体/繁体中国語・追加CJK）と `TiltUIFallbackThai.otf`（TLWG Loma サブセット：タイ語）を `FontVariation.fallbacks` に連結（`tools/subset_intl_fonts.py` でUI文字列から自動サブセット）。全翻訳・全12言語の主要画面で豆腐文字ゼロを自動テスト。
- **UIリッチ化**：`scripts/rich_ui.gd` / `scripts/rich_panel.gd` / `scripts/celebrate_fx.gd` を追加。ガラス調のグラデーション光沢・アクセントの光る縁・奥行きシャドウ・上端ハイライトを持つパネルと、押し心地のある立体ボタン（ハイライト＋下ベベル＋シャドウ）へ刷新。
  - ホーム：ブランドロゴ風ヘッダー（光彩アウトラインの TILTOTIL!!）、タグラインのガラスチップ、色分けセクションバナー、左アクセントバー付きカード＋光沢。
  - ゲーム中HUD・VSバー：ネオングラスの RichPanel、太い光沢プログレスバー。
  - 一時停止・キャリブレーション・リザルト：ヒーローパネル、あそびかたカード、クリア時の華やかな `CelebrateFx`（放射光＋紙吹雪風ドット、演出OFFで無効）＋NEW BEST ゴールドバッジ。
  - PROモーダル：ゴールドのヒーローパネル＋特典カード＋光沢ボタン。対戦ロビー/QR/結果もガラス・ゴールドパネルに統一。背景のグラデーションとグローも強化。
- **維持**：ゲームプレイ物理定数・丸太の左右判定・迷路のv5チューナー初期値・Tセット17項目・PRO ¥200 買い切り・2人対戦（QR/ルーム）。
- テスト **2213件 全PASS**（新規 `tests/test_v8.gd` 96件：コース切替・穴/崖通過検証・物理パイロット8コース・12言語表と全訳グリフ・言語切替・矢印メッシュwatertight/均一マージン・Rich UI）。プレビュー：`tests/render_v8_preview.gd`（44枚、`downloads/tiltotil-v8-preview/`）。

## v9 安定メーター・鳥飛行ジャイロ改善・iOS共有シート（2026-12-20 feat/v9-stability-meter-and-bird-gyro）

- **ゲーム中「安定メーター」新設（時間バーとは別パネル）**：`scripts/stability_meter.gd`。丸太バランスのWebシミュレーター（`docs/maze-tuner/` の🪵丸太）と同じ、緑（安全）/黄（注意）/赤（危険）の3ゾーンバー＋白い針＋状態ピル（●安全・●注意・●危険）。しきい値は `live_coach` と同じ 0.68 / 0.86。HUDの時間カードの右隣（横画面ゲーム）または真下（縦画面ゲーム）に配置し、時間バーと重ならない。`main.stability_danger()` が各ゲームの既存リスク値（log/glass/pan/tower は `balance_sim.danger`、surf/ski は `glide_sim.danger`、bird/space は `flight_sim.danger`、sky は境界＋パラシュート開傘後の着地点ずれ）を 0〜1 に正規化。**搭載9ゲーム**：丸太バランス・グラス運び・フライパン・人間タワー・巨大波サーフィン・雪山スキー・鳥の自由飛行・宇宙飛行・スカイダイビング。**重力迷路のみ非搭載**（バランス/危険ゲージの概念がなく、傾きは鉄球の動き自体が示すため）。特大文字・縦横・幅広/縦長画面でもHUD・一時停止ボタンと非重複。ラベルは12言語（`安定メーター / Stability`、`安全 / Safe`、`注意 / Caution`、`危険 / Danger`）で豆腐ゼロ。
- **丸太バランスの木目と危険フィードバック**：`scripts/balance_visual.gd`。丸太の樹皮・年輪を暖かい木目色に調整し、長手方向の木目ストリークを8本追加。手前端の年輪キャップにWeb版と同じ**緑の安全帯＋左右の赤い落下アーク＋白い中央ティック**、外周に**危険度連動リング**（緑→黄→赤、危険時は赤で脈動）を追加。危険時は水しぶきパーティクルも増える。
- **鳥の自由飛行（bird）ジャイロ反応改善**：原因は (1) 入力が全ゲーム共通の16°フルスケールで、楽な部分傾き（例5〜8°）では出力が0.3〜0.5しか出ない、(2) `flight_sim.bird_tick()` の姿勢応答が遅く（bank 0.85rad/時定数4.8、pitch 0.44rad/3.8）、t=0.4 の傾きでは1秒で横速度約1.8m/s・0.8秒で上昇約0.85m/sしか出ない、(3) バンク時に `lift*cos(bank)` で最大約50%の揚力を失い旋回中に沈む、の3点。対策として `motion.gd` に**bird専用プロファイル（フルスケール13°、感度設定はユーザー値をそのまま適用）**を追加し、`bird_tick()` を強化（BANK_MAX 1.05 / PITCH_MAX 0.58、応答 8.0 / 6.5、旋回G 1.15、横減衰0.80、横速度上限11、揚力傾斜3.4・上限1.9、バンク揚力損失0.22）。t=0.4 で1秒後 約3.05m/s（約1.7倍）、上昇は0.8秒で約2.1m/s（約2.5倍）に改善。8°傾きの合成出力は0.62（旧0.50→約1.24倍）。既存の参照パイロットは35秒クリア・リング数14〜17（旧12〜15）で全勝。
- **iOS共有シート（UIActivityViewController）対応**：`tools/ios_storekit/TiltotilStoreKit.swift`（CIで `dummy.swift` に埋め込み済み）に共有シート処理を追加。`scripts/share_bridge.gd` が `user://tiltotil_storekit/share_req_<seq>.json` を書き、Swiftがメインスレッドで最前面の `UIViewController` から `UIActivityViewController` を提示（`popoverPresentationController` を設定しiPadでもクラッシュしない）。`share_presented / share_closed / share_error` を `share_events.jsonl` で返す。`main.share_text()` がホーム・リザルト・対戦リザルト・**設定の「シェア」ボタン（新設）**の共通導線：常にクリップボードへコピーしつつ、Swiftブリッジが生きていれば共有シートを開き「共有シートを開いています…」を表示。開けない環境（デスクトップ等）や失敗時は「シェア文をコピーしました…」のトースト＋既存ラベルで通知。トーストは画面中央上に3秒表示し、`share_closed` で消える。
- テスト **2465件 全PASS**（新規 `tests/test_v9.gd` 207件：メーター単体・9ゲーム配置/状態・特大文字/幅広/縦長レイアウト・12言語グリフ・bird入力プロファイル/飛行応答・共有ブリッジ/フォールバック/各シェア導線・Swiftソース検査）。プレビュー：`tests/render_v9_preview.gd`（24枚、`downloads/tiltotil-v9-preview/`）。

## v10 全10ステージ無料化・PROルームモードQR化（2026-12-21 feat/v10-free-all-stages-pro-room-qr）

- **無料モード：全10ステージを開放**：1人プレイの全10ゲーム（縦画面5・横画面5）を未購入でも無料で遊べるように変更。`scripts/pro_store.gd` の `PRO_GAME_IDS` を空、`FREE_GAME_IDS` を全10ゲームに変更し（`all_games_free()` / `pro_unlocks_room_mode()` を追加）、`main.gd` の `game_locked()` は常に false。ゲームカードは全10枚が「無料 / FREE」バッジのみ（PROバッジ・ロックアイコンなし）で、タップで直接キャリブレーションへ進む。セクション見出し（各5ゲームすべて無料）、フッター（全10ステージ無料・PROでルーム対戦（QR））、PROバナー、シェア文も新仕様に更新。
- **有料PRO（買い切り ¥200 / `jp.signlink.Tiltotil.pro`）：ルームモード（QRコード付き2人対戦）**：ホームの「ルームモード（2人対戦・QR）  PRO」ボタン、`on_versus_pressed` / `open_versus_lobby` / `versus.open_lobby` / `create_room` / `join_room` のすべてで未購入時は PRO 購入モーダル（StoreKit 2・¥200・購入・復元）へ誘導。購入後はロビー（QRコードで対戦：ルーム作成してQR表示／QRを読み取る・コード入力、ルームで対戦：ルーム作成／ルームコードで参加）→ホスト待機（6文字コード＋25×25 QR、`tiltotil://versus?room=<CODE>`）→ゲスト参加→全10ゲームから種目選択→準備完了→対戦、がそのまま利用可能。未購入のまま「戻る」を押したときモーダルが再表示されループする問題も修正（`close_pro_modal` は未購入ならホームへ）。
- **12言語の文言整合**：旧「無料4本＋PRO6本」「残り6ゲーム」系の i18n キー15件を削除し、新キー15件（core 12・settings_qa 2・versus 1）を10言語ぶん追加して `scripts/i18n_data.gd` を再生成（333キー×10言語）。ホーム・PROモーダル・設定PROカード・ルームモードロビー・2人対戦ルール・シェア文の全12言語で新仕様の文言＋豆腐文字ゼロをテストで検証。新文言の字形を含むよう `assets/fonts/TiltUIJP.otf`（Noto Sans JP）と `TiltUIFallbackCJK.otf` / `TiltUIFallbackThai.otf` を再サブセット。
- **テスト 2567件 全PASS（17スイート）**：新規 `tests/test_v10.gd` 83件（全10ステージ無料モデル・ホーム全カード無料＋ロックなし＋全10カード直接キャリブレーション・未購入PROゲート／購入／復元・購入後のQRルーム作成/QRテクスチャ/QR内容参加/ルームコード対戦・12言語i18n整合と全画面表示）。`tests/test_v7.gd` を v10 仕様へ更新（230→249件）。`tests/run.sh` に test_v10 を追加。プレビュー：`tests/render_v10_preview.gd`（19枚、`downloads/tiltotil-v10-preview/`）。
