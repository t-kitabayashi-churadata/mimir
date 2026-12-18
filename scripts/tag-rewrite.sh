#!/bin/sh
# 旧タグを持つメモの tags を、okf-stamp で書き換える(統合、改名、削除)。
# 使い方:
#   tag-rewrite.sh <親フォルダ> <旧タグ> <新タグ> [--dry-run]    旧タグを新タグに置き換える(新タグが既にあれば、重複させない)
#   tag-rewrite.sh <親フォルダ> <旧タグ> --remove [--dry-run]    旧タグを外す
# 旧タグの比較は、大文字小文字を区別しない(完全一致。子タグ「旧/…」は変えない)。他のタグは、そのまま残す。
# --dry-run は、変更するメモの件数だけを出力して、書かない。書いたときも、最後に「変更したメモ: N 件」を出力する。
# 書き換えは、okf-stamp apply --mode overwrite(マニフェストを標準入力で渡す)。メモの他の frontmatter と本文は、変えない。
# 終了コード: 0 成功、1 okf-stamp のエラーまたはスキップあり、2 引数エラー、3 親フォルダが無い。
set -eu
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 3 ] || { echo "使い方: tag-rewrite.sh <親フォルダ> <旧タグ> (<新タグ> | --remove) [--dry-run]" >&2; exit 2; }
root=$1; old=$2; new=$3; shift 3
dry=0
[ "${1:-}" = "--dry-run" ] && dry=1
proj=${CLAUDE_PROJECT_DIR:-$PWD}
cd "$proj"

list=$(mktemp); manifest=$(mktemp); trap 'rm -f "$list" "$manifest"' EXIT
"$here/tag-notes.sh" "$root" > "$list" || exit $?

# メモごとの新しい tags を、okf-stamp のマニフェスト(JSON)にする
awk -F '\t' -v old="$old" -v new="$new" '
  function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
  { n[$1]++; t[$1, n[$1]]=$2; if (!($1 in order)) { order[$1]=++cnt; names[cnt]=$1 }
    if (tolower($2)==tolower(old)) hit[$1]=1 }
  END {
    printf "{\"version\":1,\"mode\":\"overwrite\",\"files\":["
    first=1
    for (i=1;i<=cnt;i++) {
      f=names[i]; if (!(f in hit)) continue
      out=""; have=0; m=0
      for (j=1;j<=n[f];j++) {
        x=t[f, j]
        if (tolower(x)==tolower(old)) { if (new=="--remove") continue; x=new }
        if (tolower(x)==tolower(new) && new!="--remove") { if (have) continue; have=1 }
        out=out (m++?",":"") "\"" esc(x) "\""
      }
      printf "%s{\"path\":\"%s\",\"frontmatter\":{\"tags\":[%s]}}", (first?"":","), esc(f), out
      first=0; total++
    }
    printf "]}\n"
    print total+0 > "/dev/stderr"
  }
' "$list" > "$manifest" 2> "$manifest.count"
count=$(cat "$manifest.count"); rm -f "$manifest.count"

if [ "$dry" = 1 ] || [ "$count" = 0 ]; then
  echo "変更するメモ: $count 件"
  exit 0
fi
res=$("$here/okf.sh" stamp apply --manifest - --write --format json < "$manifest") || rc=$?
echo "${res:-}" | grep -o '"summary":{[^}]*}' | head -n 1
echo "変更したメモ: $count 件"
if echo "${res:-}" | grep -q '"summary":{[^}]*"skip":[1-9]' || [ -n "${rc:-}" ]; then
  echo "okf-stamp が、一部をスキップ、またはエラーにしました。出力: $res" >&2
  exit 1
fi
