# 旧APS → 新APS 機能対応表

旧: `/index.html`（単一HTML、約8,500行、本番配信）
新: `/renewal/index.html`（ui-renewal ブランチ、プレビュー隔離）

## 画面マッピング

| 旧タブID | 旧ファイル行 | 新カテゴリ → ページ | 新ページID | ロジック再利用元 |
|---|---|---|---|---|
| `dashboard` | ~2600-3250 | 概況 → ダッシュボード | `/renewal/#/dashboard` | renderDashboard*, computeMonthCosts, getPeriodCostBreakdown, getMonthlyCandidates |
| `list` | ~380-700, ~1760-1960 | 日々の採用業務 → 応募者管理 | `/renewal/#/candidates` | renderTable, kanbanStatuses, applyRowStatusChange, candidates[] |
| `kanban` | | 日々の採用業務 → 選考進捗管理 | `/renewal/#/pipeline` | 同上、kanban view |
| (新規) | — | 日々の採用業務 → 面接スケジュール | `/renewal/#/interviews` | candidates[].interviewAt から派生、新データ追加なし |
| (新規) | — | 日々の採用業務 → 対応タスク | `/renewal/#/tasks` | candidates[].nextDate + status + appliedAt から派生 |
| `form` | | （応募者管理の「新規登録」ボタンから） | ドロワー内 | handleCandidateSubmit, normalizeCandidate |
| `plan` | | 採用計画・媒体管理 → 採用計画 | `/renewal/#/plan` | plans[], normalizePlan |
| `media` | | 採用計画・媒体管理 → 求人媒体・紹介会社管理 | `/renewal/#/media` | mediaCosts[], getPeriodCostBreakdown |
| (新規) | | 採用計画・媒体管理 → 採用費用管理 | `/renewal/#/costs` | getPeriodCostBreakdown, computeMonthCosts |
| (新規) | | 分析・レポート → 採用分析 | `/renewal/#/analytics` | getActivityStats |
| `report` | | 分析・レポート → 月次レポート | `/renewal/#/report` | renderMonthlyReport, getActivityStats, exportMonthlyReportCSV |
| `settings` | | 設定・管理 → データ管理 | `/renewal/#/data` | saveLocal, loadLocal, exportCandidatesCSV, importCandidatesCSV, JSONバックアップ |
| | | 設定・管理 → システム設定 | `/renewal/#/settings` | API URL/Key 設定、クラウド同期、自動更新 |

## 既存ロジックで再利用必須のもの（新UIから呼び出す）

### データ正規化
- `normalizeCandidate(c)`
- `normalizePlan(p)`
- `normalizeMediaCost(m)`

### 定数・判定
- `HIRED_STATUSES = ['内定','内定承諾','入社決定']`
- `isHiredCandidate(c)`
- `NO_SHOW_STATUS = '面接不参加'`
- `statuses`, `jobs`, `ratings`, `sources`

### 日付・金額
- `parseJpAppliedDate(raw)`
- `getCandidateApplicationDate(c)`, `getCandidateAppliedYM(c)`
- `formatMoney(n)`, `yen(n)`, `yenKpi(n)`, `yenCell(n)`
- `cpa(cost, count)`
- `isAllFilter(v)`

### 集計（最重要・新旧で一致必須）
- `getPeriodCostBreakdown(periodStart, periodEnd, opts)`
- `computeMonthCosts(mediaList, ym)`
- `getMediaMonthlyCost(m, yyyyMm)`
- `getHalfYearMediaProgress(mediaKey, opts)`
- `getAllHalfYearProgress(opts)`
- `getMonthlyCandidates(yyyyMm, jobFilter, sourceFilter)`
- `getMonthlyApplicantStats(yyyyMm, jobFilter, sourceFilter)`
- `getActivityStats(ym, jobFilter, sourceFilter)`
- `normalizeMediaKey(source, workType)`
- `normalizeMediaName(text)`
- `getInvoiceSignatureKeys(m)`

### CSV・PDF
- `parseCsv(text)`, `rowsToObjects(rows)`
- `exportCandidatesCSV()`, `exportPlansCSV()`, `exportMediaCSV()`
- `parseInvoiceText(text, fileName)` + 全ベンダーパーサ
- `extractPdfText(file)`

### クラウド連携
- `callCloud(action, payload)`
- `cloudReload(silent)`, `cloudPush()`
- `startAutoPolling`, `stopAutoPolling`, `pauseAutoPolling`, `resumeAutoPolling`
- `saveLocal()`, `loadLocal()`, `persist(showCloudMessage)`

### ストレージキー（本番・絶対維持）
- `STORAGE_CANDIDATES = 'apsLocal.candidates.v2'`
- `STORAGE_PLANS = 'apsLocal.plans.v2'`
- `STORAGE_MEDIA = 'apsLocal.mediaCosts.v1'`
- `STORAGE_MEDIA_COMMITS = 'apsLocal.mediaCommitPlans.v1'`
- `STORAGE_HALFYEAR_TARGETS = 'apsLocal.halfYearMediaTargets.v1'`
- `STORAGE_API_URL = 'aps_api_url'`
- `STORAGE_API_KEY = 'aps_api_key'`

### プレビュー隔離ストレージキー（新規）
- `apsPreview.candidates.v2`
- `apsPreview.plans.v2`
- `apsPreview.mediaCosts.v1`
- `apsPreview.mediaCommitPlans.v1`
- `apsPreview.halfYearMediaTargets.v1`
- APIキー・URL は プレビューでは**使用しない**（本番の aps_api_url/aps_api_key は読まない）

## 再利用アプローチ

renewal/index.html は上記関数の **移植版**（純粋ロジックのみ、DOM依存なし）を内包する。storageKey だけプレビューnamespaceに差し替える。

## 既存CSVフォーマット互換性

以下のヘッダ順を維持:
- CAND_HEADERS: id / 応募者名 / 電話番号 / メールアドレス / 希望職種 / 応募経路 / 雇用形態 / 免許区分 / 希望勤務地 / 面接日時 / 選考ステータス / 評価 / 次回対応日 / 担当者 / メモ / 履歴書ファイル名 / 履歴書URL / 応募日 / 内定日 / 内定承諾日 / 入社決定日 / 登録日 / 更新日
- PLAN_HEADERS: id / 職種 / 今期目標人数 / 1Q目標 / 2Q目標 / 3Q目標 / 4Q目標
- MEDIA_HEADERS: 39列（別途参照）

## JSONバックアップ互換性

既存の `exportJSONBackup()` が出力する形式（candidates/plans/mediaCosts/mediaCommitPlans/halfYearMediaTargets をオブジェクトで束ねる形）を維持。プレビューでも同じ構造で import/export できること。
