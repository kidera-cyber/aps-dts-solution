# GAS 読み取り専用自動取得ガイド（代替案 C）

V6-0 向け。`script.projects.readonly` + `script.deployments.readonly` の
**最小 2 スコープ**で GAS ソース・デプロイ情報を自動取得する手順です。

書き込み系（`script.projects` / `script.deployments` / `script.webapp.deploy`
/ `drive.file` など）は**一切要求しません**。

---

## あなたが行う作業（合計 5〜8 分）

### ① Apps Script API を自分のアカウントで有効化（30 秒・1クリック）

1. ブラウザで下記を開く：
   **https://script.google.com/home/usersettings**
2. 「**Google Apps Script API**」のトグルを **ON** にする
3. そのまま閉じて OK

### ② GCP プロジェクト + OAuth クライアント作成（5 分・初回のみ）

1. ブラウザで下記を開く：
   **https://console.cloud.google.com/**
2. 上部の **プロジェクト選択プルダウン** → 「**新しいプロジェクト**」
   - プロジェクト名：`aps-gas-readonly` （任意）
   - 組織：なし でも可
   - 「作成」
3. 作成完了後、同じプロジェクトを選択した状態で左上メニュー → **API とサービス** → **ライブラリ**
4. 検索欄に `Apps Script API` と入力 → 表示される「Apps Script API」をクリック → **有効にする**
5. 左サイド → **OAuth 同意画面**
   - User Type: **外部** → 作成
   - アプリ名：`APS GAS Readonly Fetch` （任意）
   - サポートメール：あなたのメール
   - デベロッパー連絡先：あなたのメール
   - 「保存して次へ」
   - **スコープ画面はそのまま「保存して次へ」**（スコープはここでは追加しない。認証時に動的に要求されます）
   - **テストユーザー**：あなた自身のメールアドレスを追加 → 「保存して次へ」
   - 概要 → 「ダッシュボードに戻る」
6. 左サイド → **認証情報** → 上部「**+ 認証情報を作成**」 → **OAuth クライアント ID**
   - アプリケーションの種類：**デスクトップ アプリ**
   - 名前：`APS Readonly Client` （任意）
   - 「作成」
7. ポップアップで「**JSON をダウンロード**」をクリック
   - ダウンロードされたファイル名は `client_secret_xxxxxxxx.json` のような形式
8. ダウンロードしたファイルを下記パスに**リネーム保存**：
   ```
   ~/aps-gas-source/notes/oauth-client.json
   ```
   （Finder の `Cmd+Shift+G` で `~/aps-gas-source/notes/` と入力してその場所を開いてから、ファイルをドラッグしてリネーム）

### ③ スクリプト ID を取得（1 分）

1. 対象の採用管理APS が使用している Google スプレッドシートを開く
2. **拡張機能** → **Apps Script** をクリック
3. 開いた Apps Script エディタの URL をコピー：
   ```
   https://script.google.com/.../d/XXXXXXXXXXXXXXXXXX/edit
                                 ^^^^^^^^^^^^^^^^^^^^
   ```
4. この `XXXX…` の部分（スクリプトID）をチャットに貼り付けて私に教えてください

### ④ ブラウザ認証（私が実行後、自動で開くもの）

私がソース取得スクリプトを実行すると、ブラウザが自動で開きます：

1. Google アカウントを選択（スプレッドシートの持ち主アカウント）
2. 「このアプリは Google で確認されていません」と警告が出る場合 →
   「**詳細**」→ 「**APS GAS Readonly Fetch（安全ではないページ）に移動**」
   （これはあなたが作成した個人用クライアントなので安全です）
3. 要求権限の一覧を確認（**以下 2 つのみ表示されます**）：
   - Google Apps Script プロジェクトの表示
   - Google Apps Script のデプロイの表示
4. 「許可」をクリック
5. 「認証が完了しました」のページが開けば完了、タブを閉じて OK

---

## 私が行う作業（自律実行）

1. `~/aps-gas-source/notes/oauth-client.json` の存在確認
2. `python3 scripts/gas-readonly-fetch.py <SCRIPT_ID>` 実行
3. 認証成功後、以下を自動取得：
   - エディタ最新版 (HEAD-editor/) 全 `.gs` `.html` `appsscript.json`
   - デプロイ済み各バージョン (deployed-v1/, v2/, ...) のソース
   - デプロイ一覧 (notes/deployments-*.json)
   - バージョン一覧 (notes/versions-*.json)
   - プロジェクトメタ (notes/project-meta-*.json)
4. `bash scripts/gas-intake-scan.sh` で秘密情報スキャン
5. エディタ最新版 vs 本番稼働版 の差分を diff で算出
6. V5.4 CLOUD_ADAPTER と GAS API の照合
7. 必要な互換性修正を `renewal/index.html` に反映
8. 回帰 131 ケース再実行
9. prod / readonly 候補再ビルド
10. 本番移行可否 Go/No-Go 判定

---

## 作業完了後のクリーンアップ

GAS 仕様検証が完了したら、以下で認証を取り消せます：

1. https://myaccount.google.com/permissions
2. 「APS GAS Readonly Fetch」を選択
3. 「アクセス権を削除」

ローカル側のクリーンアップ：
```bash
rm -f ~/aps-gas-source/notes/oauth-token.json
# oauth-client.json は再度取得する場合に備えて残すか、同じく削除してください
```

GCP プロジェクト自体も不要になれば削除可能です（GCP Console → IAM と管理 → プロジェクトを削除）。
