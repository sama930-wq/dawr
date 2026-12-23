-- Dawr production foundation: tenant-aware PostgreSQL schema for Supabase.
-- Apply with: supabase db push (after linking a Supabase project).
begin;

create extension if not exists pgcrypto;
create schema if not exists private;

do $$ begin
  create type public.dawr_role as enum ('platform_admin','organization_admin','branch_manager','employee');
exception when duplicate_object then null; end $$;
do $$ begin
  create type public.ticket_status as enum ('waiting','called','serving','completed','no_show','cancelled');
exception when duplicate_object then null; end $$;
do $$ begin
  create type public.counter_status as enum ('offline','available','busy','paused');
exception when duplicate_object then null; end $$;

create table if not exists private.booking_rate_limits (
  bucket_key text primary key,
  window_started_at timestamptz not null,
  request_count integer not null check(request_count>=0)
);
revoke all on private.booking_rate_limits from public, anon, authenticated;

create or replace function private.consume_booking_rate_limit(p_bucket text)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
  v_count integer;
begin
  insert into private.booking_rate_limits(bucket_key,window_started_at,request_count)
  values(p_bucket,date_trunc('minute',now()),1)
  on conflict(bucket_key) do update
    set window_started_at=case
          when private.booking_rate_limits.window_started_at <= date_trunc('minute',now()) - interval '1 minute'
          then date_trunc('minute',now()) else private.booking_rate_limits.window_started_at end,
        request_count=case
          when private.booking_rate_limits.window_started_at <= date_trunc('minute',now()) - interval '1 minute'
          then 1 else private.booking_rate_limits.request_count+1 end
  returning request_count into v_count;
  -- Allow the required 300-person/minute burst plus a 20% shared-network buffer.
  -- The key is a hashed client IP, so campus/NAT users share this bucket.
  return v_count <= 360;
end $$;
revoke all on function private.consume_booking_rate_limit(text) from public,anon,authenticated;

create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  timezone text not null default 'Africa/Cairo',
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  created_at timestamptz not null default now()
);
-- Keep one application profile for every Supabase Auth user.
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_display_name text;
begin
  v_display_name := left(
    coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''),
      nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
      nullif(btrim(new.raw_user_meta_data ->> 'name'), ''),
      ''
    ),
    80
  );

  insert into public.profiles(id, display_name)
  values (new.id, v_display_name)
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_auth_user();

-- Backfill profiles for Auth users that existed before this migration.
insert into public.profiles(id, display_name)
select
  u.id,
  left(
    coalesce(
      nullif(btrim(u.raw_user_meta_data ->> 'display_name'), ''),
      nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''),
      nullif(btrim(u.raw_user_meta_data ->> 'name'), ''),
      ''
    ),
    80
  )
from auth.users u
on conflict (id) do nothing;

create table if not exists public.organization_members (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.dawr_role not null,
  is_active boolean not null default true,
  unique(organization_id,user_id),
  unique(organization_id,id)
);
create table if not exists public.branches (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null,
  code text not null,
  address text,
  floor_label text,
  opens_at time,
  closes_at time,
  is_active boolean not null default true,
  unique(organization_id,code),
  unique(organization_id,id)
);
create table if not exists public.services (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null,
  code text not null,
  estimated_minutes integer not null default 5 check(estimated_minutes between 1 and 480),
  is_active boolean not null default true,
  unique(organization_id,code),
  unique(organization_id,id)
);
create table if not exists public.branch_services (
  organization_id uuid not null,
  branch_id uuid not null,
  service_id uuid not null,
  is_active boolean not null default true,
  primary key(branch_id,service_id),
  foreign key(organization_id,branch_id) references public.branches(organization_id,id) on delete cascade,
  foreign key(organization_id,service_id) references public.services(organization_id,id) on delete cascade
);
create table if not exists public.counters (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  branch_id uuid not null,
  code text not null,
  label text not null,
  status public.counter_status not null default 'offline',
  heartbeat_at timestamptz,
  process_id text,
  created_at timestamptz not null default now(),
  unique(organization_id,id),
  unique(organization_id,branch_id,id),
  unique(branch_id,code),
  foreign key(organization_id,branch_id) references public.branches(organization_id,id) on delete cascade
);
create table if not exists public.counter_services (
  organization_id uuid not null,
  counter_id uuid not null,
  service_id uuid not null,
  primary key(counter_id,service_id),
  foreign key(organization_id,counter_id) references public.counters(organization_id,id) on delete cascade,
  foreign key(organization_id,service_id) references public.services(organization_id,id) on delete cascade
);
create table if not exists public.ticket_sequences (
  organization_id uuid not null,
  branch_id uuid not null,
  service_id uuid not null,
  service_date date not null,
  last_value bigint not null default 0 check(last_value>=0),
  primary key(organization_id,branch_id,service_id,service_date),
  foreign key(organization_id,branch_id) references public.branches(organization_id,id),
  foreign key(organization_id,service_id) references public.services(organization_id,id)
);
create table if not exists public.tickets (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  branch_id uuid not null,
  service_id uuid not null,
  customer_id uuid references auth.users(id) on delete set null,
  ticket_number text not null,
  sequence_value bigint not null check(sequence_value>0),
  service_date date not null,
  status public.ticket_status not null default 'waiting',
  priority smallint not null default 0 check(priority between 0 and 5),
  booking_channel text not null check(booking_channel in ('web','qr','kiosk')),
  idempotency_key text not null,
  public_token uuid not null default gen_random_uuid() unique,
  called_counter_id uuid,
  created_at timestamptz not null default now(),
  called_at timestamptz,
  serving_at timestamptz,
  completed_at timestamptz,
  updated_at timestamptz not null default now(),
  unique(organization_id,branch_id,service_id,service_date,sequence_value),
  unique(organization_id,idempotency_key),
  unique(organization_id,id),
  foreign key(organization_id,branch_id) references public.branches(organization_id,id),
  foreign key(organization_id,service_id) references public.services(organization_id,id),
  foreign key(organization_id,branch_id,called_counter_id) references public.counters(organization_id,branch_id,id)
);
create index if not exists tickets_waiting_queue_idx
  on public.tickets(organization_id,branch_id,service_id,priority desc,created_at,id)
  where status='waiting';
create index if not exists tickets_public_token_idx on public.tickets(public_token);
create table if not exists public.ticket_events (
  id bigint generated always as identity primary key,
  organization_id uuid not null,
  ticket_id uuid not null,
  actor_id uuid references auth.users(id) on delete set null,
  event_type text not null,
  from_status public.ticket_status,
  to_status public.ticket_status,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  foreign key(organization_id,ticket_id) references public.tickets(organization_id,id) on delete cascade
);
create index if not exists ticket_events_ticket_idx on public.ticket_events(ticket_id,created_at);
create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  organization_id uuid references public.organizations(id) on delete set null,
  actor_id uuid references auth.users(id) on delete set null,
  action text not null,
  resource_type text not null,
  resource_id uuid,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create table if not exists public.outbox_events (
  id bigint generated always as identity primary key,
  topic text not null,
  aggregate_id uuid not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  published_at timestamptz
);
create index if not exists outbox_unpublished_idx on public.outbox_events(id) where published_at is null;

create or replace function private.is_org_member(target_org uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select exists(select 1 from public.organization_members m where m.organization_id=target_org and m.user_id=auth.uid() and m.is_active) $$;
create or replace function private.has_org_role(target_org uuid, allowed public.dawr_role[])
returns boolean language sql stable security definer set search_path = ''
as $$ select exists(select 1 from public.organization_members m where m.organization_id=target_org and m.user_id=auth.uid() and m.is_active and m.role=any(allowed)) $$;

-- RLS policies call these narrowly scoped helpers as the authenticated user.
revoke all on function private.is_org_member(uuid) from public,anon;
revoke all on function private.has_org_role(uuid,public.dawr_role[]) from public,anon;
grant usage on schema private to authenticated;
grant execute on function private.is_org_member(uuid) to authenticated;
grant execute on function private.has_org_role(uuid,public.dawr_role[]) to authenticated;

alter table public.profiles enable row level security;
alter table public.organizations enable row level security;
alter table public.organization_members enable row level security;
alter table public.branches enable row level security;
alter table public.services enable row level security;
alter table public.branch_services enable row level security;
alter table public.counters enable row level security;
alter table public.counter_services enable row level security;
alter table public.tickets enable row level security;
alter table public.ticket_events enable row level security;
alter table public.audit_logs enable row level security;
alter table public.outbox_events enable row level security;
alter table public.ticket_sequences enable row level security;

create policy "profile self read" on public.profiles for select to authenticated using(id=auth.uid());
create policy "profile self update" on public.profiles for update to authenticated using(id=auth.uid()) with check(id=auth.uid());
create policy "members read own org" on public.organization_members for select to authenticated using(user_id=auth.uid() or private.is_org_member(organization_id));
create policy "org members read org" on public.organizations for select to authenticated using(private.is_org_member(id));
create policy "branches read org" on public.branches for select to authenticated using(private.is_org_member(organization_id));
create policy "services read org" on public.services for select to authenticated using(private.is_org_member(organization_id));
create policy "branch services read org" on public.branch_services for select to authenticated using(private.is_org_member(organization_id));
create policy "counters read org" on public.counters for select to authenticated using(private.is_org_member(organization_id));
create policy "counter services read org" on public.counter_services for select to authenticated using(private.is_org_member(organization_id));
create policy "tickets read scoped" on public.tickets for select to authenticated using(customer_id=auth.uid() or private.is_org_member(organization_id));
create policy "ticket events read scoped" on public.ticket_events for select to authenticated using(private.is_org_member(organization_id) or exists(select 1 from public.tickets t where t.id=ticket_id and t.customer_id=auth.uid()));
create policy "audit read admins" on public.audit_logs for select to authenticated using(private.has_org_role(organization_id,array['organization_admin','branch_manager']::public.dawr_role[]));
-- Writes are performed only through server-validated RPCs using the service role.
-- No client INSERT/UPDATE/DELETE policies are intentionally granted.

create or replace function public.create_queue_ticket(
  p_branch_id uuid,
  p_service_id uuid,
  p_channel text default 'web',
  p_idempotency_key text default null,
  p_client_fingerprint text default 'unknown'
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_branch public.branches%rowtype;
  v_service public.services%rowtype;
  v_org public.organizations%rowtype;
  v_date date;
  v_seq bigint;
  v_ticket public.tickets%rowtype;
begin
  if p_channel not in ('web','qr','kiosk') then raise exception 'invalid booking channel'; end if;
  if p_client_fingerprint is null or length(p_client_fingerprint)>128 then raise exception 'invalid client fingerprint'; end if;
  if not private.consume_booking_rate_limit(md5(p_client_fingerprint)) then raise exception 'booking rate limit exceeded' using errcode='P0001'; end if;
  if p_idempotency_key is null or length(p_idempotency_key)<12 or length(p_idempotency_key)>120 then raise exception 'valid idempotency key required'; end if;
  select * into v_branch from public.branches where id=p_branch_id and is_active;
  if not found then raise exception 'branch unavailable'; end if;
  select * into v_service from public.services where id=p_service_id and organization_id=v_branch.organization_id and is_active;
  if not found or not exists(select 1 from public.branch_services bs where bs.branch_id=p_branch_id and bs.service_id=p_service_id and bs.is_active) then raise exception 'service unavailable'; end if;
  select * into v_org from public.organizations where id=v_branch.organization_id and is_active;
  if not found then raise exception 'organization unavailable'; end if;
  -- Serialize retries with the same key before checking/incrementing the sequence.
  perform pg_advisory_xact_lock(hashtextextended(v_org.id::text || ':' || p_idempotency_key, 0));
  if exists(select 1 from public.tickets where organization_id=v_org.id and idempotency_key=p_idempotency_key) then
    select * into v_ticket from public.tickets where organization_id=v_org.id and idempotency_key=p_idempotency_key;
    if v_ticket.branch_id <> p_branch_id
       or v_ticket.service_id <> p_service_id
       or v_ticket.booking_channel <> p_channel then
      raise exception 'idempotency key already used for a different booking' using errcode='23505';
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
  values(v_org.id,p_branch_id,p_service_id,auth.uid(),v_service.code||'-'||case when v_seq < 10000 then lpad(v_seq::text,4,'0') else v_seq::text end,v_seq,v_date,p_channel,p_idempotency_key)
  returning * into v_ticket;
  insert into public.ticket_events(organization_id,ticket_id,actor_id,event_type,to_status,metadata)
  values(v_org.id,v_ticket.id,auth.uid(),'ticket.created','waiting',jsonb_build_object('channel',p_channel));
  insert into public.outbox_events(topic,aggregate_id,payload)
  values('ticket.created',v_ticket.id,jsonb_build_object('organizationId',v_org.id,'branchId',p_branch_id,'serviceId',p_service_id,'ticketNumber',v_ticket.ticket_number));
  return jsonb_build_object('id',v_ticket.id,'ticketNumber',v_ticket.ticket_number,'publicToken',v_ticket.public_token,'status',v_ticket.status,'createdAt',v_ticket.created_at);
end $$;

-- Only the server-side service-role client may create tickets through this privileged RPC.
revoke all on function public.create_queue_ticket(uuid,uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.create_queue_ticket(uuid,uuid,text,text,text) to service_role;
-- Append-only audit trail for database-level ticket mutations.
create or replace function private.audit_ticket_mutation()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_org uuid;
  v_id uuid;
  v_actor uuid;
begin
  v_actor := auth.uid();
  if tg_op = 'DELETE' then
    v_org := old.organization_id;
    v_id := old.id;
    insert into public.audit_logs(organization_id,actor_id,action,resource_type,resource_id,metadata)
    values(v_org,v_actor,'delete','ticket',v_id,
      jsonb_build_object('status',old.status,'ticketNumber',old.ticket_number));
    return old;
  elsif tg_op = 'INSERT' then
    v_org := new.organization_id;
    v_id := new.id;
    insert into public.audit_logs(organization_id,actor_id,action,resource_type,resource_id,metadata)
    values(v_org,v_actor,'insert','ticket',v_id,
      jsonb_build_object('status',new.status,'ticketNumber',new.ticket_number));
    return new;
  else
    v_org := new.organization_id;
    v_id := new.id;
    insert into public.audit_logs(organization_id,actor_id,action,resource_type,resource_id,metadata)
    values(v_org,v_actor,'update','ticket',v_id,
      jsonb_build_object('status',new.status,'ticketNumber',new.ticket_number));
    return new;
  end if;
end $$;
drop trigger if exists tickets_audit_mutation on public.tickets;
create trigger tickets_audit_mutation after insert or update or delete on public.tickets
for each row execute function private.audit_ticket_mutation();

-- Realtime is optional until the project publication is initialized.
do $$ begin
  alter publication supabase_realtime add table public.tickets;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.counters;
exception when duplicate_object then null; when undefined_object then null; end $$;

commit;
