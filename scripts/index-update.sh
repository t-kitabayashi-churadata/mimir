#!/bin/sh
# 検索用の索引(<プロジェクト直下>/.okf-lens-index/index.db)を、現在の wiki に合わせる。
# 使い方:
#   index-update.sh             前回の反映以降に変わったメモだけを、索引に反映する(通常はこれ)
#   index-update.sh --rebuild   全メモを読み、索引を作り直す(初回、または、ずれたとき)
#   index-update.sh --check     索引の状態を表示する(反映が必要か)
#
# 仕組み(docs/performance_tuning.md 案3):
#   - 索引に反映した時点のコミットを、<プロジェクト直下>/.okf-lens-index/last-head に記録する。
#   - 反映した時点で、コミットされていなかった変更のパスを、last-dirty に記録する。
#     その変更を元に戻したとき(例: 未コミットの削除を取り消す)に、索引も戻すため。
#   - 通常の更新は、last-head と、いまの作業ツリーの差分(コミット済み、未コミット、新規ファイル)と、last-dirty のパスを反映する。
#   - git のフックが失敗しても、rebase や checkout があっても、次の実行で追いつく(フックに頼らない)。
#   - 記録が無い、または記録したコミットが履歴に無いときは、自動で作り直さない(10万件で約30秒〜数分かかるため)。
#     `--rebuild` を案内して終了する(終了コード 3)。
# 索引は各人のマシンの派生物で、git に入れない(案2)。
set -u
here=$(cd "$(dirname "$0")" && pwd)
mode=update
case "${1:-}" in
  "") ;;
  --rebuild) mode=rebuild ;;
  --check) mode=check ;;
  *) echo "使い方: index-update.sh [--rebuild | --check]" >&2; exit 2 ;;
esac

top=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "git のリポジトリではありません" >&2; exit 2; }
cd "$top" || exit 2
cfg="$top/.mimir.json"
[ -f "$cfg" ] || { echo ".mimir.json が見つかりません。/wiki-init を先に実行してください" >&2; exit 2; }
root=$(sed -n 's/.*"root"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$cfg" | head -n 1)
[ -n "$root" ] || { echo ".mimir.json に root がありません" >&2; exit 2; }
root=${root%/}
[ -d "$root/03.wiki" ] || { echo "$root/03.wiki が見つかりません" >&2; exit 2; }

idxdir="$top/.okf-lens-index"
db="$idxdir/index.db"
marker="$idxdir/last-head"
dirtyfile="$idxdir/last-dirty"
head=$(git rev-parse HEAD 2>/dev/null || echo "")

lens() { "$here/okf.sh" lens "$@"; }

# 反映した時点の状態を記録する(HEAD と、コミットされていない変更のパス)。
record_state() {
  printf '%s\n' "$head" > "$marker"
  { git diff --no-renames --name-only HEAD -- "$root/03.wiki"
    git ls-files --others --exclude-standard -- "$root/03.wiki"
  } > "$dirtyfile" 2>/dev/null || : > "$dirtyfile"
}

do_rebuild() {
  # --exclude は付けない。除外は、プロジェクト直下の .okf-lensignore に任せる(設計書 B6)。
  # search は、構築時と同じ --exclude のときだけ索引を使うため、指定をそろえる。
  lens index build --dir "$top" || return $?
  record_state
}

case "$mode" in
  rebuild) do_rebuild; exit $? ;;
  check)
    if [ ! -f "$db" ]; then echo "索引なし。index-update.sh --rebuild で作る"; exit 3; fi
    last=$(cat "$marker" 2>/dev/null || echo "")
    if [ "$last" = "$head" ]; then echo "索引は、現在のコミットに追いついている($head)"; else echo "索引は、前回の反映($last)から遅れている。index-update.sh で更新する"; fi
    exit 0 ;;
esac

# --- 通常の更新 ---
if [ ! -f "$db" ] || [ ! -f "$marker" ]; then
  echo "索引がまだありません。初回は、全体の構築が要ります: $0 --rebuild" >&2
  exit 3
fi
last=$(cat "$marker")
if ! git cat-file -e "${last}^{commit}" 2>/dev/null; then
  echo "前回の反映のコミット($last)が履歴にありません。全体の構築が要ります: $0 --rebuild" >&2
  exit 3
fi

list=$(mktemp) || exit 1
trap 'rm -f "$list"' EXIT
# コミット済みの差分と、未コミットの変更(追跡中のファイル)。リネームは、削除と追加に分ける。
git diff --no-renames --name-status "$last" -- "$root/03.wiki" > "$list"
# 新規ファイル(追跡前)。
git ls-files --others --exclude-standard -- "$root/03.wiki" >> "$list"
# 前回、コミットされていなかった変更のパス(元に戻っていれば、索引も戻す)。
[ -f "$dirtyfile" ] && cat "$dirtyfile" >> "$list"

if [ ! -s "$list" ]; then
  record_state
  echo "索引は最新です(変更なし)"
  exit 0
fi

lens index update --dir "$top" --stdin < "$list" || { echo "索引の更新に失敗しました。$0 --rebuild で作り直せます" >&2; exit 4; }
record_state
