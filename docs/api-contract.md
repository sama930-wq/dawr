# Dawr — API Contract Draft

> Illustrative REST contract only. These are proposed routes, not implemented endpoints.

## Conventions
- JSON request and response bodies.
- Authentication via secure server-managed session or short-lived token; final choice pending.
- Organization and branch scope validated from authenticated membership.
- Opaque UUID identifiers; ISO 8601 UTC timestamps.
- Consistent error shape: error code, safe message, and request ID.

## Identity
| Method | Route | Purpose |
|---|---|---|
| POST | /api/v1/auth/register | Register customer |
| POST | /api/v1/auth/login | Start session |
| POST | /api/v1/auth/logout | End session |
| GET | /api/v1/me | Current actor and permitted scopes |

## Discovery and booking
| Method | Route | Purpose |
|---|---|---|
| GET | /api/v1/organizations | List discoverable organizations |
| GET | /api/v1/organizations/{organizationId}/branches | List public branches |
| GET | /api/v1/branches/{branchId}/services | List available services |
| POST | /api/v1/branches/{branchId}/tickets | Create booking |
| GET | /api/v1/tickets/{publicReference} | Read public ticket status |
| GET | /api/v1/me/tickets | List customer's tickets |

Booking request fields: serviceId and bookingChannel. The server chooses the ticket number; clients must never choose or increment it.

## Organization administration
| Method | Route | Purpose |
|---|---|---|
| GET/POST | /api/v1/org/branches | List/create branches |
| PATCH | /api/v1/org/branches/{branchId} | Update branch |
| GET/POST | /api/v1/org/services | List/create services |
| PATCH | /api/v1/org/services/{serviceId} | Update service |
| GET/POST | /api/v1/org/members | List/invite members |
| PATCH | /api/v1/org/members/{memberId} | Change role/status |

## Branch operations
| Method | Route | Purpose |
|---|---|---|
| GET | /api/v1/branches/{branchId}/queue | Queue snapshot |
| POST | /api/v1/counters/{counterId}/call-next | Atomically claim next ticket |
| POST | /api/v1/tickets/{ticketId}/recall | Recall ticket |
| POST | /api/v1/tickets/{ticketId}/complete | Complete service |
| POST | /api/v1/tickets/{ticketId}/no-show | Record no-show |
| POST | /api/v1/tickets/{ticketId}/transfer | Transfer permitted ticket |
| POST | /api/v1/counters/{counterId}/heartbeat | Counter health report |

## Realtime event names
Proposed events: ticket.created, ticket.called, ticket.recalled, ticket.serving, ticket.completed, ticket.no_show, ticket.transferred, counter.status_changed.
Subscriptions must be authorized by organization and branch. Public display channels expose only the minimum information needed to call a ticket.

## Mandatory server checks
1. Actor authentication.
2. Active organization membership.
3. Branch scope, when applicable.
4. Permission for the operation.
5. Ticket/counter belongs to the authorized tenant and branch.
6. Current ticket state permits the transition.
7. Concurrency and idempotency rules.

No endpoint here is live until implemented, tested, and documented against a running service.
