#!/usr/bin/env bash
# V6: GAS 源泉コード取込検査
# 使い方:
#   1. ~/aps-gas-source/raw/ に .gs / .html / .json を置く (解凍済みで可)
#   2. このスクリプトを実行: bash scripts/gas-intake-scan.sh
# 役割:
#   - ファイル一覧 + 行数 + ハッシュ記録
#   - 秘密情報の混入を検知 (API Key / 認証トークン / PII 疑い)
#   - 混入があれば extracted/ への複製を中断
#   - 安全確認後 extracted/<timestamp>/ に転記、解析対象として確定
# 注意: 本スクリプトは GAS 本体への接続を一切しません。ローカルファイル処理のみ。

set -euo pipefail

GAS_DIR="${HOME}/aps-gas-source"
RAW_DIR="${GAS_DIR}/raw"
OUT_BASE="${GAS_DIR}/extracted"
NOTES_DIR="${GAS_DIR}/notes"

if [[ ! -d "$RAW_DIR" ]]; then
  echo "[FATAL] ${RAW_DIR} が存在しません。まず mkdir -p で作成してください。" >&2
  exit 1
fi

ts="$(date +%Y%m%d-%H%M%S)"
OUT_DIR="${OUT_BASE}/${ts}"
mkdir -p "$OUT_DIR" "$NOTES_DIR"

echo "=== GAS intake scan: ${ts} ==="
echo "入力: ${RAW_DIR}"
echo "出力候補: ${OUT_DIR} (問題なければ複製)"
echo

files=()
# --from-fetch で呼ばれた場合は HEAD-editor / deployed-v* 配下も含める
while IFS= read -r -d '' f; do
  # __meta.json / __manifest.txt / __scan_flagged.txt は検査対象外
  bn=$(basename "$f")
  case "$bn" in __meta.json|__manifest.txt|__scan_flagged.txt) continue;; esac
  files+=("$f")
done < <(find "$RAW_DIR" -type f \( -name "*.gs" -o -name "*.html" -o -name "*.json" -o -name "*.md" -o -name "*.txt" \) -print0)

if [[ ${#files[@]} -eq 0 ]]; then
  echo "[WARN] 検査対象ファイルが見つかりません。"
  echo "       ~/aps-gas-source/raw/ に .gs / .html / appsscript.json を置いてください。"
  exit 2
fi

echo "検査対象 ${#files[@]} 件:"
for f in "${files[@]}"; do
  rel="${f#$RAW_DIR/}"
  printf "  %-60s %6s 行  %s\n" "$rel" "$(wc -l <"$f" | tr -d ' ')" "$(shasum -a 256 <"$f" | cut -c1-12)"
done
echo

# --- 秘密情報スキャン ---
# false positive を減らすため、キーワード × 値パターンで検出
flagged_file="${OUT_DIR}/__scan_flagged.txt"
> "$flagged_file"

scan_pattern() {
  local label="$1" pattern="$2"
  for f in "${files[@]}"; do
    # grep -E でパターン検索、ファイル名 + 行番号 + ラベルのみ保存（値本体は保存しない）
    while IFS=: read -r line_no match; do
      [[ -z "$line_no" ]] && continue
      echo "[${label}] $(basename "$f"):${line_no}" >> "$flagged_file"
    done < <(grep -nE "$pattern" "$f" 2>/dev/null || true)
  done
}

# Google API key (AIza で始まる39文字)
scan_pattern "GOOGLE_API_KEY" 'AIza[0-9A-Za-z_-]{35}'
# OAuth client secret パターン
scan_pattern "OAUTH_CLIENT_SECRET" 'GOCSPX-[A-Za-z0-9_-]{28}'
# Google OAuth access/refresh token
scan_pattern "OAUTH_REFRESH_TOKEN" '1//[0-9A-Za-z_-]{40,}'
# Google service account private key
scan_pattern "SERVICE_ACCOUNT_KEY" '-----BEGIN (RSA )?PRIVATE KEY-----'
# 単純な password / secret / token / apiKey 代入 (値ありのもののみ)
scan_pattern "GENERIC_SECRET_LITERAL" '(password|secret|api[_-]?key|access[_-]?token|refresh[_-]?token)\s*[:=]\s*["\x27][A-Za-z0-9+/=_-]{16,}'
# ScriptProperties.setProperty で値を直接書いているもの (本来は UI から設定するのが安全)
scan_pattern "SETPROPERTY_LITERAL" 'setProperty\s*\(\s*["\x27][^"\x27]+["\x27]\s*,\s*["\x27][^"\x27]{8,}["\x27]'
# メールアドレス (PII)
scan_pattern "EMAIL_ADDR" '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
# 日本の電話番号 (PII)
scan_pattern "JP_PHONE" '0[789]0-?[0-9]{4}-?[0-9]{4}'
# マイナンバー類似 (12桁連続)
scan_pattern "MAYBE_MYNUMBER" '[^0-9][0-9]{12}[^0-9]'

flagged_count=$(wc -l <"$flagged_file" | tr -d ' ')

echo
if [[ "$flagged_count" -gt 0 ]]; then
  echo "[SECURITY] 秘密情報/PII 候補を ${flagged_count} 箇所検出:"
  # 値は出さない。ファイル名と行番号のみ。
  sort -u "$flagged_file" | head -40
  echo
  echo "[ACTION] 以下のどちらかを実施してください:"
  echo "  (a) 該当行を raw/ 内のファイルから削除 (ScriptProperties の値は UI 設定なので不要)"
  echo "  (b) そのままで良ければ --force を付けて再実行: bash scripts/gas-intake-scan.sh --force"
  echo
  if [[ "${1:-}" != "--force" ]]; then
    echo "複製を中止しました。${OUT_DIR} は空のまま残します。"
    exit 3
  fi
  echo "[--force 指定] 検出済みのまま複製を続行します。"
fi

# --- extracted/ への複製 ---
cp -R "$RAW_DIR"/. "$OUT_DIR"/
ls_report="${OUT_DIR}/__manifest.txt"
{
  echo "# GAS intake manifest (${ts})"
  echo "# このファイルは ~/aps-gas-source/extracted/${ts}/ 内のみ。公開リポジトリには出ません。"
  echo
  find "$OUT_DIR" -type f ! -name "__*" | while read -r f; do
    rel="${f#$OUT_DIR/}"
    printf "%s  %s  %6s lines  sha256=%s\n" \
      "$rel" \
      "$(stat -f '%z' "$f" | awk '{printf "%7d B", $1}')" \
      "$(wc -l <"$f" | tr -d ' ')" \
      "$(shasum -a 256 <"$f" | cut -c1-16)"
  done
} > "$ls_report"

echo
echo "[OK] ${OUT_DIR} に ${#files[@]} 件を複製 (検査済)"
echo "     manifest: ${ls_report}"
echo
echo "次ステップ:"
echo "  - 開発者 (Claude) 側で以下のファイルを参照して API 契約照合・read-only 性検証を進めます:"
echo "    - ${OUT_DIR}/"
echo "  - 本ソースは公開 GitHub には push されません (リポジトリ外 + .gitignore 多重保護)。"
