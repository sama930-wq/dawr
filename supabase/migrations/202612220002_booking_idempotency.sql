-- Idempotency hardening for anonymous kiosk/web booking retries.
-- Keys are random per booking attempt and unique within an organization.
begin;

create unique index if not exists tickets_org_idempotency_key_uidx
  on public.tickets(organization_id,idempotency_key);

create or replace function public.create_queue_ticket(
  p_branch_id uuid,
  p_service_id uuid,
  p_channel text default 'web',
  p_idempotency_key text default null
) returns jsonb
language plpgsql security definer set search_path=public,private,auth
as $$
declare
  v_branch public.branches%rowtype;
  v_service public.services%rowtype;
  v_org public.organizations%rowtype;
  v_date date;
  v_seq bigint;
  v_ticket public.tickets%rowtype;
begin
  if p_channel not in ('web','qr','kiosk','staff') then raise exception 'invalid booking channel'; end if;
  if p_idempotency_key is null or length(p_idempotency_key)<12 or length(p_idempotency_key)>120 then raise exception 'valid idempotency key required'; end if;

  select * into v_branch from public.branches where id=p_branch_id and is_active;
  if not found then raise exception 'branch unavailable'; end if;
  select * into v_service from public.services where id=p_service_id and organization_id=v_branch.organization_id and is_active;
  if not found or not exists(select 1 from public.branch_services bs where bs.branch_id=p_branch_id and bs.service_id=p_service_id and bs.is_active) then raise exception 'service unavailable'; end if;
  select * into v_org from public.organizations where id=v_branch.organization_id and is_active;
  if not found then raise exception 'organization unavailable'; end if;

  -- Serialize retries using the same request key before checking or allocating.
  perform pg_advisory_xact_lock(hashtextextended(v_org.id::text || ':' || p_idempotency_key,0));
  select * into v_ticket from public.tickets
   where organization_id=v_org.id and idempotency_key=p_idempotency_key;
  if found then
    if v_ticket.branch_id<>p_branch_id or v_ticket.service_id<>p_service_id then
      raise exception 'idempotency key already used for a different booking';
    end if;
    return jsonb_build_object('id',v_ticket.id,'ticketNumber',v_ticket.ticket_number,'publicToken',v_ticket.public_token,'status',v_ticket.status,'createdAt',v_ticket.created_at);
  end if;

  v_date:=(now() at time zone v_org.timezone)::date;
  insert into public.ticket_sequences(organization_id,branch_id,service_id,service_date,last_value)
  values(v_org.id,p_branch_id,p_service_id,v_date,1)
  on conflict(organization_id,branch_id,service_id,service_date)
  do update set last_value=public.ticket_sequences.last_value+1
  returning last_value into v_seq;

  insert into public.tickets(organization_id,branch_id,service_id,customer_id,ticket_number,sequence_value,service_date,booking_channel,idempotency_key)
  values(v_org.id,p_branch_id,p_service_id,auth.uid(),v_service.code||'-'||lpad(v_seq::text,4,'0'),v_seq,v_date,p_channel,p_idempotency_key)
  returning * into v_ticket;

  insert into public.ticket_events(organization_id,ticket_id,actor_id,event_type,to_status,metadata)
  values(v_org.id,v_ticket.id,auth.uid(),'ticket.created','waiting',jsonb_build_object('channel',p_channel));
  insert into public.audit_logs(organization_id,actor_id,action,resource_type,resource_id,metadata)
  values(v_org.id,auth.uid(),'ticket.created','ticket',v_ticket.id,jsonb_build_object('channel',p_channel,'ticketNumber',v_ticket.ticket_number));
  insert into public.outbox_events(topic,aggregate_id,payload)
  values('ticket.created',v_ticket.id,jsonb_build_object('organizationId',v_org.id,'branchId',p_branch_id,'serviceId',p_service_id,'ticketNumber',v_ticket.ticket_number));

  return jsonb_build_object('id',v_ticket.id,'ticketNumber',v_ticket.ticket_number,'publicToken',v_ticket.public_token,'status',v_ticket.status,'createdAt',v_ticket.created_at);
end $$;

commit;
