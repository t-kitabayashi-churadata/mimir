#!/bin/sh
# 02.raw の中身の編集を拒否する。移動(mv)は許す。
# 設計書 6章・12章(A2)。wiki の親フォルダは、プロジェクト直下の .mimir.json の root から読む。
# 拒否は終了コード 2 と標準エラー出力で返す(PreToolUse フックの規約)。

input=$(cat)
proj=${CLAUDE_PROJECT_DIR:-$PWD}
cfg="$proj/.mimir.json"
[ -f "$cfg" ] || exit 0

root=$(sed -n 's/.*"root"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$cfg" | head -n 1)
[ -n "$root" ] || exit 0
root=${root%/}
raw="$root/02.raw"

deny() {
  echo "02.raw の中身は変更できません(wiki のルール)。移動(mv)だけ許可されています: $1" >&2
  exit 2
}

tool=$(printf '%s' "$input" | sed -n 's/.*"tool_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)

case "$tool" in
  Edit|Write|MultiEdit|NotebookEdit)
    path=$(printf '%s' "$input" | sed -n 's/.*"file_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
    [ -n "$path" ] || path=$(printf '%s' "$input" | sed -n 's/.*"notebook_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
    case "$path" in
      */"$raw"/*|"$raw"/*) deny "$path" ;;
    esac
    ;;
  Bash)
    cmd=$(printf '%s' "$input" | sed -n 's/.*"command"[[:space:]]*:[[:space:]]*"\(.*\)"[[:space:]]*[,}].*/\1/p' | head -n 1)
    case "$cmd" in
      *"$raw"*) ;;
      *) exit 0 ;;
    esac
    # 02.raw を含むコマンドのうち、書き込み・削除・上書きの形を拒否する
    if printf '%s' "$cmd" | grep -Eq '(^|[^0-9a-zA-Z])(rm|rmdir|truncate|tee|dd|shred)[[:space:]]|sed[[:space:]]+-[a-zA-Z]*i|perl[[:space:]]+-[a-zA-Z]*i|>>?[[:space:]]*[^[:space:]]*02\.raw|(^|[^0-9a-zA-Z])(ed|ex|vi|vim|nano)[[:space:]]'; then
      deny "$cmd"
    fi
    ;;
esac
exit 0
