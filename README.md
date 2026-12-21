# Dawr — Multi-Organization Queue Platform

Dawr is a queue and service operations platform designed for multiple independent organizations.

## Preview pages
- **Operations dashboard:** [index.html](./index.html)
- **Customer booking portal:** [portal.html](./portal.html)
- **Authentication UI:** [auth.html](./auth.html)
- **Role workspace:** [workspace.html](./workspace.html) — preview Platform Admin, Organization Admin, Branch Supervisor, and Employee screens.
- **Authentication UI:** [auth.html](./auth.html)
- **Role-based operations workspace:** [workspace.html](./workspace.html) — switch between Platform Admin, Organization Admin, Branch Supervisor, and Employee views.

Open either HTML file in a browser to review the static front-end prototype.

## Current UI scope
- Operations dashboard with overview metrics and recent tickets.
- Live queue view and ticket list.
- Branch, service, employee, and service-window management screens.
- Booking form preview and ticket display screen.
- Customer landing page, organization selection, booking preview, and ticket tracking preview.
- Arabic-first interface, RTL layout, responsive desktop/mobile layouts, and an English language toggle.

## Product scope
- Multiple organizations: universities, hospitals, libraries, and public-service institutions.
- Organization and branch data isolation.
- Customer ticket booking and live ticket tracking.
- Employee counter console and public display screen.
- Queue scheduling with priority and aging.
- Supervisor and organization dashboards.
- Platform administration and analytics.

## Design system
- Navy: #14213D
- Teal: #18A999
- Background: #F4F6FA
- Warning: #F4B544
- Danger: #DC5555
- Arabic typeface: Cairo
- English typeface: Inter

## Important prototype note
This repository currently contains a front-end demonstration using HTML, CSS, and vanilla JavaScript. Sample data and actions are for interface review only. Authentication, database persistence, real ticket issuance, role enforcement, and WebSocket updates are not implemented yet.

## Planned architecture (subject to final review)
- Frontend: Next.js + TypeScript
- Backend: Node.js + TypeScript
- Database: PostgreSQL + Prisma
- Real-time updates: WebSocket
- C++ queue simulator for load and scheduling measurements

## Security principles
All organization, branch, and role permissions must be enforced by the backend. Hiding interface elements is not an authorization mechanism.
