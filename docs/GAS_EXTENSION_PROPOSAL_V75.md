# GAS 拡張提案（V7.5）：mediaCommitPlans / halfYearMediaTargets の永続化

**ステータス**: 提案中・要ユーザー承認
**作成日**: 2026-12-24
**対象**: GAS Web App `APS_SHARED_DATA` スプレッドシート

---

## 1. 背景と事実

### GAS 診断（本番 live 実測、2026-12-24）

| 項目 | 現状 |
|---|---|
| Spreadsheet | DTS採用管理APS_共有DB |
| Sheet | APS_SHARED_DATA（5 行） |
| 対応データ型 | `candidates` / `plans` / `mediacosts` の 3 種のみ |
| `mediaCommitPlans`（88 件） | GAS 側に保存領域なし。`save` しても捨てられる |
| `halfYearMediaTargets`（5 媒体） | 同上 |

### 現在の挙動

- フロント `CLOUD_ADAPTER.save()` は 5 配列を payload に含めて送信している
- GAS 側 `doPost` は3種のみ sheet に書き戻し、他は無視
- GAS 側 `load` は3種のみを返し、`mediaCommitPlans` と `halfYearMediaTargets` は `undefined`
- V7.4 の shrinkage guard が `undefined` を「ゼロ件」と解釈せず「未対応」として localStorage の既存値を保護している（偶然ながら機能している）

### 影響

- **データ損失リスク**: 現状は localStorage のみに存在するため、ブラウザキャッシュ消失/別端末ログインで `mediaCommitPlans` と `halfYearMediaTargets` が失われる
- **同期不能**: 別 PC から編集した場合、互いに見えない
- **UI 不整合**: 採用費用管理 → 媒体別 費用対効果の「半期目標」「コミット計画」が端末ごとに違う値を示しうる

---

## 2. 提案する変更内容

### 2-A. GAS 側（Apps Script）

1. `APS_SHARED_DATA` スプレッドシートに 2 シートを追加
   - `mediacommitplans`（1シート、チャンク対応）
   - `halfyearmediatargets`（1シート、単一レコード）
2. `doPost` の `save` アクション内で 2 配列を追加書き込み
3. `doGet`/`doPost` の `load` アクションのレスポンスに 2 配列を追加
4. `diagnose` アクションに 2 項目を追加

**差分（最小）**: 現行の candidates/plans/mediacosts と同一パターンを 2 セット複製するだけ。既存 3 配列のコードは一切変更しない。

### 2-B. フロント側（renewal/index.html）

**変更なし**。V7.4 の `cloudReload` 内 `_applyArr` は既に `Array.isArray(cloudArr)` 判定を持ち、GAS が配列を返した瞬間から通常の sync 経路に乗る。

### 2-C. シート初期値

- `mediacommitplans`: 空（既存 localStorage の値はユーザー操作で一度 save すれば GAS 側に流れ込む）
- `halfyearmediatargets`: 現行値 5 媒体をユーザー承認後に移行

---

## 3. 影響範囲

| コンポーネント | 影響 |
|---|---|
| GAS Web App | シート追加 + doPost/doGet/diagnose の読み書き拡張 |
| 本番フロント | なし（V7.4 のガードが先行対応済） |
| 既存 3 配列 | 一切変更なし |
| 既存 ユーザー運用 | 変更なし（意識不要） |
| ロールバック難易度 | 低（新規シート削除 + コードを旧バージョンに戻すだけ） |

---

## 4. 移行手順

1. **バックアップ**（必須・最初）
   - `APS_SHARED_DATA` スプレッドシート全体を Google Drive でコピー
   - GAS プロジェクトの現行コードを「旧バージョン」として Apps Script エディタでタグ付け（Deploy > Manage deployments > version history）
   - 本番 API URL は変えない（既存 fetch 先と同じ Web App を再デプロイ）

2. **シート追加**
   - 既存 `APS_SHARED_DATA` スプレッドシートに `mediacommitplans` と `halfyearmediatargets` シートを手動追加（1 行目に header のみ）

3. **GAS コード差し替え**
   - ユーザー承認後、旧コードを新コードで差し替え
   - 新しいバージョンとしてデプロイ（既存 deployment は残す）
   - 新 URL でなく「同じ URL」のまま更新（Web App URL は変わらない）

4. **動作確認**
   - フロントから `diagnose` 呼び出し → mediacommitplans / halfyearmediatargets 行が報告されるか
   - `load` 呼び出し → 空配列 `[]` が返るか（まだ保存していない）
   - 設定画面で「ローカルをクラウドへ保存」→ `save` → 再度 `load` でローカルと一致するか
   - 既存 3 配列（candidates/plans/mediacosts）件数に変化がないか確認

5. **既存 localStorage の 2 配列の GAS 投入**
   - 任意の 1 端末から設定画面「ローカルをクラウドへ保存」を 1 回押下
   - 以降、他端末でも cloudReload で同期される

---

## 5. バックアップとロールバック

### バックアップ（必須・変更着手前に実施）

- Google Drive 上で `APS_SHARED_DATA` スプレッドシートを「コピーを作成」
- 命名例: `APS_SHARED_DATA_backup_2026-12-24_pre-v75`
- GAS プロジェクトの「Deploy > Manage deployments」で現行バージョンを保存

### ロールバック手順

- **即時**: Apps Script エディタで旧バージョンを再デプロイ（同 URL 更新）
- **シート**: 新規追加した 2 シートは残してよい（フロントが読まないだけ）。削除する場合も 3 配列には影響なし
- **フロント**: 変更なしのため不要
- **データ**: バックアップ Google Drive のスプレッドシートから復元可能

---

## 6. 承認依頼

以下の実施に承認をください：

- [ ] 1. `APS_SHARED_DATA` バックアップ（私が代理ではなく、オーナー様が Google Drive で実施）
- [ ] 2. 新規シート `mediacommitplans` と `halfyearmediatargets` の追加
- [ ] 3. GAS コードの差し替え（新バージョンの deploy）
- [ ] 4. 本番 Web App URL は変更しない方針

承認後、該当 GAS ソースの差分案を本リポジトリ `docs/` 配下に配置します（実際の値は書き込まない。URL/Key も受け取りません）。

---

## 7. 代替案（承認が取れない場合）

**暫定**: GAS 変更を行わず、`mediaCommitPlans` と `halfYearMediaTargets` を「端末ローカル専用」と明記し、設定画面に「JSON バックアップ出力/入力で端末間移動してください」と案内を追加するにとどめる。

この場合でも V7.4 の shrinkage guard により、クラウド同期時に消失するリスクはない。
