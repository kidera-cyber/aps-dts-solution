#!/bin/bash
# =============================================================================
# V5.2 本番リリース候補ビルダー (2 variants)
# -----------------------------------------------------------------------------
# renewal/index.html (PREVIEW_MODE=true) を元に、2 つの本番候補を生成する:
#
#   1. renewal-prod/index.html
#        - 本番運用版（カットオーバーで root index.html に差し替える対象）
#        - PREVIEW_MODE=false, PREVIEW_PREFIX='apsLocal.'
#        - CLOUD_ADAPTER.mode = 'production'
#        - 開発機能 (seedData / loadTestFixture / mockGasCall /
#          runRegressionChecks / APS_PREVIEW 公開 / preview-only ボタン) を
#          @dev:begin/@dev:end で囲まれたブロックごと物理的に削除
#
#   2. renewal-readonly/index.html
#        - 本番接続の事前確認用「読み取り専用」候補
#        - PREVIEW_MODE=false, PREVIEW_PREFIX='apsReadonly.'（本番 apsLocal.* とは完全隔離）
#        - __APS_READONLY_LOCKED__=true が自動注入され、ランタイム解除不可
#        - CLOUD_ADAPTER.callCloud() は ping/diagnose/load のみ許可
#        - 開発機能も同様に物理削除
#
# 両者とも .gitignore 済み。GitHub Pages には公開されない。
# =============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/renewal/index.html"

if [[ ! -f "$SRC" ]]; then
  echo "[ERROR] source not found: $SRC" >&2
  exit 1
fi

# -----------------------------------------------------------------------------
# strip_dev_blocks: 入力ファイルから @dev:begin / @dev:end ブロックを削除
# @dev:placeholder コメントは残し、removal の痕跡として「DEV-ONLY REMOVED」に置換
# -----------------------------------------------------------------------------
strip_dev_blocks() {
  local in="$1"
  local out="$2"
  python3 -I - "$in" "$out" <<'PY'
import re, sys
src_path, dst_path = sys.argv[1], sys.argv[2]
with open(src_path, 'r', encoding='utf-8') as f:
    text = f.read()

# Remove JS block /* @dev:begin X */ ... /* @dev:end */
js_pattern = re.compile(r'/\*\s*@dev:begin\s+([a-zA-Z0-9_\-]+)\s*\*/.*?/\*\s*@dev:end\s*\*/', re.DOTALL)
text = js_pattern.sub(lambda m: f'/* DEV-ONLY REMOVED: {m.group(1)} */', text)

# Remove HTML block <!-- @dev:begin X --> ... <!-- @dev:end -->
html_pattern = re.compile(r'<!--\s*@dev:begin\s+([a-zA-Z0-9_\-]+)\s*-->.*?<!--\s*@dev:end\s*-->', re.DOTALL)
text = html_pattern.sub(lambda m: f'<!-- DEV-ONLY REMOVED: {m.group(1)} -->', text)

# @dev:placeholder X -> comment marker (unchanged visually, just confirms stripping ran)
text = re.sub(r'/\*\s*@dev:placeholder\s+([a-zA-Z0-9_\-]+)\s*\*/',
              lambda m: f'/* DEV-STRIPPED: {m.group(1)} */', text)
text = re.sub(r'<!--\s*@dev:placeholder\s+([a-zA-Z0-9_\-]+)\s*-->',
              lambda m: f'<!-- DEV-STRIPPED: {m.group(1)} -->', text)

with open(dst_path, 'w', encoding='utf-8') as f:
    f.write(text)
PY
}

# -----------------------------------------------------------------------------
# build_variant: $1=variant_name, $2=output_dir, $3=sed_substitutions_file
# -----------------------------------------------------------------------------
build_variant() {
  local name="$1"
  local dst_dir="$2"
  local tmp_sed="$3"

  mkdir -p "$dst_dir"
  local dst="$dst_dir/index.html"

  # Stage 1: strip @dev:* blocks into tmp
  local tmp_stripped="$(mktemp -t aps-stripped.XXXXXX)"
  strip_dev_blocks "$SRC" "$tmp_stripped"

  # Stage 2: apply variant-specific sed substitutions
  cp "$tmp_stripped" "$dst"
  sed -i '' -f "$tmp_sed" "$dst"
  rm -f "$tmp_stripped"

  # Stage 3: verify substitutions applied
  local pv_line=$(grep -E "^const PREVIEW_MODE" "$dst" | head -1)
  local px_line=$(grep -E "^const PREVIEW_PREFIX" "$dst" | head -1)

  if [[ "$pv_line" != "const PREVIEW_MODE = false;" ]]; then
    echo "[ERROR:$name] PREVIEW_MODE substitution failed: $pv_line" >&2
    exit 2
  fi

  # Stage 4: verify dev stripping succeeded (no @dev:begin left)
  if grep -q "@dev:begin" "$dst"; then
    echo "[ERROR:$name] stray @dev:begin after stripping" >&2
    exit 3
  fi
  if grep -q "function seedData\|function mockGasCall\|function runRegressionChecks\|function loadTestFixture\|window\.APS_PREVIEW" "$dst"; then
    echo "[ERROR:$name] dev symbol survived stripping" >&2
    grep -n "function seedData\|function mockGasCall\|function runRegressionChecks\|function loadTestFixture\|window\.APS_PREVIEW" "$dst" | head >&2
    exit 4
  fi

  local bytes=$(wc -c < "$dst" | tr -d ' ')
  local sha=$(shasum -a 256 "$dst" | cut -d' ' -f1)
  echo "[OK:$name] $dst_dir/index.html built (${bytes} bytes)"
  echo "        SHA-256: $sha"
  echo "        PREVIEW_MODE=false, PREVIEW_PREFIX=$(echo "$px_line" | sed 's/.*= //;s/;//')"
}

# -----------------------------------------------------------------------------
# Variant 1: renewal-prod/ (production cutover candidate)
# -----------------------------------------------------------------------------
TMP_SED_PROD="$(mktemp -t aps-sed-prod.XXXXXX)"
cat > "$TMP_SED_PROD" <<'SED'
s|^const PREVIEW_MODE = true;|const PREVIEW_MODE = false;|
s|^const PREVIEW_PREFIX = 'apsPreview.';|const PREVIEW_PREFIX = 'apsLocal.';|
SED
build_variant "prod" "$ROOT/renewal-prod" "$TMP_SED_PROD"
rm -f "$TMP_SED_PROD"

# -----------------------------------------------------------------------------
# Variant 2: renewal-readonly/ (read-only verification candidate)
# PREVIEW_PREFIX='apsReadonly.' により本番 apsLocal.* と完全隔離。
# 起動時に __APS_READONLY_LOCKED__=true を <head> で注入 → ランタイム解除不可。
# -----------------------------------------------------------------------------
TMP_SED_RO="$(mktemp -t aps-sed-ro.XXXXXX)"
cat > "$TMP_SED_RO" <<'SED'
s|^const PREVIEW_MODE = true;|const PREVIEW_MODE = false;|
s|^const PREVIEW_PREFIX = 'apsPreview.';|const PREVIEW_PREFIX = 'apsReadonly.';|
s|<title>採用管理APS|<title>[READ-ONLY] 採用管理APS|
s|<head>|<head><script>window.__APS_READONLY_LOCKED__=true;window.__APS_READONLY__=true;</script>|
SED
build_variant "readonly" "$ROOT/renewal-readonly" "$TMP_SED_RO"
rm -f "$TMP_SED_RO"

# -----------------------------------------------------------------------------
echo ""
echo "次工程:"
echo "  1. 読み取り専用版 (renewal-readonly/) を隔離環境で本番GASに接続して検証"
echo "     - load 応答と既存 JSON バックアップを data_compare_tool で比較"
echo "     - apsReadonly.* 名前空間は本番 apsLocal.* とは物理的に別"
echo "  2. 比較結果に問題がなければ 本番運用版 (renewal-prod/) をユーザー承認後に展開"
echo "  3. 詳細: docs/USER_CUTOVER_GUIDE.md / docs/MIGRATION_PLAN.md"
