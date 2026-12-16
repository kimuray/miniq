#!/usr/bin/env bash
# 受け入れテストを実行する。該当するテストが 0 件なら失敗にする。
# 実行後、Redis が受けたコマンドが SPEC.md 5節の範囲に収まっているか確かめる。
set -euo pipefail
pattern=$1 count=${2:-1}
found=$(go test -list "$pattern" ./acceptance) || { echo "$found" >&2; exit 1; }
if ! grep -q '^Test' <<<"$found"; then
  echo "該当する受け入れテストがありません: $pattern" >&2
  exit 1
fi
redis_cli() { docker compose exec -T redis-test redis-cli "$@"; }
redis_cli CONFIG RESETSTAT >/dev/null
go test -race -count="$count" -timeout 60m -run "$pattern" ./acceptance
redis_cli INFO commandstats | "$(dirname "$0")/redis-commands.sh"
