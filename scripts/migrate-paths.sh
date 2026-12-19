#!/bin/sh
# 既存の wiki を、プロジェクト直下からの絶対パスの規則(設計書 B28)へ移す。何度実行しても同じ結果になる。
# 使い方: migrate-paths.sh <親フォルダ(.mimir.json の root)> [--write]
#   既定は dry-run(直す予定のファイルと件数だけを出す)。--write を付けたときだけ、書く。
# プロジェクト直下で実行する。やること:
#   1. <親フォルダ>/{01.rule,03.wiki,04.query,05.lint,06.output} の md で、
#      /03.wiki/… と /02.raw/… を、/<親フォルダ>/03.wiki/… と /<親フォルダ>/02.raw/… に直す(リンク、resource、影響の欄のパス)。
#      00.inbox と 02.raw(資料。変更不可)は触らない。
#   2. <親フォルダ>/.okf-lensignore の各行に <親フォルダ>/ を付けて、プロジェクト直下の .okf-lensignore へ移す(あれば、足りない行だけ足す)。
#   3. プロジェクト直下の .gitignore に .okf-lens-index/ の行が無ければ足す。
#   4. 旧い索引(<親フォルダ>/.okf-lens-index/)を消す。作り直しは index-update.sh --rebuild。
# 親フォルダが . のときは、パスの形が変わらないため、何もしない。
set -u
root=${1:-}; mode=${2:-}
[ -n "$root" ] || { echo "使い方: migrate-paths.sh <親フォルダ> [--write]" >&2; exit 2; }
root=${root%/}
case "$root" in ""|.) echo "親フォルダがプロジェクト直下です。移行は要りません"; exit 0 ;; esac
[ -d "$root/03.wiki" ] || { echo "$root/03.wiki が見つかりません。プロジェクト直下で実行してください" >&2; exit 2; }
write=0; [ "$mode" = "--write" ] && write=1

# 直前が英数字、_、. 、/ でない /03.wiki/ と /02.raw/ だけを直す(直した後の形 /wiki/03.wiki/ を、もう一度直さないため)。
rewrite() { sed -E "s#(^|[^A-Za-z0-9_./])/(03\\.wiki|02\\.raw)/#\\1/$root/\\2/#g" "$1"; }

n=0
for d in 01.rule 03.wiki 04.query 05.lint 06.output; do
  [ -d "$root/$d" ] || continue
  while IFS= read -r f; do
    tmp=$(mktemp) || exit 1
    rewrite "$f" > "$tmp"
    if cmp -s "$f" "$tmp"; then rm -f "$tmp"; continue; fi
    n=$((n + 1))
    if [ "$write" = 1 ]; then cat "$tmp" > "$f"; else echo "直す予定: $f"; fi
    rm -f "$tmp"
  done <<LIST
$(find "$root/$d" -type f -name '*.md')
LIST
done
echo "パスを直すファイル: $n 件$([ "$write" = 1 ] || echo '(dry-run。書いていません)')"

# 検索の除外ファイルを、プロジェクト直下へ移す。
old="$root/.okf-lensignore"
if [ -f "$old" ]; then
  if [ "$write" = 1 ]; then
    touch .okf-lensignore
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      case "$line" in .okf-lens-index/) new=$line ;; /*) new="/$root$line" ;; *) new="$root/$line" ;; esac
      grep -qxF "$new" .okf-lensignore || printf '%s\n' "$new" >> .okf-lensignore
    done < "$old"
    rm -f "$old"
  fi
  echo ".okf-lensignore を、プロジェクト直下へ移す$([ "$write" = 1 ] || echo '(予定)')"
fi
if [ "$write" = 1 ]; then
  [ -f .gitignore ] && grep -qxF '.okf-lens-index/' .gitignore || printf '.okf-lens-index/\n' >> .gitignore
  rm -rf "$root/.okf-lens-index"
fi
[ "$write" = 1 ] && echo "完了。索引は、scripts/index-update.sh --rebuild で作り直してください"
exit 0
