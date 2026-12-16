# scripts/worktree-setup.sh が作る、作業ツリーごとの設定
-include .env.worktree
MINIQ_REDIS_PORT ?= 6380
COMPOSE_PROJECT_NAME ?= miniq
MINIQ_TEST_REDIS_URL ?= redis://localhost:$(MINIQ_REDIS_PORT)/0
export MINIQ_REDIS_PORT COMPOSE_PROJECT_NAME MINIQ_TEST_REDIS_URL

# STAGE: 検査する段階。既定は .stage に書かれた、完了済みの段階
STAGE ?= $(shell cat .stage)
COUNT ?= 1
PATTERN_1 := ^TestA[0-9]
PATTERN_2 := ^Test[AB][0-9]
PATTERN_3 := ^Test[ABC][0-9]
PATTERN_4 := ^Test[ABCD][0-9]

# 開発ツールは版を固定し、go.mod の Go でこの作業ツリーの tools/ に入れる
GOLANGCI_LINT_VERSION := v2.16.0
GOLANGCI_LINT := tools/golangci-lint-$(GOLANGCI_LINT_VERSION)/golangci-lint

.PHONY: setup up down check lint unit accept one guard harness push
setup: ; ./scripts/worktree-setup.sh
up: ; docker compose up -d --wait redis-test
down: ; docker compose down

## 完了前に必ず通す一式。CI もこれを実行する
check: guard harness lint unit accept

lint: $(GOLANGCI_LINT)
	go mod tidy -diff
	./scripts/deps.sh
	go vet ./...
	$(GOLANGCI_LINT) run

$(GOLANGCI_LINT):
	GOBIN=$(CURDIR)/$(@D) go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@$(GOLANGCI_LINT_VERSION)

unit:
	go test -race -count=1 $$(go list ./... | grep -v '/acceptance')

accept:
	@case "$(STAGE)" in \
	0) echo "完了済みの段階がないため、受け入れテストは実行しません" ;; \
	1|2|3|4) ./scripts/accept.sh '$(PATTERN_$(STAGE))' $(COUNT) ;; \
	*) echo "STAGE は 0〜4 で指定してください: $(STAGE)" >&2; exit 2 ;; \
	esac

## 例: make one RUN=TestB1_
one: ; ./scripts/accept.sh '^$(RUN)' $(COUNT)

guard: ; ./scripts/guard.sh

## origin/main に載せ直し、make check を通してから main に push する
push: ; ./scripts/push.sh

## 検査の仕組み自身が、違反を見つけられることを確かめる
harness: $(GOLANGCI_LINT)
	GOLANGCI_LINT=$(GOLANGCI_LINT) ./scripts/harness-test.sh
