#!/bin/sh
# 05.lint のレポートの名前(ハッシュ)を作る。
# 使い方: lint-id.sh <種別> <メモのパス>...
#   例: lint-id.sh 矛盾 03.wiki/a3/f/20261216T183015-a3f9c2e1.md 03.wiki/b1/0/20261101T091500-b10c44d2.md
# 出力: ハッシュ12桁(16進数)。レポートは、05.lint/<ハッシュ>.md に書く(docs/performance_tuning.md 案15、案16)。
# 規則:
#   - メモのパスは、並べ替えてからハッシュにする。2人が同じ組を、違う順序で見つけても、同じ名前になる。
#   - 種別を、ハッシュに含める。同じメモに、矛盾と空白が別々にあっても、別のファイルになる。
set -eu

kind=${1:-}
[ -n "$kind" ] && [ $# -ge 2 ] || { echo "使い方: lint-id.sh <種別> <メモのパス>..." >&2; exit 2; }
shift

sha() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum
  else shasum -a 256
  fi
}

{
  printf '%s\n' "$kind"
  for p in "$@"; do printf '%s\n' "${p#/}"; done | LC_ALL=C sort
} | sha | cut -c1-12
