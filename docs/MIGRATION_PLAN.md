# 本番移行・ロールバック計画

最終更新：2026-12-23（V5 リリース候補完成）

## 1. 現状の棲み分け（V5時点）

| パス | 内容 | 公開 | 変更 |
|---|---|---|---|
| `index.html`（本番ルート） | 現行稼働中の採用管理 APS | 本番URL | **変更禁止・無変更を維持（V3/V4/V4.2/V5 で 1 行も変更なし）** |
| `renewal/index.html` | V4.2 デザイン + V5 CLOUD_ADAPTER（PREVIEW_MODE=true・モック） | プレビューURL | 本ディレクトリ内のみ編集 |
| `renewal-prod/index.html` | 本番リリース候補（PREVIEW_MODE=false・`apsLocal.*`・`aps_api_url/key`） | **非公開（.gitignore）** | ビルダー経由でのみ生成 |
| `scripts/build-prod-candidate.sh` | renewal → renewal-prod 自動変換（sed 2行差替） | — | 本番ビルド手順 |
| `apsLocal.*`（本番ストレージ） | 本番データ | — | 承認まで一切触らない |
| `apsPreview.*`（検証ストレージ） | リニューアル版の検証データ | — | リニューアル版のみ使用 |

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

## 4. 本番切替手順（承認後・V5 版 10 ステップ）

### Step 1. 現行バージョンの保全
```bash
cd /Users/2ka3kidera/Documents/GitHub/aps-dts-solution
git tag backup-$(date +%Y%m%d)-pre-v5
git push origin --tags
```

### Step 2. 本番データのバックアップ
§3 の 手順 A / B / C を全部実施。

### Step 3. 現行データ件数・集計値の記録
現行本番で下記を取得し、別ファイルに保存（移行後の比較基準）：
- 応募者総件数、ステータス別人数、職種別人数、雇用形態別人数、応募経路別人数
- 面接予定件数（interviewAt あり & 面接不参加以外）
- 内定数、内定承諾数、入社決定数
- 採用費用（今月／当年累計）
- `JSON.stringify({c:candidates.length, p:plans.length, m:mediaCosts.length})` をコンソールから取得

### Step 4. 本番接続用リリース候補の確認
```bash
./scripts/build-prod-candidate.sh
```
出力で `PREVIEW_MODE=false`, `PREVIEW_PREFIX='apsLocal.'`, `CLOUD_ADAPTER.mode='production'`, `CLOUD_API_URL_KEY='aps_api_url'` を確認。V5 では PREVIEW_MODE と PREVIEW_PREFIX の 2 行だけが差分のため、CLOUD_ADAPTER の差込コードは **不要**（ビルド時に自動で本番モードになる）。

### Step 5. 既存データとの互換性確認
`renewal-prod/index.html` を 127.0.0.1:8787（または任意のローカルサーバ）で起動し、Step 2 の JSON バックアップを データ管理 → JSON取込 で読み込む。Step 3 の集計値と一致することを確認する（1 件でも差異があれば先に進まない）。

### Step 6. 読み取り専用での本番接続確認
1. 同じ 127.0.0.1:8787 の `renewal-prod/index.html` で、設定画面に 本番 GAS WebApp URL と API Key を入力
2. 「接続確認（ping）」→ ok
3. 「クラウドから再読込（load）」→ 成功、候補者件数が Step 3 と一致
4. この段階では save は **絶対に実行しない**

### Step 7. 新旧データ件数・集計値比較
Step 6 で load した結果について、Step 3 と同じ集計を取得。全て一致することを確認する。

### Step 8. 承認後の限定的な更新テスト（ユーザー最終承認が必要）
1. 隔離環境の renewal-prod/ 上で 1 件だけ候補者を編集
2. 「クラウドへ反映（save）」→ ok、`cleanedDuplicates` を記録
3. 本番 index.html（別タブ）で load → その 1 件が反映されていることを確認
4. 一致を確認したら、その 1 件を元に戻して再度 save（データを元通りに戻す）

### Step 9. 正式な本番切り替え（ユーザー最終承認が必要）
```bash
cp renewal-prod/index.html index.html
git add index.html
git commit -m "V5: production cutover (candidate → root)"
git push
```
GitHub Pages ビルド完了（90〜120 秒）を待つ。

### Step 10. 切り替え後の監視開始
§6 のチェックリストに従い、1 週間の監視を開始。

## 5. ロールバック手順（問題発生時）

### Pattern A. クライアントコードのみロールバック（想定約 2 分）

**本手順はユーザー自身が手動実行してください。** 本書は参考用の記載であり、Claude Code が自動実行することはありません。

```bash
# カットオーバーのコミットを取り消し
git revert HEAD
git push origin main
```
もしくは §4 Step 1 で作成した tag から index.html だけを復旧：
```bash
git checkout backup-YYYYMMDD-pre-v5 -- index.html
git commit -m "revert: rollback index.html to pre-V5"
git push origin main
```
GitHub Pages のビルド（実測 90〜120 秒）が終われば旧 index.html が公開に戻る。`apsLocal.*` のブラウザデータは無影響。

> 注: V4.2 ドキュメントで「30 秒」と書いていたのは git revert の実行時間のみでした。公開反映は GitHub Pages ビルドに依存するため、V5 版では 90〜120 秒と訂正しています。

### Pattern B. データが壊れた場合
1. 手順 A でクライアントを旧版に戻す
2. ブラウザごとに「データ管理 → JSON取込」で `aps-backup-YYYYMMDD.json` を復元
3. Google Sheets 側は §3-B のバックアップシートから復元

### Pattern C. GAS が壊れた場合
1. GAS プロジェクト一覧から §3 手順 C のコピー版を復活
2. 新しい WebApp URL を発行（ユーザー自身が実施）
3. 各PCの設定画面で `aps_api_url` を更新（API Key は旧キーを再入力）

### Pattern D. 切替後に登録された新規データの保護（V5 で追加）

Pattern B で旧データに戻す場合、切替後に追加・更新された候補者を失わないように下記を保険として用意する：

1. §4 Step 9 の直前に **Spreadsheet の full copy** を再度取得（Step 2 とは別の、カットオーバー直前スナップショット）
2. 切替後 1 週間は **毎日 Spreadsheet のコピー** を保存（日次スナップショット）
3. Pattern B 実行時:
   - 日次スナップショットのうち、できるだけ新しい時点に戻す
   - カットオーバー後〜ロールバック時点までの新規候補者行は、最新 Spreadsheet（破損_YYYY-MM-DD）から **行だけを抽出して** 復元 Spreadsheet に追記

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
- 本番 GAS の `save` / `uploadResume` action 呼出し
- Google Drive への実データアップロード
- ルート `index.html` の変更
- `renewal-prod/` を GitHub Pages に公開すること
- API Key / WebApp URL / Spreadsheet ID / Drive フォルダ ID をチャットや公開ファイルに記載すること
- 本番 Spreadsheet への直接編集
- GAS プロジェクトの再デプロイ

リニューアル版の作業は `renewal/` ディレクトリ内のみ。本番リリース候補の生成は `renewal-prod/`（.gitignore）のみ。

## 8. 承認・切替判定の推奨チェックリスト

- [ ] デザイン品質確認（12画面 1440px）
- [ ] 全機能確認表（§9 対応表）が全 PASS
- [ ] 回帰テスト 56/56 PASS（V5 で 28 → 56 件に拡張）
- [ ] 本番バックアップ取得完了（§3 手順 A / B / C）
- [ ] V5-F 集計一致確認済み（candidates 100件 / 1000件、mediaCosts 6ヶ月全一致）
- [ ] ロールバック手順の訓練完了（§5 Pattern A〜D）
- [ ] 切替作業ウィンドウの確保（30〜45分、ユーザー承認待ち時間を含む）
- [ ] 業務停止通知（必要な場合）
- [ ] 日次 Spreadsheet スナップショット体制の確認（Pattern D）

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
