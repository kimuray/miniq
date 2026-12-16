#!/usr/bin/env bash
# 作業ツリーごとに専用の Redis を用意する。
# 並行するスレッドが同じ Redis を使うと、FLUSHDB で互いのテストを壊すため。
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
if [ ! -f .env.worktree ]; then
  sum=$(printf '%s' "$PWD" | cksum | cut -d' ' -f1)
  port=$((20000 + sum % 10000))
  printf 'MINIQ_REDIS_PORT=%s\nCOMPOSE_PROJECT_NAME=miniq-%s\n' "$port" "$sum" > .env.worktree
fi
cat .env.worktree
# main への push を make push に限る（scripts/hooks/pre-push）
git config core.hooksPath scripts/hooks
go mod download
make up
