# miniq

Redis を使う小さなジョブキューを Go で作る、Agentic Coding の練習用プロジェクト。

| ファイル | 役割 |
|---|---|
| `SPEC.md` | 仕様。判断に迷ったらここが正 |
| `CLAUDE.md` | エージェントの作業ルール |
| `docs/threads/` | T3 Code のスレッドに貼る依頼文 |
| `formal/` | TLA+ のモデル（未検査の下書き） |
| `acceptance/` | 受け入れテスト（これから作る） |

`miniq.go` は公開 API の形だけで、中身は未実装。

## 準備

必要なもの: Go、Docker、Claude Code、T3 Code。golangci-lint は `make check` が版を固定して `tools/` に入れる。形式検証には Java。

1. GitHub に空のリポジトリを作り、このフォルダを `main` として push する
2. `go.mod` の `module miniq` を自分のリポジトリのパスに変える
3. Claude Code で pstack の移植版を入れる

   ```
   /plugin marketplace add michael-denyer/pstack-claude
   /plugin install pstack@pstack-claude
   ```
4. T3 Code にこのフォルダをプロジェクトとして追加する
5. T3 Code のプロジェクト設定で、次のスクリプトを登録する

   | name | command | icon | 作業ツリーの作成時に実行 |
   |---|---|---|---|
   | Setup | `make setup` | configure | する |
   | Check | `make check` | test | しない |
   | Stop Redis | `make down` | configure | しない |

6. GitHub の `main` で force push と削除を禁止する。`main` へ直接 push するので、CI の `check` を必須にはしない（必須にすると直接の push が拒否される）

## 進め方

1. `docs/threads/00-spec.md` で仕様の穴を探し、Q1〜Q3 を決める
2. `docs/threads/01-formal.md` で設計を検査する
3. 段階1〜4で、次を繰り返す
   1. `stage-tests.md`: テストを書く → 人が読む → `make push`
   2. `stage-impl.md`: 実装する → 別スレッドでレビュー → `make push`

PR は作らず、`make push` で `main` に直接入れる。`make push` は、まだ `main` に入っていないコミットを1つにまとめ（squash）、`origin/main` の上に rebase し、`make check` を通してから push する。コミットが2つ以上あるときは、まとめたコミットのメッセージを `make push MSG="..."` で渡す（複数行なら `MSG="$(cat msg.txt)"`）。1つだけなら、そのメッセージのまま入れる。素の `git push` で `main` に入れようとすると、pre-push フックが止める（`make setup` が設定する）。

テスト、実装、検査の仕組みは別の push に分ける。混ざると `make guard` と CI が失敗する。
`.stage` は完了済みの段階を表し、テストだけを push した時点では CI を失敗させない。

rebase で衝突すると `make push` は止まり、衝突したファイルごとに次のどちらかを示す。

- 自分で解決してよい: 自分の変更と同じ役割（`scripts/roles.sh`）のファイル。解決して `git rebase --continue` を実行し、`make push` をやり直す
- 止まって人に相談する: 役割の違うファイルと、`SPEC.md` `CLAUDE.md` `go.mod` などの共有のファイル。`git rebase --abort` で戻してから相談する

作業ツリーを消す前に `make down` を実行する。専用の Redis が残り続けるのを防ぐため。
