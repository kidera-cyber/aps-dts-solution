# 引き継ぎ資料（M1〜M10 完了時点）

最終更新: 2026-12-22

## 現在の状態

- ブランチ: `ui-renewal`（main `adb5125` から分岐、push 未）
- 本番 `/index.html`: **無変更**
- 本番 GAS/スプレッドシート/API Key: **無変更**
- リニューアル版: `renewal/index.html`（単一HTML、約3,300行）
- ドキュメント: `docs/` 配下に7本（MASTER_PLAN, DESIGN_SYSTEM, FUNCTION_MAPPING, DEVELOPMENT_STATUS, REGRESSION_TEST_REPORT, HANDOVER, PRODUCTION_BRIDGE）

## ローカルでの確認手順

```bash
cd /Users/2ka3kidera/Documents/GitHub/aps-dts-solution && python3 -m http.server 8779
```
→ ブラウザで `http://localhost:8779/renewal/` を開く

- 右上「サンプル投入」でデモデータ（10件）が入る
- システム設定ページ → 「回帰テストを実行」で PART I の 21ケース実行
- 印刷プレビューは月次レポートで `window.print()` 対応済

## 本番公開の手順（ユーザー承認後）

GitHub Pages は `main` の `/` を公開しているため、`renewal/` を main にマージするだけで `https://kidera-cyber.github.io/aps-dts-solution/renewal/` で公開される。

```bash
# 1. 差分確認
git diff main..ui-renewal --stat

# 2. 本番 index.html が変更されていないこと確認
git diff main -- index.html   # 空であること

# 3. PR作成（オプション）
git push origin ui-renewal
gh pr create --title "feat: /renewal preview app (PRM-aligned UI)" --body "..."

# 4. 承認後マージ
gh pr merge --squash
```

### ロールバック

`docs/PRODUCTION_BRIDGE.md` の「4. ロールバック手順」参照。

## 本番モードへの切替（ユーザー承認後）

現状 `PREVIEW_MODE = true` で `apsPreview.*` ストレージを使用。
本番切替は：

```js
// renewal/index.html の頭
const PREVIEW_MODE = false;
const PREVIEW_PREFIX = 'apsLocal.';
```

これだけでデータキー互換のまま本番 localStorage に乗る。
GAS同期の実装は `docs/PRODUCTION_BRIDGE.md` の「2.3 既存API接続仕様」参照。

## 既知の制約

- PDF 取込は PDF.js (CDN) を使用。オフライン時はテキスト貼付モードへフォールバック
- ベンダー別パーサ（PLEX/Guidable/HRDomain）は汎用パーサ＋ベンダー検出として実装。本番のベンダー固有の詳細フィールド抽出ロジック（400行超）は未移植。必要になれば `/index.html` の `parseInvoiceText` 系から追加移植可能
- 自動クラウド同期・リアルタイム更新は本番モード切替後に実装

## 停止条件（原則違反時のみ）

- 本番データ書込/削除/上書き
- 既存API仕様変更
- スプレッドシート構造変更
- 既存機能廃止
- 本番公開への反映
- PRM側の変更
- 重大データ消失/セキュリティリスク
- 課金・認証を要する外部サービスへの新規接続
