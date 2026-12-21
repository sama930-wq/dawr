-- Dawr concurrency-safe call-next operation draft.
-- Depends on database/schema-draft.sql and booking-function-draft.sql.
-- Execute inside a transaction. Authorization must be checked by trusted server code.

CREATE OR REPLACE FUNCTION call_next_queue_ticket(
  p_organization_id uuid,
  p_branch_id uuid,
  p_counter_id uuid,
  p_actor_user_id uuid
)
RETURNS TABLE (
  ticket_id uuid,
  ticket_number varchar,
  service_id uuid,
  counter_code varchar
)
LANGUAGE plpgsql
AS $$
DECLARE
  v_counter counters%ROWTYPE;
  v_ticket tickets%ROWTYPE;
BEGIN
  SELECT c.* INTO v_counter
    FROM counters c
   WHERE c.id = p_counter_id
     AND c.organization_id = p_organization_id
     AND c.branch_id = p_branch_id
   FOR UPDATE;

  IF NOT FOUND OR v_counter.status = 'OFFLINE' THEN
    RAISE EXCEPTION 'Counter is unavailable'
      USING ERRCODE = '23514';
  END IF;

  -- One counter may only serve services explicitly assigned to it.
  SELECT t.* INTO v_ticket
    FROM tickets t
    JOIN counter_services cs
      ON cs.organization_id = t.organization_id
     AND cs.service_id = t.service_id
     AND cs.counter_id = p_counter_id
   WHERE t.organization_id = p_organization_id
     AND t.branch_id = p_branch_id
     AND t.status = 'WAITING'
   ORDER BY
     t.priority_level DESC,
     t.created_at ASC,
     t.id ASC
   FOR UPDATE OF t SKIP LOCKED
   LIMIT 1;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  UPDATE tickets
     SET status = 'CALLED',
         called_at = now(),
         updated_at = now()
   WHERE id = v_ticket.id;

  UPDATE counters
     SET status = 'BUSY'
   WHERE id = p_counter_id;

  INSERT INTO ticket_events (
    organization_id, ticket_id, actor_user_id,
    event_type, from_status, to_status, metadata
  ) VALUES (
    p_organization_id, v_ticket.id, p_actor_user_id,
    'TICKET_CALLED', 'WAITING', 'CALLED',
    jsonb_build_object('counterId', p_counter_id)
  );

  RETURN QUERY SELECT
    v_ticket.id, v_ticket.ticket_number,
    v_ticket.service_id, v_counter.code;
END;
$$;

-- Important:
-- * The API must verify that p_actor_user_id is an active employee/supervisor
--   assigned to this organization, branch, and counter before invoking this.
-- * Add configurable aging/fairness ranking before production use. This draft
--   currently prioritizes priority_level then FIFO as a deterministic baseline.
-- * A service-start command should transition CALLED -> SERVING.
-- * Completion must update the ticket, counter, and event in one transaction.
