#!/bin/sh
# スクリプトの動作確認。使い方: tests/smoke.sh
set -u
repo=$(cd "$(dirname "$0")/.." && pwd)
fail=0
ok() { echo "ok   $1"; }
ng() { echo "FAIL $1"; fail=1; }

case "$(uname -s)-$(uname -m)" in
  Darwin-arm64) plat=darwin_arm64 ;; Darwin-x86_64) plat=darwin_amd64 ;;
  Linux-x86_64) plat=linux_amd64 ;; Linux-aarch64) plat=linux_arm64 ;;
esac
# OKF ツールの用意。bin/ は git に入れない(.gitignore)ため、無ければ GitHub Releases から取得する(チェックサム確認つき)。
src=$(mktemp -d)
if [ -x "$repo/bin/0.21/okf-lens/$plat/okf-lens" ] && [ -x "$repo/bin/0.21/okf-stamp/$plat/okf-stamp" ]; then
  cp "$repo/bin/0.21/okf-lens/$plat/okf-lens" "$repo/bin/0.21/okf-stamp/$plat/okf-stamp" "$src/"
else
  echo "bin/0.21 が無いため、OKF ツールを GitHub Releases から取得する"
  d=$(env -u MIMIR_OKF_BIN_DIR OKF_CACHE_DIR="$src/cache" "$repo/scripts/fetch-tools.sh") \
    || { echo "FAIL OKF ツールを用意できない(ネットワークと scripts/config.sh の OKF_REPO を確認する)"; exit 1; }
  cp "$d/okf-lens" "$d/okf-stamp" "$src/"
fi
export MIMIR_OKF_BIN_DIR=$(mktemp -d)
cp "$src/okf-lens" "$src/okf-stamp" "$MIMIR_OKF_BIN_DIR/"

T=$(mktemp -d); W=$T/wiki
mkdir -p "$W/02.raw/2026-12" "$W/03.wiki"
echo x > "$W/02.raw/2026-12/m.md"
mk() { # path state extra-body
  printf -- '---\ntype: 決定\ntitle: %s\nx-mimir-state: 未確認\n---\n本文\n\n## 根拠\n%s\n' "$1" "$2" > "$W/03.wiki/$1.md"; }
mk a ""
mk b "- [a](/03.wiki/a.md)"
mk c "- [b](/03.wiki/b.md)
- [none](/03.wiki/zzz.md)"
mk d "- [c](/03.wiki/c.md)
- [a](/03.wiki/a.md)"

# 依存の洗い出し: a ← b ← c ← d、a ← d(深さ1と3)
out=$("$repo/scripts/dependents.sh" "$W" 03.wiki/a.md)
echo "$out" | grep -q '^1	03.wiki/b.md' && echo "$out" | grep -q '^2	03.wiki/c.md' && echo "$out" | grep -q '03.wiki/d.md' \
  && [ "$(echo "$out" | wc -l | tr -d ' ')" = 3 ] && ok "dependents: 連鎖と重複なし" || { ng "dependents"; echo "$out"; }

# 壊れたリンク
out=$("$repo/scripts/broken-links.sh" "$W")
[ "$out" = "03.wiki/c.md	/03.wiki/zzz.md" ] && ok "broken-links" || { ng "broken-links"; echo "$out"; }

# ID 生成(R4、R5): 形式、時刻の基準(wiki のルール)、2階層のパス、重複しないこと
export MIMIR_TIMEZONE=JST
id=$("$repo/scripts/new-id.sh")
echo "$id" | grep -Eq '^[0-9]{8}T[0-9]{6}-[0-9a-f]{8}$' && ok "new-id: 形式" || ng "new-id 形式($id)"
jst=$(TZ=Asia/Tokyo date +%Y%m%dT%H)
[ "$(TZ=UTC "$repo/scripts/new-id.sh" | cut -c1-11)" = "$jst" ] || [ "$(TZ=UTC "$repo/scripts/new-id.sh" | cut -c1-11)" = "$(TZ=Asia/Tokyo date -v+1H +%Y%m%dT%H 2>/dev/null)" ] \
  && ok "new-id: JST を選ぶと、マシンが UTC でも JST" || ng "new-id JST"
utc=$(date -u +%Y%m%dT%H)
[ "$(MIMIR_TIMEZONE=UTC TZ=Asia/Tokyo "$repo/scripts/new-id.sh" | cut -c1-11)" = "$utc" ] || [ "$(MIMIR_TIMEZONE=UTC TZ=Asia/Tokyo "$repo/scripts/new-id.sh" | cut -c1-11)" = "$(date -u -v+1H +%Y%m%dT%H 2>/dev/null)" ] \
  && ok "new-id: UTC を選ぶと、マシンが JST でも UTC" || ng "new-id UTC"
unset MIMIR_TIMEZONE
# wiki のルール(01.rule/timezone.md)を読む。無ければ 3 で止まり、不正な値も 3 で止まる。
TZW=$(mktemp -d); printf '{"root":"wiki"}' > "$TZW/.mimir.json"; mkdir -p "$TZW/wiki/01.rule"
( cd "$TZW" && CLAUDE_PROJECT_DIR=$TZW "$repo/scripts/new-id.sh" >/dev/null 2>&1; [ $? = 3 ] ) && ok "new-id: ルールが無ければ 3 で止まる" || ng "new-id ルールなし"
printf '# タイムゾーン\n\nタイムゾーン: UTC\n' > "$TZW/wiki/01.rule/timezone.md"
[ "$(cd "$TZW" && CLAUDE_PROJECT_DIR=$TZW TZ=Asia/Tokyo "$repo/scripts/new-id.sh" | cut -c1-11)" = "$utc" ] || [ "$(cd "$TZW" && CLAUDE_PROJECT_DIR=$TZW TZ=Asia/Tokyo "$repo/scripts/new-id.sh" | cut -c1-11)" = "$(date -u -v+1H +%Y%m%dT%H 2>/dev/null)" ] \
  && ok "new-id: ルール(UTC)を読む" || ng "new-id ルール UTC"
printf 'タイムゾーン: PST\n' > "$TZW/wiki/01.rule/timezone.md"
( cd "$TZW" && CLAUDE_PROJECT_DIR=$TZW "$repo/scripts/new-id.sh" >/dev/null 2>&1; [ $? = 3 ] ) && ok "new-id: 不正な値は 3 で止まる" || ng "new-id 不正な値"
rm -rf "$TZW"
export MIMIR_TIMEZONE=JST
pth=$("$repo/scripts/new-id.sh" --path)
h=$(basename "$pth" .md | sed 's/.*-//')
[ "$pth" = "03.wiki/$(echo "$h" | cut -c1-2)/$(echo "$h" | cut -c3)/$(basename "$pth")" ] && ok "new-id: 2階層(2文字+1文字)" || ng "new-id path($pth)"
n=$(i=0; while [ $i -lt 50 ]; do "$repo/scripts/new-id.sh"; i=$((i+1)); done | sort | uniq | wc -l | tr -d ' ')
[ "$n" = 50 ] && ok "new-id: 50回で重複なし" || ng "new-id 重複($n)"
unset MIMIR_TIMEZONE

# レポート名(R7): 順序に依存せず、種別で変わる
a=$("$repo/scripts/lint-id.sh" 矛盾 03.wiki/x.md 03.wiki/y.md); b=$("$repo/scripts/lint-id.sh" 矛盾 /03.wiki/y.md 03.wiki/x.md)
c=$("$repo/scripts/lint-id.sh" 空白 03.wiki/x.md 03.wiki/y.md)
[ "$a" = "$b" ] && [ "$a" != "$c" ] && echo "$a" | grep -Eq '^[0-9a-f]{12}$' && ok "lint-id: 順序に依存せず、種別で変わる" || ng "lint-id($a $b $c)"

# 索引の更新(R1、R2): index サブコマンドを持つ okf-lens が要る。無ければ skip する。
# 既定は、用意した okf-lens(0.2.1 以降は index を持つ)。別のバイナリを試すときは、環境変数 MIMIR_TEST_OKF_LENS に指定する。
lens_bin=${MIMIR_TEST_OKF_LENS:-$MIMIR_OKF_BIN_DIR/okf-lens}
if "$lens_bin" index help >/dev/null 2>&1; then
  TD=$(mktemp -d); cp "$lens_bin" "$TD/okf-lens"; cp "$MIMIR_OKF_BIN_DIR/okf-stamp" "$TD/okf-stamp"
  X=$(mktemp -d); IW=$X/wiki
  ( cd "$X" && git init -q . && git config user.email t@example.com && git config user.name t
    printf '{"root":"wiki"}' > .mimir.json; mkdir -p "$IW/03.wiki/a3/f" "$IW/05.lint"
    printf '05.lint/\n02.raw/\n.okf-lens-index/\n' > "$IW/.okf-lensignore"; printf 'wiki/.okf-lens-index/\n' > .gitignore
    printf -- '---\ntype: 決定\ntitle: 価格改定\n---\n本文\n' > "$IW/03.wiki/a3/f/20261216T100000-a3f00001.md"
    printf -- '---\ntype: 事実\ntitle: レポート\n---\n' > "$IW/05.lint/r.md"
    git add -A && git commit -qm init )
  icnt() { ( cd "$X" && MIMIR_OKF_BIN_DIR=$TD "$repo/scripts/okf.sh" lens search "$1" --dir wiki --format json 2>/dev/null | grep -c '"path"' ); }
  iupd() { ( cd "$X" && MIMIR_OKF_BIN_DIR=$TD "$repo/scripts/index-update.sh" "$@" >/dev/null 2>&1; echo $? ); }
  [ "$(iupd)" = 3 ] && ok "index-update: 未構築なら 3 で止まる" || ng "index-update 未構築"
  [ "$(iupd --rebuild)" = 0 ] && [ "$(icnt 価格)" = 1 ] && [ "$(icnt レポート)" = 0 ] && ok "index-update: 構築。05.lint は除外" || ng "index-update 構築"
  printf -- '---\ntype: 決定\ntitle: 値上げ\n---\n本文\n' > "$IW/03.wiki/a3/f/20261216T110000-a3f00002.md"
  [ "$(iupd)" = 0 ] && [ "$(icnt 値上げ)" = 1 ] && ok "index-update: 未コミットの追加を反映" || ng "index-update 追加"
  rm "$IW/03.wiki/a3/f/20261216T100000-a3f00001.md"; iupd >/dev/null
  [ "$(icnt 価格)" = 0 ] && ok "index-update: 削除を反映" || ng "index-update 削除"
  ( cd "$X" && git checkout -q -- . ) ; iupd >/dev/null
  [ "$(icnt 価格)" = 1 ] && ok "index-update: 未コミットの削除を戻すと、索引も戻る" || ng "index-update 削除の取り消し"
  # フックの導入: git pull のあとに、索引が追いつく
  rm -rf "$X/.git/hooks/post-merge"
  ( cd "$X" && MIMIR_OKF_BIN_DIR=$TD "$repo/scripts/install-git-hooks.sh" >/dev/null 2>&1 )
  [ -x "$X/.git/hooks/post-merge" ] && [ -x "$X/.git/hooks/post-checkout" ] && [ -x "$X/.git/hooks/post-rewrite" ] && ok "install-git-hooks: 3つのフックを入れる" || ng "install-git-hooks"
  printf '#!/bin/sh\necho x\n' > "$X/.git/hooks/post-merge"
  ( cd "$X" && "$repo/scripts/install-git-hooks.sh" 2>&1 ) | grep -q "post-merge" && grep -q "echo x" "$X/.git/hooks/post-merge" && ok "install-git-hooks: 別のフックは上書きしない" || ng "install-git-hooks 上書き"
  rm -rf "$X" "$TD"
else
  echo "skip index-update(index サブコマンドを持つ okf-lens が無い。MIMIR_TEST_OKF_LENS で指定できる)"
fi

# 壊れたリンク: 複数のメモで、リンク先の重複と並び順を確認
mkdir -p "$W/03.wiki/x"; printf -- '- [n](/03.wiki/none1.md)\n- [m](/03.wiki/none1.md)\n' > "$W/03.wiki/x/p.md"; printf -- '- [n](/03.wiki/none1.md)\n' > "$W/03.wiki/x/q.md"
out=$("$repo/scripts/broken-links.sh" "$W" | sort)
[ "$(echo "$out" | wc -l | tr -d ' ')" = 3 ] && echo "$out" | grep -q "^03.wiki/x/p.md	/03.wiki/none1.md$" && echo "$out" | grep -q "^03.wiki/x/q.md	/03.wiki/none1.md$" && ok "broken-links: 複数メモで同じリンク先(同じ組は1行)" || { ng "broken-links 複数"; echo "$out"; }
rm -rf "$W/03.wiki/x"

# フック
printf '{"root":"wiki"}' > "$T/.mimir.json"
hook() { CLAUDE_PROJECT_DIR=$T "$repo/hooks/guard-raw.sh" >/dev/null 2>&1; echo $?; }
r=$(printf '{"tool_name":"Edit","tool_input":{"file_path":"%s/wiki/02.raw/2026-12/m.md"}}' "$T" | hook); [ "$r" = 2 ] && ok "hook: Edit を拒否" || ng "hook Edit($r)"
r=$(printf '{"tool_name":"Write","tool_input":{"file_path":"%s/wiki/03.wiki/a.md"}}' "$T" | hook); [ "$r" = 0 ] && ok "hook: 03.wiki の Write は許可" || ng "hook Write($r)"
r=$(printf '{"tool_name":"Bash","tool_input":{"command":"mv wiki/00.inbox/x.md wiki/02.raw/2026-12/x.md"}}' | hook); [ "$r" = 0 ] && ok "hook: mv は許可" || ng "hook mv($r)"
r=$(printf '{"tool_name":"Bash","tool_input":{"command":"sed -i s/a/b/ wiki/02.raw/2026-12/m.md"}}' | hook); [ "$r" = 2 ] && ok "hook: sed -i を拒否" || ng "hook sed($r)"
r=$(printf '{"tool_name":"Bash","tool_input":{"command":"echo y > wiki/02.raw/2026-12/m.md"}}' | hook); [ "$r" = 2 ] && ok "hook: リダイレクトを拒否" || ng "hook redirect($r)"
r=$(printf '{"tool_name":"Bash","tool_input":{"command":"rm wiki/02.raw/2026-12/m.md"}}' | hook); [ "$r" = 2 ] && ok "hook: rm を拒否" || ng "hook rm($r)"
r=$(printf '{"tool_name":"Bash","tool_input":{"command":"git ls-files --cached --others --exclude-standard -- wiki/02.raw/2026-12/m.md"}}' | hook); [ "$r" = 0 ] && ok "hook: git ls-files(存在確認)は許可" || ng "hook git ls-files($r)"
r=$(printf '{"tool_name":"Bash","tool_input":{"command":"ed wiki/02.raw/2026-12/m.md"}}' | hook); [ "$r" = 2 ] && ok "hook: ed は拒否" || ng "hook ed($r)"
rm "$T/.mimir.json"; r=$(printf '{"tool_name":"Edit","tool_input":{"file_path":"%s/wiki/02.raw/m.md"}}' "$T" | hook); [ "$r" = 0 ] && ok "hook: 設定が無ければ何もしない" || ng "hook no-config($r)"

# ツール取得: 上書き指定
unset MIMIR_OKF_BIN_DIR
export OKF_CACHE_DIR=$T/cache MIMIR_OKF_BIN_DIR=
unset MIMIR_OKF_BIN_DIR
OKF_REPO= "$repo/scripts/fetch-tools.sh" >/dev/null 2>$T/err; [ $? = 3 ] && ok "fetch: 取得元が未設定なら 3 で止まる" || ng "fetch unset"

# チェックサム: file:// の疑似 Releases
R=$T/rel; mkdir -p "$R" "$T/pk"
cp "$src/okf-lens" "$src/okf-stamp" "$T/pk/"
goos=$(uname -s | tr A-Z a-z); case "$(uname -m)" in arm64|aarch64) ga=arm64 ;; *) ga=amd64 ;; esac
for t in okf-lens okf-stamp; do tar -czf "$R/${t}_0.2.1_${goos}_${ga}.tar.gz" -C "$T/pk" "$t"; done
(cd "$R" && shasum -a 256 *.tar.gz > checksums.txt)
rm -rf "$T/cache"; OKF_BASE_URL=file://$R "$repo/scripts/fetch-tools.sh" >"$T/out" 2>"$T/err"; r=$?
[ $r = 0 ] && [ -x "$T/cache/okf-lens" ] && ok "fetch: チェックサム一致で取得" || { ng "fetch good($r)"; cat "$T/err"; }
echo tamper >> "$R/okf-lens_0.2.1_${goos}_${ga}.tar.gz"
rm -rf "$T/cache"; OKF_BASE_URL=file://$R "$repo/scripts/fetch-tools.sh" >"$T/out" 2>"$T/err"; r=$?
[ $r = 5 ] && [ ! -x "$T/cache/okf-lens" ] && ok "fetch: 改ざんは 5 で止まり、実行ファイルを置かない" || { ng "fetch tamper($r)"; cat "$T/err"; }

rm -rf "$T"
exit $fail
