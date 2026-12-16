# guard.sh と push.sh が source する。ファイルの役割を1か所で決める。
#   test     acceptance/ の下
#   harness  検査の仕組みそのもの（Makefile、scripts/ など）
#   stage    .stage
#   impl     acceptance/ の外の .go
#   other    それ以外（SPEC.md、CLAUDE.md、go.mod など）
role() {
  case $1 in
    acceptance/*) echo test ;;
    Makefile | .golangci.yml | docker-compose.yml | .claude/settings.json | scripts/* | .github/*) echo harness ;;
    .stage) echo stage ;;
    *.go) echo impl ;;
    *) echo other ;;
  esac
}

# まだ main に入っていない変更（比較元からの差分と、未追跡のファイル）を「役割 パス」の行で出す
pending_roles() {
  local f
  { git diff --name-only --no-renames "$1"; git ls-files --others --exclude-standard; } | sort -u |
    while IFS= read -r f; do [ -z "$f" ] || printf '%s %s\n' "$(role "$f")" "$f"; done
}
