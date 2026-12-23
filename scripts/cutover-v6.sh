#!/usr/bin/env bash
# V6 Cutover - フロントエンドのみの差替
#
# 実行ステップ:
#   1. 事前チェック (git clean, working tree, 最新候補ハッシュ照合)
#   2. 本番 index.html を index.html.pre-v6-backup.<ts> にリネーム (フォールバックコピー)
#   3. renewal-prod/index.html を index.html にコピー
#   4. git tag v6-cutover-<ts> (push 前の状態をマーク)
#   5. commit + push
#   6. 完了レポート (本番/ロールバック URL、ハッシュ、ロールバック手順)
#
# 本スクリプトは GAS / Sheets / Drive には一切触れない。
# ロールバック: `bash scripts/cutover-v6-rollback.sh` もしくは
#               `git revert <cutover commit>` && `git push`
#
# 使い方:
#   DRY-RUN (差替なし・確認のみ): bash scripts/cutover-v6.sh --dry-run
#   本実行:                        bash scripts/cutover-v6.sh --execute
#
# ユーザー承認後にのみ --execute を渡してください。

set -euo pipefail

cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

MODE="${1:---dry-run}"
if [[ "$MODE" != "--dry-run" && "$MODE" != "--execute" ]]; then
  echo "Usage: bash scripts/cutover-v6.sh [--dry-run | --execute]" >&2
  exit 2
fi

ts="$(date +%Y%m%d-%H%M%S)"
BACKUP="index.html.pre-v6-backup.${ts}"
TAG_PRE="v6-pre-cutover-${ts}"
TAG_POST="v6-cutover-${ts}"

echo "=== V6 Cutover ($MODE) ==="
echo "timestamp: $ts"
echo

# --- 事前チェック 1: git working tree が clean か ---
if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "[FATAL] 未コミットの変更があります。先にコミットしてください:"
  git status --short
  exit 1
fi

# --- 事前チェック 2: renewal-prod/index.html が存在するか ---
if [[ ! -f renewal-prod/index.html ]]; then
  echo "[FATAL] renewal-prod/index.html が存在しません。先にビルドしてください:"
  echo "        bash scripts/build-prod-candidate.sh"
  exit 1
fi

# --- 事前チェック 3: ハッシュ記録 ---
prod_src_sha=$(shasum -a 256 renewal/index.html | cut -d' ' -f1)
prod_cand_sha=$(shasum -a 256 renewal-prod/index.html | cut -d' ' -f1)
cur_root_sha=$(shasum -a 256 index.html | cut -d' ' -f1)
cur_commit=$(git rev-parse HEAD)
cur_branch=$(git rev-parse --abbrev-ref HEAD)

echo "--- 現在の状態 ---"
echo "branch: $cur_branch"
echo "commit: $cur_commit"
echo "root index.html sha:       $cur_root_sha"
echo "renewal/index.html sha:    $prod_src_sha"
echo "renewal-prod/index.html sha: $prod_cand_sha"
echo

# --- 事前チェック 4: ビルド候補が最新 renewal/ から生成されたことを確認 ---
# (再ビルドして bit-for-bit 等価なら OK)
tmp_rebuild="$(mktemp)"
trap "rm -f $tmp_rebuild" EXIT
if bash scripts/build-prod-candidate.sh > /dev/null 2>&1; then
  new_cand_sha=$(shasum -a 256 renewal-prod/index.html | cut -d' ' -f1)
  if [[ "$new_cand_sha" != "$prod_cand_sha" ]]; then
    echo "[WARN] renewal-prod/index.html が古かったため再ビルドしました。"
    echo "       旧 sha: $prod_cand_sha"
    echo "       新 sha: $new_cand_sha"
    prod_cand_sha="$new_cand_sha"
  else
    echo "[OK] renewal-prod/index.html は renewal/ と整合 (再ビルドで同一ハッシュ)"
  fi
else
  echo "[WARN] 再ビルド試行失敗。既存 renewal-prod/index.html を使用します。"
fi
echo

# --- 事前チェック 5: 本番と候補の sha が異なることを確認 (差替えに意味があるか) ---
if [[ "$cur_root_sha" == "$prod_cand_sha" ]]; then
  echo "[FATAL] 本番 index.html と renewal-prod/index.html が同一ハッシュです。差替え不要。"
  exit 1
fi

# --- 事前チェック 6: renewal-prod の内容スモークテスト ---
if ! grep -q "autoFillStatusDate" renewal-prod/index.html; then
  echo "[FATAL] renewal-prod/index.html に autoFillStatusDate がありません (V6 互換性修正欠落)"
  exit 1
fi
if ! grep -q "apsLocal\." renewal-prod/index.html; then
  echo "[FATAL] renewal-prod/index.html が apsLocal.* 名前空間を使っていません"
  exit 1
fi
if ! grep -q "'production'" renewal-prod/index.html; then
  echo "[FATAL] renewal-prod/index.html の __cloudMode が 'production' を返していません"
  exit 1
fi
echo "[OK] 候補スモークテスト PASS (autoFillStatusDate / apsLocal / production mode)"
echo

if [[ "$MODE" == "--dry-run" ]]; then
  echo "=== DRY-RUN: 差替えは実行されません ==="
  echo "本実行するには: bash scripts/cutover-v6.sh --execute"
  echo
  echo "本実行時に行う操作:"
  echo "  1. cp index.html $BACKUP"
  echo "  2. cp renewal-prod/index.html index.html"
  echo "  3. git tag $TAG_PRE $cur_commit"
  echo "  4. git add index.html $BACKUP"
  echo "  5. git commit -m 'V6 cutover: swap root index.html to renewal-prod build'"
  echo "  6. git tag $TAG_POST HEAD"
  echo "  7. git push origin main --tags"
  exit 0
fi

# --- 本実行 ---
echo "=== EXECUTE: 本番差替を実行します ==="
echo

echo "[1/7] 現行 index.html をバックアップ: $BACKUP"
cp -p index.html "$BACKUP"

echo "[2/7] renewal-prod/index.html を root index.html にコピー"
cp -p renewal-prod/index.html index.html

echo "[3/7] 事前タグ $TAG_PRE を作成"
git tag -a "$TAG_PRE" "$cur_commit" -m "V6 pre-cutover state"

echo "[4/7] 差替変更をステージング"
git add index.html "$BACKUP"

echo "[5/7] コミット作成"
git commit -m "$(cat <<EOF
V6 cutover: swap root index.html to renewal-prod build

ts: $ts
pre-cutover commit: $cur_commit
pre-cutover tag:    $TAG_PRE
new root sha256:    $prod_cand_sha
old root sha256:    $cur_root_sha (preserved at $BACKUP)

GAS / Sheets / Drive are not touched. localStorage keys (apsLocal.*),
API URL/key keys (aps_api_url/aps_api_key), callCloud contract, and
save/load payloads are identical between old and new root. Existing
data on all connected PCs remains accessible without re-setup.

Rollback: bash scripts/cutover-v6-rollback.sh
          OR: git revert HEAD && git push

Co-Authored-By: Claude Opus 4.7 <noreply@anthropic.com>
EOF
)"

post_commit=$(git rev-parse HEAD)
echo "[6/7] 事後タグ $TAG_POST を作成"
git tag -a "$TAG_POST" "$post_commit" -m "V6 cutover applied"

echo "[7/7] push (main + tags)"
git push origin main
git push origin "$TAG_PRE"
git push origin "$TAG_POST"

echo
echo "=== CUTOVER COMPLETE ==="
echo "新 commit: $post_commit"
echo "事前タグ:  $TAG_PRE (元の状態)"
echo "事後タグ:  $TAG_POST"
echo "本番 URL:  https://kidera-cyber.github.io/aps-dts-solution/"
echo "          (GitHub Pages 反映まで 1〜2 分)"
echo
echo "ロールバック手順 (問題発生時):"
echo "  bash scripts/cutover-v6-rollback.sh"
echo "  (内部で git revert + push を実行)"
