#!/bin/sh
# メモ(<親フォルダ>/03.wiki)の tags から、タグごとの使用回数を数える。辞書(01.rule/tags.jsonl)があれば、辞書にあって使われていないタグ(0回)も出す。
# 使い方: tag-counts.sh <親フォルダ>
# 出力: タブ区切りで「タグ名 直接の回数 子を含む回数 辞書」。辞書は「あり」か「なし」(メモにあるが、辞書に無いタグ)。
#   - 直接の回数: そのタグを tags に持つメモの件数。
#   - 子を含む回数: 直接の回数に、子タグ(タグ名/...)の直接の回数を足した値(人間の決定 2026-12-18: 親の回数は加算せず、集計時に子の合計を見る)。
#   - 1つのメモの tags に同じタグが2回あっても、1回と数える。英字は小文字にして比べる。
# tags は、frontmatter の `tags: [a, b]`(1行)と、`tags:` の次行からの `- a` の並びの、どちらも読む。
set -eu
[ $# -eq 1 ] || { echo "使い方: tag-counts.sh <親フォルダ>" >&2; exit 2; }
root=${1%/}
wiki="$root/03.wiki"
dict="$root/01.rule/tags.jsonl"
[ -d "$wiki" ] || { echo "03.wiki がありません: $wiki" >&2; exit 3; }
tab=$(printf '\t')

used=$(mktemp); names=$(mktemp); trap 'rm -f "$used" "$names"' EXIT

"$(dirname "$0")/tag-notes.sh" "$root" | awk -F "$tab" '{ print tolower($2) "\t" $1 }' | sort -u | cut -f1 | sort | uniq -c | awk '{ c=$1; $1=""; sub(/^ /, ""); print $0 "\t" c }' > "$used" || true

if [ -f "$dict" ]; then
  sed -n 's/^{"name":"\([^"\\]*\)".*$/\1/p' "$dict" | tr 'A-Z' 'a-z' | sort -u > "$names"
else
  : > "$names"
fi

awk -F "$tab" -v OFS="$tab" '
  NR==FNR { direct[$1]=$2; all[$1]=1; next }
  FILENAME==ARGV[2] { indict[$1]=1; all[$1]=1; next }
  END {
    for (t in all) {
      total=direct[t]+0
      for (u in direct) if (index(u, t "/")==1) total+=direct[u]
      print t, direct[t]+0, total, (t in indict)?"あり":"なし"
    }
  }
' "$used" "$names" | sort
