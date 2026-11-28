-- Identity and tenancy schema: firms, memberships, roles, permissions, plans, settings, audit.

create type public.app_role as enum (
  'admin', 'project_manager', 'designer', 'purchase_manager', 'site_engineer',
  'accountant', 'rider', 'labour', 'contractor', 'client'
);
create type public.firm_status as enum ('trial', 'active', 'past_due', 'suspended', 'free_forever');
create type public.membership_status as enum ('active', 'removed');

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text,
  email text,
  phone text,
  created_at timestamptz not null default now()
);

create table public.platform_admins (
  user_id uuid primary key references auth.users (id) on delete cascade
);

create table public.plans (
  id text primary key,
  name text not null,
  core_user_limit int not null,
  active_project_limit int not null,
  monthly_price_paise bigint,
  yearly_price_paise bigint,
  is_active boolean not null default true
);

insert into public.plans (id, name, core_user_limit, active_project_limit) values
  ('starter', 'Starter', 3, 5),
  ('growth', 'Growth', 6, 12),
  ('scale', 'Scale', 12, 30);

create table public.firms (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 120),
  gstin text check (gstin ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$'),
  state_code text check (state_code ~ '^[0-9]{2}$'),
  status public.firm_status not null default 'trial',
  plan_id text not null default 'starter' references public.plans (id),
  extra_core_users int not null default 0 check (extra_core_users >= 0),
  extra_projects int not null default 0 check (extra_projects >= 0),
  trial_ends_at timestamptz not null default now() + interval '14 days',
  past_due_since timestamptz,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create table public.firm_memberships (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  roles public.app_role[] not null check (cardinality(roles) >= 1),
  status public.membership_status not null default 'active',
  created_at timestamptz not null default now(),
  unique (firm_id, user_id)
);
create index firm_memberships_user_idx on public.firm_memberships (user_id) where status = 'active';

create table public.invitations (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  email extensions.citext,
  phone text,
  roles public.app_role[] not null check (cardinality(roles) >= 1),
  invited_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  accepted_by uuid references auth.users (id) on delete set null,
  check (email is not null or phone is not null)
);
create index invitations_pending_email_idx on public.invitations (email) where accepted_at is null;
create index invitations_pending_phone_idx on public.invitations (phone) where accepted_at is null;

create table public.permission_catalog (
  key text primary key,
  description text not null,
  default_roles public.app_role[] not null default '{}'
);

insert into public.permission_catalog (key, description, default_roles) values
  ('members.manage', 'Invite, edit and remove team members', '{admin}'),
  ('firm.settings', 'Edit firm profile and settings', '{admin}'),
  ('projects.create', 'Create projects', '{admin,project_manager}'),
  ('approvals.approve', 'Approve requests', '{admin,project_manager}'),
  ('money.view', 'See payments, dues and balances', '{admin,accountant}'),
  ('rates.view', 'See item and labour rates', '{admin,purchase_manager,accountant,project_manager}'),
  ('expenses.view', 'See site expenses', '{admin,accountant,project_manager}');

create table public.role_permissions (
  firm_id uuid not null references public.firms (id) on delete cascade,
  role public.app_role not null,
  permission_key text not null references public.permission_catalog (key) on delete cascade,
  allowed boolean not null,
  primary key (firm_id, role, permission_key)
);

create table public.platform_settings (
  key text primary key,
  value jsonb,
  updated_at timestamptz not null default now()
);

insert into public.platform_settings (key, value) values
  ('seller_legal_name', null),
  ('seller_gstin', null),
  ('seller_state_code', null);

create table public.audit_log (
  id bigint generated always as identity primary key,
  firm_id uuid,
  actor_id uuid,
  table_name text not null,
  row_id text,
  action text not null,
  old_data jsonb,
  new_data jsonb,
  at timestamptz not null default now()
);
create index audit_log_firm_idx on public.audit_log (firm_id, at desc);
