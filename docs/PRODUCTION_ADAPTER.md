# PRODUCTION_ADAPTER — 本番接続用 CLOUD_ADAPTER 実装仕様

> V5 完了版。本書は「設計書」ではなく「実装済みの仕様」です。コードは `renewal/index.html` 内で稼働し、`renewal-prod/index.html` でPREVIEW_MODE=false に切り替えられた状態が本番リリース候補になります。

## 1. 位置と公開可否

| ファイル | PREVIEW_MODE | ストレージ prefix | 公開 | 役割 |
|---|---|---|---|---|
| `index.html` (ルート) | — | `apsLocal.*` | 本番URL (`/`) | 本番（既存稼働中・V5では無編集） |
| `renewal/index.html` | **true** | `apsPreview.*` | プレビューURL (`/renewal/`) | V4.2デザイン＋モック |
| `renewal-prod/index.html` | **false** | `apsLocal.*` | **非公開（.gitignore）** | 本番リリース候補 |

ビルド: `./scripts/build-prod-candidate.sh`（PREVIEW_MODE と PREVIEW_PREFIX の2行だけ sed 差替）

## 2. GAS API 契約（本番 index.html と 1:1 互換）

### リクエスト
```
POST {endpoint}
Content-Type: text/plain;charset=utf-8

{
  "key": "{apiKey}",
  "action": "ping" | "diagnose" | "load" | "save" | "uploadResume",
  "payload": {...}
}
```

`Content-Type: text/plain` は意図的（CORS preflight 回避）。

### 各 action の payload / response

| action | payload | 成功レスポンス |
|---|---|---|
| `ping` | `{}` | `{ ok:true, ... }` |
| `diagnose` | `{}` | `{ ok:true, ... }`（GAS 側で診断情報を返す） |
| `load` | `{}` | `{ ok:true, data:{ candidates, plans, mediaCosts, mediaCommitPlans, halfYearMediaTargets } }` |
| `save` | `{ candidates, plans, mediaCosts, mediaCommitPlans, halfYearMediaTargets }` | `{ ok:true, cleanedDuplicates?: number }` |
| `uploadResume` | `{ applicantName, originalName, mimeType, size, dataBase64 }` | `{ ok:true, resume:{ fileName, url, fileId, uploadedAt } }` |

### 失敗レスポンス
```
{ "ok": false, "error": "{日本語メッセージ}" }
```

`CLOUD_ADAPTER.callCloud` は `ok:false` を **必ず例外化** する（成功偽装の防止）。

### クライアント側エラー分類（本番と完全一致）

| 条件 | 例外メッセージ |
|---|---|
| URL/Key 未設定 | `Apps Script WebアプリURLとAPI Keyを設定してください。` |
| ネットワーク失敗 | `ネットワークエラー：{err.message}` |
| HTTP 404 | `Apps Script WebアプリURLが無効です（404）…` |
| HTTP 403 | `Apps Scriptアクセス拒否（403）。デプロイ設定で…` |
| HTTP 401 | `Apps Script認可エラー（401）。編集画面で手動実行して承認を完了…` |
| HTTP その他 | `Apps Script HTTPエラー：{status}（応答先頭：…）` |
| HTML 返却（ログイン/認可画面など） | `Apps ScriptがJSONではなくHTMLを返しました。{hint}` |
| JSON parse 失敗 | `Apps Scriptの応答をJSONとして解釈できませんでした（content-type: …）。` |
| `ok:false` | GAS が返した `error` 文言 |

## 3. ストレージキー互換表

| 用途 | 本番 index.html | `renewal/` (preview) | `renewal-prod/` (prod candidate) |
|---|---|---|---|
| 応募者 | `apsLocal.candidates.v2` | `apsPreview.candidates.v2` | `apsLocal.candidates.v2` 完全一致 |
| 計画 | `apsLocal.plans.v2` | `apsPreview.plans.v2` | `apsLocal.plans.v2` 完全一致 |
| 媒体費用 | `apsLocal.mediaCosts.v1` | `apsPreview.mediaCosts.v1` | `apsLocal.mediaCosts.v1` 完全一致 |
| 媒体コミット | `apsLocal.mediaCommitPlans.v1` | `apsPreview.mediaCommitPlans.v1` | `apsLocal.mediaCommitPlans.v1` 完全一致 |
| 半期目標 | `apsLocal.halfYearMediaTargets.v1` | `apsPreview.halfYearMediaTargets.v1` | `apsLocal.halfYearMediaTargets.v1` 完全一致 |
| GAS WebApp URL | `aps_api_url` | `apsPreview.gasWebAppUrl`（モック） | `aps_api_url` 完全一致 |
| GAS API Key | `aps_api_key` | `apsPreview.gasApiKey`（モック） | `aps_api_key` 完全一致 |
| UI: 現在タブ | `APS_LAST_TAB` | — (別方式: hash route) | — (別方式: hash route) |
| UI: 不採用表示 | `APS_SHOW_REJECTED` | （独自 UI） | （独自 UI） |

本番の既存 `APS_LAST_TAB` / `APS_SHOW_REJECTED` は renewal 側では参照されない（UI 構造が異なり不要）。本番データキーと競合はしない。

## 4. データ正規化（normalize*）の互換性

V5-C 検証で **本番 index.html の normalizeCandidate / normalizePlan / normalizeMediaCost のフィールド集合と完全一致** することを回帰テスト C31〜C32 で機械的に担保。

### V5 で修正した欠落フィールド（データロス防止）
- `normalizeCandidate`: `resumeFileId`, `resumeUploadedAt` を追加
- `normalizeMediaCost`: `yearMonth`, `vendor`, `candidateId`, `job`, `employmentType`, `amount`, `area`, `transactionDate`, `postedDate`, `description`, `rawNote` を追加

いずれも「本番で保存されるが renewal 側で読み落としていた」フィールドで、修正前は renewal で保存すると **本番側の既存データが黙って欠落する** 重大バグ。V5-B で `normalizeMediaCost.costType` を `['media','recruitment_fee','other']` でホワイトリスト検証するなど、本番側と挙動を完全一致させた。

## 5. 集計ロジック互換性（V5-F 実証結果）

| 比較対象 | 件数 | 結果 |
|---|---|---|
| 応募者（決定論的 seed=42） | **100件** | 本番と renewal で **全集計値が完全一致**（bySt / byJob / bySrc / byWT / hired / interviewed / noshow / offers / accepts / joined） |
| 応募者（決定論的 seed=7） | **1000件** | 本番 `{hired:276, offers:276, accepts:178, joined:80}` = renewal **完全一致** |
| 媒体費用（決定論的 seed=99） | 50件×6ヶ月 | `computeMonthCosts` の `total / ad / fee` が **18/18 全部一致**（円単位） |

## 6. 既知の構造差（本番仕様に揃えるため監視中）

| 項目 | 本番 | renewal | 影響 |
|---|---|---|---|
| `jobs` ホワイトリスト | 3種（中型/運行管理者/事務スタッフ） | 4種（+大型ドライバー） | renewal は 大型 を保持。本番では 大型 → 中型 に黙って変換される。本番の `mediaCommitPlans` / `halfYearMediaTargets.targets` は 大型 を含むため、**本番側の既存バグ（候補者の 大型 だけが消える）** と言える。V5 では renewal を本番互換に揃えず、より正しい 4種を維持する判断。切替時に大型候補者が救済される側面がある。 |

## 7. 本番モードでの挙動検証（V5-D 実測）

`renewal-prod/index.html` を 127.0.0.1:8787 で起動した結果:

| 状況 | 結果 |
|---|---|
| 起動直後 | `CLOUD_ADAPTER.mode = 'production'`, `isConfigured() = false`, storage key は全て `apsLocal.*`, API key は `aps_api_url` / `aps_api_key` |
| 未設定で ping | `Apps Script WebアプリURLとAPI Keyを設定してください。` を throw |
| 無効 URL で ping | `ネットワークエラー：Failed to fetch` を throw |
| 本番 GAS 疎通 | **未実施**（本番GAS接続は承認後） |

## 8. 本番GAS側の未確認事項（PART H への回答）

### 8.1 既に判明している仕様（本番 index.html の呼出から逆算）
- 必須 action: `ping` / `diagnose` / `load` / `save` / `uploadResume`
- POST method, body: `text/plain` JSON（CORSプリフライト回避）
- 返却: `ContentService.MimeType.JSON` の JSON
- 認証: `payload.key === API_KEY` のサーバー側比較（と推定）
- `save` の最適化: サーバー側で重複整理し `cleanedDuplicates` を返す（本番側で表示している）
- `uploadResume` の Drive 連携: サーバー側で Drive に書き込み、`fileName/url/fileId/uploadedAt` を返す

### 8.2 ソース未確認のため推測を含む点（本番運用前に要確認）
1. GAS プロジェクト本体（.gs）のソース — どの Spreadsheet ID / Drive フォルダ ID を参照しているか
2. 認証実装の詳細 — API Key のストレージ（Script Properties？）と比較方式
3. 競合制御 — `save` 中に別クライアントが `load`/`save` した場合のロック方式（楽観/悲観/なし）
4. `cleanedDuplicates` のキー — 応募者を何で重複判定しているか（id / phone+email / name+phone）
5. Drive 保存の権限伝播 — アップロードされた履歴書の共有設定（リンク公開 / 特定ユーザー）
6. エラー時の logs — Stackdriver / GAS 実行ログの参照方法

### 8.3 ユーザーに依頼したい提供情報

| 必要なもの | 取得場所 | 形式 |
|---|---|---|
| GAS プロジェクトのソース (.gs 全部) | Google Apps Script エディタ → ファイル → 全部コピー | テキスト貼付、または .zip |
| Script Properties の **キー名のみ**（値は不要） | GAS エディタ → プロジェクトの設定 → スクリプトプロパティ | スクリーンショットのキー列のみ |
| Spreadsheet のシート構造 | 対象 Spreadsheet のタブ名一覧と各タブの列ヘッダー | テキスト列挙、または 1 行目のみ CSV |
| Drive 保存先フォルダの構造 | Drive で「履歴書」フォルダを開いた URL（フォルダ ID 部分のみ） | URL か ID |
| 現行 WebApp URL / API Key | **チャットには貼付禁止**。本番切替作業時に該当PC上で直接設定画面に入力 | — |

API Key、認証トークン、スクリプトプロパティの値、PII を含むデータは **チャット・GitHub・公開HTMLには一切含めない** こと。

## 9. 本番切替フロー（概要・詳細は MIGRATION_PLAN.md）

1. `./scripts/build-prod-candidate.sh` 実行 → `renewal-prod/index.html` 生成
2. 現行 `index.html` を `git tag backup-{date}` で待避
3. 隔離環境（127.0.0.1:8787）で `renewal-prod/index.html` を起動
4. 本番 GAS URL/Key を設定画面で入力 → `ping` → `load` で 読取専用確認
5. 本番の `candidates / plans / mediaCosts` 件数を記録
6. 承認後 `cp renewal-prod/index.html index.html` → commit → push
7. GitHub Pages ビルド完了を待って、本番で設定画面→接続確認→集計一致確認

## 10. 契約変更禁止事項（再掲）

- `apsLocal.*` キーの名前・形式・JSON 構造の変更禁止
- GAS action 名の追加・変更禁止（既存 5 種を完全互換で踏襲）
- `callCloud` のリクエスト/レスポンス形式の変更禁止
- 本番 `index.html` の無編集維持（`git diff backup..HEAD -- index.html = 0 行` を維持）

---
**最終更新**: 2026-12-23（V5 リリース候補完成時点）
