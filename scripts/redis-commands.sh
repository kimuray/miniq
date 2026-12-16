#!/usr/bin/env bash
# 標準入力の `INFO commandstats` に、SPEC.md 5節で許していないコマンドがあれば失敗する。
# 許可の一覧は SPEC.md の「使ってよいコマンド:」の行から読む。
set -euo pipefail
cd "$(dirname "$0")/.."
allowed=$(grep '^- 使ってよいコマンド:' SPEC.md | grep -o '`[A-Z]*`' | tr -d '`' | tr 'A-Z' 'a-z')
if [ -z "$allowed" ]; then
  echo "redis-commands: SPEC.md から許可するコマンドを読めません" >&2
  exit 2
fi
# SPEC.md 5節が一覧の外で認めるもの: テスト用の FLUSHDB、go-redis が接続時に送るもの。
# INFO と CONFIG RESETSTAT は、この検査自身が使う。
allowed+=$'\nflushdb\nhello\nclient|setinfo\ninfo\nconfig|resetstat'
used=$(tr -d '\r' | sed -n 's/^cmdstat_\([^:]*\):.*/\1/p' | sort -u)
bad=$(comm -23 <(printf '%s\n' "$used" | grep . || true) <(printf '%s\n' "$allowed" | sort -u))
if [ -n "$bad" ]; then
  echo "redis-commands: SPEC.md 5節で許していないコマンドが使われました:" >&2
  printf '  %s\n' $bad >&2
  exit 1
fi
echo "redis-commands: OK ($(printf '%s\n' "$used" | grep -c . || true) 種類)"
