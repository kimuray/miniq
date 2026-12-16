#!/usr/bin/env bash
# ブランチの変更が、1つの役割に収まっているか確かめる。
# 比較元は BASE_REF（既定は origin/main、なければ main）。
#
# 変更したファイルを次の役割に分ける。
#   test     acceptance/ の下
#   impl     acceptance/ の外の .go
#   harness  検査の仕組みそのもの（Makefile、scripts/ など）
#   stage    .stage
# 同じブランチに置けない組み合わせは forbidden に並べる。
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
base=${BASE_REF:-}
if [ -z "$base" ]; then
  if git rev-parse -q --verify origin/main >/dev/null; then base=origin/main; else base=main; fi
fi
if ! fork=$(git merge-base "$base" HEAD); then
  echo "guard: 比較元 $base が見つかりません" >&2
  exit 2
fi

role() {
  case $1 in
    acceptance/*) echo test ;;
    Makefile | .golangci.yml | docker-compose.yml | .claude/settings.json | scripts/* | .github/*) echo harness ;;
    .stage) echo stage ;;
    *.go) echo impl ;;
    *) echo other ;;
  esac
}

forbidden=(
  "test impl 受け入れテストと実装"
  "harness test 検査の仕組みと受け入れテスト"
  "harness impl 検査の仕組みと実装"
  "stage test .stage と受け入れテスト"
)

changed=$( { git diff --name-only --no-renames "$fork"; git ls-files --others --exclude-standard; } | sort -u )
roles=$(while IFS= read -r f; do [ -z "$f" ] || printf '%s %s\n' "$(role "$f")" "$f"; done <<<"$changed")
files_of() { grep "^$1 " <<<"$roles" | cut -d' ' -f2- || true; }

status=0
for rule in "${forbidden[@]}"; do
  read -r a b label <<<"$rule"
  fa=$(files_of "$a") fb=$(files_of "$b")
  if [ -n "$fa" ] && [ -n "$fb" ]; then
    echo "guard: ${label}が同じブランチで変更されています。ブランチを分けてください。" >&2
    printf -- '--- %s\n%s\n--- %s\n%s\n' "$a" "$fa" "$b" "$fb" >&2
    status=1
  fi
done

old=$(git show "$fork:.stage" 2>/dev/null || echo 0)
new=$(cat .stage)
if ! [[ $new =~ ^[0-4]$ ]]; then
  echo "guard: .stage は 0〜4 の数字1つにしてください: '$new'" >&2
  status=1
elif [ "$new" -lt "$old" ]; then
  echo "guard: .stage を $old から $new に下げることはできません" >&2
  status=1
elif [ "$new" -gt $((old + 1)) ]; then
  echo "guard: .stage は1つずつ上げてください: $old から $new" >&2
  status=1
fi

[ "$status" -eq 0 ] && echo "guard: OK"
exit "$status"
