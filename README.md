# Dawr — Multi-Organization Queue Platform

Dawr is a multi-organization queue and service operations platform for independent organizations, branches, and service teams.

## Run locally

Requirements: Node.js 20.9 or newer and npm.

```bash
git clone https://github.com/sama930-wq/dawr.git
cd dawr
git switch feat/dawr-ui-foundation
npm install
npm run dev
```

Open http://localhost:3000. The Next.js home route currently opens the customer booking portal. Other front-end prototype pages are available at:

- Customer booking portal: `/portal` or `/portal.html`
- Operations dashboard: `/dashboard` or `/index.html`
- Login and registration UI: `/login` or `/auth.html`
- Workspace selector: `/workspace` or `/workspace.html`

To check a production build locally:

```bash
npm run build
npm start
```

## Current interface scope

- Organization overview, branches, services, employees, windows, and analytics.
- Customer organization selection, booking preview, and ticket tracking preview.
- Login and registration interface.
- Role previews for Platform Admin, Organization Admin, Branch Supervisor, and Employee.
- Queue simulation with priority, waiting-time aging, no-show, service completion, and service transfer examples.
- Public display with current ticket, next tickets, and counter states.
- Arabic-first RTL layout and responsive desktop/mobile styling.

## Design system

- Navy: #14213D
- Teal: #18A999
- Background: #F4F6FA
- Warning: #F4B544
- Danger: #DC5555
- Arabic: Cairo · English: Inter

## Prototype limitations

The current screens are front-end demonstrations. Sample records and actions are local demo data only. Authentication, persistent storage, real ticket issuance, enforced role permissions, multi-organization data isolation, and real-time WebSocket updates are not implemented yet.

## Engineering design drafts

- [Architecture and tenant boundaries](./docs/architecture.md)
- [API contract draft](./docs/api-contract.md)
- [Queue scheduling policy](./docs/queue-policy.md)
- [PostgreSQL schema draft](./database/schema-draft.sql)
- [Atomic booking function draft](./database/booking-function-draft.sql)
- [Atomic call-next function draft](./database/call-next-function-draft.sql)
- [Database design notes](./database/README.md)
- [Ticket lifecycle transaction functions](./database/ticket-lifecycle-functions-draft.sql)
- [Ticket state machine](./docs/ticket-state-machine.md)
- [Security and release acceptance checklist](./docs/acceptance-checklist.md)

These are design artifacts for review. They are not deployed backend services or applied database migrations.

## Planned architecture (pending final technical approval)

- Frontend: Next.js + TypeScript
- Backend: Node.js + TypeScript
- Database: PostgreSQL + Prisma
- Real-time updates: WebSocket
- C++ queue simulator for load and scheduling measurements

## Security requirement

Organization, branch, and role permissions must be validated on the backend. Hiding interface elements is not authorization.
