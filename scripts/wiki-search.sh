#!/bin/sh
# okf-lens search を、wiki(<親フォルダ>/03.wiki)のメモだけに絞って呼ぶ(設計書 B28)。
# 使い方: wiki-search.sh <wiki の親フォルダ(.mimir.json の root)> [okf-lens search の引数...]
# 検索の根はプロジェクト直下(.)。リンクが、プロジェクト直下からの絶対形のため。
# okf-lens は汎用ツールで、wiki の外の OKF 文書も返す。LLM Wiki の機能は、wiki の外を対象にしないため、
# 結果の path が <親フォルダ>/03.wiki/ で始まるものだけを残す。
# 出力: JSON の配列(絞り込み後)。件数は標準エラーに「N 件」と出す。プロジェクト直下で実行する。
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=${1:-}
[ -n "$root" ] || { echo "使い方: wiki-search.sh <親フォルダ> [search の引数...]" >&2; exit 2; }
shift
root=${root%/}
case "$root" in ""|.) prefix="03.wiki/" ;; *) prefix="$root/03.wiki/" ;; esac

out=$("$here/okf.sh" lens search "$@" --dir . --format json 2>/dev/null) || exit $?
printf '%s\n' "$out" | awk -v prefix="$prefix" '
  /^\[/ { inarr = 1; next }
  /^\]/ { inarr = 0; next }
  !inarr { next }
  /^  \{/ { buf = $0; keep = 0; next }
  /^  \}/ {
    buf = buf "\n" $0
    if (keep) { items[++n] = buf }
    buf = ""; next
  }
  {
    buf = buf "\n" $0
    if ($0 ~ /^    "path": "/) { p = $0; sub(/^    "path": "/, "", p); if (index(p, prefix) == 1) keep = 1 }
  }
  END {
    print "["
    for (i = 1; i <= n; i++) { printf "%s%s\n", items[i], (i < n ? "," : "") }
    print "]"
    printf "%d 件\n", n > "/dev/stderr"
  }'
