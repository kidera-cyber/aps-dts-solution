# 採用管理APS — 保守・引継ぎガイド

> **ステータス**: 正式運用中（V7.6 最終リリース、2026-12-24 本番反映完了）
> **本番 URL**: https://kidera-cyber.github.io/aps-dts-solution/
> **GAS WebApp バージョン**: 18（2026-12-24 19:55:10 デプロイ、URL 維持）
> **GAS API 応答**: `APS API v4.1 (V7.6: 5-array) running`
> **本書の目的**: 別 PC / 別エンジニア / 別 AI エージェント でも保守できる状態にするための情報集約

本ドキュメントは認証情報を含みません。認証情報は Apps Script エディタ内および担当者ローカルにのみ存在します。

---

## 1. システム構成

| レイヤ | 実装 | 配置 |
|---|---|---|
| フロントエンド | 単一 HTML SPA (`index.html`) | GitHub Pages: https://kidera-cyber.github.io/aps-dts-solution/ |
| プレビュー | `renewal/index.html` (PREVIEW_MODE=true, `apsPreview.*` namespace) | 同上 `/renewal/` |
| 本番候補ビルド | `renewal-prod/index.html` (PREVIEW_MODE=false) | `.gitignore` 対象、ローカル生成 |
| バックエンド API | Google Apps Script (WebApp, doPost) | Google Cloud 側 |
| ストレージ | Google Spreadsheet `DTS採用管理APS_共有DB` の `APS_SHARED_DATA` シート | Google Drive 共有ドライブ |
| 履歴書 | Google Drive フォルダ `DTS_APS_履歴書` | Google Drive |

### データフロー

```
Browser localStorage (apsLocal.*)
  ↕ [save/load] 
Browser CLOUD_ADAPTER.callCloud(POST, Content-Type: text/plain)
  ↕
GAS doPost → loadData/saveData/uploadResume
  ↕
Spreadsheet `APS_SHARED_DATA` (key/json/updatedAt 3列、全データ型を汎用 key-value で格納)
Drive `DTS_APS_履歴書` (履歴書 PDF)
```

---

## 2. フロントエンドと GAS の連携仕様

### HTTP リクエスト

```
POST {GAS_WebApp_URL}
Content-Type: text/plain;charset=utf-8

{
  "key": "{API_KEY}",
  "action": "ping" | "diagnose" | "load" | "save" | "uploadResume" | "cleanup",
  "payload": {...}
}
```

`text/plain` は CORS preflight 回避の意図。

### アクション別仕様

| action | payload | 成功レスポンス |
|---|---|---|
| `ping` | `{}` | `{ ok:true, message:"接続成功", savedAt }` |
| `diagnose` | `{}` | `{ ok:true, checks:[...] }` — スプレッドシート接続・シート存在・行数・各キーの行数・書込権限・履歴書フォルダ |
| `load` | `{}` | `{ ok:true, data:{ candidates, plans, mediaCosts, mediaCommitPlans, halfYearMediaTargets }, savedAt }` |
| `save` | 上記 5 配列 | `{ ok:true, savedAt, cleanedDuplicates }` |
| `uploadResume` | `{ applicantName, originalName, mimeType, size, dataBase64 }` | `{ ok:true, resume:{ fileName, url, fileId, uploadedAt } }` |
| `cleanup` | `{}` | `{ ok:true, cleaned }` — 古い updatedAt の重複を削除 |

### 失敗レスポンス

```
{ "ok": false, "error": "{日本語メッセージ}" }
```

クライアント側 `CLOUD_ADAPTER.callCloud` は `ok:false` を必ず例外化。

---

## 3. スプレッドシート構造

**Spreadsheet**: `DTS採用管理APS_共有DB`（Google Drive 共有ドライブ）
**Sheet**: `APS_SHARED_DATA`（データ格納先。他にレガシー保持用シートあり、触らないこと）

| 列 | 内容 |
|---|---|
| A: `key` | データ型キー（例: `candidates|0000/0003`, `plans`, `mediaCosts`, `mediaCommitPlans`, `halfYearMediaTargets`） |
| B: `json` | JSON シリアライズしたデータ本体（Array または Object） |
| C: `updatedAt` | ISO 日時文字列（`yyyy/MM/dd HH:mm:ss`） |

### キー命名規則

- 48KB を超えるデータは `|<index>/<count>` 形式でチャンク分割（例: `candidates|0000/0003`）
- 48KB 以下のデータは単一行（例: `plans`, `mediaCosts`）

### データ型対応表（V7.6 時点）

| key | 型 | 典型件数 |
|---|---|---:|
| `candidates` | Array | 197件（チャンク3分割） |
| `plans` | Array | 2件（単一行） |
| `mediaCosts` | Array | 20件（単一行） |
| `mediaCommitPlans` | Array | 88件（単一行） |
| `halfYearMediaTargets` | **Object**（`{periodStart, periodEnd, targets:{}}`） | 5媒体 |

---

## 4. ストレージキー（localStorage）

| 用途 | 本番 (`index.html`) | プレビュー (`renewal/`) |
|---|---|---|
| 応募者 | `apsLocal.candidates.v2` | `apsPreview.candidates.v2` |
| 計画 | `apsLocal.plans.v2` | `apsPreview.plans.v2` |
| 媒体費用 | `apsLocal.mediaCosts.v1` | `apsPreview.mediaCosts.v1` |
| 媒体コミット | `apsLocal.mediaCommitPlans.v1` | `apsPreview.mediaCommitPlans.v1` |
| 半期目標 | `apsLocal.halfYearMediaTargets.v1` | `apsPreview.halfYearMediaTargets.v1` |
| GAS WebApp URL | `aps_api_url` | 同上 |
| GAS API Key | `aps_api_key` | 同上 |
| 同期状態 | `apsLocal.dirty.v1` / `apsLocal.lastSync.v1` | 同上 |

---

## 5. 採用費用の計算方法

### 集計の原則

- 期間フィルターは `costMonth`（計上月）基準
- 同一請求書番号・同一月の重複は `getInvoiceSignatureKeys()` によるシグネチャで除外
- `getMediaMonthlyCost()` が 0 を返す行は `seen` セットに登録しない（V7.2/V7.5 修正の核心）
- 「実績」「予定」は `isActualYm()` で判定（計上月 ≤ 今日の月 → 実績）

### 主要アグリゲータ

| 関数 | 用途 | 配置 |
|---|---|---|
| `computeMonthCosts(list, ym)` | 単月の listing/success/other/ad/fee を算出 | 採用分析月次推移 |
| `getMediaMonthlyCost(m, ym)` | 単一行×単一月の基本コスト | 他関数の内部 |
| `getPeriodCostBreakdown(periodStart, periodEnd, opts)` | 期間ブレイクダウン（実績 vs 予定、媒体別） | 採用費用管理 / 媒体 ROI |
| `v71BuildCostAgg(months, filters)` | 採用費用管理画面専用のフィルター対応集計 | 採用費用管理 KPI |
| `v71MediaROI(months, mediaSet)` | 媒体別 ROI（応募・面接・内定承諾・入社と費用の対応） | 採用費用管理 媒体表 |

### 既知の集計規則

- 2026-07〜2026-12 の 20 明細税抜合計 = ¥8,710,000（期間内）
- 2027-01 計上分（¥1,000,000）は期間外
- 全 20 明細 税抜合計 = ¥9,710,000
- 2026-12 単月 = ¥1,250,000
- 内訳: PLEX 成功報酬 ¥8,000,000 ／ PLEX月額利用 ¥300,000 ／ Indeed ¥660,000 ／ Guidable ¥750,000

---

## 6. CSV・請求書の取込方法

### CSV 取込

- データ管理画面の「CSV取込」で以下 3 種を対応:
  - 応募者 CSV（UTF-8、header: `id,応募日,氏名,媒体,職種,...`）
  - 計画 CSV
  - 媒体費用 CSV（header: `id,費用タイプ,媒体,求人タイトル,対象者,経路,計上月,請求日,支払期日,請求書番号,掲載金額,その他,税抜,税額,税込,費用種別,メモ`）

- CRLF セーフ（`\r` ストリップ対応）
- 取込モード: 「追加取込」（既存残しつつ追加） / 「全上書き」
- 取込後は自動的に `saveLocal()` + `cloudReload() / cloudSave()` 相当のフローが走る（dirty フラグ / lastSync 更新）

### PDF 取込（請求書）

- データ管理画面の「請求書PDF取込」で pdf.js を使った OCR 類似パース
- PLEX / Indeed / Guidable の請求書フォーマットに対応
- 抽出失敗時は CSV にフォールバック可能

---

## 7. バックアップ方法

### 定期バックアップ（推奨: 月次）

1. **スプレッドシート**: Google Drive で `DTS採用管理APS_共有DB` を「コピーを作成」
   - 命名例: `DTS採用管理APS_共有DB_backup_YYYY-MM-DD`
2. **GAS ソース**: Apps Script エディタで「デプロイ > デプロイを管理 > バージョン履歴」にタグ付け
3. **フロントエンド**: git タグ（既に実装、`v6-cutover-*`）

### オンデマンドバックアップ（本番変更前）

1. 上記 1〜3 を実施
2. localStorage の全 5 配列を JSON エクスポート：APS 設定画面「JSON 出力」ボタン、または `aps_full_backup_*.json` 生成スクリプト

### 既存のタグ/バックアップ

- git タグ: `v6-pre-cutover-20261224-154745` などが各 cutover 時点に自動付与
- `index.html.pre-v6-backup.*` の過去 8 スナップショットがリポジトリ内に保持

---

## 8. 障害時の対応

### 症状: 「Apps Script WebアプリURLとAPI Keyを設定してください」

- 設定画面でURL/Keyが未入力 → 入力して「接続テスト」

### 症状: cloudReload で 404 / 403 / 401

- 404: WebApp URL が無効（再デプロイ後に URL が変わった可能性）→ Apps Script エディタで最新 URL を取得
- 403/401: Apps Script の実行権限がない → Apps Script エディタで該当関数を手動実行し OAuth 承認

### 症状: 保存操作後に数値が変わらない

1. 設定画面「クラウドから再読込（安全）」を実行
2. ダメなら「ローカルをクラウドへ保存」で手動同期
3. それでも不一致なら「ローカル vs クラウド 比較」で差分確認

### 症状: 採用費用の集計が合わない

1. V7.5 修正を確認（コミット `d540d2a`）: `v71BuildCostAgg` と `v71MediaROI` の seen-poisoning バグ修正
2. 期間フィルターを確認（「全期間」vs「直近6ヶ月」で値が変わる）
3. `getPeriodCostBreakdown` と `v71BuildCostAgg` の値が一致するか確認

---

## 9. ロールバック方法

### フロントエンド

```bash
# 事前タグ一覧
git tag -l 'v6-pre-cutover-*' | tail -5

# 即時ロールバック（直前の cutover 前に戻す）
bash scripts/cutover-v6-rollback.sh
```

### GAS

- Apps Script エディタ > 「デプロイを管理」 > バージョン履歴 から旧バージョンを「再デプロイ」
- URL は変わらない

### データ

- バックアップしたスプレッドシートを「APS_SHARED_DATA」にリネームして置き換え
- 個別の 1 配列のみ戻す場合は、バックアップシートの該当 key 行をコピー → 本番シートに貼り付け

---

## 10. 別 PC への引継ぎ方法

### 新しい担当者のセットアップ

1. 本番 URL https://kidera-cyber.github.io/aps-dts-solution/ をブラウザで開く
2. 設定画面で以下を入力:
   - Apps Script WebアプリURL（既存の `/exec` URL）
   - API Key
3. 「接続テスト」→ 成功確認
4. 「クラウドから再読込（安全）」→ 全 5 配列がローカルに読み込まれる

### 新しい開発者のセットアップ

1. リポジトリ clone: `git clone https://github.com/kidera-cyber/aps-dts-solution.git`
2. ローカル確認用サーバー起動: `cd aps-dts-solution && python3 -m http.server 8080` → http://localhost:8080/ でアクセス
3. renewal/ でモック動作確認、本番 URL/Key 設定で実動確認
4. ビルド: `bash scripts/build-prod-candidate.sh` → `renewal-prod/index.html` 生成
5. cutover: `bash scripts/cutover-v6.sh --execute` → root `index.html` 差替 + git タグ付け + push

---

## 11. 開発再開時の注意事項

### 変更を加える前に

- `index.html`（本番）を直接編集しないこと。`renewal/index.html` を編集 → build → cutover
- `__TEST__` ブロック（dev 専用の回帰テスト）は build 時に自動除去される
- 集計ロジック（`v71BuildCostAgg` / `v71MediaROI` / `computeMonthCosts` / `getPeriodCostBreakdown` / `getMediaMonthlyCost`）は V7.5 で seen-poisoning 修正済。順序を変える場合は `__TEST__` V72-06, V75-01..04 の回帰テストを通すこと

### GAS を変更する前に

- `docs/GAS_SOURCE_EXTRACTION_GUIDE.md` の手順で現行版を取得
- Apps Script エディタ「デプロイを管理 > バージョン履歴」に現行を保存
- スプレッドシートを Drive でコピー（バックアップ）
- テスト用に別スプレッドシート + 別 WebApp を用意して検証後、本番に反映

### スプレッドシート構造を変更する前に

- `APS_SHARED_DATA` の 3 列構造（key/json/updatedAt）は汎用 key-value として設計されている
- 新しい key を追加するだけでよい場合、シート構造変更は不要
- 実データの型（Array/Object）は `loadData`/`saveData` の `expectType` 分岐で判別

---

## 12. 重要ドキュメント一覧

| ドキュメント | 内容 |
|---|---|
| `HANDOVER.md`（本書） | 保守・引継ぎガイド |
| `docs/PRODUCTION_ADAPTER.md` | GAS 契約、ストレージキー互換、集計ロジック互換 |
| `docs/GAS_SOURCE_EXTRACTION_GUIDE.md` | GAS ソース取得手順 |
| `docs/GAS_READONLY_FETCH_GUIDE.md` | 読み取り専用モード設定 |
| `docs/MIGRATION_PLAN.md` | 本番移行計画 |
| `docs/USER_CUTOVER_GUIDE.md` | ユーザー視点の切替手順 |
| `docs/V76_GAS_APPROVAL_PACKAGE.md` | V7.6 GAS 拡張の全差分・移行手順 |
| `docs/GAS_EXTENSION_PROPOSAL_V75.md` | V7.5 時点の提案（V7.6 で実現済） |
| `docs/FUNCTION_MAPPING.md` | フロントエンド関数の責務マップ |

---

## 13. 連絡先と権限

- **プロジェクトオーナー**: 社内管理の担当者
- **GAS プロジェクト**: Google Apps Script `DTS採用管理APS_共有DB`（オーナーのみ編集可、エディタ URL はオーナーローカルで管理）
- **スプレッドシート**: Google Spreadsheet `DTS採用管理APS_共有DB`（共有ドライブメンバーアクセス可、ID はオーナーローカルで管理）
- **履歴書フォルダ**: Drive 名称 `DTS_APS_履歴書`

### 認証情報の取り扱い

- API Key / Spreadsheet ID は GAS ソース本体にハードコード（現状）
- 将来の改修推奨: ScriptProperties への移動（本書 §15 Tier2 課題）
- 認証情報を公開リポジトリ（本リポジトリ含む）にコミットしないこと

---

## 14. 既知の制約と設計判断

- **フロントエンドは単一 HTML ファイル**（ビルド不要、GitHub Pages で即配信）
- **GAS は単一 `.gs` ファイル**（約 360 行）
- **スプレッドシートは key-value 汎用 3 列**（新データ種類追加は key 追加のみで可能）
- **排他制御は ScriptLock のみ**（process-level 連続化、楽観ロックなし）
- **複数 PC 同時編集時の lost-update リスク**: V7.6 時点では軽減策なし（Tier2 課題）
- **履歴書は Drive 直保存**（外部 URL 取得、容量に応じたクォータ消費）

---

## 15. 今後の改善候補（Tier 2、必須ではない）

| # | 改修 | 優先度 | 備考 |
|---|---|---|---|
| 1 | API Key を ScriptProperties に移動 | 中 | ソース漏洩時のリスク低減 |
| 2 | savedAt ベースの楽観ロック（If-Match 相当） | 中 | 複数 PC 間 lost-update 完全防止 |
| 3 | `appsscript.json` の OAuth スコープ明示 | 低 | 最小権限原則 |
| 4 | 複数媒体一括登録 UI | 低 | 現状は 1 件ずつ |
| 5 | 履歴書の ClamAV スキャン | 低 | セキュリティ強化 |

本リリース（V7.6）ではこれら Tier 2 課題には対応していません。重大な業務影響がある場合のみ別途検討してください。
