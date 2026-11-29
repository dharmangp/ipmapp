-- Stage 2: projects, plan (phases, activities, dependencies), progress log, snags, issues, variations,
-- files, comments, templates. Reads via RLS on project visibility; writes only through RPCs.

-- Functions must be private unless granted. The schema-level default revoke in 20261201000008 cannot
-- remove Postgres's global EXECUTE-to-PUBLIC default, so revoke that globally for the migration role.
alter default privileges for role postgres revoke execute on functions from public;

create type public.project_type as enum ('residential', 'commercial', 'office', 'retail', 'hospitality');
create type public.project_status as enum ('planning', 'active', 'on_hold', 'completed', 'archived');
create type public.activity_status as enum ('not_started', 'in_progress', 'on_hold', 'done', 'skipped');
create type public.activity_kind as enum ('standard', 'snag_walkthrough', 'snag_rectification', 'handover');
create type public.issue_status as enum ('open', 'in_progress', 'closed');
create type public.snag_status as enum ('open', 'closed');
create type public.variation_status as enum ('draft', 'approved', 'rejected');
create type public.file_kind as enum ('photo', 'document');

create table public.projects (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 120),
  client_name text,
  client_phone text,
  client_email extensions.citext,
  site_address text,
  lat numeric(9, 6) check (lat between -90 and 90),
  lng numeric(9, 6) check (lng between -180 and 180),
  geofence_m int not null default 70 check (geofence_m between 20 and 1000),
  type public.project_type not null default 'residential',
  area_sqft numeric(10, 2) check (area_sqft > 0),
  budget_paise bigint check (budget_paise >= 0),
  start_date date not null,
  target_date date,
  status public.project_status not null default 'active',
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  check (target_date is null or target_date >= start_date)
);
create index projects_firm_idx on public.projects (firm_id, status);

create table public.project_members (
  project_id uuid not null references public.projects (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  added_at timestamptz not null default now(),
  primary key (project_id, user_id)
);
create index project_members_user_idx on public.project_members (user_id);

create table public.project_phases (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  position int not null,
  name text not null check (char_length(name) between 1 and 120)
);
create index project_phases_project_idx on public.project_phases (project_id, position);

create table public.activities (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  phase_id uuid not null references public.project_phases (id) on delete cascade,
  parent_id uuid references public.activities (id) on delete cascade,
  code text not null,
  name text not null check (char_length(name) between 1 and 200),
  position int not null,
  kind public.activity_kind not null default 'standard',
  optional boolean not null default false,
  default_days int not null default 1 check (default_days >= 1),
  status public.activity_status not null default 'not_started',
  progress_pct int not null default 0 check (progress_pct between 0 and 100),
  owner_id uuid references auth.users (id) on delete set null,
  planned_start date not null,
  planned_end date not null,
  actual_start date,
  actual_end date,
  rooms text[] not null default '{}',
  notes text,
  updated_at timestamptz not null default now(),
  check (planned_end >= planned_start)
);
create index activities_project_idx on public.activities (project_id, phase_id, position);

create table public.activity_dependencies (
  activity_id uuid not null references public.activities (id) on delete cascade,
  depends_on_id uuid not null references public.activities (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  primary key (activity_id, depends_on_id),
  check (activity_id <> depends_on_id)
);
create index activity_dependencies_on_idx on public.activity_dependencies (depends_on_id);

create table public.activity_updates (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  activity_id uuid not null references public.activities (id) on delete cascade,
  author_id uuid references auth.users (id) on delete set null,
  status public.activity_status not null,
  progress_pct int not null check (progress_pct between 0 and 100),
  note text,
  created_at timestamptz not null default now()
);
create index activity_updates_activity_idx on public.activity_updates (activity_id, created_at desc);

create table public.snags (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  activity_id uuid not null references public.activities (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  room text,
  owner_id uuid references auth.users (id) on delete set null,
  due_date date,
  status public.snag_status not null default 'open',
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  closed_at timestamptz,
  closed_by uuid references auth.users (id) on delete set null
);
create index snags_project_idx on public.snags (project_id, status);

create table public.issues (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  activity_id uuid references public.activities (id) on delete set null,
  title text not null check (char_length(title) between 1 and 200),
  description text,
  owner_id uuid references auth.users (id) on delete set null,
  status public.issue_status not null default 'open',
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  closed_at timestamptz
);
create index issues_project_idx on public.issues (project_id, status);

create table public.variations (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  activity_id uuid references public.activities (id) on delete set null,
  title text not null check (char_length(title) between 1 and 200),
  description text,
  amount_paise bigint not null,
  status public.variation_status not null default 'draft',
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  decided_at timestamptz
);
create index variations_project_idx on public.variations (project_id);

create table public.project_files (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  kind public.file_kind not null,
  path text not null unique,
  name text not null,
  mime text,
  size_bytes bigint not null check (size_bytes >= 0),
  caption text,
  activity_id uuid references public.activities (id) on delete set null,
  update_id uuid references public.activity_updates (id) on delete set null,
  snag_id uuid references public.snags (id) on delete set null,
  issue_id uuid references public.issues (id) on delete set null,
  uploaded_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index project_files_project_idx on public.project_files (project_id, kind, created_at desc);

create table public.project_comments (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  author_id uuid references auth.users (id) on delete set null,
  body text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now()
);
create index project_comments_project_idx on public.project_comments (project_id, created_at);

create table public.project_templates (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 120),
  is_default boolean not null default false,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index project_templates_one_default on public.project_templates (firm_id) where is_default;

create table public.template_activities (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  template_id uuid not null references public.project_templates (id) on delete cascade,
  phase_no int not null,
  phase_name text not null,
  position int not null,
  code text not null,
  name text not null,
  default_days int not null default 1 check (default_days >= 1),
  depends_on_codes text[] not null default '{}',
  optional boolean not null default false,
  kind public.activity_kind not null default 'standard'
);
create index template_activities_template_idx on public.template_activities (template_id, position);

-- ---------- Helpers ----------

create or replace function public.project_firm(p_project_id uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select firm_id from public.projects where id = p_project_id $$;

create or replace function public.is_project_member(p_project_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.project_members where project_id = p_project_id and user_id = auth.uid())
     and public.is_firm_member(public.project_firm(p_project_id));
$$;

create or replace function public.can_view_project(p_project_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select case
    when public.project_firm(p_project_id) is null then false
    else public.is_platform_admin()
      or public.has_role(public.project_firm(p_project_id), '{admin,accountant,purchase_manager}')
      or public.is_project_member(p_project_id)
  end;
$$;

create or replace function public.can_manage_project(p_project_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select case
    when public.project_firm(p_project_id) is null then false
    else public.has_role(public.project_firm(p_project_id), '{admin}')
      or (public.is_project_member(p_project_id)
          and public.has_role(public.project_firm(p_project_id), '{project_manager,designer}'))
  end;
$$;

create or replace function public.can_update_activity(p_activity_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce((
    select public.can_manage_project(a.project_id)
        or (public.is_project_member(a.project_id)
            and (public.has_role(a.firm_id, public.core_roles()) or a.owner_id = auth.uid()))
    from public.activities a where a.id = p_activity_id), false);
$$;

create or replace function public.caller_is_free_role(p_firm_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select not coalesce(public.my_roles(p_firm_id) && public.core_roles(), false) $$;

-- ---------- Audit ----------

create trigger audit_projects after insert or update or delete on public.projects
  for each row execute function public.audit_row();
create trigger audit_project_members after insert or update or delete on public.project_members
  for each row execute function public.audit_row();
create trigger audit_activities after insert or update or delete on public.activities
  for each row execute function public.audit_row();
create trigger audit_snags after insert or update or delete on public.snags
  for each row execute function public.audit_row();
create trigger audit_issues after insert or update or delete on public.issues
  for each row execute function public.audit_row();
create trigger audit_variations after insert or update or delete on public.variations
  for each row execute function public.audit_row();

-- ---------- RLS ----------

alter table public.projects enable row level security;
alter table public.project_members enable row level security;
alter table public.project_phases enable row level security;
alter table public.activities enable row level security;
alter table public.activity_dependencies enable row level security;
alter table public.activity_updates enable row level security;
alter table public.snags enable row level security;
alter table public.issues enable row level security;
alter table public.variations enable row level security;
alter table public.project_files enable row level security;
alter table public.project_comments enable row level security;
alter table public.project_templates enable row level security;
alter table public.template_activities enable row level security;

create policy projects_select on public.projects for select to authenticated using (public.can_view_project(id));
create policy project_members_select on public.project_members for select to authenticated using (public.can_view_project(project_id));
create policy project_phases_select on public.project_phases for select to authenticated using (public.can_view_project(project_id));
create policy activities_select on public.activities for select to authenticated using (public.can_view_project(project_id));
create policy activity_dependencies_select on public.activity_dependencies for select to authenticated using (public.can_view_project(project_id));
create policy activity_updates_select on public.activity_updates for select to authenticated using (public.can_view_project(project_id));
create policy snags_select on public.snags for select to authenticated using (public.can_view_project(project_id));
create policy issues_select on public.issues for select to authenticated using (public.can_view_project(project_id));
create policy variations_select on public.variations for select to authenticated using (public.can_view_project(project_id));
create policy project_files_select on public.project_files for select to authenticated using (public.can_view_project(project_id));
create policy project_comments_select on public.project_comments for select to authenticated using (public.can_view_project(project_id));
create policy project_templates_select on public.project_templates for select to authenticated using (public.is_firm_member(firm_id));
create policy template_activities_select on public.template_activities for select to authenticated using (public.is_firm_member(firm_id));

-- ---------- Grants (functions are private by default since 20261201000008) ----------

grant execute on function public.can_view_project(uuid) to authenticated;
grant execute on function public.can_manage_project(uuid) to authenticated;
grant execute on function public.can_update_activity(uuid) to authenticated;
