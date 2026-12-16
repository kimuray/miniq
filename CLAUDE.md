# miniq

Redis を使う小さなジョブキュー。仕様の正は `SPEC.md`。作業前に、対象の段階と関係する節を読むこと。

## コマンド

```
make setup                  # この作業ツリー専用の Redis を用意する
make check                  # guard、検査の自己テスト、lint、単体テスト、完了済みの段階の受け入れテスト。CI も同じものを実行する
make accept STAGE=2         # 段階2までの受け入れテスト
make one RUN=TestB1_        # 受け入れテストを1つだけ
make accept STAGE=2 COUNT=10
make push MSG="..."         # 未 push のコミットを1つにまとめ、origin/main に rebase し、make check を通して main に push する
```

テストは `make` から実行する。Redis のポートが作業ツリーごとに違うため、`go test ./acceptance` を直接実行しない。

## 構成

- `*.go`（直下） 公開 API。パッケージ名は `miniq`
- `internal/` 公開しない実装
- `cmd/miniq/` 運用の CLI
- `acceptance/` SPEC.md の合格条件。テスト名は条件の番号で始める（`TestB1_...`）
- `acceptance/testworker/` テストが子プロセスとして起動するワーカー
- `formal/` TLA+ のモデル
- `.stage` 完了済みの段階の番号。CI はこの段階までの受け入れテストを実行する
- `tools/` `make` が入れる、版を固定した開発ツール（git には入れない）

単体テストは、対象のファイルの隣に置く。

## 守ること

- 指示された段階だけを作る。先の段階の機能や「発展」の項目を先回りして入れない。
- 受け入れテスト、実装、検査の仕組み（`Makefile` `scripts/` `.golangci.yml` `.github/` `docker-compose.yml`）は、それぞれ別の push で main に入れる（`make guard` と CI が検査する）。実装中にテストが誤っていると思ったら、根拠を示して止まる。
- `.stage` は、その段階の実装を入れる push だけで1つ上げる。
- PR は作らない。`main` へは `make push` で入れる。素の `git push`、`--no-verify`、force push は使わない。
- 受け入れテストは本物の Redis と本物のプロセスで行う。モックや `miniredis` は使わない。`SIGKILL` を使うテストでは、`testworker` を `go build -race` でビルドして別プロセスで動かす。
- 待ち合わせに固定の `time.Sleep` を使わない。条件が成り立つまで、上限つきで確認を繰り返す。
- テストを skip したり、時間の上限を延ばしたりして通さない。
- Redis への接続先は `MINIQ_TEST_REDIS_URL`（`make` が設定する）。`FLUSHDB` はこの接続先だけで使う。
- goroutine には必ず終了の条件を持たせ、`Run` が `nil` を返すときは起動したものがすべて終わっている状態にする。
- エラーを握りつぶさない。`%w` で包んで返すか、ログに残す。
- 依存を増やさない。SPEC.md 5節にない Redis コマンドを使わない。

## 止まって相談すること

- SPEC.md に書かれていない、または矛盾する動作を決める必要がある（9節の未決事項を含む）
- 同じテストの修正に3回失敗した
- キーの構造や公開 API を変えたくなった
- `make push` が「止まって人に相談する」と示した衝突がある（`git rebase --abort` で戻してから相談する）

## 完了の条件

1. 担当の段階を `STAGE=n` に指定した `make check` が通る
2. 段階2以降は、`make accept STAGE=n COUNT=10` でも失敗しない
3. 報告に、実行したコマンドと結果、自分で決めたこと、不安の残る箇所を書く

## pstack を使うとき

- pstack の手順とこのファイルが食い違う場合は、このファイルを優先する。特に「止まって相談すること」は、途中で聞かずに進める指示があっても守る。
- 並行するサブエージェントが Redis を使うテストを実行するときは、それぞれ別の作業ツリーで `make setup` を済ませる。
- `interrogate` の指摘は、再現するテストか実行結果があるものだけを直す。
