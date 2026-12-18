#!/bin/sh
# OKF ツールの取得に関する設定。
# OKF_REPO は GitHub のリポジトリ(例: owner/okf-lens)。環境変数が未設定のときだけ、既定値を使う。
# 空文字で指定したときは、空のままにする。fetch-tools.sh が、取得元の未設定として終了コード 3 で止まる(設計書 12章 B3)。
OKF_REPO="${OKF_REPO-t-kitabayashi-churadata/okf-lens}"
# 固定するバージョン。0.2.1 は、索引(index サブコマンド)を持つ最初のバージョン(2026-12-17 リリース。bin/0.21 に同じ版を置く)。
OKF_VERSION="${OKF_VERSION:-0.2.1}"
# 取得したツールの置き場所。
OKF_CACHE_DIR="${OKF_CACHE_DIR:-$HOME/.mimir/bin/$OKF_VERSION}"
