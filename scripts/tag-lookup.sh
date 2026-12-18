#!/bin/sh
# タグ辞書(<親フォルダ>/01.rule/tags.jsonl)を引く。
# 使い方:
#   tag-lookup.sh <親フォルダ> --count        タグの件数を出力する
#   tag-lookup.sh <親フォルダ>                全タグを出力する
#   tag-lookup.sh <親フォルダ> <語>...        語のどれかを、タグ名・別名・定義・作成理由に含むタグだけを出力する(大文字小文字は区別しない)
# 出力は、1行1タグ。タブ区切りで「タグ名 別名(カンマ区切り) 定義」。
# 辞書の1行の形は、docs/design.md の B21 を参照。
# 辞書が無いときは、終了コード 3(/wiki-init の実行が要る)。
set -eu
[ $# -ge 1 ] || { echo "使い方: tag-lookup.sh <親フォルダ> [--count | <語>...]" >&2; exit 2; }
root=${1%/}; shift
dict="$root/01.rule/tags.jsonl"
[ -f "$dict" ] || { echo "タグ辞書がありません: $dict(/wiki-init を実行してください)" >&2; exit 3; }

if [ "${1:-}" = "--count" ]; then
  grep -c '^{' "$dict" || true
  exit 0
fi

tab=$(printf '\t')
to_tsv() {
  sed -n 's/^{"name":"\([^"]*\)","definition":"\(.*\)","aliases":\[\(.*\)\],"created":"[^"]*","reason":".*"}$/\1'"$tab"'\3'"$tab"'\2/p' | sed "s/\"//g"
}

if [ "$#" -eq 0 ]; then
  grep '^{' "$dict" | to_tsv
else
  pat=$(mktemp); trap 'rm -f "$pat"' EXIT
  printf '%s\n' "$@" > "$pat"
  grep '^{' "$dict" | grep -i -F -f "$pat" | to_tsv || true
fi
