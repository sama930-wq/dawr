-- Dawr transactional booking operation draft
-- Depends on database/schema-draft.sql. Review and test before applying.
-- This function allocates a sequence value and creates the ticket + first event
-- in one database transaction (the caller's transaction).

CREATE OR REPLACE FUNCTION create_queue_ticket(
  p_organization_id uuid,
  p_branch_id uuid,
  p_service_id uuid,
  p_customer_user_id uuid DEFAULT NULL,
  p_booking_channel booking_channel DEFAULT 'WEB'
)
RETURNS TABLE (
  ticket_id uuid,
  public_reference uuid,
  ticket_number varchar,
  sequence_date date,
  sequence_value bigint
)
LANGUAGE plpgsql
AS $$
DECLARE
  v_timezone text;
  v_service_code varchar(40);
  v_sequence_date date;
  v_sequence_value bigint;
  v_ticket_id uuid;
  v_public_reference uuid;
  v_ticket_number varchar(40);
BEGIN
  -- Verify organization and branch/service relationship; never trust the browser.
  SELECT o.timezone, s.code
    INTO v_timezone, v_service_code
    FROM organizations o
    JOIN branches b
      ON b.organization_id = o.id
     AND b.id = p_branch_id
     AND b.is_active = true
    JOIN branch_services bs
      ON bs.organization_id = o.id
     AND bs.branch_id = b.id
     AND bs.service_id = p_service_id
     AND bs.is_active = true
    JOIN services s
      ON s.organization_id = o.id
     AND s.id = bs.service_id
     AND s.is_active = true
   WHERE o.id = p_organization_id
     AND o.status = 'ACTIVE';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Branch or service is unavailable'
      USING ERRCODE = '23514';
  END IF;

  IF p_customer_user_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM users u
        WHERE u.id = p_customer_user_id AND u.is_active = true
     ) THEN
    RAISE EXCEPTION 'Customer account is unavailable'
      USING ERRCODE = '23514';
  END IF;

  v_sequence_date := (now() AT TIME ZONE v_timezone)::date;

  -- The unique primary key serializes concurrent allocations for this scope.
  INSERT INTO ticket_sequences (
    organization_id, branch_id, service_id, sequence_date, last_number
  ) VALUES (
    p_organization_id, p_branch_id, p_service_id, v_sequence_date, 1
  )
  ON CONFLICT (organization_id, branch_id, service_id, sequence_date)
  DO UPDATE SET last_number = ticket_sequences.last_number + 1
  RETURNING last_number INTO v_sequence_value;

  v_ticket_number := v_service_code || '-' || lpad(v_sequence_value::text, 4, '0');
  v_ticket_id := gen_random_uuid();
  v_public_reference := gen_random_uuid();

  INSERT INTO tickets (
    id, organization_id, branch_id, service_id, customer_user_id,
    ticket_number, sequence_date, sequence_value, status,
    booking_channel, public_reference
  ) VALUES (
    v_ticket_id, p_organization_id, p_branch_id, p_service_id, p_customer_user_id,
    v_ticket_number, v_sequence_date, v_sequence_value, 'WAITING',
    p_booking_channel, v_public_reference
  );

  INSERT INTO ticket_events (
    organization_id, ticket_id, actor_user_id,
    event_type, from_status, to_status, metadata
  ) VALUES (
    p_organization_id, v_ticket_id, p_customer_user_id,
    'TICKET_CREATED', NULL, 'WAITING',
    jsonb_build_object('channel', p_booking_channel)
  );

  RETURN QUERY SELECT
    v_ticket_id, v_public_reference, v_ticket_number,
    v_sequence_date, v_sequence_value;
END;
$$;

-- Example call (use real IDs only in a test database):
-- SELECT * FROM create_queue_ticket(
--   'organization-uuid', 'branch-uuid', 'service-uuid', NULL, 'WEB'
-- );
--
-- The application must still enforce customer authentication and organization
-- visibility before calling this function. Never expose internal UUIDs publicly.
