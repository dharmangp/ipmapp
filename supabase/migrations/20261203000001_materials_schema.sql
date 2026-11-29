-- Stage 3: materials, stock and the FF&E schedule.
-- A location is a project site (project_id) or a firm store (store_id), exactly one of them.
-- Stock is never stored: it is the sum of signed stock_movements. Reads via RLS, writes via RPCs.

create type public.material_request_status as enum (
  'draft', 'pending_approval', 'approved', 'waiting_delivery', 'picked_up',
  'delivered_bill_pending', 'delivered_bill_uploaded', 'verified', 'rejected', 'cancelled');
create type public.request_urgency as enum ('jet', 'turbo', 'normal');
create type public.request_kind as enum ('standard', 'photo');
create type public.line_rate_status as enum ('pending', 'approved', 'wrong');
create type public.bill_type as enum ('gst', 'non_gst', 'none');
create type public.payment_mode as enum ('advance', 'credit');
create type public.stock_move_kind as enum ('delivery', 'transfer_out', 'transfer_in', 'adjustment', 'disposal', 'return_in');
create type public.transfer_status as enum ('requested', 'picked_up', 'received', 'cancelled');
create type public.ffe_category as enum ('furniture', 'fixture', 'finish', 'appliance', 'soft_furnishing', 'lighting', 'sanitaryware');
create type public.ffe_supply_mode as enum ('in_house', 'bought', 'client_supplied');
create type public.ffe_status as enum ('specified', 'awaiting_approval', 'approved', 'ordered', 'delivered', 'installed');
create type public.request_file_kind as enum ('photo', 'delivery_photo', 'bill');

insert into public.permission_catalog (key, description, default_roles) values
  ('materials.request', 'Raise material requests', '{project_manager,designer,purchase_manager,site_engineer}'),
  ('materials.photo_request', 'Send a photo material request', '{labour,contractor}'),
  ('materials.buy', 'Buy, assign riders and vendors, record bills', '{purchase_manager}'),
  ('stock.adjust', 'Adjust stock, set thresholds', '{purchase_manager}'),
  ('catalog.manage', 'Edit the item catalogue and vendors', '{purchase_manager}'),
  ('ffe.manage', 'Edit the FF&E schedule', '{project_manager,designer}');

-- ---------- Tables ----------

create table public.stores (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 120),
  address text,
  lat numeric(9, 6) check (lat between -90 and 90),
  lng numeric(9, 6) check (lng between -180 and 180),
  geofence_m int not null default 70 check (geofence_m between 20 and 1000),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create index stores_firm_idx on public.stores (firm_id);

create table public.vendors (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 120),
  phone text,
  gstin text check (gstin is null or public.is_valid_gstin(gstin)),
  created_at timestamptz not null default now()
);
create unique index vendors_firm_name_idx on public.vendors (firm_id, lower(name));

create table public.catalog_items (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  code text,
  name text not null check (char_length(name) between 1 and 200),
  brand text,
  size text,
  colour text,
  unit text not null check (char_length(unit) between 1 and 20),
  category text,
  default_rate_paise bigint check (default_rate_paise >= 0),
  active boolean not null default true,
  merged_into uuid references public.catalog_items (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index catalog_items_dedupe_idx on public.catalog_items
  (firm_id, lower(name), lower(coalesce(brand, '')), lower(coalesce(size, '')), lower(unit)) where active;

create table public.ffe_items (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  room text not null check (char_length(room) between 1 and 120),
  name text not null check (char_length(name) between 1 and 200),
  category public.ffe_category not null default 'furniture',
  size text,
  material text,
  finish text,
  colour_code text,
  brand text,
  model text,
  qty numeric(12, 3) not null default 1 check (qty > 0),
  unit text not null default 'nos',
  image_path text,
  supply_mode public.ffe_supply_mode not null default 'bought',
  vendor_id uuid references public.vendors (id) on delete set null,
  budget_rate_paise bigint check (budget_rate_paise >= 0),
  actual_rate_paise bigint check (actual_rate_paise >= 0),
  status public.ffe_status not null default 'specified',
  notes text,
  position int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index ffe_items_project_idx on public.ffe_items (project_id, room, position);

create table public.ffe_item_activities (
  ffe_item_id uuid not null references public.ffe_items (id) on delete cascade,
  activity_id uuid not null references public.activities (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  primary key (ffe_item_id, activity_id)
);

create table public.material_requests (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  number int not null,
  project_id uuid references public.projects (id) on delete cascade,
  store_id uuid references public.stores (id) on delete cascade,
  kind public.request_kind not null default 'standard',
  status public.material_request_status not null default 'draft',
  urgency public.request_urgency not null default 'normal',
  activity_id uuid references public.activities (id) on delete set null,
  remarks text,
  delivery_location text,
  requested_by uuid references auth.users (id) on delete set null,
  submitted_at timestamptz,
  approved_by uuid references auth.users (id) on delete set null,
  approved_at timestamptz,
  rejection_reason text,
  rider_id uuid references auth.users (id) on delete set null,
  picked_up_at timestamptz,
  delivered_at timestamptz,
  bill_type public.bill_type,
  payment_mode public.payment_mode,
  verified_by uuid references auth.users (id) on delete set null,
  verified_at timestamptz,
  parent_request_id uuid references public.material_requests (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (firm_id, number),
  check (num_nonnulls(project_id, store_id) = 1)
);
create index material_requests_firm_idx on public.material_requests (firm_id, status);
create index material_requests_project_idx on public.material_requests (project_id);

create table public.material_request_lines (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  request_id uuid not null references public.material_requests (id) on delete cascade,
  position int not null,
  item_id uuid not null references public.catalog_items (id),
  qty numeric(12, 3) not null check (qty > 0),
  rate_paise bigint not null default 0 check (rate_paise >= 0),
  rate_status public.line_rate_status not null default 'pending',
  vendor_id uuid references public.vendors (id) on delete set null,
  issued_to uuid references auth.users (id) on delete set null,
  delivered_qty numeric(12, 3) check (delivered_qty >= 0),
  unavailable boolean not null default false,
  ffe_item_id uuid references public.ffe_items (id) on delete set null
);
create index material_request_lines_request_idx on public.material_request_lines (request_id, position);
create index material_request_lines_item_idx on public.material_request_lines (item_id);

create table public.material_request_files (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  request_id uuid not null references public.material_requests (id) on delete cascade,
  kind public.request_file_kind not null,
  path text not null unique,
  name text not null,
  mime text,
  size_bytes bigint not null check (size_bytes >= 0),
  uploaded_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index material_request_files_request_idx on public.material_request_files (request_id);

create table public.stock_transfers (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  number int not null,
  from_project_id uuid references public.projects (id) on delete cascade,
  from_store_id uuid references public.stores (id) on delete cascade,
  to_project_id uuid references public.projects (id) on delete cascade,
  to_store_id uuid references public.stores (id) on delete cascade,
  status public.transfer_status not null default 'requested',
  rider_id uuid references auth.users (id) on delete set null,
  notes text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  picked_up_at timestamptz,
  received_at timestamptz,
  unique (firm_id, number),
  check (num_nonnulls(from_project_id, from_store_id) = 1),
  check (num_nonnulls(to_project_id, to_store_id) = 1),
  check (from_project_id is distinct from to_project_id or from_store_id is distinct from to_store_id)
);
create index stock_transfers_firm_idx on public.stock_transfers (firm_id, status);

create table public.stock_transfer_lines (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  transfer_id uuid not null references public.stock_transfers (id) on delete cascade,
  item_id uuid not null references public.catalog_items (id),
  qty numeric(12, 3) not null check (qty > 0)
);
create index stock_transfer_lines_transfer_idx on public.stock_transfer_lines (transfer_id);

create table public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  item_id uuid not null references public.catalog_items (id),
  project_id uuid references public.projects (id) on delete cascade,
  store_id uuid references public.stores (id) on delete cascade,
  qty numeric(12, 3) not null check (qty <> 0),
  kind public.stock_move_kind not null,
  request_id uuid references public.material_requests (id) on delete set null,
  transfer_id uuid references public.stock_transfers (id) on delete set null,
  reason text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  check (num_nonnulls(project_id, store_id) = 1)
);
create index stock_movements_loc_idx on public.stock_movements (firm_id, item_id, project_id, store_id);

create table public.stock_thresholds (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  item_id uuid not null references public.catalog_items (id) on delete cascade,
  project_id uuid references public.projects (id) on delete cascade,
  store_id uuid references public.stores (id) on delete cascade,
  min_qty numeric(12, 3) not null check (min_qty >= 0),
  check (num_nonnulls(project_id, store_id) = 1),
  unique nulls not distinct (item_id, project_id, store_id)
);

create table public.stock_watch (
  user_id uuid not null references auth.users (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  item_id uuid not null references public.catalog_items (id) on delete cascade,
  primary key (user_id, item_id)
);

-- ---------- Helpers ----------

-- Firm of a location; null when the location does not exist or is malformed. Internal.
create or replace function public.location_firm(p_project_id uuid, p_store_id uuid)
returns uuid language sql stable security definer set search_path = ''
as $$
  select case
    when num_nonnulls(p_project_id, p_store_id) <> 1 then null
    when p_project_id is not null then (select firm_id from public.projects where id = p_project_id)
    else (select firm_id from public.stores where id = p_store_id)
  end;
$$;

-- Project sites follow project visibility; stores are visible to the firm's core roles.
create or replace function public.can_view_location(p_project_id uuid, p_store_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select case
    when num_nonnulls(p_project_id, p_store_id) <> 1 then false
    when p_project_id is not null then public.can_view_project(p_project_id)
    else coalesce((select public.is_platform_admin() or public.has_role(s.firm_id, public.core_roles())
                   from public.stores s where s.id = p_store_id), false)
  end;
$$;

-- A request is visible with its location, or to its requester or rider while they are active members.
create or replace function public.can_view_request(p_request_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce((
    select public.is_platform_admin()
        or (public.is_firm_member(r.firm_id)
            and (public.can_view_location(r.project_id, r.store_id)
                 or r.requested_by = auth.uid() or r.rider_id = auth.uid()))
    from public.material_requests r where r.id = p_request_id), false);
$$;

create or replace function public.can_view_transfer(p_transfer_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce((
    select public.can_view_location(t.from_project_id, t.from_store_id)
        or public.can_view_location(t.to_project_id, t.to_store_id)
        or (t.rider_id = auth.uid() and public.is_firm_member(t.firm_id))
    from public.stock_transfers t where t.id = p_transfer_id), false);
$$;

-- Storage entry point, extended for request files at {firm}/materials/{request}/...
create or replace function public.can_access_project_file(p_name text, p_access text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_parts text[] := string_to_array(coalesce(p_name, ''), '/');
  v_id uuid;
  v_firm uuid;
  v_mode text;
begin
  if cardinality(v_parts) < 4 then
    return false;
  end if;
  v_id := public.try_uuid(v_parts[3]);
  if v_id is null then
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

create trigger audit_material_requests after insert or update or delete on public.material_requests
  for each row execute function public.audit_row();
create trigger audit_material_request_lines after insert or update or delete on public.material_request_lines
  for each row execute function public.audit_row();
create trigger audit_stock_movements after insert or update or delete on public.stock_movements
  for each row execute function public.audit_row();
create trigger audit_stock_transfers after insert or update or delete on public.stock_transfers
  for each row execute function public.audit_row();
create trigger audit_ffe_items after insert or update or delete on public.ffe_items
  for each row execute function public.audit_row();

-- ---------- RLS ----------

alter table public.stores enable row level security;
alter table public.vendors enable row level security;
alter table public.catalog_items enable row level security;
alter table public.ffe_items enable row level security;
alter table public.ffe_item_activities enable row level security;
alter table public.material_requests enable row level security;
alter table public.material_request_lines enable row level security;
alter table public.material_request_files enable row level security;
alter table public.stock_transfers enable row level security;
alter table public.stock_transfer_lines enable row level security;
alter table public.stock_movements enable row level security;
alter table public.stock_thresholds enable row level security;
alter table public.stock_watch enable row level security;

create policy stores_select on public.stores for select to authenticated using (public.is_firm_member(firm_id));
create policy vendors_select on public.vendors for select to authenticated using (public.is_firm_member(firm_id));
create policy catalog_items_select on public.catalog_items for select to authenticated using (public.is_firm_member(firm_id));
create policy ffe_items_select on public.ffe_items for select to authenticated using (public.can_view_project(project_id));
create policy ffe_item_activities_select on public.ffe_item_activities for select to authenticated using (public.can_view_project(project_id));
create policy material_requests_select on public.material_requests for select to authenticated using (public.can_view_request(id));
create policy material_request_lines_select on public.material_request_lines for select to authenticated using (public.can_view_request(request_id));
create policy material_request_files_select on public.material_request_files for select to authenticated using (public.can_view_request(request_id));
create policy stock_transfers_select on public.stock_transfers for select to authenticated using (public.can_view_transfer(id));
create policy stock_transfer_lines_select on public.stock_transfer_lines for select to authenticated using (public.can_view_transfer(transfer_id));
create policy stock_movements_select on public.stock_movements for select to authenticated using (public.can_view_location(project_id, store_id));
create policy stock_thresholds_select on public.stock_thresholds for select to authenticated using (public.can_view_location(project_id, store_id));
create policy stock_watch_select on public.stock_watch for select to authenticated using (user_id = auth.uid());

grant execute on function public.can_view_location(uuid, uuid) to authenticated;
grant execute on function public.can_view_request(uuid) to authenticated;
grant execute on function public.can_view_transfer(uuid) to authenticated;
