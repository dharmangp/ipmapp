-- Stage 6: site reporting. Transport / machine / tool requests, daily progress reports, the notification
-- inbox and preferences, the email outbox, report schedules and runs. Reads via RLS, writes via RPCs.

create type public.transport_kind as enum ('transport', 'machine', 'tool');
create type public.transport_status as enum (
  'draft', 'pending_approval', 'approved', 'assigned', 'in_progress', 'completed', 'rejected', 'cancelled');
create type public.dpr_status as enum ('draft', 'submitted');
create type public.alert_kind as enum ('budget_crossed', 'off_site_punch', 'missed_punch_out', 'low_stock', 'overdue_snag');
create type public.outbox_status as enum ('queued', 'sending', 'sent', 'failed', 'skipped');
create type public.report_kind as enum ('dpr', 'project_summary', 'payments', 'spend', 'attendance');
create type public.report_frequency as enum ('daily', 'weekly', 'monthly');

insert into public.permission_catalog (key, description, default_roles) values
  ('dpr.submit', 'Fill and submit daily progress reports', '{project_manager,site_engineer}'),
  ('reports.manage', 'Report schedules and recipients', '{project_manager,accountant}');

create table public.transport_requests (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  number int not null,
  project_id uuid not null references public.projects (id) on delete cascade,
  activity_id uuid references public.activities (id) on delete set null,
  kind public.transport_kind not null,
  status public.transport_status not null default 'draft',
  title text not null check (char_length(title) between 1 and 200),
  details text,
  from_location text,
  to_location text,
  qty numeric(12, 3) check (qty is null or qty > 0),
  needed_on date not null,
  days numeric(6, 1) check (days is null or days > 0),
  requested_by uuid references auth.users (id) on delete set null,
  submitted_at timestamptz,
  approved_by uuid references auth.users (id) on delete set null,
  approved_at timestamptz,
  reject_reason text,
  vendor_id uuid references public.vendors (id) on delete set null,
  rider_id uuid references auth.users (id) on delete set null,
  amount_paise bigint check (amount_paise is null or amount_paise >= 0),
  pickup_photos text[] not null default '{}',
  drop_photos text[] not null default '{}',
  picked_up_at timestamptz,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (firm_id, number)
);
create index transport_requests_project_idx on public.transport_requests (project_id, status);

create table public.dprs (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  date date not null,
  status public.dpr_status not null default 'draft',
  manpower_note text,
  hindrances text,
  safety text,
  tomorrow_note text,
  weather text,
  snapshot jsonb,
  shared_with_client boolean not null default false,
  submitted_by uuid references auth.users (id) on delete set null,
  submitted_at timestamptz,
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now(),
  unique (project_id, date)
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  kind public.alert_kind not null,
  title text not null check (char_length(title) between 1 and 200),
  body text,
  link text,
  project_id uuid references public.projects (id) on delete cascade,
  dedupe_key text not null,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  unique (user_id, dedupe_key)
);
create index notifications_user_idx on public.notifications (user_id, firm_id, created_at desc);

create table public.notification_prefs (
  user_id uuid not null references auth.users (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  kind public.alert_kind not null,
  in_app boolean not null default true,
  email boolean not null default false,
  primary key (user_id, firm_id, kind)
);

create table public.report_schedules (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  kind public.report_kind not null,
  frequency public.report_frequency not null,
  project_id uuid references public.projects (id) on delete cascade,
  recipients text[] not null check (cardinality(recipients) between 1 and 20),
  send_hour int not null default 7 check (send_hour between 0 and 23),
  active boolean not null default true,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create table public.report_runs (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  schedule_id uuid not null references public.report_schedules (id) on delete cascade,
  period_start date not null,
  period_end date not null,
  status text not null default 'claimed' check (status in ('claimed', 'done', 'failed')),
  pdf_path text,
  error text,
  created_at timestamptz not null default now(),
  unique (schedule_id, period_start)
);

create table public.email_outbox (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  to_email text not null,
  subject text not null,
  html text not null,
  attachment_path text,
  attachment_name text,
  status public.outbox_status not null default 'queued',
  attempts int not null default 0,
  lease_until timestamptz,
  last_error text,
  provider_id text,
  notification_id uuid references public.notifications (id) on delete set null,
  report_run_id uuid references public.report_runs (id) on delete set null,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index email_outbox_status_idx on public.email_outbox (status, created_at);

alter table public.purchase_bills add column transport_request_id uuid references public.transport_requests (id) on delete set null;

-- ---------- Helpers ----------

create or replace function public.can_view_transport(p_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select coalesce((select public.can_view_project(project_id) from public.transport_requests where id = p_id), false) $$;

-- has_permission for any user (not only the caller). Internal.
create or replace function public.user_has_permission(p_firm uuid, p_user uuid, p_key text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_roles public.app_role[];
begin
  select roles into v_roles from public.firm_memberships where firm_id = p_firm and user_id = p_user and status = 'active';
  if v_roles is null then
    return false;
  end if;
  if 'admin' = any (v_roles) then
    return true;
  end if;
  return exists (
    select 1 from unnest(v_roles) as r(role)
    join public.permission_catalog c on c.key = p_key
    left join public.role_permissions o on o.firm_id = p_firm and o.role = r.role and o.permission_key = p_key
    where coalesce(o.allowed, r.role = any (c.default_roles)));
end;
$$;

-- can_view_project for any user: a project member, or a role that sees every project. Internal.
create or replace function public.user_sees_project(p_user uuid, p_project uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.projects p
    join public.firm_memberships m on m.firm_id = p.firm_id and m.user_id = p_user and m.status = 'active'
    where p.id = p_project
      and (m.roles && '{admin,accountant,purchase_manager}'::public.app_role[]
           or exists (select 1 from public.project_members pm where pm.project_id = p.id and pm.user_id = p_user)))
$$;

-- ---------- RLS ----------

alter table public.transport_requests enable row level security;
alter table public.dprs enable row level security;
alter table public.notifications enable row level security;
alter table public.notification_prefs enable row level security;
alter table public.report_schedules enable row level security;
alter table public.report_runs enable row level security;
alter table public.email_outbox enable row level security;

create policy transport_requests_select on public.transport_requests for select to authenticated using (public.can_view_transport(id));
create policy dprs_select on public.dprs for select to authenticated using (public.can_view_project(project_id));
create policy notifications_select on public.notifications for select to authenticated using (user_id = auth.uid());
create policy notification_prefs_select on public.notification_prefs for select to authenticated using (user_id = auth.uid());
create policy report_schedules_select on public.report_schedules for select to authenticated
  using (public.has_permission(firm_id, 'reports.manage'));
create policy report_runs_none on public.report_runs for select to authenticated using (false);
create policy email_outbox_none on public.email_outbox for select to authenticated using (false);

grant execute on function public.can_view_transport(uuid) to authenticated;

alter publication supabase_realtime add table public.notifications;

-- ---------- Storage ----------

create or replace function public.can_access_project_file(p_name text, p_access text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_parts text[] := string_to_array(coalesce(p_name, ''), '/');
  v_id uuid;
  v_firm uuid;
  v_mode text;
  v_punch public.punches;
  v_exp public.expenses;
  v_bill_firm uuid;
  v_tr public.transport_requests;
begin
  if cardinality(v_parts) < 4 then
    return false;
  end if;
  v_id := public.try_uuid(v_parts[3]);
  if v_id is null then
    return false;
  end if;

  if v_parts[2] = 'expenses' then
    v_firm := public.try_uuid(v_parts[1]);
    if v_firm is null or not public.is_firm_member(v_firm) then
      return false;
    end if;
    select * into v_exp from public.expenses where id = v_id;
    if v_exp.id is not null and v_exp.firm_id <> v_firm then
      return false;
    end if;
    if p_access = 'read' then
      return v_exp.id is not null and public.can_view_expense(v_id);
    elsif p_access = 'write' then
      if v_exp.id is not null and (v_exp.submitted_by is distinct from auth.uid() or v_exp.status <> 'submitted') then
        return false;
      end if;
      return public.has_permission(v_firm, 'expenses.submit') and public.firm_write_mode(v_firm) = 'full';
    elsif p_access = 'manage' then
      return public.has_permission(v_firm, 'accounts.manage');
    end if;
    return false;
  end if;

  if v_parts[2] = 'transport' then
    select * into v_tr from public.transport_requests where id = v_id;
    if v_tr.id is null or v_tr.firm_id::text <> v_parts[1] or not public.is_firm_member(v_tr.firm_id) then
      return false;
    end if;
    if p_access = 'read' then
      return public.can_view_transport(v_id);
    elsif p_access = 'write' then
      return (v_tr.requested_by = auth.uid() or v_tr.rider_id = auth.uid() or public.has_permission(v_tr.firm_id, 'materials.buy'))
             and public.can_view_transport(v_id) and public.firm_write_mode(v_tr.firm_id) = 'full';
    elsif p_access = 'manage' then
      return public.has_permission(v_tr.firm_id, 'materials.buy');
    end if;
    return false;
  end if;

  if v_parts[2] = 'bills' then
    v_firm := public.try_uuid(v_parts[1]);
    if v_firm is null or not public.is_firm_member(v_firm) then
      return false;
    end if;
    select firm_id into v_bill_firm from public.purchase_bills where id = v_id;
    if v_bill_firm is not null and v_bill_firm <> v_firm then
      return false;
    end if;
    if p_access = 'read' then
      return public.can_view_accounts(v_firm) or public.has_permission(v_firm, 'materials.buy');
    elsif p_access = 'write' then
      return (public.has_permission(v_firm, 'accounts.manage') or public.has_permission(v_firm, 'materials.buy'))
             and public.firm_write_mode(v_firm) = 'full';
    elsif p_access = 'manage' then
      return public.has_permission(v_firm, 'accounts.manage');
    end if;
    return false;
  end if;

  if v_parts[2] = 'vendors' then
    select firm_id into v_firm from public.vendors where id = v_id;
    if v_firm is null or v_firm::text <> v_parts[1] or not public.is_firm_member(v_firm) then
      return false;
    end if;
    if p_access = 'read' then
      return public.can_view_accounts(v_firm) or public.has_permission(v_firm, 'materials.buy');
    elsif p_access = 'write' then
      return (public.has_permission(v_firm, 'catalog.manage') or public.has_permission(v_firm, 'accounts.manage'))
             and public.firm_write_mode(v_firm) = 'full';
    elsif p_access = 'manage' then
      return public.has_permission(v_firm, 'catalog.manage') or public.has_permission(v_firm, 'accounts.manage');
    end if;
    return false;
  end if;

  if v_parts[2] = 'attendance' then
    v_firm := public.try_uuid(v_parts[1]);
    if v_firm is null or not public.is_firm_member(v_firm) then
      return false;
    end if;
    select * into v_punch from public.punches where id = v_id;
    if v_punch.id is not null and v_punch.firm_id <> v_firm then
      return false;
    end if;
    if p_access = 'read' then
      return v_punch.id is not null and public.can_view_punch(v_id);
    elsif p_access = 'write' then
      if v_punch.id is not null and v_punch.created_by is distinct from auth.uid() then
        return false;
      end if;
      v_mode := public.firm_write_mode(v_firm);
      return v_mode = 'full' or (v_mode = 'free_roles_only' and public.caller_is_free_role(v_firm));
    elsif p_access = 'manage' then
      return public.has_permission(v_firm, 'labour.manage');
    end if;
    return false;
  end if;

  if v_parts[2] = 'materials' then
    select firm_id into v_firm from public.material_requests where id = v_id;
    if v_firm is null or v_firm::text <> v_parts[1] then
      return false;
    end if;
    if p_access = 'read' then
      return public.can_view_request(v_id);
    elsif p_access = 'write' then
      if not public.can_view_request(v_id) then
        return false;
      end if;
      v_mode := public.firm_write_mode(v_firm);
      return v_mode = 'full' or (v_mode = 'free_roles_only' and public.caller_is_free_role(v_firm));
    elsif p_access = 'manage' then
      return public.has_permission(v_firm, 'materials.buy');
    end if;
    return false;
  end if;

  if v_parts[2] <> 'projects' or public.project_firm(v_id)::text is distinct from v_parts[1] then
    return false;
  end if;
  return case p_access
    when 'read' then public.can_view_project(v_id)
    when 'write' then public.can_upload_to_project(v_id)
    when 'manage' then public.can_manage_project(v_id)
    else false
  end;
end;
$$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('reports', 'reports', false, 10485760, array['application/pdf'])
on conflict (id) do nothing;

-- ---------- Audit ----------

create trigger audit_transport_requests after insert or update or delete on public.transport_requests for each row execute function public.audit_row();
create trigger audit_dprs after insert or update or delete on public.dprs for each row execute function public.audit_row();
create trigger audit_report_schedules after insert or update or delete on public.report_schedules for each row execute function public.audit_row();
