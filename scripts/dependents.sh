#!/bin/sh
# あるメモに、根拠の連鎖で依存するメモをすべて洗い出す(設計書 7章。決定D18)。
# 使い方: dependents.sh <プロジェクト直下> <メモのパス(プロジェクト直下からの相対。例: wiki/03.wiki/a.md)>
# 検索の根は、プロジェクト直下(リンクが、プロジェクト直下からの絶対形のため。設計書 B28)。
# 出力(1行1件、タブ区切り): 深さ  メモのパス  経路(→区切り)
# 根拠のリンクの逆引きは、okf-lens の --links-to を繰り返す。循環は1回で止める。
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=${1:-}
start=${2:-}
[ -n "$root" ] && [ -n "$start" ] || { echo "使い方: dependents.sh <プロジェクト直下> <メモのパス>" >&2; exit 2; }
start=${start#/}
# 根拠の連鎖は、wiki(…/03.wiki/)のメモだけをたどる。wiki の外のメモは含めない(設計書 B28)。
wikiprefix="${start%%03.wiki/*}03.wiki/"

seen="
$start
"
queue="$start"
depth=0
paths="$start	$start"   # 「パス<タブ>経路」を改行区切りで持つ(連想配列は使わない)

while [ -n "$queue" ]; do
  depth=$((depth + 1))
  next=""
  for cur in $queue; do
    curpath=$(printf '%s\n' "$paths" | awk -F'\t' -v k="$cur" '$1==k {print $2; exit}')
    out=$("$here/okf.sh" lens search --links-to "$cur" --format json --dir "$root" 2>/dev/null) || exit $?
    for dep in $(printf '%s\n' "$out" | sed -n 's/^[[:space:]]*"path":[[:space:]]*"\([^"]*\)".*/\1/p'); do
      case "$dep" in "$wikiprefix"*) ;; *) continue ;; esac
      case "$seen" in
        *"
$dep
"*) continue ;;
      esac
      seen="$seen$dep
"
      paths="$paths
$dep	${curpath}→${dep}"
      printf '%s\t%s\t%s\n' "$depth" "$dep" "${curpath}→${dep}"
      next="$next $dep"
    done
  done
  queue=$next
done
