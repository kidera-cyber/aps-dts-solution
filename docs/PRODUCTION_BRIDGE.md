# 本番運用接続の設計書（M10）

リニューアル版 (`/renewal/index.html`) を **PREVIEW モード** から **本番モード** に切替える際の接続方式。

> 本番への実接続・書込み・切替は **ユーザー承認後に実施**。現時点ではコード設計と、モック/本番配線用のスイッチのみを準備。

---

## 1. 現状（PREVIEW_MODE = true）

| 項目 | 現状 |
|------|------|
| ストレージキー | `apsPreview.*` のみ（`apsLocal.*` は読み書きしない） |
| GAS 同期 | 実行しない |
| API Key 参照 | しない |
| CSV/JSON | 旧APS互換フォーマット（23列/7列/17列）で出力。構造は本番と同一 |
| JSONバックアップ | `{candidates, plans, mediaCosts, mediaCommitPlans, halfYearMediaTargets, _previewMode:true}` |

---

## 2. 本番接続方式（未実装・設計のみ）

### 2.1 既存ストレージキーとの互換性

本番 `/index.html` は以下のキーを使用：

```
apsLocal.candidates.v2
apsLocal.plans.v2
apsLocal.mediaCosts.v1
apsLocal.mediaCommitPlans.v1
apsLocal.halfYearMediaTargets.v1
apsLocal.gasWebAppUrl
apsLocal.gasApiKey
apsLocal.cloudSyncConfig
```

リニューアル版の切替は **`PREVIEW_MODE` フラグ** と **`PREVIEW_PREFIX`** 定数の変更のみ：

```js
// 現在
const PREVIEW_MODE = true;
const PREVIEW_PREFIX = 'apsPreview.';

// 本番切替時
const PREVIEW_MODE = false;
const PREVIEW_PREFIX = 'apsLocal.';
```

これでデータ形状を一切変えずに本番 localStorage にぶら下がる。`normalizeCandidate / normalizePlan / normalizeMediaCost` は既に本番から移植済みで、保存フィールド名も同一。

### 2.2 既存クラウド接続設定との互換性

本番の同期設定は：

- `apsLocal.gasWebAppUrl` — GAS WebApp URL
- `apsLocal.gasApiKey` — API Key
- `apsLocal.cloudSyncConfig` — 自動同期設定

本番切替時は、`loadLocal()` でこれらを読んで `window.APS_CONFIG` を構築。リニューアル側でも本番と同じ値を参照する。

**プレビュー中は絶対に読まない**。システム設定ページの「隔離検証」ブロックで、本番キーの存在／未存在を表示する（表示のみ、変更しない）。

### 2.3 既存API接続仕様（GAS WebApp）

本番の GAS action 一覧：

- `syncAll` — 全データ双方向同期
- `uploadResume` — 履歴書ファイルアップロード
- `fetchStatus` — サーバ側ステータス
- `pushCandidate` / `pushMediaCost` — 個別更新

リニューアル版の本番モード実装は：

```js
async function gasCall(action, payload){
  if(PREVIEW_MODE) throw new Error('プレビューモードではGAS呼出は禁止');
  const url = localStorage.getItem('apsLocal.gasWebAppUrl');
  const key = localStorage.getItem('apsLocal.gasApiKey');
  if(!url || !key) throw new Error('GAS接続未設定');
  const res = await fetch(url, {
    method:'POST',
    headers:{'Content-Type':'application/json'},
    body: JSON.stringify({action, apiKey:key, payload})
  });
  if(!res.ok) throw new Error('GAS: '+res.status);
  return await res.json();
}
```

**本番接続前のモックテスト**：`APS_PREVIEW.gasCallMock(action, payload)` を公開し、固定レスポンスで動作確認する。

### 2.4 GAS 同期・自動更新・編集中の同期制御

- 定期同期（既存：5分間隔）はリニューアルでも継続可能だが、**ドロワー/モーダル開中はスキップ** する（編集競合回避）
- 保存失敗時：ローカルは保持、`sync-pill` を `off` 表示＋トースト通知。次回手動保存で再試行
- オフライン時：`navigator.onLine === false` で自動同期停止、オフライン表示

### 2.5 CSV入出力・JSONバックアップ

**既にリニューアル側で完全互換**。本番と同じカラム構成（23/7/17列）、同じCSVエスケープ、同じJSONスキーマ。
本番切替時に追加変更不要。

---

## 3. 切替手順（承認後）

1. **本番 `/index.html` は無変更のまま、`/renewal/index.html` を本番モードに切替**
   - `PREVIEW_MODE = false` + `PREVIEW_PREFIX = 'apsLocal.'`
   - GAS呼出関数を実装（`gasCall`, `syncAll`, `uploadResume`）
   - 編集中の同期制御コードを追加
2. **モックAPIで動作確認**（`APS_PREVIEW.gasCallMock`）
3. **ユーザーが dev 環境で本番モード動作確認**
4. **承認後、`/index.html` を `/renewal/index.html` で置換するか、ハンドラ付リダイレクトで切替**
5. 旧 `/index.html` は `/legacy/index.html` に退避（ロールバック用）

---

## 4. ロールバック手順

### 即時ロールバック（本番UI に戻す）

```bash
cd /Users/2ka3kidera/Documents/GitHub/aps-dts-solution
git checkout adb5125 -- index.html   # 本番の最後の良好版
git commit -m "revert: rollback to stable index.html"
git push origin main
```

### プレビューサブパスだけ消す

```bash
git rm -r renewal/
git commit -m "revert: remove renewal preview"
git push origin main
```

### 完全リセット（PR未マージ前）

`ui-renewal` ブランチを削除するだけ。`main` は無変更。

```bash
git branch -D ui-renewal
```

---

## 5. 本番接続前チェックリスト（ユーザー承認用）

- [ ] システム設定ページ「隔離検証」で本番キーへの読み書きがないことを確認済
- [ ] 回帰テスト 21 項目すべて PASS（`APS_PREVIEW.runRegressionChecks()`）
- [ ] 6幅スクリーンショット取得済（1920/1440/1280/1024/768/390）
- [ ] 新旧集計値一致確認済（PART I ケース）
- [ ] CSV/JSON 旧APS互換の往復確認済
- [ ] PDF取込 のサンプル請求書で解析OK
- [ ] 印刷プレビューで月次レポートが1〜2ページに収まる
- [ ] ドロワー保存バリデーション（必須/メール/電話/URL/面接日時）
- [ ] 危険操作に二段階確認
- [ ] `ui-renewal` ブランチが main を上書きしないことを git diff で確認
- [ ] プレビュー公開対象ファイル一覧（下記）が `/renewal/` 配下に限定

### プレビュー公開対象ファイル一覧

```
renewal/index.html    # 単一HTMLアプリ（約3,200行）
docs/MASTER_PLAN.md
docs/DESIGN_SYSTEM.md
docs/FUNCTION_MAPPING.md
docs/DEVELOPMENT_STATUS.md
docs/REGRESSION_TEST_REPORT.md
docs/HANDOVER.md
docs/PRODUCTION_BRIDGE.md   # 本ファイル
```

**本番 `/index.html` および既存のストレージ/GAS/スプレッドシート は一切変更しない**。
