# 引き継ぎ資料

## このファイルの目的

別セッション／別時刻／別エージェントが作業を再開する際、現在の状況を把握し、途中から継続できるようにするためのメモ。

## 絶対に守ること

1. **本番 `/index.html` を触らない**
2. **本番 GAS、スプレッドシート、API Key を触らない／読み出さない**
3. **応募者 PII をコード・ログ・スクリーンショットに含めない**
4. **本番 main ブランチへの push は、ユーザー承認後の M10 のみ**
5. **storageKey, candidate/plan/mediaCost フィールド名, GAS action 名, CSV/JSON 構造を変更しない**

## 現在の状態

- 作業ディレクトリ: `/Users/2ka3kidera/Documents/GitHub/aps-dts-solution`
- 現在ブランチ: `ui-renewal`
- main: `adb5125`（**無変更**）
- 追加ファイル:
  - `docs/MASTER_PLAN.md`
  - `docs/DESIGN_SYSTEM.md`
  - `docs/FUNCTION_MAPPING.md`
  - `docs/DEVELOPMENT_STATUS.md`
  - `docs/REGRESSION_TEST_REPORT.md`
  - `docs/HANDOVER.md`（本ファイル）
  - `renewal/index.html`（骨格＋ダッシュボードまで）

## プレビュー運用

```bash
cd /Users/2ka3kidera/Documents/GitHub/aps-dts-solution
python3 -m http.server 8000
# → http://localhost:8000/renewal/
```

- `PREVIEW_MODE = true` が renewal 内のフラグ
- `storageKey` は `apsPreview.*` namespace
- クラウド同期（callCloud）は呼ばない
- 本番 `aps_api_url` / `aps_api_key` は読まない
- 初回ロード時にゼロ件なら、同梱のシードデータを localStorage に入れる

## 再開時のチェックリスト

1. `git status` で未コミットの変更がないか
2. `git log --oneline -10` で直近コミット確認
3. `docs/DEVELOPMENT_STATUS.md` で完了・進行中を確認
4. `docs/MASTER_PLAN.md` でマイルストーン確認
5. 作業続行

## 次に実装すべき優先順位

1. **M3 ダッシュボード仕上げ**（6段構成、PRM 準拠）
2. **M4 応募者管理**（一覧＋ドロワー詳細）
3. **M5 選考進捗 + 面接スケジュール + 対応タスク**
4. **M6 採用計画 + 媒体管理 + 採用費用**
5. **M7 採用分析 + 月次レポート**
6. **M8 データ管理 + システム設定**
7. **M9 回帰テスト ＋ 6幅スクリーンショット**
8. **M10 公開候補報告（承認待ち）**

## 既存コードからロジックを移植するときの注意

旧 `index.html` の該当関数を読み取り、コピーして storageKey だけ `apsPreview.*` に差し替える。他の変更はしない（既存ロジック変更はテスト範囲が膨大になる）。

## 連絡が必要な停止条件

Part K の条件に該当したときのみ、作業を止めてユーザーに確認:
- 本番データ書込/削除/上書き
- 既存API仕様変更
- GAS/シート構造変更
- 既存機能廃止
- 本番公開反映
- PRM 側変更
- 重大データ消失/セキュリティリスク
- 課金・認証要外部サービス
