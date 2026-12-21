# Dawr — Architecture Draft

> Status: design draft for review. This does not mean a stack has been approved or deployed.

## Product boundaries
Dawr is a multi-organization queue platform. Each organization owns its branches, services, counters, staff assignments, queue policies, tickets, and reports. Tenant isolation is a security boundary, not merely a UI filter.

## Actors and authorization
| Role | Scope | Main capabilities |
|---|---|---|
| Platform Super Admin | Platform | Create/suspend organizations, platform health, global settings |
| Organization Admin | One organization | Manage branches, services, staff, counters, policies, reports |
| Branch Supervisor | Assigned branches | Monitor queues, counters, attendance, branch reports |
| Employee | Assigned counter/branch | Call, recall, complete, no-show, transfer permitted tickets |
| Customer | Own identity and tickets | Discover services, book, view and cancel eligible tickets |

Authorization must be enforced by the server on every request. Hidden buttons and client-side route guards are not authorization.

## Proposed logical components
- Web client: customer portal, organization workspace, employee console, public display.
- API service: authentication, tenant resolution, authorization, booking, queue commands, reporting.
- Relational database: organizations, memberships, branch configuration, tickets, events, audit records.
- Realtime gateway: publish committed queue/display events to authorized rooms.
- Queue simulator: independent C++ load and scheduling test utility.

These are logical boundaries. Framework and deployment choices remain pending approval.

## Core workflows
### Booking
1. Resolve organization, branch, and service.
2. Validate service availability and booking policy.
3. Allocate the next ticket number in a database transaction.
4. Persist ticket and first event atomically.
5. Return a public ticket reference and tracking information.

### Calling the next ticket
1. Authenticate employee and resolve assigned counter.
2. Lock eligible queue rows for the branch/service policy.
3. Apply priority and aging policy deterministically.
4. Claim one ticket atomically and record the call event.
5. Publish only after transaction commit.

### Counter heartbeat and recovery
- Counters periodically report health.
- A stale counter is marked unavailable by a server-side timeout policy.
- An interrupted ticket is recovered through an explicit state transition and audit event.
- Recovery must be tested for races with completion and recall.

## Ticket lifecycle
Main path: WAITING → CALLED → SERVING → COMPLETED.
Other controlled transitions: WAITING → CANCELLED; CALLED → NO_SHOW; CALLED or SERVING → WAITING only through a controlled recovery/requeue operation; WAITING → TRANSFERRED with a linked destination or recorded reassignment.
Every transition must be validated server-side and written to an append-only ticket event history.

## Multi-tenant protection
- Derive organization scope from authenticated membership, not a client-supplied organization ID alone.
- Check branch membership for branch-level roles.
- Apply tenant predicates to every read, update, delete, export, and background job.
- Consider PostgreSQL row-level security as defense in depth if PostgreSQL is selected.
- Never use sequential internal IDs as authorization credentials.
- Audit privileged actions and cross-tenant administrative access.

## Reliability and concurrency
- Allocate ticket numbers using a transaction-safe counter/sequence strategy scoped to the agreed numbering policy.
- Use unique constraints as an integrity barrier.
- Use row locking or equivalent claim semantics to prevent two employees calling the same ticket.
- Use an outbox pattern or equivalent reliable publication mechanism for realtime events.
- Make retryable commands idempotent with request keys where appropriate.

## Decisions still required
Final framework/deployment, authentication/session strategy, ticket numbering scope, priority categories and aging formula, no-show grace period, transfer semantics, retention, privacy, and backup policies.
