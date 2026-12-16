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

.PHONY: setup up down check lint unit accept one guard
setup: ; ./scripts/worktree-setup.sh
up: ; docker compose up -d --wait redis-test
down: ; docker compose down

## 完了前に必ず通す一式
check: guard lint unit accept

lint:
	go vet ./...
	golangci-lint run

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
