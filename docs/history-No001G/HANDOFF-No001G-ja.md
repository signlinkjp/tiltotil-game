# No.001-G 次担当への引継ぎ
- 最新ソース: Tilt-No001G/project.godot、Godot 4.8 stable、GL Compatibility。通常/内部QA preset 4本、0.0.7 build7。No.001-Fの既存565テスト＋G114＝679合格。
- 内部QAのみ、Tセットに「実機検証（内部版）」追加。四方向補正を縦横個別で適用。通常版はQA機能非起動。4 PCK起動・feature確認済み。PCKはインストールできない。
- 実機初回ビルドは停止中。Android公式テンプレート、JDK設定、Android SDK、デバッグ署名の不足が実際のdebug exportエラー。macOS/XcodeがなくiOSはゲートで停止。GitHubの対象名検索も該当なし。署名・初回インストール・TestFlightなし。
- 最優先: QA用Mac/Androidビルド環境と承認済みQA ID・Team IDを確保→tools/build_device_qa.py→実機へ開発ビルドを配布→両OS四方向確認→10本すべて計測→JSON/画像を元に改善。docs/DEVICE-CHECKLIST-No001G-ja.md。
- docs/packs-No001Gは検証済みゲームコンテンツ4種。docs/previews-No001Gは通常20＋QA5画面（PCソフトウェア描画。QA成功は合成姿勢の表示検証）。
- 正式名/アイコンは未決定。QA用仮称と別IDのみ。正式ストア提出はユーザーと合意してから。ユーザーの既存アプリ、GitHub、ストア、署名を上書きしない。
