#!/bin/sh
# メモ(<親フォルダ>/03.wiki)の tags を、1行1組で出力する。
# 使い方: tag-notes.sh <親フォルダ>
# 出力: タブ区切りで「メモのパス タグ」。パスは、プロジェクト直下(CLAUDE_PROJECT_DIR か、いまのフォルダ)からの相対パス。
#   tags を持たないメモは、出力に出ない。1つのメモに同じタグが2回あれば(大文字小文字を区別せず)、1行にする。
# tags は、frontmatter の `tags: [a, b]`(1行)と、`tags:` の次行からの `- a` の並びの、どちらも読む(okf-stamp は後者で書く)。
set -eu
[ $# -eq 1 ] || { echo "使い方: tag-notes.sh <親フォルダ>" >&2; exit 2; }
root=${1%/}
proj=${CLAUDE_PROJECT_DIR:-$PWD}
case "$root" in "$proj"/*) root=${root#"$proj"/} ;; esac
[ -d "$proj/$root/03.wiki" ] || [ -d "$root/03.wiki" ] || { echo "03.wiki がありません: $root/03.wiki" >&2; exit 3; }
cd "$proj" 2>/dev/null || true
find "$root/03.wiki" -type f -name '*.md' -print0 | xargs -0 awk '
  FNR==1 { fm=0; intags=0; delete seen }
  /^---[[:space:]]*$/ { fm++; if (fm>=2) nextfile; next }
  fm==1 {
    if ($0 ~ /^tags:[[:space:]]*\[/) {
      s=$0; sub(/^tags:[[:space:]]*\[/, "", s); sub(/\].*$/, "", s)
      k=split(s, a, ",")
      for (i=1;i<=k;i++) emit(a[i])
      intags=0
    } else if ($0 ~ /^tags:[[:space:]]*$/) { intags=1 }
    else if (intags && $0 ~ /^[[:space:]]*-[[:space:]]*/) { s=$0; sub(/^[[:space:]]*-[[:space:]]*/, "", s); emit(s) }
    else if (intags) { intags=0 }
  }
  function emit(s,   l) { gsub(/^[ \t"'\'']+|[ \t"'\'']+$/, "", s); l=tolower(s); if (s!="" && !(l in seen)) { seen[l]=1; print FILENAME "\t" s } }
' 2>/dev/null
