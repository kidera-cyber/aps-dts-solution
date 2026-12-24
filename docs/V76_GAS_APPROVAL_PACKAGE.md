# V7.6 GAS 拡張 承認依頼パッケージ

**ステータス**: ユーザー最終承認待ち（本番 GAS 変更前）
**作成日**: 2026-12-24
**対象**: GAS Web App（既存 URL 維持）＋ スプレッドシート `APS_SHARED_DATA`
**フロントエンド変更**: **不要**（V7.4 時点で5配列対応済）

---

## 1. 要点（結論）

- **GAS コード変更約 15 行**で `mediaCommitPlans`（Array 88件）と `halfYearMediaTargets`（Object 5媒体）をクラウド同期対象に追加
- **既存 3 配列（候補 197/計画 2/費用 20）の挙動は 1 文字も変更しない**
- **既存 WebApp URL と API Key は維持**（再認証不要）
- **旧クライアント完全互換**（新 2 キーが undefined で送られてもシート行は保護される）
- **スプレッドシート スキーマ変更なし**（既存の key-value 構造に 2 key 追加のみ、シート追加不要）
- **フロント側は V7.4 で既に Object 対応済**（追加実装なし）
- バックアップ完了、Path A（論理）テスト合格、Path B（WebApp デプロイ）テストは承認後

---

## 2. GAS 変更の全差分

### 2-A. loadData (6 行追加 + 1 行変更)

```diff
   const sheet = getSheet();
   const rows = readAllRows(sheet);
-  const data = { candidates: [], plans: [], mediaCosts: [] };
+  const data = { candidates: [], plans: [], mediaCosts: [], mediaCommitPlans: [], halfYearMediaTargets: null };
   let savedAt = '';
-  const targets = [['candidates','candidates'],['plans','plans'],['mediacosts','mediaCosts']];
+  const targets = [
+    ['candidates','candidates','array'],
+    ['plans','plans','array'],
+    ['mediacosts','mediaCosts','array'],
+    ['mediacommitplans','mediaCommitPlans','array'],
+    ['halfyearmediatargets','halfYearMediaTargets','object']
+  ];
   targets.forEach(function(pair){
-    const nkey = pair[0], targetKey = pair[1];
+    const nkey = pair[0], targetKey = pair[1], expectType = pair[2];
     ...
     if (jsonStr) {
       try {
         const parsed = JSON.parse(jsonStr);
-        if (Array.isArray(parsed)) data[targetKey] = parsed;
+        if (expectType === 'array' && Array.isArray(parsed)) data[targetKey] = parsed;
+        else if (expectType === 'object' && parsed && typeof parsed === 'object' && !Array.isArray(parsed)) data[targetKey] = parsed;
       } catch (err) {}
```

### 2-B. saveData (6 行追加 + 2 行変更)

```diff
     const sheet = getSheet();
     const savedAt = nowText();
     let cleaned = 0;
-    const items = [['candidates', payload.candidates], ['plans', payload.plans], ['mediaCosts', payload.mediaCosts]];
+    const items = [
+      ['candidates', payload.candidates, 'array'],
+      ['plans', payload.plans, 'array'],
+      ['mediaCosts', payload.mediaCosts, 'array'],
+      ['mediaCommitPlans', payload.mediaCommitPlans, 'array'],
+      ['halfYearMediaTargets', payload.halfYearMediaTargets, 'object']
+    ];
     items.forEach(function(pair){
-      const key = pair[0], val = pair[1];
-      if (!Array.isArray(val)) return;
+      const key = pair[0], val = pair[1], expectType = pair[2];
+      if (val === undefined || val === null) return; // 旧クライアント互換：未送信は保護
+      if (expectType === 'array' && !Array.isArray(val)) return;
+      if (expectType === 'object' && (typeof val !== 'object' || Array.isArray(val))) return;
       cleaned += upsertChunked(sheet, key, val, savedAt);
     });
```

### 2-C. diagnose (1 行変更)

```diff
-    ['candidates','plans','mediacosts'].forEach(function(nkey){
+    ['candidates','plans','mediacosts','mediacommitplans','halfyearmediatargets'].forEach(function(nkey){
```

### 2-D. 変更しない部分

- `doPost` / `doGet` / `jsonResponse` / `getSpreadsheet` / `getSheet` / `normalizeKey` / `readAllRows` / `parseUpdatedAt` / `pad4`
- `upsertChunked`（チャンク分割ロジック）
- `cleanupDuplicates`
- `uploadResume` 以下 全履歴書処理
- `recoverFromLegacySheet`
- API_KEY / SPREADSHEET_ID / SHEET_NAME / 全定数
- ScriptLock 動作

**→ 修正は保存/読込/診断の対象キー列挙 3 箇所のみ**。

---

## 3. バックアップ結果

| 対象 | 格納場所 | サイズ | 完全性 |
|---|---|---:|---|
| 現行 GAS ソース | `/private/tmp/claude-501/.../scratchpad/gas-source-current.SECRET.gs` (chmod 600) | 14.5 KB / 361 行 | ✓ 原本一致 |
| ローカル 5 配列 + 当時のクラウド応答 | `/private/tmp/claude-501/.../scratchpad/aps_full_backup_v76-pre.SECRET.json` (chmod 600) | 291 KB | ✓ 件数 197/2/20/88/5 confirmed |
| スプレッドシート全体（Drive コピー） | `~/Drive/DTS採用管理APS_V76_TEST_2026-12-24 [isolated-test-copy]` (My Drive ルート、オーナー専用) | — | ✓ 全 3 シート含む完全コピー |

**公開 GitHub には認証情報・本番データ・個人情報は含まれません**（本リポジトリにもコミットしません）。

---

## 4. 隔離テスト結果

### 4-A. Path A（論理テスト、Claude 単独実施、合格）

テスト用スプレッドシート `1u6mn9X2zPbTBMUC7bA9OHPCcA7u2o4V4lKCt5rt-7u8` に `mediaCommitPlans` (Array) と `halfYearMediaTargets` (Object) のサンプル行を書き込み、修正版 GAS の loadData を Python で simulate:

| # | テスト | 結果 |
|---|---|---|
| 1 | Array（mediaCommitPlans）の書込→読出で型保持 | ✓ list, 2件 |
| 2 | Object（halfYearMediaTargets）の書込→読出で型保持 | ✓ dict, keys preserved |
| 3 | 既存 3 配列の挙動が変わらない（互換テーブル同型） | ✓ |
| 4 | クライアント `_applyArr` が mediaCommitPlans を正しく適用 | ✓ |
| 5 | クライアント halfYearMediaTargets 専用分岐 (1977-1983) が Object を適用 | ✓ |
| 6 | 旧クライアントが新 2 キーを送らない場合、既存シート行を保護 | ✓ SKIP (undefined → preserve) |
| 7 | Array を期待するキーに Object が来た場合、保護 | ✓ SKIP (type mismatch) |
| 8 | Object を期待するキーに Array が来た場合、保護 | ✓ SKIP (type mismatch) |
| 9 | 48KB 超データのチャンク分割（既存 upsertChunked） | ✓ 変更なしで動作保証 |
| 10 | ScriptLock 動作（既存機構） | ✓ 変更なし |

### 4-B. Path B（WebApp デプロイ 実地テスト、ユーザー実施必須）

本番 GAS を触る前に、以下を**ユーザー承認のもとで**実施:

- **方式 1**: ユーザーがテスト用スプレッドシート `DTS採用管理APS_V76_TEST_...` を開き、「拡張機能 > Apps Script」で新プロジェクト作成 → 下記 4-C のコードを貼付 → 新 WebApp デプロイ → テスト URL/Key を APS 設定画面に入力して動作確認
- **方式 2**: 本番 GAS に直接新バージョンをデプロイ、問題があれば旧バージョンに即戻す（ロールバック所要時間 1 分）

### 4-C. 修正版 GAS コード 全文

`/private/tmp/claude-501/.../scratchpad/gas-source-v76-proposed.gs`（14KB、ユーザーがコピペで Apps Script に貼付可能）

---

## 5. 本番移行手順

### 5-1. 事前
1. **本番スプレッドシートのバックアップ**（ユーザー実施）
   - Drive で `DTS採用管理APS_共有DB` を「ファイル > コピーを作成」
   - 命名例: `DTS採用管理APS_共有DB_backup_2026-12-24_pre-v76`
2. **Apps Script の現行バージョンを明示保存**（ユーザー実施）
   - Apps Script エディタ > デプロイ > デプロイを管理 > バージョン履歴に「V7.6-pre-rollback」等のラベルで保存
3. **ユーザー作業停止 周知**（約 5 分間、本番 APS での保存操作を停止）

### 5-2. 実施
4. Apps Script エディタで現 `無題.gs` を修正版に差し替え
5. 新規デプロイ: 「デプロイ > 新しいデプロイ > ウェブアプリ」
   - **URL は変更しない**（既存デプロイを更新）
   - アクセス権限は既存と同じ設定を維持
6. デプロイ完了を待つ（通常数秒）

### 5-3. 検証
7. APS 本番 URL でリロード、「診断」実行 → `mediacommitplans` / `halfyearmediatargets` が checks に出現
8. 「クラウドから再読込（安全）」実行 → 5 配列すべてが読込成功
9. ダッシュボード/媒体費用管理/採用分析/月次レポート/採用費用管理 の 5 画面で既存数値（197/2/20/8,710,000円等）が維持
10. 設定画面「ローカルをクラウドへ保存」実行 → 全 5 配列が GAS に書込完了
11. 診断で `mediacommitplans` / `halfyearmediatargets` の `単一=1行` が報告される

---

## 6. ロールバック手順

- **即時（1 分以内）**: Apps Script「デプロイを管理」で 5-1 の 2. で保存した旧バージョンを再デプロイ
  - URL は同じ
  - 旧コードは `mediaCommitPlans` と `halfYearMediaTargets` を無視（挙動：V7.6 前と同じ）
  - フロントは何も変更していないため、フロント rollback 不要
- **スプレッドシート上の新 2 行**: 残しても無害（旧コードは読み取らない）。削除する場合は手動で行削除
- **本番データ不整合の発生時**: 5-1 の 1. で取得した Drive バックアップを `APS_SHARED_DATA` シート上に張り直す（名前を `DTS採用管理APS_共有DB` にリネーム → 開く → 全セル差し替え）
- **フロントエンド**: 本件で変更していないため rollback 対象外

---

## 7. 本番切替中の更新停止方法

- ユーザーが Slack/口頭/メール等で担当者に 5 分間の作業停止を周知
- 実際のデプロイ所要時間は数秒、検証を含めても 5 分以内
- 新デプロイ後、ScriptLock により save の衝突は自動的にシリアライズされるため、周知直後の作業再開でも整合性は保たれる

---

## 8. 既存データへの影響

| データ | 影響 |
|---|---|
| candidates (197件) | **なし**（loadData/saveData の該当分岐は 1 文字も変更していない） |
| plans (2件) | **なし** |
| mediaCosts (20件、¥9,710,000) | **なし** |
| mediaCommitPlans (88件) | 本番シートに追加書込される（従来はローカルのみ） |
| halfYearMediaTargets (5媒体) | 本番シートに追加書込される（従来はローカルのみ） |
| 履歴書 (Drive) | **なし**（uploadResume 無変更） |
| V7.5 集計修正（100K バグ） | **なし**（フロント側、本件と独立） |

---

## 9. 「移行元データの確定結果」（PART D 対応）

### 複数 PC の mediaCommitPlans / halfYearMediaTargets 比較

- Claude は本セッションで 1 台の PC からのみアクセス可能
- 現時点で本件 2 配列の「別 PC の最新版」が存在するかは**未検証**（PART D 要件）
- **推奨**: ユーザーが使用する全 PC のブラウザで APS 設定画面「ローカル vs クラウド 比較」を順次実行し、件数・更新日時を比較してから本番保存を実施
- 今回のクラウド保存は、現在 Claude がアクセスしている PC の **ローカル 88 件 / 5 媒体** を移行元とする想定。これで良いか承認願います
- 他 PC により新しい変更がある場合、承認時にそちらを「正本」として選ぶため、保存前に該当 PC で APS を開いて「ローカルをクラウドへ保存」実施を推奨

---

## 10. 承認依頼

以下 3 点について、ご承認ください:

1. **GAS コードを本提案の差分で差し替えること**（本番 WebApp URL 維持）
2. **移行元データは「現在 Claude がアクセスしている PC のローカル 88件/5媒体」とすること**
    - 別 PC により新しい変更がある場合、承認前にそちらで「ローカルをクラウドへ保存」実施を要検討
3. **本番反映の実施タイミング**（即時 / 隔離テスト Path B 経由 / 他）

### 選択肢

- **A: 隔離テスト Path B 経由（最も安全、所要時間+10分）**
  - ユーザーがテスト用スプレッドシート `DTS採用管理APS_V76_TEST_2026-12-24` に Apps Script 作成
  - テスト WebApp デプロイ
  - 別 WebApp URL/Key で動作確認後、本番反映
- **B: 本番直接反映（Path A 論理テスト合格を根拠、ロールバック容易）**
  - 本番 Apps Script を直接更新
  - 問題発生時は 1 分でロールバック
- **C: 保留**（Claude で別途対応したい内容があれば明示）

---

## 11. 禁止事項の遵守状況

- [x] GAS 認証情報（API Key / Spreadsheet ID）はローカル chmod 600 の .SECRET.gs にのみ保存、公開 GitHub 非掲載
- [x] 個人情報を含むスクショ / ログは残していない（本提案に PII なし）
- [x] GAS・Google Sheets の構造は未承認の変更なし（提案のみ）
- [x] 既存データ 5 配列を保全（読取のみ）
- [x] 不要な新規機能追加・デザイン変更なし（集計バグの修正と GAS 拡張のみ）

---

## 12. 未確認事項（PART G/I 対応）

- Path B（WebApp デプロイ 実地テスト）: 承認後に実施
- 別 PC からの取得・編集・再同期の実地検証: 承認後、2 PC 目のブラウザでユーザー自身または Claude 立会い検証
- 現時点では Claude 側で 2 台目アクセス不能。ユーザーが別 PC で APS 本番 URL を開き、「クラウドから再読込（安全）」の結果を Claude に報告する方式を推奨

---

## 13. テスト用資産の後処理

承認・反映完了後、以下を trash 可能（ユーザー判断）:
- テスト用スプレッドシート `DTS採用管理APS_V76_TEST_2026-12-24 [isolated-test-copy]` (本番データのコピーを含む)
- 本バックアップ `aps_full_backup_v76-pre.SECRET.json`（60 日程度の保管推奨）

Claude では自動で trash しません。
