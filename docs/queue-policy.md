# Dawr — Queue Scheduling Policy Draft

> Policy proposal. Actual weights and service rules require product-owner approval.

## Goals
1. Respect approved priority accommodations.
2. Prevent ordinary tickets from waiting indefinitely.
3. Keep ordering deterministic and explainable.
4. Prevent two counters claiming the same ticket.
5. Preserve an auditable history for every state transition.

## Scheduling model
Filter for eligible tickets first: correct branch, permitted service, active counter, and valid ticket state. Then rank eligible tickets using an explicit policy.

A conceptual score may combine organization-configured priority class, waiting-time aging, and optional service-specific fairness rules. Never trust a priority value supplied by the browser; verify priority eligibility from trusted records and policy.

## Aging and fairness
Aging increases a waiting ticket's rank gradually. Its interval, cap, and interaction with priority must be configurable and tested. Define a maximum-wait fairness rule and monitor it.

## No-show
Record time, counter, and actor. Apply a configured grace period. Preserve ticket history. Apply an explicit retry/requeue policy instead of deleting the ticket.

## Transfers
Validate that the destination service is active and belongs to the same organization and permitted branch. Preserve a link to the original ticket or record a clear reassignment event according to the approved policy.

## Concurrency tests
- Two employees call next simultaneously.
- Counter heartbeat expires while a ticket is being served.
- Completion races with recovery/requeue.
- Transfer races with cancellation.
- Client retries the same booking request.
- Realtime publisher restarts after a transaction commits.

## Acceptance criteria
- No duplicate ticket number within the agreed numbering scope.
- No ticket claimed by two counters.
- Every state change has actor/system source and timestamp.
- Failed realtime publishing does not lose committed ticket state.
- Queue order is reproducible for the same input and policy version.
