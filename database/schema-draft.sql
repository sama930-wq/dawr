-- Dawr initial relational schema draft (PostgreSQL)
-- Review before applying to any database. Not yet a deployed migration.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TYPE member_role AS ENUM (
  'PLATFORM_ADMIN', 'ORG_ADMIN', 'BRANCH_SUPERVISOR', 'EMPLOYEE', 'CUSTOMER'
);
CREATE TYPE ticket_status AS ENUM (
  'WAITING', 'CALLED', 'SERVING', 'COMPLETED', 'NO_SHOW', 'CANCELLED', 'TRANSFERRED'
);
CREATE TYPE booking_channel AS ENUM ('WEB', 'QR', 'KIOSK', 'STAFF');
CREATE TYPE counter_status AS ENUM ('AVAILABLE', 'BUSY', 'OFFLINE', 'PAUSED');

CREATE TABLE organizations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name varchar(180) NOT NULL,
  slug varchar(100) NOT NULL UNIQUE,
  status varchar(20) NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE','SUSPENDED','PENDING')),
  timezone varchar(80) NOT NULL DEFAULT 'Africa/Cairo',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email varchar(254) NOT NULL UNIQUE,
  display_name varchar(160) NOT NULL,
  password_hash text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE organization_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role member_role NOT NULL CHECK (role <> 'PLATFORM_ADMIN'),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, user_id),
  UNIQUE (organization_id, id)
);

CREATE TABLE branches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  name varchar(180) NOT NULL,
  code varchar(40) NOT NULL,
  address text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, code),
  UNIQUE (organization_id, id)
);

CREATE TABLE services (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  name varchar(180) NOT NULL,
  code varchar(40) NOT NULL,
  estimated_minutes integer NOT NULL DEFAULT 5 CHECK (estimated_minutes BETWEEN 1 AND 480),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, code),
  UNIQUE (organization_id, id)
);

CREATE TABLE branch_services (
  organization_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  service_id uuid NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  PRIMARY KEY (branch_id, service_id),
  FOREIGN KEY (organization_id, branch_id) REFERENCES branches(organization_id, id) ON DELETE CASCADE,
  FOREIGN KEY (organization_id, service_id) REFERENCES services(organization_id, id) ON DELETE CASCADE
);

CREATE TABLE member_branches (
  organization_id uuid NOT NULL,
  member_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  PRIMARY KEY (member_id, branch_id),
  FOREIGN KEY (organization_id, member_id) REFERENCES organization_members(organization_id, id) ON DELETE CASCADE,
  FOREIGN KEY (organization_id, branch_id) REFERENCES branches(organization_id, id) ON DELETE CASCADE
);

CREATE TABLE counters (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  code varchar(40) NOT NULL,
  label varchar(100) NOT NULL,
  status counter_status NOT NULL DEFAULT 'OFFLINE',
  last_heartbeat_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, id),
  UNIQUE (branch_id, code),
  FOREIGN KEY (organization_id, branch_id) REFERENCES branches(organization_id, id) ON DELETE CASCADE
);

CREATE TABLE counter_services (
  organization_id uuid NOT NULL,
  counter_id uuid NOT NULL,
  service_id uuid NOT NULL,
  PRIMARY KEY (counter_id, service_id),
  FOREIGN KEY (organization_id, counter_id) REFERENCES counters(organization_id, id) ON DELETE CASCADE,
  FOREIGN KEY (organization_id, service_id) REFERENCES services(organization_id, id) ON DELETE CASCADE
);

CREATE TABLE ticket_sequences (
  organization_id uuid NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  branch_id uuid NOT NULL,
  service_id uuid NOT NULL,
  sequence_date date NOT NULL,
  last_number bigint NOT NULL DEFAULT 0 CHECK (last_number >= 0),
  PRIMARY KEY (organization_id, branch_id, service_id, sequence_date),
  FOREIGN KEY (organization_id, branch_id) REFERENCES branches(organization_id, id),
  FOREIGN KEY (organization_id, service_id) REFERENCES services(organization_id, id)
);

CREATE TABLE tickets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  service_id uuid NOT NULL,
  customer_user_id uuid REFERENCES users(id) ON DELETE SET NULL,
  ticket_number varchar(40) NOT NULL,
  sequence_date date NOT NULL,
  sequence_value bigint NOT NULL CHECK (sequence_value > 0),
  status ticket_status NOT NULL DEFAULT 'WAITING',
  priority_level smallint NOT NULL DEFAULT 0 CHECK (priority_level BETWEEN 0 AND 5),
  booking_channel booking_channel NOT NULL,
  public_reference uuid NOT NULL DEFAULT gen_random_uuid() UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now(),
  called_at timestamptz,
  completed_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, branch_id, service_id, sequence_date, sequence_value),
  UNIQUE (organization_id, id),
  FOREIGN KEY (organization_id, branch_id) REFERENCES branches(organization_id, id),
  FOREIGN KEY (organization_id, service_id) REFERENCES services(organization_id, id)
);

CREATE INDEX tickets_queue_lookup
  ON tickets (organization_id, branch_id, service_id, status, created_at)
  WHERE status = 'WAITING';
CREATE INDEX tickets_customer_history
  ON tickets (customer_user_id, created_at DESC);
CREATE INDEX tickets_branch_activity
  ON tickets (organization_id, branch_id, created_at DESC);

CREATE TABLE ticket_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL,
  ticket_id uuid NOT NULL,
  actor_user_id uuid REFERENCES users(id) ON DELETE SET NULL,
  event_type varchar(40) NOT NULL,
  from_status ticket_status,
  to_status ticket_status,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (organization_id, ticket_id) REFERENCES tickets(organization_id, id) ON DELETE CASCADE
);
CREATE INDEX ticket_events_history ON ticket_events (ticket_id, created_at);

CREATE TABLE audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid REFERENCES organizations(id) ON DELETE SET NULL,
  actor_user_id uuid REFERENCES users(id) ON DELETE SET NULL,
  action varchar(100) NOT NULL,
  resource_type varchar(80) NOT NULL,
  resource_id uuid,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX audit_logs_org_time ON audit_logs (organization_id, created_at DESC);

-- Implementation notes:
-- 1. Allocate sequence values in one transaction using INSERT ... ON CONFLICT
--    DO UPDATE ... RETURNING, then insert the ticket before committing.
-- 2. Never trust priority_level from a public client; set it from verified policy.
-- 3. Validate all role/branch permissions in the application service.
-- 4. Add PostgreSQL RLS policies after choosing the authenticated DB session model.
-- 5. Add migration tests for tenant-crossing foreign keys and duplicate allocation.
