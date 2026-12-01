-- Stage 7A (Clients): leads, design approvals, client sign-offs. Client-only members leave the firm view and use
-- the portal RPCs instead; portal clients read plain project photos and sent approval files.

create type public.lead_stage as enum ('new', 'contacted', 'site_visit', 'design_presented', 'quotation_sent', 'negotiation', 'won', 'lost');
create type public.call_outcome as enum ('connected', 'no_answer', 'busy', 'callback', 'not_interested', 'wrong_number');
create type public.approval_category as enum ('layout', 'render_3d', 'laminate', 'veneer', 'tile', 'stone', 'paint_shade', 'hardware',
  'fabric', 'light_fixture', 'other');
create type public.approval_status as enum ('draft', 'pending', 'approved', 'changes_requested', 'rejected');
create type public.approval_response as enum ('approved', 'rejected', 'changes');
create type public.signoff_kind as enum ('snag_list', 'handover');

insert into public.permission_catalog (key, description, default_roles) values
  ('leads.manage', 'Leads, follow-ups, calls, templates and conversion', '{project_manager,designer}'),
  ('design.approvals', 'Create and send design approval items', '{project_manager,designer}');

create table public.leads (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  phone text,
  email extensions.citext,
  source text,
  project_type public.project_type,
  area_sqft numeric(10, 1) check (area_sqft is null or area_sqft > 0),
  budget_paise bigint check (budget_paise is null or budget_paise >= 0),
  location text,
  tags text[] not null default '{}',
  stage public.lead_stage not null default 'new',
  owner_id uuid references auth.users (id) on delete set null,
  next_follow_up date,
  follow_up_note text,
  lost_reason text,
  project_id uuid references public.projects (id) on delete set null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index leads_firm_phone_key on public.leads (firm_id, phone) where phone is not null;
create index leads_follow_up_idx on public.leads (firm_id, next_follow_up);

create table public.lead_calls (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  lead_id uuid not null references public.leads (id) on delete cascade,
  outcome public.call_outcome not null,
  note text,
  called_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index lead_calls_lead_idx on public.lead_calls (lead_id, created_at);

create table public.message_templates (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now(),
  unique (firm_id, name)
);

create table public.approval_items (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  room text,
  category public.approval_category not null,
  due_date date,
  status public.approval_status not null default 'draft',
  revision int not null default 1 check (revision >= 1),
  approved_option_id uuid,
  locked_at timestamptz,
  blocks_activities boolean not null default false,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index approval_items_project_idx on public.approval_items (project_id, status);

create table public.approval_options (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  item_id uuid not null references public.approval_items (id) on delete cascade,
  revision int not null,
  label text not null check (char_length(label) between 1 and 120),
  code text,
  brand text,
  price_diff_paise bigint,
  notes text,
  position int not null default 0,
  created_at timestamptz not null default now()
);
create index approval_options_item_idx on public.approval_options (item_id, revision, position);
alter table public.approval_items add constraint approval_items_option_fk
  foreign key (approved_option_id) references public.approval_options (id) on delete set null;

create table public.approval_option_files (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  option_id uuid not null references public.approval_options (id) on delete cascade,
  path text not null unique,
  name text not null,
  mime text,
  created_at timestamptz not null default now()
);

create table public.approval_responses (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  item_id uuid not null references public.approval_items (id) on delete cascade,
  revision int not null,
  option_id uuid references public.approval_options (id) on delete set null,
  response public.approval_response not null,
  comment text,
  responded_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index approval_responses_item_idx on public.approval_responses (item_id, created_at);

create table public.approval_activity_links (
  item_id uuid not null references public.approval_items (id) on delete cascade,
  activity_id uuid not null references public.activities (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  primary key (item_id, activity_id)
);
create index approval_activity_links_activity_idx on public.approval_activity_links (activity_id);

create table public.client_signoffs (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  kind public.signoff_kind not null,
  accepted boolean not null,
  comment text,
  signed_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index client_signoffs_project_idx on public.client_signoffs (project_id, kind, created_at);

alter table public.variations
  add column decided_by uuid references auth.users (id) on delete set null,
  add column decided_via text check (decided_via in ('client', 'firm')),
  add column client_comment text,
  add column approval_item_id uuid references public.approval_items (id) on delete set null;

alter table public.invitations add column project_ids uuid[] not null default '{}';

-- ---------- Visibility ----------

-- The caller's only role in the firm is client. Internal.
create or replace function public.is_client_only(p_firm uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select coalesce(public.my_roles(p_firm) = '{client}'::public.app_role[], false) $$;

-- The caller is a member of the project and holds the client role in its firm.
create or replace function public.is_portal_client(p_project uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select public.is_project_member(p_project) and coalesce('client' = any (public.my_roles(public.project_firm(p_project))), false)
$$;

-- Redefined from Stage 2: a client-only member leaves the firm view (the portal RPCs serve them instead).

create or replace function public.can_view_project(p_project_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select case
    when public.project_firm(p_project_id) is null then false
    else public.is_platform_admin()
      or public.has_role(public.project_firm(p_project_id), '{admin,accountant,purchase_manager}')
      or public.is_project_member(p_project_id)
  end and not public.is_client_only(public.project_firm(p_project_id));
$$;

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
      or (public.is_portal_client(v_id)
          and (exists (select 1 from public.project_files f where f.path = p_name and f.project_id = v_id and f.kind = 'photo' and f.issue_id is null)
               or exists (select 1 from public.approval_option_files af join public.approval_options o on o.id = af.option_id
                          join public.approval_items i on i.id = o.item_id
                          where af.path = p_name and i.project_id = v_id and i.status <> 'draft')))
    when 'write' then public.can_upload_to_project(v_id) and not public.is_client_only(public.project_firm(v_id))
    when 'manage' then public.can_manage_project(v_id)
    else false
  end;
end;
$$;

alter table public.leads enable row level security;
alter table public.lead_calls enable row level security;
alter table public.message_templates enable row level security;
alter table public.approval_items enable row level security;
alter table public.approval_options enable row level security;
alter table public.approval_option_files enable row level security;
alter table public.approval_responses enable row level security;
alter table public.approval_activity_links enable row level security;
alter table public.client_signoffs enable row level security;

create policy leads_select on public.leads for select to authenticated using (public.has_permission(firm_id, 'leads.manage'));
create policy lead_calls_select on public.lead_calls for select to authenticated using (public.has_permission(firm_id, 'leads.manage'));
create policy message_templates_select on public.message_templates for select to authenticated
  using (public.has_permission(firm_id, 'leads.manage'));
create policy approval_items_select on public.approval_items for select to authenticated using (public.can_view_project(project_id));
create policy approval_options_select on public.approval_options for select to authenticated
  using (exists (select 1 from public.approval_items i where i.id = item_id and public.can_view_project(i.project_id)));
create policy approval_option_files_select on public.approval_option_files for select to authenticated
  using (exists (select 1 from public.approval_options o join public.approval_items i on i.id = o.item_id
                 where o.id = option_id and public.can_view_project(i.project_id)));
create policy approval_responses_select on public.approval_responses for select to authenticated
  using (exists (select 1 from public.approval_items i where i.id = item_id and public.can_view_project(i.project_id)));
create policy approval_activity_links_select on public.approval_activity_links for select to authenticated
  using (exists (select 1 from public.approval_items i where i.id = item_id and public.can_view_project(i.project_id)));
create policy client_signoffs_select on public.client_signoffs for select to authenticated using (public.can_view_project(project_id));

grant execute on function public.is_portal_client(uuid) to authenticated;

create trigger audit_leads after insert or update or delete on public.leads for each row execute function public.audit_row();
create trigger audit_approval_items after insert or update or delete on public.approval_items for each row execute function public.audit_row();
create trigger audit_approval_responses after insert or update or delete on public.approval_responses for each row execute function public.audit_row();
create trigger audit_client_signoffs after insert or update or delete on public.client_signoffs for each row execute function public.audit_row();
