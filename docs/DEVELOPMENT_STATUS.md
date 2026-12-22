# 開発ステータス

- 現在ブランチ: `ui-renewal`（main `adb5125` から分岐、push 未）
- 本番 `index.html`: **無変更**
- 本番 API/GAS/スプレッドシート: **無変更**

## 完了

- [x] Phase 1 現状調査（PRM 発見・デザイントークン把握）
- [x] `ui-renewal` ブランチ作成（ローカルのみ）
- [x] docs/MASTER_PLAN.md
- [x] docs/DESIGN_SYSTEM.md
- [x] docs/FUNCTION_MAPPING.md
- [x] docs/DEVELOPMENT_STATUS.md
- [x] docs/REGRESSION_TEST_REPORT.md（骨格）
- [x] docs/HANDOVER.md
- [ ] M2 renewal/index.html 共通基盤
- [ ] M3-M8 各画面
- [ ] M9 回帰テスト
- [ ] M10 公開候補報告（**承認待ち**）

## 進行中

M2 共通基盤実装中（`renewal/index.html` の初版）

## 次セッション開始時の手順

1. `cd /Users/2ka3kidera/Documents/GitHub/aps-dts-solution`
2. `git checkout ui-renewal`
3. 本ドキュメントを読み直す
4. `renewal/index.html` の最新状態を確認
5. 未完了の M を順番に消化
6. コミットメッセージは `feat(renewal): M<n> <概要>` 形式

## 既存コード参照ポイント

- `index.html`（本番、無変更）: 既存ロジックの参照元として読む
- `/Users/2ka3kidera/Desktop/pal-recruit-manager/app/src/app/globals.css`: デザイントークン原本（PRM、無変更）
- `/Users/2ka3kidera/Desktop/pal-recruit-manager/docs/screenshots/dashboard_v3/改修後_1440px.jpg`: PRM ダッシュボード参考画像

## プレビュー運用

- ローカル確認: `cd aps-dts-solution && python3 -m http.server 8000` → `http://localhost:8000/renewal/`
- **本番GASは呼ばない設定** (`PREVIEW_MODE = true`)
- ストレージは `apsPreview.*` namespace
- プレビュー用サンプルデータを bundle（初回ロード時にゼロ件なら seed、以後は手動操作）

## 停止条件に該当した場合の連絡

いずれかに該当したらその時点で停止し、ユーザーに確認:
- 本番データへの書込/削除/上書きが必要
- 既存API仕様変更が不可避
- スプレッドシート構造変更
- 既存機能廃止が不可避
- 本番公開への反映
- PRM 側の変更
- 重大データ消失/セキュリティリスク
- 課金/認証が必要な外部サービス
