#!/bin/sh
# 壊れたリンク(リンク先のファイルが無い)を一覧にする(設計書 7章。決定D9)。
# 使い方: broken-links.sh <wiki の親フォルダ> [<プロジェクト直下>(既定: .)]
# リンクは、プロジェクト直下からの絶対形(/<親フォルダ>/03.wiki/…。設計書 B28)。出力のメモのパスも、プロジェクト直下からの相対。
# 対象: 03.wiki の本文の Markdown リンク(先頭が / のもの)と、frontmatter の resource の値。
# 出力(タブ区切り。並べ替え済み): メモのパス  リンク先
# okf-lens は壊れたリンクの一覧を出せない(参照元の検索だけ)ため、この処理で補う。
#
# 速さ(docs/performance_tuning.md 3章): 旧版は、メモ1件ごとにプロセスを起動し、1万件で2分35秒かかった。
# この版は、全メモを1回の grep で読み、リンク先の重複を除いてから、存在を確認する。
set -u
root=${1:-}
base=${2:-.}
base=${base%/}
[ -d "$root/03.wiki" ] || { echo "03.wiki が見つかりません: $root" >&2; exit 2; }
root=${root%/}
prefix="$base/"

tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

# 1. 「メモのパス<タブ>リンク先」の組を、全メモから1回で集める。
#    絶対 URL と相対リンクは対象外(wiki 内のリンクは / で始める規則)。
find "$root/03.wiki" -type f -name '*.md' -print0 \
  | xargs -0 grep -H -o -e ']([^)]*)' -e '^[[:space:]-]*resource:[[:space:]]*.*$' 2>/dev/null \
  | sed -e 's/^\([^:]*\.md\):/\1	/' \
  | awk -F'\t' -v root="$prefix" '
      {
        f = $1; t = $2
        if (t ~ /^\]\(/) { sub(/^\]\(/, "", t); sub(/\)$/, "", t) }
        else { sub(/^[ \t-]*resource:[ \t]*/, "", t) }
        sub(/#.*$/, "", t)
        gsub(/^"|"$/, "", t)
        if (substr(t, 1, 1) != "/") next
        if (index(f, root) == 1) f = substr(f, length(root) + 1)
        print f "\t" t
      }' > "$tmp/pairs"

# 2. リンク先ごとに、1回だけ存在を確認する。
cut -f2 "$tmp/pairs" | LC_ALL=C sort -u | while IFS= read -r target; do
  [ -e "$base$target" ] || printf '%s\n' "$target"
done > "$tmp/missing"

# 3. 存在しなかったリンク先を持つ組だけを出す。
awk -F'\t' 'NR == FNR { m[$0] = 1; next } ($2 in m)' "$tmp/missing" "$tmp/pairs" | LC_ALL=C sort -u
