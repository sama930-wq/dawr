-- Dawr ticket lifecycle transaction functions (draft)
-- Requires schema-draft.sql and the earlier booking/call-next drafts.
-- Caller must authenticate and authorize actor, tenant, branch, and counter
-- before invoking these SECURITY INVOKER functions.

CREATE OR REPLACE FUNCTION start_queue_service(
  p_organization_id uuid,
  p_ticket_id uuid,
  p_counter_id uuid,
  p_actor_user_id uuid
)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_ticket tickets%ROWTYPE;
  v_counter counters%ROWTYPE;
  v_last_counter text;
BEGIN
  SELECT * INTO v_ticket FROM tickets
   WHERE id=p_ticket_id AND organization_id=p_organization_id
   FOR UPDATE;
  IF NOT FOUND OR v_ticket.status <> 'CALLED' THEN
    RAISE EXCEPTION 'Ticket is not in CALLED state' USING ERRCODE='23514';
  END IF;

  SELECT * INTO v_counter FROM counters
   WHERE id=p_counter_id AND organization_id=p_organization_id
     AND branch_id=v_ticket.branch_id FOR UPDATE;
  IF NOT FOUND OR v_counter.status <> 'BUSY' THEN
    RAISE EXCEPTION 'Counter is not serving this ticket' USING ERRCODE='23514';
  END IF;

  SELECT metadata->>'counterId' INTO v_last_counter
    FROM ticket_events
   WHERE ticket_id=p_ticket_id AND organization_id=p_organization_id
     AND event_type='TICKET_CALLED'
   ORDER BY created_at DESC LIMIT 1;
  IF v_last_counter IS DISTINCT FROM p_counter_id::text THEN
    RAISE EXCEPTION 'Ticket was called by another counter' USING ERRCODE='23514';
  END IF;

  UPDATE tickets SET status='SERVING', updated_at=now()
   WHERE id=p_ticket_id;
  INSERT INTO ticket_events(organization_id,ticket_id,actor_user_id,event_type,from_status,to_status,metadata)
  VALUES(p_organization_id,p_ticket_id,p_actor_user_id,'TICKET_SERVING','CALLED','SERVING',
    jsonb_build_object('counterId',p_counter_id));
END; $$;

CREATE OR REPLACE FUNCTION complete_queue_service(
  p_organization_id uuid,
  p_ticket_id uuid,
  p_counter_id uuid,
  p_actor_user_id uuid
)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_ticket tickets%ROWTYPE;
  v_counter counters%ROWTYPE;
BEGIN
  SELECT * INTO v_ticket FROM tickets
   WHERE id=p_ticket_id AND organization_id=p_organization_id
   FOR UPDATE;
  IF NOT FOUND OR v_ticket.status <> 'SERVING' THEN
    RAISE EXCEPTION 'Ticket is not in SERVING state' USING ERRCODE='23514';
  END IF;
  SELECT * INTO v_counter FROM counters
   WHERE id=p_counter_id AND organization_id=p_organization_id
     AND branch_id=v_ticket.branch_id FOR UPDATE;
  IF NOT FOUND OR v_counter.status <> 'BUSY' THEN
    RAISE EXCEPTION 'Counter is unavailable' USING ERRCODE='23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM ticket_events
     WHERE organization_id=p_organization_id AND ticket_id=p_ticket_id
       AND event_type='TICKET_SERVING'
       AND metadata->>'counterId'=p_counter_id::text
  ) THEN
    RAISE EXCEPTION 'Counter does not own this service' USING ERRCODE='23514';
  END IF;

  UPDATE tickets SET status='COMPLETED', completed_at=now(), updated_at=now()
   WHERE id=p_ticket_id;
  UPDATE counters SET status='AVAILABLE' WHERE id=p_counter_id;
  INSERT INTO ticket_events(organization_id,ticket_id,actor_user_id,event_type,from_status,to_status,metadata)
  VALUES(p_organization_id,p_ticket_id,p_actor_user_id,'TICKET_COMPLETED','SERVING','COMPLETED',
    jsonb_build_object('counterId',p_counter_id));
END; $$;

CREATE OR REPLACE FUNCTION mark_queue_no_show(
  p_organization_id uuid,
  p_ticket_id uuid,
  p_counter_id uuid,
  p_actor_user_id uuid
)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_ticket tickets%ROWTYPE;
BEGIN
  SELECT * INTO v_ticket FROM tickets
   WHERE id=p_ticket_id AND organization_id=p_organization_id
   FOR UPDATE;
  IF NOT FOUND OR v_ticket.status <> 'CALLED' THEN
    RAISE EXCEPTION 'Only a CALLED ticket can be marked NO_SHOW' USING ERRCODE='23514';
  END IF;
  PERFORM 1 FROM counters
   WHERE id=p_counter_id AND organization_id=p_organization_id
     AND branch_id=v_ticket.branch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Counter not found in ticket branch' USING ERRCODE='23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM ticket_events
     WHERE organization_id=p_organization_id AND ticket_id=p_ticket_id
       AND event_type='TICKET_CALLED'
       AND metadata->>'counterId'=p_counter_id::text
  ) THEN
    RAISE EXCEPTION 'Counter did not call this ticket' USING ERRCODE='23514';
  END IF;

  UPDATE tickets SET status='NO_SHOW', updated_at=now() WHERE id=p_ticket_id;
  UPDATE counters SET status='AVAILABLE' WHERE id=p_counter_id;
  INSERT INTO ticket_events(organization_id,ticket_id,actor_user_id,event_type,from_status,to_status,metadata)
  VALUES(p_organization_id,p_ticket_id,p_actor_user_id,'TICKET_NO_SHOW','CALLED','NO_SHOW',
    jsonb_build_object('counterId',p_counter_id));
END; $$;

CREATE OR REPLACE FUNCTION transfer_waiting_ticket(
  p_organization_id uuid,
  p_ticket_id uuid,
  p_destination_service_id uuid,
  p_actor_user_id uuid
)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_ticket tickets%ROWTYPE;
BEGIN
  SELECT * INTO v_ticket FROM tickets
   WHERE id=p_ticket_id AND organization_id=p_organization_id
   FOR UPDATE;
  IF NOT FOUND OR v_ticket.status <> 'WAITING' THEN
    RAISE EXCEPTION 'Only a WAITING ticket can be transferred' USING ERRCODE='23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM branch_services bs
    JOIN services s ON s.id=bs.service_id AND s.organization_id=bs.organization_id
    WHERE bs.organization_id=p_organization_id
      AND bs.branch_id=v_ticket.branch_id
      AND bs.service_id=p_destination_service_id
      AND bs.is_active=true AND s.is_active=true
  ) THEN
    RAISE EXCEPTION 'Destination service is unavailable at this branch' USING ERRCODE='23514';
  END IF;

  UPDATE tickets SET service_id=p_destination_service_id, updated_at=now()
   WHERE id=p_ticket_id;
  INSERT INTO ticket_events(organization_id,ticket_id,actor_user_id,event_type,from_status,to_status,metadata)
  VALUES(p_organization_id,p_ticket_id,p_actor_user_id,'TICKET_TRANSFERRED','WAITING','WAITING',
    jsonb_build_object('fromServiceId',v_ticket.service_id,'toServiceId',p_destination_service_id));
END; $$;

-- Recovery from a failed counter is intentionally not automated here.
-- It needs a heartbeat timeout policy and race-safe ownership model before
-- changing CALLED/SERVING tickets back to WAITING.
