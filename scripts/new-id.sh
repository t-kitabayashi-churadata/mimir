#!/bin/sh
# 新しい ID を作る。形式: 20261216T183015-a3f9c2e1(JST または UTC の時刻14桁 + ハッシュ8桁(16進数))。
# 使い方:
#   new-id.sh            ID を出力する(例: 20261216T183015-a3f9c2e1)
#   new-id.sh --path     メモの置き場所を出力する(親フォルダからの相対。例: 03.wiki/a3/f/20261216T183015-a3f9c2e1.md)
# 規則(docs/performance_tuning.md 4.3節。人間の決定 2026-12-16、2026-12-18):
#   - 時刻の基準(JST か UTC)は、wiki の作成時に、利用者が1回だけ選ぶ。選んだ値は、<親フォルダ>/01.rule/timezone.md に
#     「タイムゾーン: JST」の形で書かれる(/wiki-init が書く)。このスクリプトは、その値を読む。
#   - マシンのタイムゾーンの設定には従わない。設定が違う人が、同じ wiki にメモを作っても、時刻の基準がそろう。
#   - ルールが無いときは、作らずに終了コード 3 で止まる(基準を推測しない)。
#   - 環境変数 MIMIR_TIMEZONE(JST か UTC)があれば、ルールより優先する(テスト用)。
#   - ハッシュは、「作成者 + 作成時刻 + 乱数」から作る。内容からは作らない(メモを編集してもパスが変わらないため)。
#   - フォルダ分けは、ハッシュの先頭2文字(256個) + 次の1文字(16個)の2階層。
set -eu

mode=id
case "${1:-}" in
  "") ;;
  --path) mode=path ;;
  *) echo "使い方: new-id.sh [--path]" >&2; exit 2 ;;
esac

sha() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum
  else shasum -a 256
  fi
}

tzname=${MIMIR_TIMEZONE:-}
if [ -z "$tzname" ]; then
  proj=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}
  cfg="$proj/.mimir.json"
  root=""
  [ -f "$cfg" ] && root=$(sed -n 's/.*"root"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$cfg" | head -n 1)
  root=${root%/}
  case "$root" in /*) rule="$root/01.rule/timezone.md" ;; *) rule="$proj/$root/01.rule/timezone.md" ;; esac
  if [ -z "$root" ] || [ ! -f "$rule" ]; then
    echo "時刻の基準(JST か UTC)が、まだ選ばれていません。/wiki-init で選んでください(${rule:-<親フォルダ>/01.rule/timezone.md} に書かれます)" >&2
    exit 3
  fi
  tzname=$(sed -n 's/^タイムゾーン:[[:space:]]*\([A-Za-z]*\).*/\1/p' "$rule" | head -n 1)
fi
case "$tzname" in
  JST) tz=Asia/Tokyo ;;
  UTC) tz=UTC ;;
  *) echo "時刻の基準が読めません(JST か UTC): '$tzname'。01.rule/timezone.md の「タイムゾーン:」の行を確認してください" >&2; exit 3 ;;
esac

now=$(TZ=$tz date +%Y%m%dT%H%M%S)
author=$(git config user.email 2>/dev/null || true)
[ -n "$author" ] || author=${USER:-${USERNAME:-unknown}}
rand=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
hash=$(printf '%s|%s|%s' "$author" "$now" "$rand" | sha | cut -c1-8)

id="$now-$hash"
if [ "$mode" = path ]; then
  h2=$(printf '%s' "$hash" | cut -c1-2)
  h1=$(printf '%s' "$hash" | cut -c3)
  printf '03.wiki/%s/%s/%s.md\n' "$h2" "$h1" "$id"
else
  printf '%s\n' "$id"
fi
