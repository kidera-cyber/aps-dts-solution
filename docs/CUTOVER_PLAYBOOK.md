# CUTOVER_PLAYBOOK — 本番切替ウィンドウ運用手順（V5.1）

> 複数PCで稼働している既存 APS を V5 本番候補に切り替える際の、更新競合防止と担当者調整の手順書。MIGRATION_PLAN.md §4 と組み合わせて使用します。

## 1. 競合リスクの構造理解

### 1.1 本番 save の挙動（既存 index.html）
```
callCloud('save', { candidates: [...], plans: [...], mediaCosts: [...], ... })
```
**全データ一括送信方式** — GAS 側は 受信した candidates 配列で Spreadsheet を全置換します（推定）。

### 1.2 競合シナリオ
| シナリオ | 発生条件 | 結果 |
|---|---|---|
| **古いタブからの上書き** | A が 10:00 に開いたタブで 10:30 に save 。その間に B が別PCで 10:15 に save した | A が B の変更を含まない 10:00 時点のデータで save → **B の変更が消失** |
| **切替中の新規登録** | 切替作業中（10:00-10:30）に C が新規応募者を登録 | 切替後に load する際、C の登録が旧タブに残ったままで、新環境に反映されない |
| **切替後の旧タブ save** | 切替完了後（10:30 以降）に D が 古いタブで save | 旧 index.html から save されるが保存先 Sheets は同じなので、新 UI と齟齬は生じない（データ構造は互換）。ただし D は新 UI を見ていない |

**最大のリスクは「古いタブからの上書き」で、全データ一括送信方式のため小さな編集でも全体が巻き戻る恐れがあります。**

## 2. 切替ウィンドウの事前準備（切替 24h 前まで）

### 2.1 切替予定時間の設定
- 推奨: 平日 **業務時間外**（例: 21:00〜22:00）または 休日
- 応募フォームからの流入が最少の時間帯を選ぶ
- ウィンドウ長: 30〜45 分（MIGRATION_PLAN.md §4 準拠）

### 2.2 他利用者への事前案内（必須）
以下のテンプレートを **24時間前** に社内チャット / メールで送付:

```
【予告】採用管理APS メンテナンス実施
日時: 20XX年X月X日 21:00〜22:00
影響: 上記の時間帯、APS が一時的に利用停止になります
お願い:
  1. 21:00 の 10 分前（20:50）までに、進行中の編集を保存してください
  2. 20:50 以降は 新規登録・編集を停止してください
  3. 20:50 以降に 開いているブラウザタブは、22:00 以降に閉じて開き直してください
  4. 21:00〜22:00 の間、APS は開かないでください
  5. 22:00 以降、同じURL (https://kidera-cyber.github.io/aps-dts-solution/) でアクセスできます
  6. 最初のログイン時に、画面右上に「新しいUIになりました」の案内が出ます
注意: 21:00 以降に 古いタブから save すると、他の人の編集が消えます
緊急連絡: [担当者 連絡先]
```

### 2.3 切替 10 分前（20:50）の最終同期案内
```
【10分前リマインド】APS メンテナンス 21:00 開始
今から 10 分後にメンテナンスが始まります。
いま編集中の内容を保存してから、ブラウザを閉じてください。
```

## 3. 切替ウィンドウ中の手順（担当者が実施）

### Step W1 (21:00): 最終バックアップ取得
```bash
# 1. git tag で現行コードを待避
cd /Users/2ka3kidera/Documents/GitHub/aps-dts-solution
git tag backup-$(date +%Y%m%d-%H%M)-cutover
git push origin --tags
```
```
# 2. Spreadsheet の full copy を取得（直前スナップショット）
Google Sheets → ファイル → コピーを作成
名前: "APS_Spreadsheet_直前_YYYYMMDD_HHMM"
```
```
# 3. 現行本番 を開いて、ブラウザ で JSON バックアップを取得
設定 → 「JSONバックアップを出力」→ aps-backup-YYYYMMDD-HHMM.json を保存
```

### Step W2 (21:05): 他タブの駆逐
- 社内チャットに **【切替開始】全員 APS を閉じてください** を投稿
- 可能なら 全 PC で Chrome の cmd+shift+T で開いた全 APS タブを閉じる
- 旧タブから save されないようにするため、**既存 index.html の冒頭に案内バナー** を挟む（任意）

### Step W3 (21:10): 現行集計値の記録
- 開き直したブラウザで DevTools Console を開く
- 以下のスニペットを実行して結果を保存:
```js
const snapshot = {
  ts: new Date().toISOString(),
  candidates: candidates.length,
  plans: plans.length,
  mediaCosts: mediaCosts.length,
  byStatus: candidates.reduce((a,c)=>{a[c.status]=(a[c.status]||0)+1; return a;}, {}),
  byJob: candidates.reduce((a,c)=>{a[c.job]=(a[c.job]||0)+1; return a;}, {}),
  bySource: candidates.reduce((a,c)=>{a[c.source]=(a[c.source]||0)+1; return a;}, {}),
  byEmployment: candidates.reduce((a,c)=>{a[c.workType]=(a[c.workType]||0)+1; return a;}, {}),
  hired: candidates.filter(c => ['内定','内定承諾','入社決定'].includes(c.status)).length,
  interviews: candidates.filter(c => c.interviewAt && c.status !== '面接不参加').length,
  noshow: candidates.filter(c => c.status === '面接不参加').length,
  offered: candidates.filter(c => c.offerAt).length,
  accepted: candidates.filter(c => c.acceptedAt).length,
  joined: candidates.filter(c => c.joinedAt).length
};
copy(JSON.stringify(snapshot, null, 2));
console.log('スナップショットをクリップボードにコピーしました');
```
- クリップボードを `aps-snapshot-pre-cutover.json` に貼り付けて保存

### Step W4 (21:15): 本番候補をローカル検証
```bash
./scripts/build-prod-candidate.sh
```
```
別ターミナルで ローカルサーバー起動:
cd renewal-prod && python3 -m http.server 8787
```
- ブラウザで http://localhost:8787 を開く
- **READONLY_MODE を有効化** してから GAS 接続:
```js
// DevTools Console
APS_PREVIEW.CLOUD_ADAPTER.setReadOnly(true);
localStorage.setItem('aps_api_url', '{本番 /exec URL}');
localStorage.setItem('aps_api_key', '{本番 API Key}');
await APS_PREVIEW.cloudReload(true);
```
- Step W3 のスナップショットと件数一致を確認

### Step W5 (21:25): 1 件だけの書込テスト（READONLY 解除、ユーザー承認後）
```js
// ユーザー承認を得てから READONLY 解除
APS_PREVIEW.CLOUD_ADAPTER.setReadOnly(false);
// 1件だけ編集（例: 自分自身を仮登録→即削除）
candidates.push(APS_PREVIEW.normalizeCandidate({name:'【切替テスト】', status:'応募受付'}));
await APS_PREVIEW.persist();  // save 実行
// 別タブで旧 index.html を開き、load して 反映を確認
// 確認後、テスト 1件を削除してもう一度 persist
candidates = candidates.filter(c => c.name !== '【切替テスト】');
await APS_PREVIEW.persist();
```

### Step W6 (21:35): ルートカットオーバー（ユーザー承認後）
```bash
cp renewal-prod/index.html index.html
git add index.html
git commit -m "V5: production cutover"
git push origin main
```
- GitHub Pages ビルド完了を待つ（90〜120 秒、`gh api repos/kidera-cyber/aps-dts-solution/pages/builds/latest` で確認可能）

### Step W7 (21:40): 本番URL で最終動作確認
- https://kidera-cyber.github.io/aps-dts-solution/ をリロード
- V5 UI が表示されることを確認
- 設定画面で GAS 接続確認（ping / load）
- Step W3 と同じスニペットでスナップショット取得 → 件数完全一致を確認

### Step W8 (21:45): 利用者への開通案内
```
【開通】APS メンテナンス完了
新しいUIになりました。
URL: https://kidera-cyber.github.io/aps-dts-solution/
最初に画面を開いたら、応募者件数が XXX 件 になっていることを確認してください。
不具合があれば [担当者連絡先]
```

### Step W9 (21:50〜): 監視開始
- MIGRATION_PLAN.md §6 のチェックリストを 1 日 1 回 実施
- 特に **最初の 24 時間** は Console エラー、cleanedDuplicates の異常値、保存失敗を注視

## 4. 競合防止の技術的な補強（オプション）

### 4.1 旧タブからの save を物理的に阻止（切替直前）
切替 5 分前に、現行 `index.html` の `callCloud` を即座に差し替えて「メンテナンス中」で reject させる:
```bash
# 切替直前（20:55）に実行
sed -i '' 's/async function callCloud(/async function __callCloud_disabled(/' index.html
# 冒頭に stub を追加（21:00時点では save を物理的に阻止）
```

### 4.2 版数チェック (任意・GAS側改修が必要)
load で `version: n` を返し、save の payload に `expectedVersion: n` を含める。version が合わなければ save を reject する楽観ロック方式。
→ 現状 GAS ソース未確認のため **現時点では実装しない**。GAS ソース取得後に検討。

## 5. ロールバック時のデータ救済（Pattern D 詳細）

もし切替後 3 時間で不具合が発覚してロールバックする場合:
1. MIGRATION_PLAN.md §5 Pattern A でクライアント復元
2. 以下のフローで新規登録を救済:
   ```js
   // 破損_YYYYMMDD Spreadsheet（カットオーバー後に登録されたデータを含む）を開く
   // Spreadsheet → ファイル → ダウンロード → CSV
   // Spreadsheet バックアップ（カットオーバー直前）を元の名前に戻した後、
   // 旧 UI でダウンロード CSV の 差分行だけ 取込
   ```
3. CSV の差分抽出は手動で行う（切替時刻以降に `createdAt` が新しい行を抽出）

## 6. 競合防止 事前チェックリスト

- [ ] 切替予定時間を 24h 前 に社内全員に通知
- [ ] 10 分前に リマインド送信
- [ ] Step W1 で Spreadsheet バックアップ取得
- [ ] Step W2 で 他タブ駆逐の確認
- [ ] Step W3 で 集計スナップショット取得
- [ ] Step W4 で READONLY で件数一致確認
- [ ] Step W5 の書込テスト承認取得
- [ ] Step W6 のルート差替承認取得
- [ ] Step W7 の切替後確認
- [ ] 1 週間の日次 Spreadsheet スナップショット体制

---
**最終更新**: 2026-12-23（V5.1）
