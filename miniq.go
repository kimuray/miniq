// Package miniq は Redis を使う小さなジョブキュー。動作の定義は SPEC.md を参照。
//
// このファイルは公開 API の形だけを定めた土台で、中身は未実装。
package miniq

import (
	"context"
	"errors"
	"log/slog"
	"time"
)

var (
	// ErrNotImplemented は未実装の機能を呼んだことを示す。実装が済んだら削除する。
	ErrNotImplemented = errors.New("miniq: not implemented")
	// ErrJobNotFound は指定した ID のジョブが存在しないことを示す。
	ErrJobNotFound = errors.New("miniq: job not found")
	// ErrGraceExceeded は猶予時間内に実行中のジョブが終わらなかったことを示す。
	ErrGraceExceeded = errors.New("miniq: grace period exceeded")
)

// State はジョブの状態。許される遷移は SPEC.md 3節を参照。
type State string

// ジョブの状態。
const (
	StateQueued    State = "queued"
	StateScheduled State = "scheduled"
	StateRunning   State = "running"
	StateSucceeded State = "succeeded"
	StateDead      State = "dead"
)

// Config はキューの設定。ゼロ値の項目には既定値を使う。
type Config struct {
	Queue    string // キュー名
	RedisURL string // 例: redis://localhost:6379/0

	LeaseDuration     time.Duration // 既定 30 秒
	HeartbeatInterval time.Duration // 既定 10 秒
	RetryBase         time.Duration // 既定 2 秒
	RetryMax          time.Duration // 既定 300 秒
	GracePeriod       time.Duration // 既定 10 秒

	Logger *slog.Logger // 既定 slog.Default()
}

// Job はある時点でのジョブの情報。
type Job struct {
	ID          string
	Task        string
	State       State
	Attempts    int
	MaxAttempts int
	LastError   string
}

// Stats は状態ごとのジョブの件数。
type Stats struct {
	Queued    int64
	Scheduled int64
	Running   int64
	Dead      int64
}

// Queue は1つのキューへの接続。
type Queue struct {
	cfg Config
}

// New は設定を検証してキューを返す。
func New(cfg Config) (*Queue, error) {
	return &Queue{cfg: cfg}, nil
}

// Close は接続を閉じる。
func (q *Queue) Close() error { return nil }

// Handle はタスク名に処理を登録する。Run より前に呼ぶ。
func Handle[T any](q *Queue, task string, fn func(ctx context.Context, args T) error) {
}

// EnqueueOption は登録時の指定。
type EnqueueOption func(*enqueueOptions)

type enqueueOptions struct {
	delay       time.Duration
	maxAttempts int
}

// Delay は実行を d だけ遅らせる。
func Delay(d time.Duration) EnqueueOption {
	return func(o *enqueueOptions) { o.delay = d }
}

// MaxAttempts は初回を含む最大試行回数を指定する。既定は 3。
func MaxAttempts(n int) EnqueueOption {
	return func(o *enqueueOptions) { o.maxAttempts = n }
}

// Enqueue はジョブを登録して ID を返す。
func (q *Queue) Enqueue(ctx context.Context, task string, args any, opts ...EnqueueOption) (string, error) {
	return "", ErrNotImplemented
}

// GetJob はジョブの現在の情報を返す。存在しなければ ErrJobNotFound を返す。
func (q *Queue) GetJob(ctx context.Context, id string) (Job, error) {
	return Job{}, ErrNotImplemented
}

// Run はワーカーを動かす。ctx がキャンセルされると停止を始める（SPEC.md 4.5）。
func (q *Queue) Run(ctx context.Context) error { return ErrNotImplemented }

// Stats は状態ごとの件数を返す。
func (q *Queue) Stats(ctx context.Context) (Stats, error) { return Stats{}, ErrNotImplemented }

// DeadJobs は失敗が確定したジョブを返す。
func (q *Queue) DeadJobs(ctx context.Context) ([]Job, error) { return nil, ErrNotImplemented }

// RetryDead は失敗が確定したジョブを、試行回数を 0 に戻して再登録する。
func (q *Queue) RetryDead(ctx context.Context, id string) error { return ErrNotImplemented }
