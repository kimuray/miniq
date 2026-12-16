#!/usr/bin/env bash
# まだ main に入っていないコミットを1つにまとめ、origin/main の上に載せ直し、
# make check を通してから main に push する。
# 衝突したら止まり、衝突したファイルごとに、自分で解決してよいかを示す。
# 解決してよいのは、自分の変更と同じ役割（scripts/roles.sh）のファイルだけ。
set -euo pipefail
. "$(dirname "$0")/roles.sh"
cd "$(git rev-parse --show-toplevel)"
remote=${MINIQ_REMOTE:-origin}
check=${MINIQ_CHECK_CMD:-make check}
attempts=3

if [ -e "$(git rev-parse --git-path rebase-merge)" ] || [ -e "$(git rev-parse --git-path rebase-apply)" ]; then
  echo "push: rebase の途中です。解決して git rebase --continue するか、git rebase --abort してから、make push をやり直してください" >&2
  exit 1
fi
if [ -n "$(git status --porcelain)" ]; then
  echo "push: コミットしていない変更があります。コミットしてから make push を実行してください" >&2
  git status --short >&2
  exit 1
fi

# origin/main に入っていないコミットを1つにまとめる。メッセージは MSG で渡す。
# 1つだけなら、MSG がない限りそのまま使う。
git fetch -q "$remote" main
fork=$(git merge-base "$remote/main" HEAD)
count=$(git rev-list --count "$fork..HEAD")
msg=${MSG:-}
if [ "$count" -ge 2 ] && [ -z "$msg" ]; then
  echo "push: $count 個のコミットを1つにまとめます。まとめたコミットのメッセージを MSG で渡してください" >&2
  echo "      例: make push MSG=\"\$(cat msg.txt)\"" >&2
  git log --format='  %h %s' "$fork..HEAD" >&2
  exit 1
fi
if [ "$count" -ge 1 ] && [ -n "$msg" ]; then
  git reset -q --soft "$fork"
  git commit -q -m "$msg"
  echo "push: $count 個のコミットを $(git rev-parse --short HEAD) にまとめました"
fi

for attempt in $(seq "$attempts"); do
  git fetch -q "$remote" main
  base=$remote/main
  mine=$(pending_roles "$(git merge-base "$base" HEAD)" | cut -d' ' -f1 | sort -u)
  if ! git rebase -q "$base"; then
    echo "push: $base との衝突で止まりました。" >&2
    git diff --name-only --diff-filter=U | while IFS= read -r f; do
      r=$(role "$f")
      if [ "$r" != other ] && grep -qx "$r" <<<"$mine"; then
        echo "  自分で解決してよい      $f ($r)" >&2
      else
        echo "  止まって人に相談する    $f ($r)" >&2
      fi
    done
    echo "push: 解決したら git add と git rebase --continue を実行し、make push をやり直してください。相談するときは git rebase --abort で戻せます" >&2
    exit 1
  fi
  if [ "$(git rev-list --count "$base..HEAD")" -eq 0 ]; then
    echo "push: $base に入っていないコミットはありません"
    exit 0
  fi
  bash -c "$check"
  if MINIQ_PUSH=1 git push -q "$remote" HEAD:main; then
    echo "push: $(git rev-parse --short HEAD) を $remote の main に入れました"
    exit 0
  fi
  echo "push: 拒否されました。ほかの push を取り込み直します ($attempt/$attempts)" >&2
done
echo "push: $attempts 回続けて拒否されました" >&2
exit 1
