#!/usr/bin/env bash
# まだ main に入っていない変更が、1つの役割に収まっているか確かめる。
# 比較元は BASE_REF（既定は origin/main、なければ main）。CI では push の前の main を渡す。
# 役割の分け方は scripts/roles.sh。同じ push に入れられない組み合わせは forbidden に並べる。
set -euo pipefail
. "$(dirname "$0")/roles.sh"
cd "$(git rev-parse --show-toplevel)"
base=${BASE_REF:-}
if [ -z "$base" ]; then
  if git rev-parse -q --verify origin/main >/dev/null; then base=origin/main; else base=main; fi
fi
if ! fork=$(git merge-base "$base" HEAD); then
  echo "guard: 比較元 $base が見つかりません" >&2
  exit 2
fi

forbidden=(
  "test impl 受け入れテストと実装"
  "harness test 検査の仕組みと受け入れテスト"
  "harness impl 検査の仕組みと実装"
  "stage test .stage と受け入れテスト"
)

roles=$(pending_roles "$fork")
files_of() { grep "^$1 " <<<"$roles" | cut -d' ' -f2- || true; }

status=0
for rule in "${forbidden[@]}"; do
  read -r a b label <<<"$rule"
  fa=$(files_of "$a") fb=$(files_of "$b")
  if [ -n "$fa" ] && [ -n "$fb" ]; then
    echo "guard: ${label}が同じ push に入っています。別々に push してください。" >&2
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
