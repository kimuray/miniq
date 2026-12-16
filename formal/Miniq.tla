------------------------------- MODULE Miniq -------------------------------
(* miniq の設計モデル。SPEC.md の 3 節、4.1〜4.5、4.7、6 節に対応する。      *)
(* 時間は扱わず、「リースはいつ切れてもよい」「予定時刻はいつ来てもよい」    *)
(* とみなす。実際の時刻の長さに関する性質（C2, C3 など）は対象外。           *)
EXTENDS Naturals, FiniteSets

CONSTANTS
  Jobs, Workers,
  MaxAttempts,        \* 初回を含む最大試行回数
  MaxInterrupts,      \* 停止による中断の上限（状態数を有限にするため）
  MaxDeadRetries,     \* dead retry の上限（同上）
  NoToken,
  CountInterrupts,    \* TRUE: 停止による中断も試行回数に数える
  CheckToken,         \* FALSE: わざと入れるバグ。トークンを照合しない
  AtomicClaim         \* FALSE: わざと入れるバグ。取得を 2 回の書き込みに分ける

VARIABLES
  \* Redis 側
  state, attempts, token, expired, ready, scheduled, running, dead,
  \* ワーカー側
  pc, job, held, outcome,
  \* 検査と有限化のための補助変数
  nextToken, interrupts, deadRetries, executed, belief

redis  == <<state, attempts, token, expired, ready, scheduled, running, dead>>
worker == <<pc, job, held, outcome>>
aux    == <<nextToken, interrupts, deadRetries, executed, belief>>
vars   == <<redis, worker, aux>>

NoJob == CHOOSE x : x \notin Jobs

Init ==
  /\ state = [j \in Jobs |-> "none"]
  /\ attempts = [j \in Jobs |-> 0]
  /\ token = [j \in Jobs |-> NoToken]
  /\ expired = [j \in Jobs |-> FALSE]
  /\ ready = {} /\ scheduled = {} /\ running = {} /\ dead = {}
  /\ pc = [w \in Workers |-> "idle"]
  /\ job = [w \in Workers |-> NoJob]
  /\ held = [w \in Workers |-> NoToken]
  /\ outcome = [w \in Workers |-> "none"]
  /\ nextToken = [j \in Jobs |-> 1]
  /\ interrupts = 0
  /\ deadRetries = 0
  /\ executed = [j \in Jobs |-> FALSE]
  /\ belief = [j \in Jobs |-> FALSE]

ResetWorker(w) ==
  /\ pc' = [pc EXCEPT ![w] = "idle"]
  /\ job' = [job EXCEPT ![w] = NoJob]
  /\ held' = [held EXCEPT ![w] = NoToken]
  /\ outcome' = [outcome EXCEPT ![w] = "none"]

-----------------------------------------------------------------------------
(* 登録と予定時刻の到達 *)

Enqueue(j) ==
  /\ state[j] = "none"
  /\ \/ /\ state' = [state EXCEPT ![j] = "queued"]
        /\ ready' = ready \cup {j}
        /\ UNCHANGED scheduled
     \/ /\ state' = [state EXCEPT ![j] = "scheduled"]
        /\ scheduled' = scheduled \cup {j}
        /\ UNCHANGED ready
  /\ UNCHANGED <<attempts, token, expired, running, dead, worker, aux>>

Promote(j) ==
  /\ j \in scheduled
  /\ scheduled' = scheduled \ {j}
  /\ ready' = ready \cup {j}
  /\ state' = [state EXCEPT ![j] = "queued"]
  /\ UNCHANGED <<attempts, token, expired, running, dead, worker, aux>>

-----------------------------------------------------------------------------
(* 取得 *)

FinishClaim(w, j) ==
  /\ running' = running \cup {j}
  /\ state' = [state EXCEPT ![j] = "running"]
  /\ attempts' = [attempts EXCEPT ![j] = @ + 1]
  /\ token' = [token EXCEPT ![j] = nextToken[j]]
  /\ expired' = [expired EXCEPT ![j] = FALSE]
  /\ nextToken' = [nextToken EXCEPT ![j] = @ + 1]
  /\ pc' = [pc EXCEPT ![w] = "working"]
  /\ job' = [job EXCEPT ![w] = j]
  /\ held' = [held EXCEPT ![w] = nextToken[j]]
  /\ UNCHANGED <<scheduled, dead, outcome, interrupts, deadRetries,
                 executed, belief>>

Claim(w, j) ==
  /\ AtomicClaim
  /\ pc[w] = "idle" /\ j \in ready
  /\ ready' = ready \ {j}
  /\ FinishClaim(w, j)

BadClaimPop(w, j) ==
  /\ ~AtomicClaim
  /\ pc[w] = "idle" /\ j \in ready
  /\ ready' = ready \ {j}
  /\ pc' = [pc EXCEPT ![w] = "popped"]
  /\ job' = [job EXCEPT ![w] = j]
  /\ UNCHANGED <<state, attempts, token, expired, scheduled, running, dead,
                 held, outcome, aux>>

BadClaimRecord(w) ==
  /\ pc[w] = "popped"
  /\ UNCHANGED ready
  /\ FinishClaim(w, job[w])

-----------------------------------------------------------------------------
(* 実行と報告 *)

Execute(w) ==
  /\ pc[w] = "working"
  /\ \E r \in {"ok", "fail"} :
       /\ outcome' = [outcome EXCEPT ![w] = r]
       /\ executed' = [executed EXCEPT ![job[w]] = @ \/ r = "ok"]
  /\ pc' = [pc EXCEPT ![w] = "reporting"]
  /\ UNCHANGED <<redis, job, held, nextToken, interrupts, deadRetries, belief>>

Accepted(w) ==
  \/ ~CheckToken
  \/ /\ state[job[w]] = "running"
     /\ token[job[w]] = held[w]
     /\ ~expired[job[w]]

ReleaseLease(j) ==
  /\ running' = running \ {j}
  /\ token' = [token EXCEPT ![j] = NoToken]
  /\ expired' = [expired EXCEPT ![j] = FALSE]

ApplySuccess(j) ==
  /\ state' = [state EXCEPT ![j] = "succeeded"]
  /\ UNCHANGED <<attempts, ready, scheduled, dead>>

ApplyFailure(j) ==
  /\ IF attempts[j] < MaxAttempts
       THEN /\ state' = [state EXCEPT ![j] = "scheduled"]
            /\ scheduled' = scheduled \cup {j}
            /\ UNCHANGED dead
       ELSE /\ state' = [state EXCEPT ![j] = "dead"]
            /\ dead' = dead \cup {j}
            /\ UNCHANGED scheduled
  /\ UNCHANGED <<attempts, ready>>

(* 報告は Redis に届いた。lost なら応答だけが失われ、成否がわからない。 *)
Report(w) ==
  /\ pc[w] = "reporting"
  /\ LET j == job[w] IN
       /\ IF Accepted(w)
            THEN /\ ReleaseLease(j)
                 /\ IF outcome[w] = "ok" THEN ApplySuccess(j)
                                         ELSE ApplyFailure(j)
            ELSE UNCHANGED redis
       /\ \/ /\ ResetWorker(w)
             /\ belief' = [belief EXCEPT ![j] =
                             @ \/ (Accepted(w) /\ outcome[w] = "ok")]
          \/ /\ pc' = [pc EXCEPT ![w] = "unsure"]
             /\ UNCHANGED <<job, held, outcome, belief>>
  /\ UNCHANGED <<nextToken, interrupts, deadRetries, executed>>

(* 成否がわからないときは状態を読み直す（SPEC.md 4.8）。 *)
Resolve(w) ==
  /\ pc[w] = "unsure"
  /\ belief' = [belief EXCEPT ![job[w]] = @ \/ state[job[w]] = "succeeded"]
  /\ ResetWorker(w)
  /\ UNCHANGED <<redis, nextToken, interrupts, deadRetries, executed>>

-----------------------------------------------------------------------------
(* 障害、回収、停止、手動の再実行 *)

Crash(w) ==
  /\ pc[w] # "idle"
  /\ ResetWorker(w)
  /\ UNCHANGED <<redis, aux>>

Expire(j) ==
  /\ state[j] = "running" /\ ~expired[j]
  /\ expired' = [expired EXCEPT ![j] = TRUE]
  /\ UNCHANGED <<state, attempts, token, ready, scheduled, running, dead,
                 worker, aux>>

Reap(j) ==
  /\ state[j] = "running" /\ expired[j]
  /\ ReleaseLease(j)
  /\ IF attempts[j] < MaxAttempts
       THEN /\ state' = [state EXCEPT ![j] = "queued"]
            /\ ready' = ready \cup {j}
            /\ UNCHANGED dead
       ELSE /\ state' = [state EXCEPT ![j] = "dead"]
            /\ dead' = dead \cup {j}
            /\ UNCHANGED ready
  /\ UNCHANGED <<attempts, scheduled, worker, aux>>

(* 猶予時間を超えた停止。                                                   *)
(* 数える案: 状態に触れず終了し、リース切れで回収する（現在の SPEC.md）。   *)
(* 数えない案: 試行回数を 1 戻して queued に返してから終了する。            *)
Interrupt(w) ==
  /\ pc[w] = "working"
  /\ interrupts < MaxInterrupts
  /\ interrupts' = interrupts + 1
  /\ LET j == job[w] IN
       IF ~CountInterrupts /\ Accepted(w)
         THEN /\ ReleaseLease(j)
              /\ state' = [state EXCEPT ![j] = "queued"]
              /\ ready' = ready \cup {j}
              /\ attempts' = [attempts EXCEPT ![j] = @ - 1]
              /\ UNCHANGED <<scheduled, dead>>
         ELSE UNCHANGED redis
  /\ ResetWorker(w)
  /\ UNCHANGED <<nextToken, deadRetries, executed, belief>>

DeadRetry(j) ==
  /\ j \in dead
  /\ deadRetries < MaxDeadRetries
  /\ deadRetries' = deadRetries + 1
  /\ dead' = dead \ {j}
  /\ ready' = ready \cup {j}
  /\ state' = [state EXCEPT ![j] = "queued"]
  /\ attempts' = [attempts EXCEPT ![j] = 0]
  /\ UNCHANGED <<token, expired, scheduled, running, worker,
                 nextToken, interrupts, executed, belief>>

-----------------------------------------------------------------------------

WorkerStep(w) ==
  \/ \E j \in Jobs : Claim(w, j) \/ BadClaimPop(w, j)
  \/ BadClaimRecord(w) \/ Execute(w) \/ Report(w) \/ Resolve(w)

JobStep(j) == Promote(j) \/ Reap(j)

Next ==
  \/ \E w \in Workers : WorkerStep(w) \/ Crash(w) \/ Interrupt(w)
  \/ \E j \in Jobs : Enqueue(j) \/ JobStep(j) \/ Expire(j) \/ DeadRetry(j)

(* 公平性: 落ちたワーカーの代わりがいつか動き、期限の監視もいつか動く。 *)
(* Crash, Interrupt, DeadRetry, Enqueue には公平性を課さない。          *)
Orphaned(j) ==
  state[j] = "running" /\ ~\E w \in Workers : job[w] = j /\ held[w] = token[j]

Fairness ==
  /\ \A w \in Workers :
       /\ WF_vars(BadClaimRecord(w) \/ Execute(w) \/ Report(w) \/ Resolve(w))
  /\ \A j \in Jobs :
       /\ SF_vars(\E w \in Workers : Claim(w, j) \/ BadClaimPop(w, j))
       /\ WF_vars(JobStep(j))
       /\ WF_vars(Orphaned(j) /\ Expire(j))

Spec == Init /\ [][Next]_vars /\ Fairness

-----------------------------------------------------------------------------
(* 安全性: SPEC.md 6 節 *)

Places(j) ==
  (IF j \in ready     THEN {"queued"}    ELSE {}) \cup
  (IF j \in scheduled THEN {"scheduled"} ELSE {}) \cup
  (IF j \in running   THEN {"running"}   ELSE {}) \cup
  (IF j \in dead      THEN {"dead"}      ELSE {})

\* I1 と I2: ジョブはちょうど 1 か所にあり、Hash の状態と一致する。消えない。
I1_OnePlace ==
  \A j \in Jobs :
    Places(j) = IF state[j] \in {"none", "succeeded"} THEN {} ELSE {state[j]}

\* I3: 有効なトークンを持つワーカーは最大 1 つ。
I3_OneHolder ==
  \A j \in Jobs :
    Cardinality({w \in Workers : /\ job[w] = j /\ state[j] = "running"
                                 /\ held[w] = token[j]}) <= 1

I4_Attempts == \A j \in Jobs : attempts[j] <= MaxAttempts

\* 成功扱いのジョブは、処理が 1 度は最後まで成功している。
SucceededMeansExecuted ==
  \A j \in Jobs : state[j] = "succeeded" => executed[j]

\* ワーカーが「成功した」と判断したなら、本当に succeeded になっている。
BeliefIsTrue == \A j \in Jobs : belief[j] => state[j] = "succeeded"

\* 3 節の図にある遷移だけが起きる。
Allowed ==
  { <<"none", "queued">>, <<"none", "scheduled">>,
    <<"scheduled", "queued">>, <<"queued", "running">>,
    <<"running", "succeeded">>, <<"running", "scheduled">>,
    <<"running", "queued">>, <<"running", "dead">>, <<"dead", "queued">> }

OnlyAllowedTransitions ==
  [][\A j \in Jobs : state'[j] # state[j] => <<state[j], state'[j]>> \in Allowed]_vars

(* 活性: 登録したジョブは、いつか必ず succeeded か dead になる。 *)
EventuallyDone ==
  \A j \in Jobs : (state[j] # "none") ~> (state[j] \in {"succeeded", "dead"})

=============================================================================
