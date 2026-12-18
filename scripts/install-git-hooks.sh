#!/bin/sh
# git のフック(post-merge、post-checkout、post-rewrite)を、このリポジトリに入れる。
# フックは、git pull、ブランチの切り替え、rebase のあとに、検索用の索引を更新する(scripts/index-update.sh)。
# 使い方: install-git-hooks.sh        (wiki のリポジトリの中で実行する。clone ごとに1回)
#
# 規則:
#   - mimir が入れたフック(目印の行がある)だけ、上書きする。プラグインの更新で場所が変わったときは、再実行する。
#   - 他のフックが既にあるときは、上書きせず、そのフックの名前を報告して、手で足す方法を示す。
#   - フックは、失敗しても git の操作を止めない(終了コード 0)。ずれても、次の index-update.sh で追いつく。
set -eu
here=$(cd "$(dirname "$0")" && pwd)
git rev-parse --show-toplevel >/dev/null 2>&1 || { echo "git のリポジトリの中で実行してください" >&2; exit 2; }
hooks=$(git rev-parse --git-path hooks)
mkdir -p "$hooks"
mark="# mimir-index-hook"

installed=""
skipped=""
for name in post-merge post-checkout post-rewrite; do
  f="$hooks/$name"
  if [ -e "$f" ] && ! grep -q "^$mark" "$f"; then
    skipped="$skipped $name"
    continue
  fi
  cat > "$f" <<EOF
#!/bin/sh
$mark
# 索引を更新する。mimir が作ったフック。再生成: $here/install-git-hooks.sh
if [ -x "$here/index-update.sh" ]; then
  "$here/index-update.sh" || echo "mimir: 索引を更新できませんでした。\`$here/index-update.sh --rebuild\` で作り直せます" >&2
fi
exit 0
EOF
  chmod +x "$f"
  installed="$installed $name"
done

[ -z "$installed" ] || echo "フックを入れました:$installed($hooks)"
if [ -n "$skipped" ]; then
  echo "既に別のフックがあるため、入れませんでした:$skipped" >&2
  echo "そのフックの末尾に、次の1行を足してください: $here/index-update.sh || true" >&2
fi
echo "初回は、索引を作ってください: $here/index-update.sh --rebuild"
