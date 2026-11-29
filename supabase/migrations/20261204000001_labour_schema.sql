-- Stage 4: labour. Workers and contractors (login optional), punches (raw events with client-made ids),
-- attendance days (derived or set by the office), daily plans, chowk labour, payments, settlements and
-- salary sheets. Reads via RLS, writes via RPCs.

create type public.pay_type as enum ('daily', 'monthly');
create type public.punch_kind as enum ('in', 'out');
create type public.attendance_day_type as enum (
  'present', 'half', 'present_1_5', 'present_2', 'present_ot', 'paid_leave', 'week_off', 'holiday', 'absent', 'missed_punch_out');
create type public.payment_party as enum ('worker', 'contractor', 'chowk');
create type public.payment_kind as enum ('wage', 'advance', 'contractor_request', 'chowk', 'salary');
create type public.payment_status as enum ('requested', 'pending', 'pending_verification', 'confirmed', 'rejected');
create type public.pay_mode as enum ('bank', 'upi', 'cash', 'cheque');
create type public.contractor_request_kind as enum ('material', 'small_work', 'contract');
create type public.request_stage as enum ('running', 'final');
create type public.salary_sheet_status as enum ('draft', 'approved', 'paid');

insert into public.permission_catalog (key, description, default_roles) values
  ('attendance.mark', 'Mark crew attendance, confirm contractor headcount', '{project_manager,site_engineer}'),
  ('attendance.correct', 'Correct attendance with a reason', '{project_manager,site_engineer,accountant}'),
  ('labour.manage', 'Workers, contractors, pay profiles, chowk labour', '{project_manager,accountant}'),
  ('payroll.manage', 'Salary sheets, payments, settlements', '{accountant}'),
  ('plan.manage', 'Daily plan', '{project_manager,site_engineer}');

-- ---------- Tables ----------

create table public.contractors (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  user_id uuid references auth.users (id) on delete set null,
  name text not null check (char_length(name) between 2 and 120),
  phone text,
  trade text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (firm_id, user_id)
);

create table public.workers (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  user_id uuid references auth.users (id) on delete set null,
  name text not null check (char_length(name) between 2 and 120),
  phone text,
  trade text,
  pay_type public.pay_type not null default 'daily',
  daily_wage_paise bigint check (daily_wage_paise >= 0),
  monthly_salary_paise bigint check (monthly_salary_paise >= 0),
  ot_rate_paise bigint not null default 0 check (ot_rate_paise >= 0),
  allowances_paise bigint not null default 0 check (allowances_paise >= 0),
  deductions_paise bigint not null default 0 check (deductions_paise >= 0),
  max_advance_paise bigint not null default 0 check (max_advance_paise >= 0),
  weekly_off int[] not null default '{0}',
  contractor_id uuid references public.contractors (id) on delete set null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (firm_id, user_id)
);

create table public.firm_holidays (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  date date not null,
  name text not null,
  unique (firm_id, date)
);

create table public.punches (
  id uuid primary key,
  firm_id uuid not null references public.firms (id) on delete cascade,
  worker_id uuid references public.workers (id) on delete cascade,
  contractor_id uuid references public.contractors (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  kind public.punch_kind not null,
  at timestamptz not null,
  lat numeric(9, 6),
  lng numeric(9, 6),
  accuracy_m numeric(8, 1),
  distance_m int,
  off_site boolean not null default false,
  no_fix boolean not null default false,
  wrong_site boolean not null default false,
  headcount int check (headcount >= 1),
  headcount_confirmed int check (headcount_confirmed >= 0),
  confirmed_by uuid references auth.users (id) on delete set null,
  photo_paths text[] not null default '{}',
  marked_by uuid references auth.users (id) on delete set null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  check (num_nonnulls(worker_id, contractor_id) = 1)
);
create index punches_worker_idx on public.punches (worker_id, at);
create index punches_contractor_idx on public.punches (contractor_id, at);
create index punches_project_idx on public.punches (project_id, at);

create table public.attendance_days (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  worker_id uuid references public.workers (id) on delete cascade,
  contractor_id uuid references public.contractors (id) on delete cascade,
  project_id uuid references public.projects (id) on delete set null,
  date date not null,
  day_type public.attendance_day_type not null,
  ot_hours numeric(4, 1) not null default 0 check (ot_hours >= 0),
  ot_approved boolean not null default false,
  set_by_office boolean not null default false,
  flagged boolean not null default false,
  flag_reason text,
  reason text,
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now(),
  check (num_nonnulls(worker_id, contractor_id) = 1),
  unique nulls not distinct (worker_id, contractor_id, date)
);

create table public.work_plans (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  date date not null,
  project_id uuid not null references public.projects (id) on delete cascade,
  worker_id uuid references public.workers (id) on delete cascade,
  contractor_id uuid references public.contractors (id) on delete cascade,
  chowk_trade text,
  chowk_count int check (chowk_count >= 1),
  note text,
  created_by uuid references auth.users (id) on delete set null,
  check (num_nonnulls(worker_id, contractor_id, chowk_trade) = 1),
  check ((chowk_trade is null) = (chowk_count is null))
);
create index work_plans_date_idx on public.work_plans (firm_id, date);

create table public.chowk_entries (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  date date not null,
  trade text not null check (char_length(trade) between 1 and 60),
  headcount int not null check (headcount > 0),
  rate_paise bigint not null check (rate_paise >= 0),
  days numeric(4, 1) not null check (days > 0),
  amount_paise bigint generated always as (round(headcount * rate_paise * days)::bigint) stored,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create table public.salary_sheets (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  month date not null check (extract(day from month) = 1),
  status public.salary_sheet_status not null default 'draft',
  approved_by uuid references auth.users (id) on delete set null,
  approved_at timestamptz,
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  unique (firm_id, month)
);

create table public.salary_sheet_lines (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  sheet_id uuid not null references public.salary_sheets (id) on delete cascade,
  worker_id uuid not null references public.workers (id) on delete cascade,
  paid_units numeric(6, 2) not null default 0,
  gross_paise bigint not null default 0,
  ot_paise bigint not null default 0,
  allowances_paise bigint not null default 0,
  deductions_paise bigint not null default 0,
  advance_recovered_paise bigint not null default 0,
  paid_in_month_paise bigint not null default 0,
  net_paise bigint not null default 0 check (net_paise >= 0),
  unique (sheet_id, worker_id)
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  party public.payment_party not null,
  worker_id uuid references public.workers (id) on delete cascade,
  contractor_id uuid references public.contractors (id) on delete cascade,
  chowk_entry_id uuid references public.chowk_entries (id) on delete cascade,
  project_id uuid references public.projects (id) on delete set null,
  kind public.payment_kind not null,
  status public.payment_status not null,
  amount_paise bigint not null check (amount_paise > 0),
  request_kind public.contractor_request_kind,
  stage public.request_stage,
  note text,
  paid_on date,
  mode public.pay_mode,
  reference text,
  marked_paid_by uuid references auth.users (id) on delete set null,
  confirmed_by uuid references auth.users (id) on delete set null,
  salary_sheet_id uuid references public.salary_sheets (id) on delete set null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  check (case party
    when 'worker' then worker_id is not null and contractor_id is null and chowk_entry_id is null
    when 'contractor' then contractor_id is not null and worker_id is null and chowk_entry_id is null
    else chowk_entry_id is not null and worker_id is null and contractor_id is null end)
);
create index payments_firm_idx on public.payments (firm_id, status);

create table public.labour_settlements (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  worker_id uuid references public.workers (id) on delete cascade,
  contractor_id uuid references public.contractors (id) on delete cascade,
  up_to date not null,
  balance_paise bigint not null default 0,
  written_off boolean not null default false,
  reason text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  check (num_nonnulls(worker_id, contractor_id) <= 1)
);

-- ---------- Helpers ----------

create or replace function public.my_worker_id(p_firm uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select id from public.workers where firm_id = p_firm and user_id = auth.uid() and public.is_firm_member(p_firm) $$;

create or replace function public.my_contractor_id(p_firm uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select id from public.contractors where firm_id = p_firm and user_id = auth.uid() and public.is_firm_member(p_firm) $$;

create or replace function public.can_view_pay(p_firm uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select public.has_permission(p_firm, 'payroll.manage') or public.has_permission(p_firm, 'money.view') $$;

-- Self, the worker's own contractor, labour/payroll managers, or a core member who can see a project the
-- person is on (membership, punches or plans).
create or replace function public.can_view_person(p_worker uuid, p_contractor uuid)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid;
  v_user uuid;
  v_gang uuid;
begin
  if num_nonnulls(p_worker, p_contractor) <> 1 then
    return false;
  end if;
  if p_worker is not null then
    select firm_id, user_id, contractor_id into v_firm, v_user, v_gang from public.workers where id = p_worker;
  else
    select firm_id, user_id into v_firm, v_user from public.contractors where id = p_contractor;
  end if;
  if v_firm is null or not public.is_firm_member(v_firm) then
    return false;
  end if;
  if v_user = auth.uid() or (v_gang is not null and v_gang = public.my_contractor_id(v_firm))
     or public.has_permission(v_firm, 'labour.manage') or public.has_permission(v_firm, 'payroll.manage') then
    return true;
  end if;
  if not public.is_core_member(v_firm) then
    return false;
  end if;
  return exists (select 1 from public.project_members pm where v_user is not null and pm.user_id = v_user
                 and public.can_view_project(pm.project_id))
      or exists (select 1 from public.punches p where (p.worker_id = p_worker or p.contractor_id = p_contractor)
                 and public.can_view_project(p.project_id))
      or exists (select 1 from public.work_plans w where (w.worker_id = p_worker or w.contractor_id = p_contractor)
                 and public.can_view_project(w.project_id));
end;
$$;

create or replace function public.is_person_self(p_worker uuid, p_contractor uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce((select user_id = auth.uid() from public.workers where id = p_worker), false)
      or coalesce((select user_id = auth.uid() from public.contractors where id = p_contractor), false);
$$;

create or replace function public.can_view_punch(p_punch uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce((
    select public.is_person_self(p.worker_id, p.contractor_id)
        or (public.can_view_person(p.worker_id, p.contractor_id) and public.can_view_project(p.project_id))
    from public.punches p where p.id = p_punch), false);
$$;

-- Storage entry point, extended for selfies and work photos at {firm}/attendance/{punch}/...
create or replace function public.can_access_project_file(p_name text, p_access text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_parts text[] := string_to_array(coalesce(p_name, ''), '/');
  v_id uuid;
  v_firm uuid;
  v_mode text;
  v_punch public.punches;
begin
  if cardinality(v_parts) < 4 then
    return false;
  end if;
  v_id := public.try_uuid(v_parts[3]);
  if v_id is null then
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

-- ---------- Audit ----------

create trigger audit_workers after insert or update or delete on public.workers for each row execute function public.audit_row();
create trigger audit_contractors after insert or update or delete on public.contractors for each row execute function public.audit_row();
create trigger audit_punches after insert or update or delete on public.punches for each row execute function public.audit_row();
create trigger audit_attendance_days after insert or update or delete on public.attendance_days for each row execute function public.audit_row();
create trigger audit_payments after insert or update or delete on public.payments for each row execute function public.audit_row();
create trigger audit_labour_settlements after insert or update or delete on public.labour_settlements for each row execute function public.audit_row();
create trigger audit_salary_sheets after insert or update or delete on public.salary_sheets for each row execute function public.audit_row();

-- ---------- RLS ----------

alter table public.contractors enable row level security;
alter table public.workers enable row level security;
alter table public.firm_holidays enable row level security;
alter table public.punches enable row level security;
alter table public.attendance_days enable row level security;
alter table public.work_plans enable row level security;
alter table public.chowk_entries enable row level security;
alter table public.salary_sheets enable row level security;
alter table public.salary_sheet_lines enable row level security;
alter table public.payments enable row level security;
alter table public.labour_settlements enable row level security;

create policy contractors_select on public.contractors for select to authenticated using (public.can_view_person(null, id));
create policy workers_select on public.workers for select to authenticated using (public.can_view_person(id, null));
create policy firm_holidays_select on public.firm_holidays for select to authenticated using (public.is_firm_member(firm_id));
create policy punches_select on public.punches for select to authenticated using (public.can_view_punch(id));
create policy attendance_days_select on public.attendance_days for select to authenticated
  using (public.can_view_person(worker_id, contractor_id)
         and (public.is_core_member(firm_id) or public.is_person_self(worker_id, contractor_id)));
create policy work_plans_select on public.work_plans for select to authenticated
  using (public.is_core_member(firm_id) or public.is_person_self(worker_id, contractor_id));
create policy chowk_entries_select on public.chowk_entries for select to authenticated
  using (public.can_view_project(project_id) and public.is_core_member(firm_id));
create policy salary_sheets_select on public.salary_sheets for select to authenticated using (public.can_view_pay(firm_id));
create policy salary_sheet_lines_select on public.salary_sheet_lines for select to authenticated using (public.can_view_pay(firm_id));
create policy payments_select on public.payments for select to authenticated
  using (public.can_view_pay(firm_id) or public.is_person_self(worker_id, contractor_id));
create policy labour_settlements_select on public.labour_settlements for select to authenticated
  using (public.can_view_pay(firm_id) or public.is_person_self(worker_id, contractor_id));

grant execute on function public.my_worker_id(uuid) to authenticated;
grant execute on function public.my_contractor_id(uuid) to authenticated;
grant execute on function public.can_view_pay(uuid) to authenticated;
grant execute on function public.can_view_person(uuid, uuid) to authenticated;
grant execute on function public.is_person_self(uuid, uuid) to authenticated;
grant execute on function public.can_view_punch(uuid) to authenticated;
