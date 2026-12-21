# Dawr Database Design Notes

This folder contains reviewed design drafts, not applied migrations.

## Files
- [schema-draft.sql](./schema-draft.sql): initial tenant-aware relational schema.
- [booking-function-draft.sql](./booking-function-draft.sql): transaction-scoped ticket number allocation, ticket insert, and initial event.
- [call-next-function-draft.sql](./call-next-function-draft.sql): row-locking call-next baseline.

## Transaction and concurrency principles
- Ticket number allocation is scoped by organization, branch, service, and local service date in the current draft. Confirm this numbering policy with the product owner before implementation.
- Sequence allocation and ticket/event insertion must commit or roll back together.
- The unique ticket sequence constraint is a final integrity guard.
- Call-next uses row locking with SKIP LOCKED so competing workers do not claim the same waiting row.
- Counter state and ticket state must be changed in the same transaction.
- API authorization must be checked before invoking database operations. Function parameters are not proof of authorization.

## Before production
1. Review the schema and numbering scope.
2. Add trusted actor/branch authorization integration.
3. Implement aging/fairness policy and service-specific priorities.
4. Add ticket start, completion, no-show, transfer, and counter recovery transactions.
5. Add tenant isolation policies (e.g. PostgreSQL RLS) based on the final session model.
6. Add migrations and automated concurrency tests on a disposable database.
7. Validate indexes with EXPLAIN ANALYZE on representative data.
