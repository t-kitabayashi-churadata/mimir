#!/bin/sh
# OKF ツールの呼び出し口。使い方: okf.sh lens search ... / okf.sh stamp apply ...
# ツールが無ければ fetch-tools.sh で用意する。
here=$(cd "$(dirname "$0")" && pwd)
tool=${1:-}
[ -n "$tool" ] || { echo "使い方: okf.sh lens|stamp 引数..." >&2; exit 2; }
shift
case "$tool" in
  lens) name=okf-lens ;;
  stamp) name=okf-stamp ;;
  *) echo "不明なツールです: $tool(lens か stamp)" >&2; exit 2 ;;
esac
dir=$("$here/fetch-tools.sh") || exit $?
exe=""
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) exe=.exe ;; esac
exec "$dir/$name$exe" "$@"
