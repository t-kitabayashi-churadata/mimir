#!/bin/sh
# okf-lens と okf-stamp を用意し、置き場所(ディレクトリ)を標準出力に1行で出す。
# 探す順: 1. MIMIR_OKF_BIN_DIR  2. キャッシュ  3. GitHub Releases から取得(チェックサムを確認)
# 失敗したら、理由を標準エラー出力に書き、0 以外で終わる(設計書 12章 A4)。
#   終了コード 3: OKF_REPO が未設定  4: 取得失敗  5: チェックサム不一致
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/config.sh"

TOOLS="okf-lens okf-stamp"
exe=""

os=$(uname -s | tr '[:upper:]' '[:lower:]')
case "$os" in
  darwin) goos=darwin; ext=tar.gz ;;
  linux) goos=linux; ext=tar.gz ;;
  mingw*|msys*|cygwin*) goos=windows; ext=zip; exe=.exe ;;
  *) echo "未対応の OS です: $os" >&2; exit 4 ;;
esac
case "$(uname -m)" in
  x86_64|amd64) goarch=amd64 ;;
  arm64|aarch64) goarch=arm64 ;;
  *) echo "未対応の CPU です: $(uname -m)" >&2; exit 4 ;;
esac

has_all() {
  for t in $TOOLS; do [ -x "$1/$t$exe" ] || return 1; done
}

if [ -n "${MIMIR_OKF_BIN_DIR:-}" ]; then
  if has_all "$MIMIR_OKF_BIN_DIR"; then echo "$MIMIR_OKF_BIN_DIR"; exit 0; fi
  echo "MIMIR_OKF_BIN_DIR に、$TOOLS がそろっていません: $MIMIR_OKF_BIN_DIR" >&2
  exit 4
fi

if has_all "$OKF_CACHE_DIR"; then echo "$OKF_CACHE_DIR"; exit 0; fi

if [ -z "${OKF_BASE_URL:-}" ]; then
  if [ -z "$OKF_REPO" ]; then
    echo "OKF ツールの取得元(OKF_REPO)が未設定です。scripts/config.sh に GitHub のリポジトリを設定してください。" >&2
    exit 3
  fi
  OKF_BASE_URL="https://github.com/$OKF_REPO/releases/download/v$OKF_VERSION"
fi

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

tmp=$(mktemp -d) || exit 4
trap 'rm -rf "$tmp"' EXIT

got_sums=0
for name in checksums.txt "okf-lens_${OKF_VERSION}_checksums.txt"; do
  if curl -fsSL "$OKF_BASE_URL/$name" -o "$tmp/checksums.txt" 2>/dev/null; then got_sums=1; break; fi
done
if [ "$got_sums" -ne 1 ]; then
  echo "チェックサムのファイルを取得できません: $OKF_BASE_URL" >&2
  exit 4
fi

mkdir -p "$OKF_CACHE_DIR" || exit 4
for t in $TOOLS; do
  archive="${t}_${OKF_VERSION}_${goos}_${goarch}.${ext}"
  if ! curl -fsSL "$OKF_BASE_URL/$archive" -o "$tmp/$archive" 2>/dev/null; then
    # okf-stamp が okf-lens と同じアーカイブに入っている場合は、okf-lens のアーカイブで足りる
    if [ "$t" = "okf-stamp" ] && [ -x "$OKF_CACHE_DIR/okf-stamp$exe" ]; then continue; fi
    echo "取得に失敗しました: $OKF_BASE_URL/$archive" >&2
    exit 4
  fi
  want=$(grep " ${archive}\$" "$tmp/checksums.txt" | cut -d' ' -f1 | head -n 1)
  have=$(sha256_of "$tmp/$archive")
  if [ -z "$want" ] || [ "$want" != "$have" ]; then
    echo "チェックサムが一致しません: $archive(期待 ${want:-なし}、実際 $have)。実行ファイルは使いません。" >&2
    exit 5
  fi
  if [ "$ext" = "zip" ]; then unzip -oq "$tmp/$archive" -d "$OKF_CACHE_DIR" || exit 4
  else tar -xzf "$tmp/$archive" -C "$OKF_CACHE_DIR" || exit 4; fi
done

chmod +x "$OKF_CACHE_DIR"/okf-* 2>/dev/null
if has_all "$OKF_CACHE_DIR"; then echo "$OKF_CACHE_DIR"; exit 0; fi
echo "展開後に、$TOOLS がそろっていません: $OKF_CACHE_DIR" >&2
exit 4
