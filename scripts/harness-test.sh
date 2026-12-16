#!/usr/bin/env bash
# 検査の仕組み（guard.sh、redis-commands.sh、.golangci.yml）が、
# 通すべきものを通し、落とすべきものを落とすことを確かめる。
set -euo pipefail
# 手元の git の設定に左右されないよう、設定を読まず、作成者を固定する
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=harness GIT_AUTHOR_EMAIL=harness@example.invalid
export GIT_COMMITTER_NAME=harness GIT_COMMITTER_EMAIL=harness@example.invalid
# 外の make push に渡した変数を、中で起動する push.sh に持ち込まない
unset MSG MINIQ_REMOTE MINIQ_CHECK_CMD MINIQ_PUSH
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
  git -C "$repo" commit -q -m base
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

echo "push.sh"
# new_remote: 共有の main を持つ bare リポジトリ $remote と、複製を置く $work を作る
new_remote() {
  work=$tmp/push-$RANDOM$RANDOM
  remote=$work/remote.git
  mkdir -p "$work"
  new_repo 0
  git init -q --bare -b main "$remote"
  git -C "$repo" push -q "$remote" main
}
# clone_as <名前>: $remote を複製し、pre-push フックを有効にする
clone_as() {
  git clone -q "$remote" "$work/$1"
  git -C "$work/$1" config core.hooksPath "$root/scripts/hooks"
}
# commit_in <名前> <ファイル> <内容>
commit_in() {
  mkdir -p "$(dirname "$work/$1/$2")"
  printf '%s\n' "$3" >"$work/$1/$2"
  git -C "$work/$1" add -A
  git -C "$work/$1" commit -q -m "$2"
}
run_push() { (cd "$work/$1" && MINIQ_CHECK_CMD=${CHECK:-true} "$root/scripts/push.sh"); }
# pushed_one <件名>: 共有の main に、土台の後のコミットが1つだけあり、その件名が <件名> か
pushed_one() { [ "$(git -C "$remote" rev-list --count main)" = 2 ] && [ "$(git -C "$remote" log -1 --format=%s main)" = "$1" ]; }
remote_has() { git -C "$remote" cat-file -e "main:$1" 2>/dev/null; }

push_simple() { new_remote; clone_as a; commit_in a miniq.go a; run_push a && remote_has miniq.go; }
push_squash_needs_msg() { new_remote; clone_as a; commit_in a miniq.go a; commit_in a internal/a/a.go a; run_push a; }
push_squash() {
  new_remote; clone_as a; commit_in a miniq.go a; commit_in a internal/a/a.go a
  (cd "$work/a" && MSG=$'段階1を実装する\n\n本文' MINIQ_CHECK_CMD=true "$root/scripts/push.sh") &&
    pushed_one "段階1を実装する" && remote_has miniq.go && remote_has internal/a/a.go
}
push_single_keeps_msg() { new_remote; clone_as a; commit_in a miniq.go a; run_push a && pushed_one miniq.go; }
push_dirty() { new_remote; clone_as a; echo x >"$work/a/miniq.go"; run_push a; }
push_after_other() {
  new_remote; clone_as a; clone_as b
  commit_in b internal/b/b.go b; run_push b
  commit_in a internal/a/a.go a; run_push a && remote_has internal/a/a.go && remote_has internal/b/b.go
}
push_check_fails() {
  new_remote; clone_as a; commit_in a internal/a/a.go a
  ! CHECK=false run_push a && ! remote_has internal/a/a.go
}
# push_conflict <ファイル> <期待する表示>: a と b が同じファイルを変え、b が先に入れる
push_conflict() {
  new_remote; clone_as a; clone_as b
  commit_in b "$1" b; run_push b
  commit_in a "$1" a
  ! run_push a 2>"$work/err" && grep -q "$2" "$work/err" && git -C "$work/a" rebase --abort
}
raw_push() { new_remote; clone_as a; commit_in a miniq.go a; git -C "$work/a" push -q origin "HEAD:$1" && remote_has miniq.go; }
expect ok   "コミットを main に入れる"                 push_simple
expect fail "コミットしていない変更があると止まる"     push_dirty
expect fail "2つ以上のコミットは MSG がないと止まる"   push_squash_needs_msg
expect ok   "MSG で1つのコミットにまとめて入れる"    push_squash
expect ok   "1つのコミットはメッセージのまま入れる"  push_single_keeps_msg
expect ok   "先に入ったほかの push を取り込んで入れる" push_after_other
expect ok   "make check が落ちたら push しない"        push_check_fails
expect ok   "同じ役割のファイルの衝突は自分で解決"     push_conflict miniq.go "自分で解決してよい *miniq.go"
expect ok   "役割の外のファイルの衝突は相談"           push_conflict SPEC.md "止まって人に相談する *SPEC.md"
expect fail "素の git push で main に入れる"           raw_push main
expect ok   "素の git push で main 以外に入れる"       raw_push work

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
