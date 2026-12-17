# TILTOTIL!! iOS 整備メモ（No.001-H / 2026-12-18）

## 確定値

| 項目 | 値 |
|---|---|
| App 名（表示） | `TILTOTIL!!` |
| Bundle ID | `jp.signlink.Tiltotil` |
| Team ID | `TGBNH8WJV6` |
| version / build | `1.0` / `8` |
| Godot | `4.8.stable.official.6b1d9928d`（GL Compatibility / 540x960 / orientation=6） |
| 配布プロファイル | `TILTOTIL App Store CI`（IOS_APP_STORE / ACTIVE / 2027-12-02 まで / UUID `7c8c4bea-8cdc-4057-8366-736d14c16717`） |
| 署名 | Apple Distribution `9NQH4S4YRU`（既存1枚。新規証明書は作らない） |
| アイコン | `assets/branding/TILTOTIL-icon-1024.png`（1024×1024 / RGB / 不透明） |

## iOS 固有の設定

- `project.godot` の `[rendering]` に `textures/vram_compression/import_etc2_astc=true` を追加。iOS エクスポートで ETC2/ASTC が必須のため（無いと `ETC2/ASTC texture compression is required for iOS export` で停止）。
- 生成される Xcode プロジェクト: `TILTOTIL.xcodeproj` / scheme `TILTOTIL` / `PRODUCT_NAME=TILTOTIL` / 表示名 `TILTOTIL!!` / deployment target 15.0 / `PrivacyInfo.xcprivacy` 同梱。
- 生成 Info.plist のカメラ・マイク・写真の利用目的が空文字のまま（今回のゲームでは未使用）。App Store 本審査の前に削除か文言記入を検討。

## ワークフロー（手動実行のみ）

`.github/workflows/ios-testflight.yml`（このファイルのコピー元は `docs/ios-testflight.yml`）

1. Godot 4.8 stable（runner の arch に合わせて arm64 / x86_64）＋公式 iOS エクスポートテンプレートを取得
2. `tools/prepare_testflight.py` で Xcode プロジェクトを生成（`--check-only` でソース確認、ETC2/ASTC 行の有無も確認）
3. 既存 Apple Distribution 証明書＋`TILTOTIL App Store CI` で手動署名 → archive → IPA
4. `upload=yes` のときだけ `altool` で TestFlight 内部へアップロード（App Store 本審査提出はしない）

必要な Secrets（8項目）
`APP_STORE_CONNECT_KEY_ID` / `APP_STORE_CONNECT_ISSUER_ID` / `APP_STORE_CONNECT_PRIVATE_KEY` / `IOS_TEAM_ID` / `IOS_DIST_CERT_P12_BASE64` / `IOS_DIST_CERT_PASSWORD` / `IOS_PROVISIONING_PROFILE_NAME`（`TILTOTIL App Store CI`）/ `IOS_PROVISIONING_PROFILE_BASE64`

## 残作業

1. App Store Connect でアプリ本体を作成（プラットフォーム iOS / 名前 `TILTOTIL!!` / 日本語 / Bundle ID `jp.signlink.Tiltotil` / SKU 例 `TILTOTIL001`）
2. Actions「TILTOTIL iOS TestFlight (internal)」を signing=manual・upload=yes で実行
3. 処理完了後、TestFlight の内部テスターグループへ追加
