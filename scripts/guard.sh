#!/usr/bin/env bash
# 受け入れテストと実装を、同じブランチで同時に変更していないか確かめる。
# 比較元は BASE_REF（既定は origin/main、なければ main）。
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
changed=$( { git diff --name-only --no-renames "$fork"; git ls-files --others --exclude-standard; } | sort -u )
tests=$(grep -E '^acceptance/' <<<"$changed" || true)
impl=$(grep -E '\.go$' <<<"$changed" | grep -vE '^acceptance/' || true)
if [ -n "$tests" ] && [ -n "$impl" ]; then
  echo "guard: 受け入れテストと実装が同じブランチで変更されています。分けてください。" >&2
  printf '%s\n' "--- テスト" "$tests" "--- 実装" "$impl" >&2
  exit 1
fi
old=$(git show "$fork:.stage" 2>/dev/null || echo 0)
new=$(cat .stage)
if [ "$new" -lt "$old" ]; then
  echo "guard: .stage を $old から $new に下げることはできません" >&2
  exit 1
fi
echo "guard: OK"
