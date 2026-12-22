# Dawr — Queue & Service-Flow Platform

## Development branch
The Supabase backend foundation is on `feat/dawr-supabase-backend`. The UI foundation is on `feat/dawr-ui-foundation`. Neither branch is merged into `main` by this work.

## Run locally
Requirements: Node.js 20.9+ and npm.

```bash
git clone https://github.com/sama930-wq/dawr.git
cd dawr
git switch feat/dawr-supabase-backend
npm install
npm run dev
```

## Supabase configuration
Create a Supabase project, then set these variables in a local `.env.local` copied from `.env.example`:
- `NEXT_PUBLIC_SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY` — server-only secret; never expose it in browser code or commit it.

Review `supabase/migrations/202612220001_initial_queue_platform.sql` before applying it to your own Supabase project. This repository workflow has not applied or verified the migration against a live database.

## Backend foundation
- Tenant-aware tables for organizations, memberships, branches, services, counters, tickets, ticket events, audit logs, and outbox events.
- RLS read policies for authenticated organization members.
- Atomic daily ticket sequence allocation and idempotency-key serialization.
- `POST /api/tickets` for server-side ticket creation.
- `GET /api/tickets/[token]` for public ticket tracking.
- Ticket mutation audit trigger and outbox event creation.

## Validation
GitHub Actions runs dependency installation, ESLint, and a Next.js production build. A successful build does not validate Supabase connectivity, SQL migration execution, concurrency behavior, or end-to-end ticket flows.

## Remaining Task 03 work
This branch is a backend starting point, not a completed delivery. Still required: Supabase Auth/session integration and server-enforced staff roles; seed organizations/branches/services and 100,000 historical tickets; complete staff counter actions; scheduler with FCFS, priority aging, transfer, no-show and fairness tests; true realtime subscriptions/live board; notification worker; analytics, CSV and prediction with MAPE evaluation; C++ scheduler/load simulator and measured results; Linux deployment/process recovery/health/logging/backup-restore; and unit, integration, concurrency and end-to-end tests.

See `docs/` and `database/` for the initial design references.
