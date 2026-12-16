#!/usr/bin/env bash
# 検査の仕組み（guard.sh、redis-commands.sh、.golangci.yml）が、
# 通すべきものを通し、落とすべきものを落とすことを確かめる。
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failures=0

# expect <ok|fail> <名前> <コマンド...>
expect() {
  local want=$1 name=$2; shift 2
  local got=ok
  "$@" >"$tmp/out" 2>&1 || got=fail
  if [ "$got" = "$want" ]; then
    echo "  ok    $name"
  else
    echo "  FAIL  $name: $want を期待したが $got" >&2
    sed 's/^/        /' "$tmp/out" >&2
    failures=$((failures + 1))
  fi
}

echo "guard.sh"
# new_repo: .stage=<old> の main から、ブランチ work を作る
new_repo() {
  repo=$tmp/repo-$RANDOM$RANDOM
  git init -q -b main "$repo"
  printf '%s\n' "$1" >"$repo/.stage"
  mkdir -p "$repo/acceptance"
  : >"$repo/acceptance/doc.go"
  : >"$repo/miniq.go"
  : >"$repo/Makefile"
  git -C "$repo" add -A
  git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -q -m base
  git -C "$repo" switch -q -c work
}
# guard_after <old .stage> <変更するファイル...>。.stage=<n> と書くと .stage を n にする
guard_after() {
  new_repo "$1"; shift
  local f
  for f in "$@"; do
    case $f in
      .stage=*) printf '%s\n' "${f#.stage=}" >"$repo/.stage" ;;
      *) mkdir -p "$repo/$(dirname "$f")"; echo "// x" >>"$repo/$f" ;;
    esac
  done
  (cd "$repo" && BASE_REF=main "$root/scripts/guard.sh")
}
expect ok   "変更なし"                       guard_after 0
expect ok   "受け入れテストだけ"             guard_after 0 acceptance/a1_test.go acceptance/testworker/main.go
expect ok   "実装と .stage を1つ上げる"      guard_after 0 miniq.go internal/x/x.go .stage=1
expect ok   "検査の仕組みだけ"               guard_after 0 Makefile scripts/x.sh .github/workflows/ci.yml
expect fail "受け入れテストと実装"           guard_after 0 acceptance/a1_test.go miniq.go
expect fail "未追跡の実装と受け入れテスト"   guard_after 0 acceptance/a1_test.go cmd/miniq/new.go
expect fail "検査の仕組みと実装"             guard_after 0 .golangci.yml miniq.go
expect fail "検査の仕組みと受け入れテスト"   guard_after 0 scripts/accept.sh acceptance/a1_test.go
expect fail ".stage と受け入れテスト"        guard_after 0 .stage=1 acceptance/a1_test.go
expect fail ".stage を下げる"                guard_after 2 .stage=1
expect fail ".stage を2つ上げる"             guard_after 0 .stage=2
expect fail ".stage が数字でない"            guard_after 0 .stage=one

echo "redis-commands.sh"
stats() { printf 'cmdstat_%s:calls=1\r\n' "$@" | "$root/scripts/redis-commands.sh"; }
expect ok   "許可したコマンドだけ"           stats hello 'client|setinfo' watch multi hset exec flushdb
expect fail "Lua (EVAL)"                     stats watch eval
expect fail "一覧にないサブコマンド"         stats 'client|kill'
expect fail "KEYS"                           stats keys

echo ".golangci.yml"
# lint_probe <Go のテストファイルの本文>: 使い捨てのモジュールで lint する
lint_probe() {
  local dir=$tmp/lint-$RANDOM$RANDOM
  mkdir -p "$dir"
  printf 'module probe\n\ngo %s\n' "$(cd "$root" && go mod edit -json | sed -n 's/^[[:space:]]*"Go": "\(.*\)",*$/\1/p')" >"$dir/go.mod"
  printf '%s\n' "$1" >"$dir/probe_test.go"
  (cd "$dir" && "$root/$GOLANGCI_LINT" run --config "$root/.golangci.yml" ./...)
}
header=$'package probe\n\nimport (\n\t"testing"\n\t"time"\n)\n\nfunc TestProbe(t *testing.T) {\n\t_ = time.Now()\n'
expect ok   "問題のないテスト"               lint_probe "$header}"
expect fail "time.Sleep"                     lint_probe "$header"$'\ttime.Sleep(time.Millisecond)\n}'
expect fail "t.Skip"                         lint_probe "$header"$'\tt.Skip("later")\n}'
expect fail "理由のない nolint"              lint_probe "$header"$'\tt.Skip("later") //nolint:forbidigo\n}'
expect fail "gofmt していない"               lint_probe "$header"$'  _ = 1\n}'

if [ "$failures" -gt 0 ]; then
  echo "harness: $failures 件の検査が期待どおりに動きませんでした" >&2
  exit 1
fi
echo "harness: OK"
