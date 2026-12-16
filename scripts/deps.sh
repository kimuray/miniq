#!/usr/bin/env bash
# go.mod の直接の依存が、SPEC.md 冒頭で許したものだけか確かめる。
set -euo pipefail
allowed='github.com/redis/go-redis/v9'
direct=$(go list -m -f '{{if not (or .Main .Indirect)}}{{.Path}}{{end}}' all)
bad=$(grep -vxF "$allowed" <<<"$direct" | grep . || true)
if [ -n "$bad" ]; then
  echo "deps: SPEC.md で許していない依存があります:" >&2
  printf '  %s\n' $bad >&2
  exit 1
fi
echo "deps: OK"
