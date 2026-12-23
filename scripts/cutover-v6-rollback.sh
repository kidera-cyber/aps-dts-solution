#!/usr/bin/env bash
# V6 Cutover ロールバック
# 直近の cutover コミットを revert し push する。
# GAS / Sheets / Drive には触れない (元々触れていないため)。
#
# 使い方:
#   bash scripts/cutover-v6-rollback.sh --dry-run    (確認のみ)
#   bash scripts/cutover-v6-rollback.sh --execute    (実行)

set -euo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

MODE="${1:---dry-run}"

echo "=== V6 Cutover Rollback ($MODE) ==="

# 直近の "V6 cutover:" コミットを探す
target_sha=$(git log --grep="^V6 cutover:" -n 1 --format=%H)
if [[ -z "$target_sha" ]]; then
  echo "[FATAL] V6 cutover コミットが見つかりません。手動で git revert してください。"
  exit 1
fi

target_subject=$(git log -n 1 --format=%s "$target_sha")
current_head=$(git rev-parse HEAD)
echo "revert 対象: $target_sha  '$target_subject'"
echo "現在の HEAD: $current_head"

if [[ "$current_head" == "$target_sha" ]]; then
  echo "[INFO] HEAD が cutover コミット自体です。 revert すると直前状態に戻ります。"
fi

if [[ "$MODE" == "--dry-run" ]]; then
  echo
  echo "=== DRY-RUN: 操作は行いません ==="
  echo "本実行コマンド:"
  echo "  git revert --no-edit $target_sha"
  echo "  git push origin main"
  exit 0
fi

if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "[FATAL] 未コミットの変更があります。先に処理してから実行してください:"
  git status --short
  exit 1
fi

echo
echo "[1/2] revert コミット作成"
git revert --no-edit "$target_sha"

echo "[2/2] push"
git push origin main

echo
echo "=== ROLLBACK COMPLETE ==="
echo "GitHub Pages 反映まで 1〜2 分、その後本番 URL は V6 cutover 前の状態に戻ります。"
echo "本番 URL: https://kidera-cyber.github.io/aps-dts-solution/"
