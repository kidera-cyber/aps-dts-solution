# 本番移行・ロールバック計画

最終更新：2026-12-23（V4.2）

## 1. 現状の棲み分け

| パス | 内容 | 変更 |
|---|---|---|
| `index.html`（本番ルート） | 現行稼働中の採用管理 APS | **変更禁止・無変更を維持** |
| `renewal/index.html` | リニューアル版（V4.2） | 本ディレクトリ内のみ編集 |
| `apsLocal.*`（本番ストレージ） | 本番データ | 承認まで一切触らない |
| `apsPreview.*`（検証ストレージ） | リニューアル版の検証データ | リニューアル版のみ使用 |

## 2. 本番データの保存場所

### 2.1 ローカル（ブラウザ単位）
- `localStorage['apsLocal.candidates.v2']`
- `localStorage['apsLocal.plans.v2']`
- `localStorage['apsLocal.mediaCosts.v1']`
- `localStorage['apsLocal.mediaCommitPlans.v2']`
- `localStorage['apsLocal.halfYearMediaTargets.v1']`
- `localStorage['apsLocal.resumes.v1']`（添付ファイル）
- `localStorage['apsLocal.gasWebAppUrl']`（GAS 接続先）
- `localStorage['apsLocal.gasApiKey']`（API キー）
- `localStorage['apsLocal.cloudSyncConfig']`（同期設定）

### 2.2 クラウド（Google Sheets + Google Drive）
- Google Sheets：GAS WebApp 経由で同期（action='save'/'load'）
- Google Drive：履歴書・職務経歴書バイナリ保存（action='uploadResume'）

## 3. バックアップ手順（本番切替前の必須）

### 手順 A. ブラウザごとのローカルバックアップ
1. 本番 `index.html` をブラウザで開く
2. データ管理 → JSON出力 → 保存先を指定して `aps-backup-YYYYMMDD.json` を保存
3. 各 PC で実施（複数端末運用のため）

### 手順 B. クラウドデータのバックアップ
1. Google Sheets 側で「ファイル → コピーを作成」→ バックアップシートを作る
2. Google Drive 側で履歴書フォルダ全体を右クリック → ダウンロード（ZIP）

### 手順 C. GAS プロジェクトのバックアップ
1. GAS エディタ → プロジェクト名横のメニュー → 「コピーを作成」

## 4. 本番切替手順（承認後）

### Step 1. 最終動作確認（本番切替前）
- `renewal/index.html` のプレビュー URL で全12画面を確認
- 回帰テスト 28/28 PASS を確認
- デザイン承認済みをチームに周知

### Step 2. 本番 `index.html` を差し替える
```bash
# rollback に備えてまず現行本番を退避
cp index.html index.html.bak-$(date +%Y%m%d)
# renewal版を本番にコピー
cp renewal/index.html index.html
```

### Step 3. PREVIEW_MODE を OFF に切替
```js
// index.html 内（旧 renewal/index.html のコピー先）
const PREVIEW_MODE = false;
const PREVIEW_PREFIX = 'apsLocal.';
```

### Step 4. CLOUD_ADAPTER を本番 GAS に差し込み
`docs/PRODUCTION_ADAPTER.md` §4.2 のコードを挿入。

### Step 5. git commit & push & GitHub Pages 反映待ち
```bash
git add index.html index.html.bak-*
git commit -m "chore: switch production to renewal design"
git push origin main
```

### Step 6. 本番URLでの動作確認
- 本番 URL（GitHub Pages のルート `/`）でアクセス
- 以下を確認：
  1. 既存 `apsLocal.*` データが読める（応募者 / 採用計画 / 媒体費用）
  2. GAS ping が成功する
  3. GAS diagnose がデータ件数を正しく返す
  4. 選考ステータス変更 → 自動同期 → Google Sheets に反映される
  5. 履歴書アップロード → Google Drive に保存される

## 5. ロールバック手順（問題発生時）

### Pattern A. クライアントコードのみロールバック（30 秒）
```bash
# 直前のバックアップを戻す
cp index.html.bak-YYYYMMDD index.html
git add index.html
git commit -m "revert: rollback to previous production design"
git push origin main
```
GitHub Pages のビルドが終われば旧UIが即座に復活。`apsLocal.*` データは無影響。

### Pattern B. データが壊れた場合
1. 手順 A でクライアントを旧版に戻す
2. ブラウザごとに「データ管理 → JSON取込」で `aps-backup-YYYYMMDD.json` を復元
3. Google Sheets 側は §3-B のバックアップシートから復元

### Pattern C. GAS が壊れた場合
1. GAS プロジェクト一覧から §3-C のコピー版を復活
2. 新しい WebApp URL を発行
3. `apsLocal.gasWebAppUrl` を書き換え

## 6. 本番切替後の監視項目（1週間）

- [ ] GAS 呼出し成功率（コンソールエラーログ）
- [ ] 複数PCでのデータ同期ズレがないか（同時編集テスト）
- [ ] 履歴書アップロードの Drive 保存成功率
- [ ] 新規応募者登録・編集の保存速度
- [ ] CSV / JSON 入出力の件数一致
- [ ] 月次レポートの値が従前と一致
- [ ] 採用費用の計算結果が従前と一致
- [ ] 媒体別採用進捗が従前と一致

## 7. 承認までの作業禁止事項

**デザイン承認＋本番切替承認がない状態では実施しない：**
- 本番 `apsLocal.*` への書き込み
- 本番 GAS の `save` action 呼出し
- Google Drive への実データアップロード
- `index.html` ルートファイルの変更
- PREVIEW_MODE の `false` 化

リニューアル版の作業は `renewal/` ディレクトリ内のみ。

## 8. 承認・切替判定の推奨チェックリスト

- [ ] デザイン品質確認（12画面 1440px）
- [ ] 全機能確認表（§9 対応表）が全 PASS
- [ ] 回帰テスト 28/28 PASS
- [ ] 本番バックアップ取得完了（§3）
- [ ] GAS バックアップ取得完了（§3-C）
- [ ] ロールバック手順の訓練完了
- [ ] 切替作業ウィンドウの確保（15分以内）
- [ ] 業務停止通知（必要な場合）

## 9. 機能対応表（本番 → リニューアル版）

| 機能 | 本番 | リニューアル V4.2 |
|---|---|---|
| 応募者登録・編集 | ✓ | ✓ |
| 応募者一括更新 | ✓ | ✓ |
| 選考ステータス変更 | ✓ | ✓ |
| 面接日程管理 | ✓ | ✓（カレンダー + 一覧） |
| 履歴書・職務経歴書管理 | ✓ | ✓ |
| PDF/Word/画像取込 | ✓ | ✓（PDF.js 3.11.174 CDN SRI 固定） |
| Google Drive 連携 | ✓ | ✓（uploadResume action） |
| 採用計画 | ✓ | ✓ |
| 媒体別採用コミット進捗 | ✓ | ✓ |
| 固定掲載費 | ✓ | ✓ |
| 成功報酬 | ✓ | ✓ |
| 月次費用配分 | ✓ | ✓ |
| 月次レポート | ✓ | ✓ |
| CSV入出力 | ✓ | ✓（旧APS互換フォーマット） |
| JSONバックアップ・復元 | ✓ | ✓ |
| クラウド同期（GAS） | ✓ | 本番切替時に有効化 |
