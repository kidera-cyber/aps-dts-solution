# 本番移行計画（APS リニューアル版 → 本番切替）

最終更新：2026-12-22

本書は、プレビュー公開済みのリニューアル版を現行本番システム (`https://kidera-cyber.github.io/aps-dts-solution/`) と置き換える際の作業手順書です。
**本切替作業は必ず利用者の明示承認を得てから実施してください。** 承認なしに本番 `/index.html` を変更することはありません。

---

## 1. 現在の本番データの保存場所と取得方式

| データ | 保存場所 | 読み取りキー / 経路 |
|---|---|---|
| 応募者 | ブラウザ localStorage | `apsLocal.candidates.v2` |
| 採用計画 | 同上 | `apsLocal.plans.v2` |
| 媒体費用 | 同上 | `apsLocal.mediaCosts.v1` |
| 媒体コミット | 同上 | `apsLocal.mediaCommitPlans.v1` |
| 半期目標 | 同上 | `apsLocal.halfYearMediaTargets.v1` |
| GAS 接続 | 同上 | `apsLocal.gasWebAppUrl` / `apsLocal.gasApiKey` |
| クラウド保存 | Google Sheets（GAS経由） | `callCloud('save'|'load')` |
| 履歴書ファイル | Google Drive | `callCloud('uploadResume')` |

本番は PC ごとの localStorage を主にし、`callCloud('save'|'load')` でスプレッドシートと同期しています。複数 PC 間の共有は GAS 経由で成立。

## 2. リニューアル版との互換性

| 項目 | 互換性 | 根拠 |
|---|---|---|
| CAND_KEYS 23列 | ✅ 完全互換 | `renewal/index.html` の `CAND_KEYS` が本番と1対1 |
| PLAN_HEADERS 7列 | ✅ 完全互換 | 同上 |
| MEDIA 17列 | ✅ 完全互換 | 同上 |
| halfYearMediaTargets 構造 | ✅ 完全互換 | `{ periodStart, periodEnd, targets:{} }` |
| mediaCommitPlans 構造 | ✅ 完全互換 | `[{ id, media, target }]` |
| GAS action 契約 | ✅ 完全互換 | `ping / diagnose / save / load / uploadResume` |
| JSON バックアップ | ✅ 完全互換 | 本番ファイルの import が成功することを回帰テスト C20 で検証 |
| CSV 入出力 | ✅ 完全互換 | ヘッダ順・カラム名・改行コードが一致 |

## 3. 本番切替前のバックアップ手順

本切替前に、以下を順に実施してください。

1. **本番システムを開く**（現行 PC）：`https://kidera-cyber.github.io/aps-dts-solution/`
2. **データ管理 → JSONバックアップ**：ダウンロードした `aps-backup-YYYYMMDD.json` を安全な場所に保存
3. **GASスプレッドシートのスナップショット**：
   - Google Drive → `APS_Data` スプレッドシート → ファイル → ダウンロード → Excel
   - または「変更履歴」で切替作業前のタイムスタンプを記録（復元用）
4. **GAS プロジェクトのバージョン固定**：Apps Script エディタ → デプロイ → バージョン管理 → 「切替前バックアップ」として現デプロイを命名
5. **本番 index.html のアーカイブ**（念のため）：git リポジトリに現状のタグ `backup-pre-renewal-$(date +%Y%m%d)` を打つ

## 4. 本番接続時の確認手順

本切替実施時（承認後）、以下の順で進めてください。

1. **ブランチ作成**：`git switch -c prod-switch-YYYYMMDD`
2. **PREVIEW_MODE オフ**：`renewal/index.html` の以下を変更
   ```js
   const PREVIEW_MODE = false;          // true → false
   const PREVIEW_PREFIX = 'apsLocal.';  // 'apsPreview.' → 'apsLocal.'
   ```
3. **CLOUD_ADAPTER 差し替え**：`callCloud()` 内の `mockGasCall()` を本番 GAS fetch 呼び出しに差し替え（本番 `/index.html` の `callCloud()` 相当）
4. **PDF.js のローカル同梱**（推奨）：外部 CDN 依存を外す場合は `renewal/vendor/pdf-3.11.174/` 配下にコピーし、`<script src>` を相対パスに変更
5. **本番 index.html の置き換え**：`cp renewal/index.html index.html`
6. **ローカル検証**：`python3 -m http.server 8000` で開き、以下を確認
   - サイドバー「システム設定」→「クラウド接続診断」から順に ping/load/save 成功
   - 回帰テスト 28件 PASS
   - サンプル応募者 10名 + サンプル計画 + サンプル媒体費用 + サンプルコミット計画が表示される（既存 apsLocal.* を優先使用のため、既存データがあればそちら）
7. **コミット & push**：`main` ではなく `prod-switch-*` ブランチへ
8. **Pull Request でレビュー**：少なくとも 1名の承認
9. **merge & GitHub Pages ビルド**：`built` ステータス確認
10. **本番URLで最終確認**（下記 § 5 を全件実行）

## 5. 新旧の件数・集計値の比較手順

新旧比較は、本切替後に必ず「同じクエリで同じ答え」になることを確認します。

| 比較項目 | 新 (renewal) の確認方法 | 旧 (production) の確認方法 | 期待 |
|---|---|---|---|
| 応募者件数 | 応募者管理 → 件数バー | 応募者一覧 → 件数バー | 一致 |
| 当月応募 | ダッシュボード「今月応募」 | ダッシュボード「今月応募」 | 一致 |
| 内定承諾 | ダッシュボード「内定承諾」 | 同上 | 一致 |
| 採用枠4区分 | ダッシュボード「採用枠別」 | ダッシュボード「採用枠別」 | 一致 |
| 当月費用 | 採用費用管理 → 今月合計 | 同上 | 一致 |
| 半期目標達成率 | 月次レポート | 月次レポート | 一致 |

**自動比較用クエリ**（開発者コンソール、両サイトで実行）：

```js
// 本番 / リニューアル 両方で同じ結果になることを確認
const keys = ['apsLocal.candidates.v2','apsLocal.plans.v2','apsLocal.mediaCosts.v1',
              'apsLocal.mediaCommitPlans.v1','apsLocal.halfYearMediaTargets.v1'];
keys.forEach(k => {
  const v = localStorage.getItem(k);
  console.log(k, v ? JSON.parse(v).length ?? Object.keys(JSON.parse(v)).length : '(none)');
});
```

## 6. データ欠損時の復旧手順

本切替後、「データが見当たらない」症状が出た場合：

1. **ブラウザ再読込**（キャッシュクリア付き：`Shift+Reload`）
2. **データ管理 → JSON復元** に § 3 で取得したバックアップを投入
3. それでも不整合の場合：**GAS からクラウド再取得**
   - システム設定 → クラウド接続診断 → `load` を実行
   - 得た JSON を「データ管理 → JSON復元」で投入
4. スプレッドシートからの直接復元：§ 3 の Excel ダウンロードを CSV 化し「データ管理 → CSV取込（上書き）」

## 7. 旧バージョンへのロールバック手順

本切替で致命的問題が発生した場合、以下のいずれかで旧版に戻せます。

### 方法A: 1ファイル置換（最速、5分以内）

```bash
cd /path/to/aps-dts-solution
git switch main
git revert <prod-switch commit>
git push origin main
# GitHub Pages が自動再デプロイ（~1-2分）
```

### 方法B: 強制リセット（破壊的、承認必須）

```bash
git switch main
git reset --hard <backup-tag>
git push --force origin main   # ← 要利用者承認
```

### 方法C: ブラウザ側で旧版強制表示

本番 URL は `/` と `/renewal/` の両方を残す運用にすれば、ユーザーは即座に `/renewal/` → `/` に戻せます（最もリスクが低い段階的切替）。

## 8. GAS 未確認事項

以下は本切替前に GAS 側を実測で確認する必要があります（プレビューモードでは未検証）。

| 項目 | 確認方法 | 判定基準 |
|---|---|---|
| `callCloud('save')` の最大ペイロード | 1000件応募者 + 100件計画で POST | 20秒以内に 200 応答 |
| `callCloud('uploadResume')` の最大ファイルサイズ | 10MB PDF を upload | 30秒以内に Drive URL 返却 |
| Apps Script 実行時間制限 | 連続 5 回 save | 制限 (6分/日) に抵触しない |
| Drive フォルダ権限 | uploadResume 先フォルダのオーナー確認 | 本番運用担当がオーナー |
| 同時アクセス競合 | 2PCから同時 save | 後勝ちで整合、データ欠損なし |

## 9. 本番切替後の確認事項

切替完了から 24時間、以下を毎時チェック：

- [ ] ダッシュボード KPI が正しく表示される
- [ ] 応募者の新規登録 → クラウド保存 成功
- [ ] 履歴書アップロード → Drive 保存 成功
- [ ] 複数 PC 間での共有確認（PC-A で登録 → PC-B で表示）
- [ ] CSV 取込/出力 問題なし
- [ ] GAS 実行ログにエラーなし（Apps Script → 実行数）
- [ ] 現場ユーザー 3 名以上から「違和感なし」の feedback 取得

72時間問題なければ `/renewal/` ディレクトリ削除を検討（任意）。

---

## 承認フローの原則

- 本書の 4〜7 の作業は **利用者の書面/チャットでの明示承認** が前提
- 本番データへの書き込み（save API 呼出）は **PREVIEW_MODE=false 切替後のみ**
- ロールバック方法Aは即時実行可、方法Bは **再度の明示承認** が必要
- GAS プロジェクトの編集は **本番運用担当（木寺氏）のみ** が実施
