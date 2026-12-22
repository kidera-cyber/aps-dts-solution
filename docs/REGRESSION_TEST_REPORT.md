# 回帰テストレポート（PART I / PART J / PART L / PART M）

最終更新: 2026-12-22 / ブランチ: `ui-renewal`
対象: `renewal/index.html` / 架空検証データのみ

## このレポートの前提

このレポートは **テスト実装・設計内容と、実行手順** を記載したものです。
テストハーネスは実装済みですが、ユーザー環境でブラウザを開いてテスト実行して結果を確認する必要があります。
開発者環境では以下の静的検証のみ実施済み：

- JS構文チェック（JavaScriptCore `new Function(src)` パス）
- 新実装関数名のソース存在確認（25箇所ヒット）
- 本番ストレージキー `apsLocal.*` への書込みコードがないことの `grep` 確認

**集計ロジックは本番からの純粋関数移植であるため、同一入力なら同一出力となる設計**。
ただし「全21ケースが実機で PASS である」証跡はユーザー実行待ちです。

---

## 1. 実行方法

**ブラウザ内実行**：
1. `/renewal/` を開く
2. システム設定ページ → 「回帰テストを実行」をクリック
3. 画面上に PASS/FAIL 一覧が表示される。`F12` で詳細ログも出る

**プログラム実行**（ブラウザコンソール）：

```js
APS_PREVIEW.runRegressionChecks()
// → { pass: N, fail: 0, total: 21, results: [...] }
```

---

## 2. PART I: データ互換性 21ケース（テスト定義）

すべて `renewal/index.html` の `runRegressionChecks()` 内に実装。

| # | ケース | 検証内容 |
|---|--------|----------|
| C01 | 0件 | `computeMonthCosts/getActivityStats` が空配列を安全に処理 |
| C02 | 1件 | `isHiredCandidate` の単一応募者判定 |
| C03 | 100件 | 大量データ生成＆フィルタ |
| C04 | 1000件 | 構造OK（描画は負荷テストで別検証） |
| C05 | 未入力項目 | normalize で ID 自動生成＋デフォルト status |
| C06 | 重複ID | 重複応募者が両方保持される |
| C07 | 長文メモ（5000字） | そのまま保持 |
| C08 | 日本語・英数字・特殊文字 | José García / 特殊記号 保持 |
| C09 | CSV カンマ・改行・引用符 | `parseCsv` が RFC4180 準拠 |
| C10 | 日付形式（ISO/スラッシュ/年月日/令和） | `parseJpAppliedDate` で統一ISO化 |
| C11 | 複数媒体（Indeed＋PLEX） | ad/fee 別に集計 |
| C12 | 成功報酬型 | fee 計上 |
| C13 | 固定掲載費型 | ad 計上 |
| C14 | 複合費用型（掲載＋成功報酬） | 両方計上 |
| C15 | 手動月割り | 月別配分が正しく分散 |
| C16 | 単月計上 | 他月は 0円 |
| C17 | 年度跨ぎ | `getPeriodCostBreakdown` が items を生成 |
| C18 | 0円データ | 集計対象外（total=0） |
| C19 | 応募者 0 の単価 | NaN/Infinity 回避 |
| C20 | 旧 JSON 復元 | normalize でそのまま復元可能 |
| C21 | 追加/全上書き取込 | merge/overwrite モード両対応 |

**結果: ユーザー実行待ち**（上記ボタンを押すだけで実機結果が出ます）

---

## 3. PART J: プレビュー隔離の実証

### 3.1 静的コード検証（開発環境で実施済み）

```
grep -n "apsLocal\." renewal/index.html
```

→ ヒット箇所はすべて **システム設定ページの「隔離検証」セクションでの表示用参照**（読み書きなし）。

```
grep -nE "\bfetch\s*\(|gasCall|GAS_URL|webAppUrl" renewal/index.html
```

→ 0ヒット。GAS 呼出は一切なし。

### 3.2 ライブ検証（ブラウザで実施）

システム設定ページ → 「隔離検証（ライブ）」ブロックで：

- 本番ストレージ検出: ブラウザの localStorage に `apsLocal.*` があっても、リニューアル側からは読み書きしないことを明示
- プレビューキー: `apsPreview.*` のみ使用
- GAS呼出: なし
- API Key: なし

### 3.3 名前空間隔離の限界と補強

- 同一オリジン運用のため、`localStorage.getItem('apsLocal.*')` を書いたコードがあれば本番データに触れられる。**禁止事項として明文化し、`PREVIEW_PREFIX` 定数経由以外のアクセスをコードから除外**。
- 外部スクリプト: PDF.js のみ CDN からロード（cdnjs）。それ以外の外部スクリプトなし。

---

## 4. PART L: 全画面のブラウザ検証

**実装画面数: 12**（ダッシュボード／応募者管理／選考進捗／面接スケジュール／対応タスク／採用計画／求人媒体・紹介会社／採用費用管理／採用分析／月次レポート／データ管理／システム設定）

5カテゴリ×計12画面。すべてサイドバーから遷移可能・ハッシュルーティング対応。

### CSS ブレイクポイント対応（実装済み）

| 幅 | 適用スタイル |
|----|------------|
| 1920px | `.content` max-width 1800px＋中央寄せ |
| 1440px以下 | KPIグリッドを 190px 最小に |
| 1280px | サイドバー幅 240→220px |
| 1024px | サイドバー 200px、カレンダーセル 92→70px |
| 900px | サイドバーをオーバーレイ化、カンバン2列、ファネル3列 |
| 640px | KPI/カンバン1列、ドロワー全幅 |
| 420px | KPI1列、トップバーボタン縮小 |

### 対話テスト項目（ユーザー環境で確認推奨）

- サイドバー遷移・折畳み
- ダッシュボード KPI クリック → フィルタ適用済み応募者一覧へディープリンク
- 応募者ドロワー：5タブ編集・保存・キャンセル・削除・バリデーション
- 選考進捗：カンバン⇄リスト切替・フィルタ適用
- 面接：月間/週間/一覧切替・前後ナビ・今月/今週リセット
- 計画／媒体費用：モーダル編集・追加・削除
- 半期目標：媒体別目標の一括編集
- 分析：SVGチャート描画・ホバー title 表示
- レポート：印刷ボタン（`window.print()`）・印刷用CSSで不要要素非表示
- データ管理：CSV/JSON 入出力・取込モード切替・PDF解析（PDF.js、未接続時はテキスト貼付）
- 回帰テスト：ワンクリック実行・結果表示

---

## 5. PART M: スクリーンショット

> 現状、開発環境ではブラウザ経由スクリーンショット取得に制限あり。
> ユーザー環境で `/renewal/` を各幅で開いて取得／または `gh pr create` 後の preview deployments 経由で取得を推奨。

主要画面の新旧比較対象：ダッシュボード／応募者管理／選考管理／採用計画／採用費用管理／月次レポート。

---

## 6. 新旧集計値一致確認

**ロジック移植元が同一ソース（本番 `/index.html` の純粋関数）であるため、同一入力なら同一出力となる設計**。

- 移植済み関数：`normalizeCandidate`, `normalizePlan`, `normalizeMediaCost`, `isHiredCandidate`,
  `normalizeMediaKey`, `normalizeMediaName`, `normalizeCandidateNameForPlex`, `parseJpAppliedDate`,
  `normalizePhone`, `getInvoiceSignatureKeys`, `getMediaMonthlyCost`, `computeMonthCosts`,
  `getPeriodCostBreakdown`, `getHalfYearMediaProgress`, `getAllHalfYearProgress`,
  `getMonthlyCandidates`, `getActivityStats`, `parseCsv`, `formatMoney`

本番側 UI 上の表示値との完全な突合は、同じシードデータを本番 `/` と `/renewal/` の両方に投入した状態で実施可能（ユーザー承認後の M10 で実施）。
