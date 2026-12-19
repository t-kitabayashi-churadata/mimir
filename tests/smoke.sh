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
mk b "- [a](/wiki/03.wiki/a.md)"
mk c "- [b](/wiki/03.wiki/b.md)
- [none](/wiki/03.wiki/zzz.md)"
mk d "- [c](/wiki/03.wiki/c.md)
- [a](/wiki/03.wiki/a.md)"

# 依存の洗い出し: a ← b ← c ← d、a ← d(深さ1と3)
out=$("$repo/scripts/dependents.sh" "$T" wiki/03.wiki/a.md)
echo "$out" | grep -q '^1	wiki/03.wiki/b.md' && echo "$out" | grep -q '^2	wiki/03.wiki/c.md' && echo "$out" | grep -q 'wiki/03.wiki/d.md' \
  && [ "$(echo "$out" | wc -l | tr -d ' ')" = 3 ] && ok "dependents: 連鎖と重複なし" || { ng "dependents"; echo "$out"; }

# 壊れたリンク
out=$("$repo/scripts/broken-links.sh" "$W" "$T")
[ "$out" = "wiki/03.wiki/c.md	/wiki/03.wiki/zzz.md" ] && ok "broken-links" || { ng "broken-links"; echo "$out"; }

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
    printf 'wiki/05.lint/\nwiki/02.raw/\n.okf-lens-index/\n' > .okf-lensignore; printf '.okf-lens-index/\n' > .gitignore
    printf -- '---\ntype: 決定\ntitle: 価格改定\n---\n本文\n' > "$IW/03.wiki/a3/f/20261216T100000-a3f00001.md"
    printf -- '---\ntype: 事実\ntitle: レポート\n---\n' > "$IW/05.lint/r.md"
    git add -A && git commit -qm init )
  icnt() { ( cd "$X" && MIMIR_OKF_BIN_DIR=$TD "$repo/scripts/okf.sh" lens search "$1" --dir . --format json 2>/dev/null | grep -c '"path"' ); }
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

# wiki-search: wiki の外の OKF 文書(type つき)を結果から除く
if [ -n "${MIMIR_OKF_BIN_DIR:-}" ] && "$MIMIR_OKF_BIN_DIR/okf-lens" index -h >/dev/null 2>&1 || true; then
  WS=$(mktemp -d); mkdir -p "$WS/wiki/03.wiki" "$WS/docs"
  printf -- '---\ntype: 決定\ntitle: 価格の内\n---\n価格\n' > "$WS/wiki/03.wiki/a.md"
  printf -- '---\ntype: 設計\ntitle: 価格の外\n---\n価格\n' > "$WS/docs/d.md"
  out=$( cd "$WS" && "$repo/scripts/wiki-search.sh" wiki 価格 2>/dev/null )
  [ "$(echo "$out" | grep -c '"path"')" = 1 ] && echo "$out" | grep -q '"path": "wiki/03.wiki/a.md"' \
    && ok "wiki-search: wiki の外の文書を除く" || { ng "wiki-search"; echo "$out"; }
  out=$( cd "$WS" && "$repo/scripts/wiki-search.sh" wiki zzz 2>/dev/null )
  [ "$(echo "$out" | tr -d ' \n')" = "[]" ] && ok "wiki-search: 0件は空の配列" || { ng "wiki-search 0件"; echo "$out"; }
  rm -rf "$WS"
fi

# migrate-paths: 既存の wiki を、プロジェクト直下からのパスへ移す(2回目は何も変えない)
MG=$(mktemp -d); mkdir -p "$MG/wiki/03.wiki/a" "$MG/wiki/02.raw/2026-12" "$MG/wiki/05.lint"
printf -- '---\nsources:\n  - resource: /02.raw/2026-12/m.md\n---\n- [x](/03.wiki/a/x.md)\n' > "$MG/wiki/03.wiki/a/y.md"
printf -- '影響: /03.wiki/a/x.md → /03.wiki/a/y.md\n' > "$MG/wiki/05.lint/r.md"
printf '/03.wiki/ は触らない\n' > "$MG/wiki/02.raw/2026-12/m.md"
printf '05.lint/\n02.raw/\n.okf-lens-index/\n' > "$MG/wiki/.okf-lensignore"
( cd "$MG" && "$repo/scripts/migrate-paths.sh" wiki >/dev/null )
grep -q '^- \[x\](/03.wiki' "$MG/wiki/03.wiki/a/y.md" && ok "migrate-paths: dry-run は書かない" || ng "migrate dry-run が書いた"
( cd "$MG" && "$repo/scripts/migrate-paths.sh" wiki --write >/dev/null )
grep -q 'resource: /wiki/02.raw/2026-12/m.md' "$MG/wiki/03.wiki/a/y.md" && grep -q '](/wiki/03.wiki/a/x.md)' "$MG/wiki/03.wiki/a/y.md" \
  && grep -q '/wiki/03.wiki/a/x.md → /wiki/03.wiki/a/y.md' "$MG/wiki/05.lint/r.md" && ok "migrate-paths: リンク、resource、影響の欄を直す" || ng "migrate-paths 書き換え"
grep -q '^/03.wiki/ は触らない' "$MG/wiki/02.raw/2026-12/m.md" && ok "migrate-paths: 02.raw は触らない" || ng "migrate-paths 02.raw"
[ ! -e "$MG/wiki/.okf-lensignore" ] && grep -qx 'wiki/05.lint/' "$MG/.okf-lensignore" && grep -qx 'wiki/02.raw/' "$MG/.okf-lensignore" && grep -qx '.okf-lens-index/' "$MG/.gitignore" \
  && ok "migrate-paths: .okf-lensignore を直下へ移す" || ng "migrate-paths ignore"
cp -R "$MG" "$MG.bak"; ( cd "$MG" && "$repo/scripts/migrate-paths.sh" wiki --write >/dev/null )
diff -r "$MG" "$MG.bak" >/dev/null && ok "migrate-paths: 2回目は何も変えない" || ng "migrate-paths 冪等"
rm -rf "$MG" "$MG.bak"

# 壊れたリンク: 複数のメモで、リンク先の重複と並び順を確認
mkdir -p "$W/03.wiki/x"; printf -- '- [n](/wiki/03.wiki/none1.md)\n- [m](/wiki/03.wiki/none1.md)\n' > "$W/03.wiki/x/p.md"; printf -- '- [n](/wiki/03.wiki/none1.md)\n' > "$W/03.wiki/x/q.md"
out=$("$repo/scripts/broken-links.sh" "$W" "$T" | sort)
[ "$(echo "$out" | wc -l | tr -d ' ')" = 3 ] && echo "$out" | grep -q "^wiki/03.wiki/x/p.md	/wiki/03.wiki/none1.md$" && echo "$out" | grep -q "^wiki/03.wiki/x/q.md	/wiki/03.wiki/none1.md$" && ok "broken-links: 複数メモで同じリンク先(同じ組は1行)" || { ng "broken-links 複数"; echo "$out"; }
rm -rf "$W/03.wiki/x"

# タグ(docs/tagging.md): 辞書の検索、集計、検査
TG=$(mktemp -d); TW=$TG/wiki; mkdir -p "$TW/01.rule" "$TW/03.wiki/a"
cat > "$TW/01.rule/tags.jsonl" <<'JL'
{"name":"ml","definition":"機械学習に関するメモ","aliases":["machine-learning"],"created":"2026-12-18","reason":"最上位"}
{"name":"ml/transformer","definition":"Transformer 系モデル","aliases":["transformers","tf"],"created":"2026-12-18","reason":"ml では広すぎる"}
{"name":"api","definition":"API の仕様","aliases":[],"created":"2026-12-10","reason":"x"}
{"name":"unused","definition":"使われない","aliases":[],"created":"2026-12-01","reason":"y"}
JL
printf -- '---\ntype: 事実\ntitle: a\ntags: [ml/transformer, API, newtag, api]\n---\nx\n' > "$TW/03.wiki/a/1.md"
printf -- '---\ntype: 事実\ntitle: b\ntags:\n  - ml/transformer\n  - ml\n---\nx\n' > "$TW/03.wiki/a/2.md"
printf -- '---\ntype: 事実\ntitle: c\n---\ntags: [zzz]\n' > "$TW/03.wiki/a/3.md"
[ "$("$repo/scripts/tag-lookup.sh" "$TW" --count)" = 4 ] && ok "tag-lookup: 件数" || ng "tag-lookup 件数"
[ "$("$repo/scripts/tag-lookup.sh" "$TW" | wc -l | tr -d ' ')" = 4 ] && ok "tag-lookup: 全件" || ng "tag-lookup 全件"
out=$("$repo/scripts/tag-lookup.sh" "$TW" TRANSFORMER); [ "$(echo "$out" | wc -l | tr -d ' ')" = 1 ] && echo "$out" | grep -q '^ml/transformer	transformers,tf	Transformer' && ok "tag-lookup: 語で絞る(大文字小文字を区別しない)" || { ng "tag-lookup 絞り込み"; echo "$out"; }
out=$("$repo/scripts/tag-lookup.sh" "$TW" machine-learning); echo "$out" | grep -q '^ml	' && ok "tag-lookup: 別名で引ける" || ng "tag-lookup 別名"
[ -z "$("$repo/scripts/tag-lookup.sh" "$TW" 存在しない語)" ] && ok "tag-lookup: 該当なしは空" || ng "tag-lookup 該当なし"
"$repo/scripts/tag-lookup.sh" "$TG" --count >/dev/null 2>&1; [ $? = 3 ] && ok "tag-lookup: 辞書が無ければ 3 で止まる" || ng "tag-lookup 辞書なし"
out=$("$repo/scripts/tag-counts.sh" "$TW")
echo "$out" | grep -q '^api	1	1	あり$' && echo "$out" | grep -q '^ml	1	3	あり$' && echo "$out" | grep -q '^ml/transformer	2	2	あり$' && echo "$out" | grep -q '^newtag	1	1	なし$' && echo "$out" | grep -q '^unused	0	0	あり$' && ! echo "$out" | grep -q zzz \
  && ok "tag-counts: 直接・子を含む回数、辞書なし、0回、大文字小文字、重複、本文の tags は数えない" || { ng "tag-counts"; echo "$out"; }
"$repo/scripts/tag-check.sh" "$TW" >/dev/null 2>&1 && ok "tag-check: 正常な辞書は 0" || ng "tag-check 正常"
printf '%s\n' '{"name":"ML","definition":"d","aliases":["tf","unused"],"created":"2026-12-18","reason":"r"}' '{"name":"api","definition":"d","aliases":[],"created":"2026-12-18","reason":"r"}' 'garbage' >> "$TW/01.rule/tags.jsonl"
out=$("$repo/scripts/tag-check.sh" "$TW"); r=$?
[ $r = 1 ] && echo "$out" | grep -q '^重複	api' && echo "$out" | grep -q '^大文字	ML' && echo "$out" | grep -q '^不正な行	7行目' && echo "$out" | grep -q '^別名の衝突	tf' && echo "$out" | grep -q '^別名の衝突	unused' \
  && ok "tag-check: 重複、大文字、不正な行、別名の衝突を検出して 1 で終わる" || { ng "tag-check 異常"; echo "$out"; }
rm -rf "$TG"

# タグ辞書の同時追記: .gitattributes の merge=union で、衝突せずに両方の行が残る
MG=$(mktemp -d)
( cd "$MG" && git init -q . && git config user.email t@example.com && git config user.name t
  mkdir -p wiki/01.rule; printf '01.rule/tags.jsonl merge=union\n' > wiki/.gitattributes
  printf '{"name":"a","definition":"d","aliases":[],"created":"2026-12-18","reason":"r"}\n' > wiki/01.rule/tags.jsonl
  git add -A && git commit -qm base && git branch -M main
  git checkout -qb p1 && printf '{"name":"b","definition":"d","aliases":[],"created":"2026-12-18","reason":"r"}\n' >> wiki/01.rule/tags.jsonl && git commit -qam p1
  git checkout -q main && git checkout -qb p2 && printf '{"name":"c","definition":"d","aliases":[],"created":"2026-12-18","reason":"r"}\n' >> wiki/01.rule/tags.jsonl && git commit -qam p2
  git merge -q p1 -m merge >/dev/null 2>&1 ); 
[ "$(grep -c '^{' "$MG/wiki/01.rule/tags.jsonl")" = 3 ] && ! grep -q '<<<<' "$MG/wiki/01.rule/tags.jsonl" && ok "merge=union: 2人の同時追記が、衝突せずに両方残る" || { ng "merge=union"; cat "$MG/wiki/01.rule/tags.jsonl"; }
rm -rf "$MG"

# タグの書き換え(okf-stamp 経由): 統合、削除、dry-run。他の frontmatter と本文は変わらない
RW=$(mktemp -d); mkdir -p "$RW/wiki/03.wiki/a" "$RW/wiki/01.rule"
printf -- '---\ntype: 決定\ntitle: 一\nx-mimir-state: 未確認\ntags: [ML, api, Web-API]\n---\n本文1\n' > "$RW/wiki/03.wiki/a/1.md"
printf -- '---\ntype: 決定\ntitle: 二\ntags:\n  - ml\n  - ml/cnn\n---\n本文2\n' > "$RW/wiki/03.wiki/a/2.md"
printf -- '---\ntype: 決定\ntitle: 三\ntags: [api]\n---\n本文3\n' > "$RW/wiki/03.wiki/a/3.md"
rwc() { ( cd "$RW" && CLAUDE_PROJECT_DIR=$RW "$repo/scripts/tag-rewrite.sh" wiki "$@" ); }
out=$(rwc ml machine-learning --dry-run); [ "$out" = "変更するメモ: 2 件" ] && ! grep -q machine-learning "$RW/wiki/03.wiki/a/1.md" && ok "tag-rewrite: --dry-run は件数だけで、書かない" || { ng "tag-rewrite dry-run"; echo "$out"; }
rwc ml machine-learning >/dev/null; r=$?
grep -q 'machine-learning' "$RW/wiki/03.wiki/a/1.md" && grep -q 'ml/cnn' "$RW/wiki/03.wiki/a/2.md" && grep -q 'machine-learning' "$RW/wiki/03.wiki/a/2.md" && [ $r = 0 ] \
  && ok "tag-rewrite: 統合(大文字小文字を区別せず、子タグは変えない)" || ng "tag-rewrite 統合"
grep -q 'x-mimir-state: 未確認' "$RW/wiki/03.wiki/a/1.md" && grep -q '^本文1$' "$RW/wiki/03.wiki/a/1.md" && grep -q 'api' "$RW/wiki/03.wiki/a/1.md" && grep -qi 'web-api' "$RW/wiki/03.wiki/a/1.md" \
  && ok "tag-rewrite: 他のキー、他のタグ、本文は残る" || ng "tag-rewrite 残るもの"
rwc api web-api >/dev/null; [ "$(grep -ci 'web-api' "$RW/wiki/03.wiki/a/1.md")" = 1 ] && ok "tag-rewrite: 新タグが既にあるときは重複しない" || ng "tag-rewrite 重複"
rwc machine-learning --remove >/dev/null; ! grep -q 'machine-learning' "$RW/wiki/03.wiki/a/1.md" "$RW/wiki/03.wiki/a/2.md" && grep -q 'ml/cnn' "$RW/wiki/03.wiki/a/2.md" && ok "tag-rewrite: --remove" || ng "tag-rewrite remove"
[ "$(rwc 存在しない 新 | tail -1)" = "変更するメモ: 0 件" ] && ok "tag-rewrite: 対象が無ければ 0 件" || ng "tag-rewrite 0件"
n=$(cd "$RW" && CLAUDE_PROJECT_DIR=$RW "$repo/scripts/tag-notes.sh" wiki | wc -l | tr -d ' '); [ "$n" = 3 ] && ok "tag-notes: メモごとのタグ(インラインとブロックの両方)" || ng "tag-notes($n)"
rm -rf "$RW"

# 棚卸しの hook(SessionStart): 間隔、「あとで」、設定が無いとき
HK=$(mktemp -d); mkdir -p "$HK/wiki/01.rule"; printf '{"root":"wiki"}' > "$HK/.mimir.json"
hk() { CLAUDE_PROJECT_DIR=$HK MIMIR_TIMEZONE=JST MIMIR_NOW=$1 "$repo/hooks/tags-inventory.sh"; }
[ -z "$(hk 2026-12-30T10:00)" ] && ok "tags hook: 辞書が無ければ何もしない" || ng "tags hook 辞書なし"
: > "$HK/wiki/01.rule/tags.jsonl"
[ -z "$(hk 2026-12-30T10:00)" ] && ok "tags hook: 状態ファイルが無ければ何もしない" || ng "tags hook 状態なし"
printf '最終実施日: 2026-12-18\n次に尋ねる日時:\n' > "$HK/wiki/01.rule/tags-state.md"
[ -z "$(hk 2026-12-24T23:59)" ] && ok "tags hook: 間隔(既定7日)の前日までは尋ねない" || ng "tags hook 間隔前"
hk 2026-12-25T00:00 | grep -q '棚卸しの時期' && ok "tags hook: 間隔の当日に尋ねる" || ng "tags hook 間隔当日"
hk 2026-12-25T10:30 | grep -q '2026-12-26T10:30' && hk 2026-12-25T10:30 | grep -q '「最終実施日:」の値を 2026-12-25 に' && ok "tags hook: 「あとで」は24時間後、「今回は不要」は今日" || ng "tags hook 値"
printf '最終実施日: 2026-12-18\n次に尋ねる日時: 2026-12-26T10:30\n' > "$HK/wiki/01.rule/tags-state.md"
[ -z "$(hk 2026-12-26T10:29)" ] && hk 2026-12-26T10:30 | grep -q '棚卸しの時期' && ok "tags hook: 「あとで」の24時間は尋ねず、過ぎたら尋ねる" || ng "tags hook あとで"
printf '棚卸しの間隔(日): 3\n' > "$HK/wiki/01.rule/tags.md"; printf '最終実施日: 2026-12-18\n次に尋ねる日時:\n' > "$HK/wiki/01.rule/tags-state.md"
hk 2026-12-21T00:00 | grep -q '3 日' && ok "tags hook: ルールの間隔を読む" || ng "tags hook ルール"
rm -f "$HK/.mimir.json"; [ -z "$(hk 2026-12-30T10:00)" ] && ok "tags hook: 設定が無ければ何もしない" || ng "tags hook 設定なし"
rm -rf "$HK"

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
