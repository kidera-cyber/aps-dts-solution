# CLOUD_ADAPTER 本番接続準備

## 1. 概要

リニューアル版 (`renewal/index.html`) は、本番システム (`index.html`) の GAS / Google Sheets / Google Drive 連携仕様と互換性を保ちつつ、プレビューモードでは完全隔離で動作します。本書は、デザイン承認後に本番データへ接続する際の設計・切替手順・制約を明記します。

## 2. 現状の実装状態

| 項目 | 状態 |
|---|---|
| `PREVIEW_MODE` フラグ | `true` 固定（`renewal/index.html` L958付近） |
| `CLOUD_ADAPTER.callCloud(action, payload)` | 定義済み（L982）。PREVIEW_MODE=true では `mockGasCall` のみ呼ぶ |
| `mockGasCall` | `ping/diagnose/save/load/uploadResume` 5 action を模擬（外部I/Oなし） |
| 本番 `apsLocal.*` ストレージ | **読み書きなし**（検証コードで未参照を実測） |
| 本番 GAS WebApp URL | **fetch しない** |

## 3. 本番 GAS API 契約（既存本番 `index.html` から継承）

action 名・payload・レスポンス形式は本番と完全一致：

```js
// POST application/json to GAS WebApp URL
// body:
{ action: 'load'|'save'|'ping'|'diagnose'|'uploadResume', apiKey: string, payload: any }

// レスポンス（成功）
{ ok:true, ... }
// エラー
{ ok:false, error:string }
```

### 各 action の仕様

- **ping**: `{ok:true, mode:string, version:string}` を返す。接続確認用。
- **diagnose**: `{ok:true, env, candidates:number, plans:number, mediaCosts:number}` を返す。健全性診断。
- **load**: `{ok:true, data:{candidates, plans, mediaCosts, mediaCommitPlans, halfYearMediaTargets}}` を返す。初期ロード。
- **save**: payload に `{candidates?, plans?, mediaCosts?, mediaCommitPlans?, halfYearMediaTargets?}` を含めて送信。`{ok:true, saved:{...件数}}` を返す。
- **uploadResume**: payload に `{originalName, mimeType, bytesBase64, candidateId?}` を含む。Google Drive へ保存し `{ok:true, resume:{fileName, url, fileId, uploadedAt}}` を返す。

## 4. 本番切替時の差し込み方

### 4.1 PREVIEW_MODE を false に切替

`renewal/index.html` の冒頭付近：

```js
const PREVIEW_MODE = false;
const PREVIEW_PREFIX = 'apsLocal.'; // 本番ストレージキーに切替
```

### 4.2 CLOUD_ADAPTER.callCloud を本番 GAS に接続

```js
const CLOUD_ADAPTER = {
  async callCloud(action, payload){
    if(PREVIEW_MODE){ return mockGasCall(action, payload); }
    const url = localStorage.getItem('apsLocal.gasWebAppUrl');
    const apiKey = localStorage.getItem('apsLocal.gasApiKey');
    if(!url || !apiKey){ throw new Error('GAS WebApp URL / API Key が未設定'); }
    const res = await fetch(url, {
      method:'POST',
      headers:{'Content-Type':'application/json'},
      body: JSON.stringify({action, apiKey, payload})
    });
    if(!res.ok){ throw new Error('GAS HTTP '+res.status); }
    const j = await res.json();
    if(!j.ok){ throw new Error('GAS: '+(j.error||'unknown')); }
    return j;
  },
  isConfigured(){
    return !!(localStorage.getItem('apsLocal.gasWebAppUrl') && localStorage.getItem('apsLocal.gasApiKey'));
  }
};
```

### 4.3 既存本番の実装を直接流用

`index.html`（本番）に既にある `callCloud` / `postJson` のコードを、名前空間（apsLocal.*）を変えず、そのまま `renewal/index.html` 側へコピー可能。契約は完全一致なので、挙動差は出ません。

## 5. ストレージキー互換性

| 種別 | 検証モード | 本番モード | 本番 `index.html` の値 |
|---|---|---|---|
| 応募者 | `apsPreview.candidates.v2` | `apsLocal.candidates.v2` | ✓ 同一 |
| 採用計画 | `apsPreview.plans.v2` | `apsLocal.plans.v2` | ✓ 同一 |
| 媒体費用 | `apsPreview.mediaCosts.v1` | `apsLocal.mediaCosts.v1` | ✓ 同一 |
| 媒体コミット計画 | `apsPreview.mediaCommitPlans.v2` | `apsLocal.mediaCommitPlans.v2` | ✓ 同一 |
| 半年目標 | `apsPreview.halfYearMediaTargets.v1` | `apsLocal.halfYearMediaTargets.v1` | ✓ 同一 |
| 履歴書バイナリ | `apsPreview.resumes.v1`（Blob） | `apsLocal.resumes.v1` | ✓ 同一 |

**データ移行不要**：本番切替時、既存 `apsLocal.*` キーが自動的に読まれます。

## 6. 隔離保証（プレビューから本番への誤侵入を防ぐ）

- プレビューモード中は **`apsLocal.*` を一切 `get/set` しない**（コード検索で確認可能）
- プレビューモード中は **外部 fetch（GAS WebApp）を一切呼ばない**
- システム設定画面に「隔離検証（ライブ）」セクションを配置し、現在使用中のキー・GAS 呼出・API Key を可視化
- 回帰テスト #28「プレビュー隔離」で検証（apsLocal.* に get/set が走った場合は FAIL）

## 7. 同期設計の継承

既存本番の自動同期仕様（`autoSync.intervalMs`, `lastPulledAt`, 競合解決）はそのまま流用可能です。本番切替時、`setInterval` 起動処理のみ有効化します。

## 8. 通信失敗時の処理

- GAS 呼出し失敗 → ユーザーに通知バナー＋ローカル localStorage へ継続書込み（既存本番と同じ）
- 次回オンライン時に `save` リトライ（将来実装の余地）
- オフライン編集は現在の localStorage に残るため、データ消失リスクなし

## 9. 未確認事項

- **本番 GAS 本体のソース**は確認できていません。action 名・レスポンス形式は本番 `index.html` のクライアント側呼出しから逆算した仕様です。
- `uploadResume` の Google Drive フォルダ ID、共有設定、画像変換ルールは GAS 側実装に依存。
- クラウド同期の衝突解決（CRDT / 最終書込み勝ち / バージョン番号）の方針も GAS 側実装に依存。

これらは本番 GAS のソースを提供いただければ即座に差分を洗い出せます。
