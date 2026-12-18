#!/bin/sh
# タグ辞書(<親フォルダ>/01.rule/tags.jsonl)の検査。問題があれば、1行1件で出力し、終了コード 1 で終わる。
# 使い方: tag-check.sh <親フォルダ>
# 検出するもの(docs/design.md B22):
#   不正な行   1行1タグの形(docs/design.md B21)でない行。git の merge=union で、同じタグが2行になることもある。
#   重複       同じタグ名が2行以上ある。
#   別名の衝突 別名が、別のタグ名または別のタグの別名と同じ。
#   大文字     タグ名に、英大文字がある(wiki のルール: 英字は小文字)。
# 出力は、タブ区切りで「種別 内容」。
set -eu
[ $# -eq 1 ] || { echo "使い方: tag-check.sh <親フォルダ>" >&2; exit 2; }
root=${1%/}
dict="$root/01.rule/tags.jsonl"
[ -f "$dict" ] || { echo "タグ辞書がありません: $dict(/wiki-init を実行してください)" >&2; exit 3; }

tab=$(printf '\t')
out=$(mktemp); trap 'rm -f "$out"' EXIT

# 不正な行(空行は許す)
awk -v t="$tab" '
  /^[[:space:]]*$/ { next }
  !/^\{"name":"[^"\\]+","definition":".*","aliases":\[.*\],"created":"[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]","reason":".*"\}$/ { print "不正な行" t NR "行目: " $0 }
' "$dict" >> "$out"

# 名前と別名の一覧(タグ名<TAB>別名)
sed -n 's/^{"name":"\([^"\\]*\)","definition":".*","aliases":\[\(.*\)\],"created":.*$/\1'"$tab"'\2/p' "$dict" | sed 's/"//g' > "$out.names"
trap 'rm -f "$out" "$out.names"' EXIT

awk -F "$tab" -v t="$tab" '
  { name=$1; n[NR]=name; cnt[name]++
    k=split($2, a, ",")
    for (i=1;i<=k;i++) { al=a[i]; gsub(/^ +| +$/, "", al); if (al!="") { owner[NR "," i]=al; alcount[al]++; alfirst[al]=(al in alfirst)?alfirst[al]:name } }
    if (name ~ /[A-Z]/) print "大文字" t name
  }
  END {
    for (x in cnt) if (cnt[x]>1) print "重複" t x " が " cnt[x] " 行ある"
    for (al in alcount) {
      if (alcount[al]>1) print "別名の衝突" t al " が、複数のタグの別名にある"
      if (al in cnt) print "別名の衝突" t al " が、別のタグ名と同じ"
    }
  }
' "$out.names" >> "$out"

[ -s "$out" ] || exit 0
sort "$out"
exit 1
