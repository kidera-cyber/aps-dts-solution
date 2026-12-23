#!/bin/bash
# =============================================================================
# V5 本番リリース候補ビルダー
# -----------------------------------------------------------------------------
# renewal/index.html (PREVIEW_MODE=true) → renewal-prod/index.html (PREVIEW_MODE=false)
# 本番 index.html との差分は以下2行のみ:
#   const PREVIEW_MODE = false;
#   const PREVIEW_PREFIX = 'apsLocal.';
# これにより:
#   - STORAGE.* が apsLocal.* に切り替わり、本番の localStorage データを継承
#   - CLOUD_API_URL_KEY = 'aps_api_url', CLOUD_API_KEY_KEY = 'aps_api_key' (本番互換)
#   - CLOUD_ADAPTER.callCloud() がモックを経由せず __realCallCloud() を叩く
#   - CLOUD_ADAPTER.mode が 'production' になる
# 出力は .gitignore 済み。GitHub Pages には公開されない。
# =============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/renewal/index.html"
DST_DIR="$ROOT/renewal-prod"
DST="$DST_DIR/index.html"

if [[ ! -f "$SRC" ]]; then
  echo "[ERROR] source not found: $SRC" >&2
  exit 1
fi

mkdir -p "$DST_DIR"
cp "$SRC" "$DST"

# macOS BSD sed in-place
sed -i '' \
  -e "s|^const PREVIEW_MODE = true;|const PREVIEW_MODE = false;|" \
  -e "s|^const PREVIEW_PREFIX = 'apsPreview.';|const PREVIEW_PREFIX = 'apsLocal.';|" \
  "$DST"

# verify
PV_LINE=$(grep -E "^const PREVIEW_MODE" "$DST" | head -1)
PX_LINE=$(grep -E "^const PREVIEW_PREFIX" "$DST" | head -1)

if [[ "$PV_LINE" != "const PREVIEW_MODE = false;" ]]; then
  echo "[ERROR] PREVIEW_MODE substitution failed: $PV_LINE" >&2
  exit 2
fi
if [[ "$PX_LINE" != "const PREVIEW_PREFIX = 'apsLocal.';" ]]; then
  echo "[ERROR] PREVIEW_PREFIX substitution failed: $PX_LINE" >&2
  exit 3
fi

BYTES=$(wc -c < "$DST" | tr -d ' ')
echo "[OK] renewal-prod/index.html built (${BYTES} bytes)"
echo "  PREVIEW_MODE=false, PREVIEW_PREFIX='apsLocal.'"
echo "  CLOUD_ADAPTER.mode='production'"
echo "  CLOUD_API_URL_KEY='aps_api_url'  CLOUD_API_KEY_KEY='aps_api_key'"
echo ""
echo "次工程:"
echo "  1. 本番 index.html のバックアップ（git tag + Google Sheets 控え）"
echo "  2. この candidate を隔離環境で検証（docs/MIGRATION_PLAN.md §6-7）"
echo "  3. 承認後、cp renewal-prod/index.html index.html でカットオーバー"
