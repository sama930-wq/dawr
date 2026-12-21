# Dawr — Verification and Acceptance Checklist

This checklist describes tests required before a production release. Items are not marked passed until automated or manual evidence exists.

## Tenant isolation
- [ ] Organization A admin cannot read or mutate Organization B branches, services, staff, counters, tickets, or reports.
- [ ] Branch supervisor cannot access an unassigned branch.
- [ ] Employee cannot call or complete a ticket outside assigned counter/service scope.
- [ ] Public ticket lookup reveals only the minimum display-safe information.
- [ ] Exports, search, background jobs, and realtime subscriptions apply the same tenant boundaries.

## Ticket correctness
- [ ] Concurrent booking requests do not allocate duplicate numbers within the approved sequence scope.
- [ ] Two simultaneous call-next requests cannot claim the same ticket.
- [ ] Invalid state transitions are rejected by the server.
- [ ] Retried booking and command requests are idempotent where required.
- [ ] No-show and transfer retain a complete event history.
- [ ] Counter failure recovery cannot race into duplicate active service.

## Realtime and display
- [ ] Display updates only after the underlying transaction commits.
- [ ] Reconnecting clients receive a fresh authoritative snapshot.
- [ ] Unauthorized organization/branch subscriptions are rejected.
- [ ] Public display never exposes customer email, phone, or private notes.

## Security
- [ ] Passwords are hashed with a modern password hashing algorithm and unique salts.
- [ ] Login and sensitive operations have rate limits.
- [ ] Session cookies use appropriate Secure, HttpOnly, and SameSite settings when cookie sessions are selected.
- [ ] CSRF protection is applied where relevant.
- [ ] Input validation and output encoding are tested.
- [ ] Secrets are stored outside source control.
- [ ] Privileged actions are audited without logging credentials or tokens.

## Performance and operations
- [ ] Load test includes at least 200 simultaneous booking attempts.
- [ ] Queue lookup query plan is inspected with EXPLAIN ANALYZE on representative large data.
- [ ] p95 and average wait/response metrics are recorded.
- [ ] Backup restore is rehearsed and documented.
- [ ] Health checks, structured logs, and error alerts are available.
- [ ] Deployment restart and counter heartbeat expiry are tested.

## Release evidence
For each checked item, attach the test command or scenario, environment, date, result, and relevant commit/CI link. Do not describe a requirement as complete without evidence.
