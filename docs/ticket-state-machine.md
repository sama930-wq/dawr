# Dawr — Queue State Machine

The state machine defines legal ticket transitions. It is a reference for API validation and tests; the database functions are drafts and must be reviewed together before use.

| Current state | Command | Next state | Notes |
|---|---|---|---|
| WAITING | call-next | CALLED | One counter claims the ticket |
| CALLED | start-service | SERVING | Same authorized counter starts service |
| SERVING | complete | COMPLETED | Counter is released |
| CALLED | no-show | NO_SHOW | Record actor, time, and counter |
| WAITING | transfer | WAITING | Service assignment changes; event records old/new service |
| WAITING | customer-cancel | CANCELLED | Only if booking policy permits |
| CALLED / SERVING | counter-recovery | WAITING | Not enabled until timeout and ownership rules are implemented |

## Invariants
- A ticket belongs to one organization and branch for its lifetime.
- A ticket may be actively owned by no more than one counter.
- Only the current owning counter may start, complete, recall, or mark no-show.
- Every command validates the current state and records an event in the same transaction.
- A transfer validates destination service membership in the same organization and branch.
- Realtime events are published only after a successful commit.

## Not yet decided
- No-show grace period and whether it can be retried.
- Cancellation cutoff.
- Whether transfers preserve the visible ticket number.
- Counter heartbeat timeout and interrupted-service recovery.
- Priority aging formula and fairness guarantees.
