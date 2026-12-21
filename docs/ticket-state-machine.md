# Dawr — Queue Ticket State Machine

This document defines legal ticket transitions for API validation and automated tests. It is a design reference; the database functions remain drafts until reviewed and tested.

| Current state | Command | Next state | Rule |
|---|---|---|---|
| WAITING | call-next | CALLED | One eligible counter claims the ticket atomically |
| CALLED | start-service | SERVING | The same authorized counter starts service |
| SERVING | complete | COMPLETED | The service is completed and the counter is released |
| CALLED | no-show | NO_SHOW | Record actor, time, and counter |
| WAITING | transfer | WAITING | Change service assignment and record old/new service |
| WAITING | customer-cancel | CANCELLED | Only when booking policy allows |
| CALLED / SERVING | counter-recovery | WAITING | Disabled until heartbeat timeout and race-safe ownership are implemented |

## Invariants
- A ticket belongs to one organization and branch for its lifetime.
- A ticket can be actively owned by no more than one counter.
- Only the authorized owning counter may start or complete the service or record a no-show.
- Every command validates the current state and records an event in the same transaction.
- A transfer validates the destination service in the same organization and branch.
- Realtime notifications are emitted only after a successful database commit.

## Decisions still required
- No-show grace period and retry policy.
- Customer cancellation cutoff.
- Whether a transfer preserves the visible ticket number.
- Counter heartbeat timeout and interrupted-service recovery policy.
- Priority aging formula and fairness guarantees.
