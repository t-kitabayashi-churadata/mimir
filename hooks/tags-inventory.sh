#!/bin/sh
# SessionStart フック: タグの棚卸しの時期なら、人間に尋ねるよう Claude に伝える。
# 標準出力は、Claude の文脈に入る。フックは人間に直接質問できないため、Claude が AskUserQuestion で尋ねる。
# 条件: .mimir.json とタグ辞書(01.rule/tags.jsonl)と状態ファイル(01.rule/tags-state.md)があり、
#   (最終実施日 + 間隔) <= 今日、かつ「次に尋ねる日時」が空か、今より前のとき。
# 日付の基準は 01.rule/timezone.md(JST か UTC)。無ければ UTC。環境変数 MIMIR_TIMEZONE があれば、それが優先(テスト用)。
# 環境変数 MIMIR_NOW(例: 2026-12-25T10:00)があれば、今の日時として使う(テスト用)。
# 何も出さずに終わるとき(条件を満たさない)は、終了コード 0。フックは、セッションを止めない。

proj=${CLAUDE_PROJECT_DIR:-$PWD}
cfg="$proj/.mimir.json"
[ -f "$cfg" ] || exit 0
root=$(sed -n 's/.*"root"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$cfg" | head -n 1)
[ -n "$root" ] || exit 0
root=${root%/}
case "$root" in /*) ;; *) root="$proj/$root" ;; esac
rule="$root/01.rule"
[ -f "$rule/tags.jsonl" ] || exit 0
state="$rule/tags-state.md"
[ -f "$state" ] || exit 0

val() { sed -n "s/^$1:[[:space:]]*//p" "$2" 2>/dev/null | head -n 1 | sed 's/[[:space:]]*$//'; }

last=$(val 最終実施日 "$state")
next=$(val 次に尋ねる日時 "$state")
echo "$last" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' || exit 0

interval=$(sed -n 's/^棚卸しの間隔(日):[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$rule/tags.md" 2>/dev/null | head -n 1)
[ -n "$interval" ] || interval=7

tz=${MIMIR_TIMEZONE:-$(val タイムゾーン "$rule/timezone.md")}
case "$tz" in JST) tzname=Asia/Tokyo ;; *) tzname=UTC ;; esac

if [ -n "${MIMIR_NOW:-}" ]; then now=$MIMIR_NOW; else now=$(TZ=$tzname date +%Y-%m-%dT%H:%M); fi
today=${now%%T*}

# 日付に日数を足す(GNU date と BSD date の両方に対応)
add_days() {
  TZ=UTC date -d "$1 +$2 days" +%Y-%m-%d 2>/dev/null || TZ=UTC date -j -v+"$2"d -f %Y-%m-%d "$1" +%Y-%m-%d 2>/dev/null
}

due=$(add_days "$last" "$interval") || exit 0
[ -n "$due" ] || exit 0
# 文字列として比べる(YYYY-MM-DD は、辞書順が日付順)
[ "$today" \< "$due" ] && exit 0
if [ -n "$next" ] && [ "$now" \< "$next" ]; then exit 0; fi

later_date=$(add_days "$today" 1) || exit 0
later="${later_date}T${now#*T}"

cat <<MSG
【mimir: タグの棚卸しの時期です】
タグ辞書の最終実施日は $last で、棚卸しの間隔($interval 日)が過ぎています。最初の応答の前に、AskUserQuestion で、棚卸しを実施してよいかを人間に尋ねてください。
質問の前文に書くこと: 棚卸しは、使われないタグと似たタグを探して人間に報告し、承認された統合を実行する作業であること。同じ意味のタグの並立(例: ml と machine-learning)を防ぐために行うこと。
選択肢は 3 つです。各選択肢の説明欄に、メリットとデメリットを書いてください。
1. いま実施する: ${CLAUDE_PLUGIN_ROOT:-<プラグインのフォルダ>}/commands/wiki-tags.md の手順(/wiki-tags と同じ)を実行します。
2. あとで: $state の「次に尋ねる日時:」の値を $later に書き換えます(24 時間は尋ねません)。
3. 今回は不要: $state の「最終実施日:」の値を $today に書き換え、「次に尋ねる日時:」を空にします(次の間隔まで尋ねません)。
人間が、質問に答えず別の作業を始めたときは、何も書き換えず、その作業を進めてください。
MSG
exit 0
