#!/usr/bin/env bash
# V6: GAS 読み取り専用取得 - 全自動ランナー
# 使い方: bash scripts/gas-v6-runner.sh [--wait-minutes N]
#
# 1) ~/aps-gas-source/notes/oauth-client.json と script-id.txt の到着を待つ
# 2) 両方揃ったら gas-readonly-fetch.py を起動 (ブラウザが開き、ユーザーが承認)
# 3) 取得完了後、gas-intake-scan.sh でシークレットスキャン
# 4) manifest を標準出力に出す
# 5) 以降の仕様照合はこのスクリプトでは行わず、呼出元に委譲する

set -euo pipefail

NOTES_DIR="${HOME}/aps-gas-source/notes"
RAW_DIR="${HOME}/aps-gas-source/raw"
OAUTH_CLIENT="${NOTES_DIR}/oauth-client.json"
SCRIPT_ID_FILE="${NOTES_DIR}/script-id.txt"

WAIT_MINUTES=60
if [[ "${1:-}" == "--wait-minutes" && -n "${2:-}" ]]; then
  WAIT_MINUTES="$2"
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

echo "=== V6 GAS Runner ==="
echo "watch: ${NOTES_DIR}"
echo "timeout: ${WAIT_MINUTES} 分"
echo

# --- 待機ループ ---
deadline=$(( $(date +%s) + WAIT_MINUTES*60 ))
last_state=""
while true; do
  have_json="no"; have_sid="no"; sid=""
  if [[ -f "$OAUTH_CLIENT" ]]; then
    # 基本バリデーション: "installed" キーを含むか
    if grep -q '"installed"' "$OAUTH_CLIENT" 2>/dev/null; then
      have_json="yes"
    else
      have_json="exists_but_invalid"
    fi
  fi
  if [[ -f "$SCRIPT_ID_FILE" ]]; then
    sid=$(grep -v '^[[:space:]]*#' "$SCRIPT_ID_FILE" | grep -v '^[[:space:]]*$' | head -1 | tr -d '[:space:]')
    if [[ "${#sid}" -ge 20 ]]; then
      have_sid="yes"
    fi
  fi

  state="json=${have_json} sid=${have_sid}"
  if [[ "$state" != "$last_state" ]]; then
    echo "[$(date +%H:%M:%S)] $state"
    last_state="$state"
  fi

  if [[ "$have_json" == "yes" && "$have_sid" == "yes" ]]; then
    echo "[READY] oauth-client.json + script-id.txt 揃いました"
    break
  fi

  if [[ "$have_json" == "exists_but_invalid" ]]; then
    echo "[WARN] oauth-client.json が 'Desktop アプリ' 型ではありません (installed キーなし)"
    echo "       GCP Console で OAuth クライアント ID を作成する際、タイプが"
    echo "       'デスクトップ アプリ' になっていることを確認してください。"
  fi

  now=$(date +%s)
  if [[ "$now" -ge "$deadline" ]]; then
    echo "[TIMEOUT] 待機時間 ${WAIT_MINUTES} 分を超過しました。中断します。"
    exit 1
  fi
  sleep 15
done

echo
echo "=== Step A: 認証 + ソース取得 ==="
# PATH: python3 user-level deps
if ! python3 scripts/gas-readonly-fetch.py "$sid"; then
  echo "[FATAL] gas-readonly-fetch.py が失敗しました"
  exit 2
fi

echo
echo "=== Step B: シークレットスキャン ==="
if ! bash scripts/gas-intake-scan.sh; then
  rc=$?
  if [[ "$rc" -eq 3 ]]; then
    echo "[STOP] スキャンで秘密情報候補を検出。先に進みません。"
    echo "       検出項目を確認し、真に秘密な値であれば raw/ 内のファイルから除去してください。"
    echo "       ScriptProperties の値などの誤検知であれば --force で再実行:"
    echo "         bash scripts/gas-intake-scan.sh --force"
    exit 3
  fi
  echo "[FATAL] gas-intake-scan.sh が異常終了 (rc=$rc)"
  exit "$rc"
fi

echo
echo "=== Step C: 取得物サマリー ==="
find "$RAW_DIR" -type d -maxdepth 1 ! -path "$RAW_DIR" | while read -r d; do
  label="$(basename "$d")"
  n_gs=$(find "$d" -maxdepth 1 -name "*.gs" | wc -l | tr -d ' ')
  n_html=$(find "$d" -maxdepth 1 -name "*.html" | wc -l | tr -d ' ')
  n_json=$(find "$d" -maxdepth 1 -name "*.json" ! -name "__*" | wc -l | tr -d ' ')
  echo "  ${label}: .gs=${n_gs}  .html=${n_html}  .json=${n_json}"
done

echo
echo "[OK] V6 取得フェーズ完了"
echo "     次工程: V5.4 CLOUD_ADAPTER との API 契約照合 (呼出元が実行)"
