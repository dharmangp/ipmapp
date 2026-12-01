-- Stage 5: money. Cost heads and budgets, expenses and petty cash, purchase orders and GRNs (made from
-- material requests), purchase bills and vendor payments, GST sales invoices, milestones, receipts.
-- Reads via RLS, writes via RPCs. Money in bigint paise.

create type public.expense_status as enum ('submitted', 'approved', 'rejected');
create type public.po_status as enum ('open', 'received', 'cancelled');
create type public.invoice_kind as enum ('tax_invoice', 'proforma', 'credit_note');
create type public.invoice_status as enum ('draft', 'issued', 'cancelled');
create type public.petty_move_kind as enum ('topup', 'return');

insert into public.permission_catalog (key, description, default_roles) values
  ('accounts.manage', 'Purchase bills, vendor payments, invoices, receipts and petty cash', '{accountant}'),
  ('expenses.submit', 'Record expenses and petty-cash slips', '{project_manager,designer,purchase_manager,site_engineer,accountant}'),
  ('budgets.manage', 'Cost heads, project budgets and billing milestones', '{project_manager,accountant}');

-- ---------- Changed tables ----------

alter table public.firms
  add column legal_name text check (legal_name is null or char_length(legal_name) between 2 and 160),
  add column address text,
  add column phone text,
  add column email text,
  add column bank_name text,
  add column bank_account text,
  add column bank_ifsc text check (bank_ifsc is null or bank_ifsc ~ '^[A-Z]{4}0[A-Z0-9]{6}$'),
  add column upi_id text,
  add column logo_path text,
  add column invoice_terms text,
  add column expense_cap_paise bigint check (expense_cap_paise is null or expense_cap_paise >= 0);

alter table public.vendors
  add column contact_name text,
  add column email text,
  add column address text,
  add column state_code text check (state_code is null or state_code ~ '^[0-9]{2}$'),
  add column credit_days int not null default 0 check (credit_days between 0 and 365),
  add column rating smallint check (rating between 1 and 5),
  add column active boolean not null default true,
  add column notes text;

alter table public.payments add column vendor_id uuid references public.vendors (id) on delete cascade;
do $$
declare
  c text;
begin
  select conname into c from pg_constraint
  where conrelid = 'public.payments'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%chowk_entry_id%';
  execute format('alter table public.payments drop constraint %I', c);
end $$;
alter table public.payments add constraint payments_party_check check (case party
  when 'worker' then worker_id is not null and contractor_id is null and chowk_entry_id is null and vendor_id is null
  when 'contractor' then contractor_id is not null and worker_id is null and chowk_entry_id is null and vendor_id is null
  when 'vendor' then vendor_id is not null and worker_id is null and contractor_id is null and chowk_entry_id is null
  else chowk_entry_id is not null and worker_id is null and contractor_id is null and vendor_id is null end);
create index payments_vendor_idx on public.payments (vendor_id);

-- ---------- New tables ----------

create table public.cost_heads (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 60),
  system_key text check (system_key in ('material', 'labour', 'contractor')),
  position int not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create unique index cost_heads_firm_name_idx on public.cost_heads (firm_id, lower(name));
create unique index cost_heads_firm_key_idx on public.cost_heads (firm_id, system_key) where system_key is not null;

create table public.project_budgets (
  project_id uuid not null references public.projects (id) on delete cascade,
  cost_head_id uuid not null references public.cost_heads (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  amount_paise bigint not null check (amount_paise >= 0),
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (project_id, cost_head_id)
);

create table public.vendor_bank_details (
  vendor_id uuid primary key references public.vendors (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  bank_name text,
  account_no text,
  ifsc text check (ifsc is null or ifsc ~ '^[A-Z]{4}0[A-Z0-9]{6}$'),
  upi_id text,
  updated_at timestamptz not null default now()
);

create table public.vendor_files (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  vendor_id uuid not null references public.vendors (id) on delete cascade,
  path text not null,
  name text not null,
  mime text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index vendor_files_vendor_idx on public.vendor_files (vendor_id);

create table public.expenses (
  id uuid primary key,
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  cost_head_id uuid not null references public.cost_heads (id),
  amount_paise bigint not null check (amount_paise > 0),
  spent_on date not null,
  description text not null check (char_length(description) between 1 and 300),
  vendor_id uuid references public.vendors (id) on delete set null,
  petty_cash boolean not null default false,
  photo_paths text[] not null default '{}',
  status public.expense_status not null default 'submitted',
  submitted_by uuid references auth.users (id) on delete set null,
  decided_by uuid references auth.users (id) on delete set null,
  decided_at timestamptz,
  reject_reason text,
  over_budget boolean not null default false,
  over_cap boolean not null default false,
  created_at timestamptz not null default now()
);
create index expenses_firm_idx on public.expenses (firm_id, status);
create index expenses_project_idx on public.expenses (project_id, cost_head_id);

create table public.petty_cash_moves (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  kind public.petty_move_kind not null,
  amount_paise bigint not null check (amount_paise > 0),
  on_date date not null,
  note text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index petty_cash_moves_user_idx on public.petty_cash_moves (firm_id, user_id);

create table public.purchase_orders (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  number int not null,
  request_id uuid not null references public.material_requests (id) on delete cascade,
  vendor_id uuid not null references public.vendors (id),
  project_id uuid references public.projects (id) on delete cascade,
  store_id uuid references public.stores (id) on delete cascade,
  status public.po_status not null default 'open',
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (firm_id, number),
  unique (request_id, vendor_id)
);
create index purchase_orders_vendor_idx on public.purchase_orders (vendor_id);

create table public.purchase_order_lines (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  po_id uuid not null references public.purchase_orders (id) on delete cascade,
  request_line_id uuid not null unique references public.material_request_lines (id) on delete cascade,
  item_id uuid not null references public.catalog_items (id),
  qty numeric(12, 3) not null check (qty > 0),
  rate_paise bigint not null check (rate_paise >= 0)
);
create index purchase_order_lines_po_idx on public.purchase_order_lines (po_id);

create table public.goods_receipts (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  number int not null,
  po_id uuid not null unique references public.purchase_orders (id) on delete cascade,
  received_on date not null,
  has_variance boolean not null default false,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (firm_id, number)
);

create table public.goods_receipt_lines (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  grn_id uuid not null references public.goods_receipts (id) on delete cascade,
  po_line_id uuid not null references public.purchase_order_lines (id) on delete cascade,
  ordered_qty numeric(12, 3) not null,
  received_qty numeric(12, 3) not null check (received_qty >= 0),
  variance_qty numeric(12, 3) generated always as (received_qty - ordered_qty) stored
);
create index goods_receipt_lines_grn_idx on public.goods_receipt_lines (grn_id);

create table public.purchase_bills (
  id uuid primary key,
  firm_id uuid not null references public.firms (id) on delete cascade,
  vendor_id uuid not null references public.vendors (id),
  po_id uuid references public.purchase_orders (id) on delete set null,
  project_id uuid references public.projects (id) on delete cascade,
  cost_head_id uuid not null references public.cost_heads (id),
  bill_no text not null check (char_length(bill_no) between 1 and 40),
  bill_date date not null,
  due_date date not null,
  bill_type public.bill_type not null check (bill_type in ('gst', 'non_gst')),
  vendor_gstin text,
  taxable_paise bigint not null default 0,
  gst_paise bigint not null default 0,
  total_paise bigint not null default 0,
  rate_mismatch boolean not null default false,
  over_budget boolean not null default false,
  photo_paths text[] not null default '{}',
  cancelled boolean not null default false,
  cancel_reason text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index purchase_bills_vendor_no_idx on public.purchase_bills (vendor_id, lower(bill_no));
create index purchase_bills_firm_idx on public.purchase_bills (firm_id, due_date);
create index purchase_bills_po_idx on public.purchase_bills (po_id);
create index purchase_bills_project_idx on public.purchase_bills (project_id, cost_head_id);

create table public.purchase_bill_lines (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  bill_id uuid not null references public.purchase_bills (id) on delete cascade,
  position int not null,
  po_line_id uuid references public.purchase_order_lines (id) on delete set null,
  description text not null check (char_length(description) between 1 and 300),
  qty numeric(12, 3) not null check (qty > 0),
  rate_paise bigint not null check (rate_paise >= 0),
  gst_rate numeric(5, 2) not null default 0,
  taxable_paise bigint not null,
  gst_paise bigint not null
);
create index purchase_bill_lines_bill_idx on public.purchase_bill_lines (bill_id, position);

create table public.vendor_payment_allocations (
  payment_id uuid not null references public.payments (id) on delete cascade,
  bill_id uuid not null references public.purchase_bills (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  amount_paise bigint not null check (amount_paise > 0),
  primary key (payment_id, bill_id)
);
create index vendor_payment_allocations_bill_idx on public.vendor_payment_allocations (bill_id);

create table public.vendor_settlements (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  vendor_id uuid not null references public.vendors (id) on delete cascade,
  up_to date not null,
  balance_paise bigint not null default 0,
  written_off boolean not null default false,
  reason text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index vendor_settlements_vendor_idx on public.vendor_settlements (vendor_id, up_to);

create table public.doc_counters (
  firm_id uuid not null references public.firms (id) on delete cascade,
  prefix text not null,
  fy text not null,
  last_no int not null default 0,
  primary key (firm_id, prefix, fy)
);

create table public.sales_invoices (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  kind public.invoice_kind not null default 'tax_invoice',
  status public.invoice_status not null default 'draft',
  project_id uuid not null references public.projects (id) on delete cascade,
  number text,
  fy text,
  issue_date date,
  due_date date,
  client_name text not null check (char_length(client_name) between 1 and 160),
  client_gstin text check (client_gstin is null or public.is_valid_gstin(client_gstin)),
  client_address text,
  place_of_supply text not null check (place_of_supply ~ '^[0-9]{2}$'),
  intra_state boolean not null default true,
  original_invoice_id uuid references public.sales_invoices (id),
  taxable_paise bigint not null default 0,
  cgst_paise bigint not null default 0,
  sgst_paise bigint not null default 0,
  igst_paise bigint not null default 0,
  round_off_paise bigint not null default 0,
  total_paise bigint not null default 0,
  public_token text unique,
  notes text,
  cancel_reason text,
  issued_by uuid references auth.users (id) on delete set null,
  issued_at timestamptz,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (firm_id, number),
  check ((kind = 'credit_note') = (original_invoice_id is not null))
);
create index sales_invoices_project_idx on public.sales_invoices (project_id, status);

create table public.sales_invoice_lines (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  invoice_id uuid not null references public.sales_invoices (id) on delete cascade,
  position int not null,
  description text not null check (char_length(description) between 1 and 300),
  hsn_sac text,
  qty numeric(12, 3) not null check (qty > 0),
  unit text,
  rate_paise bigint not null check (rate_paise >= 0),
  gst_rate numeric(5, 2) not null default 18,
  taxable_paise bigint not null default 0,
  tax_paise bigint not null default 0,
  variation_id uuid references public.variations (id) on delete set null,
  milestone_id uuid
);
create index sales_invoice_lines_invoice_idx on public.sales_invoice_lines (invoice_id, position);

create table public.billing_milestones (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  position int not null default 0,
  name text not null check (char_length(name) between 1 and 120),
  amount_paise bigint not null check (amount_paise > 0),
  due_date date,
  activity_id uuid references public.activities (id) on delete set null,
  invoice_id uuid references public.sales_invoices (id) on delete set null,
  created_at timestamptz not null default now()
);
create index billing_milestones_project_idx on public.billing_milestones (project_id, position);
alter table public.sales_invoice_lines add constraint sales_invoice_lines_milestone_fk
  foreign key (milestone_id) references public.billing_milestones (id) on delete set null;

create table public.client_receipts (
  id uuid primary key,
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  number text not null,
  fy text not null,
  received_on date not null,
  amount_paise bigint not null check (amount_paise > 0),
  mode public.pay_mode not null,
  reference text,
  note text,
  cancelled boolean not null default false,
  cancel_reason text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (firm_id, number)
);
create index client_receipts_project_idx on public.client_receipts (project_id);

create table public.receipt_allocations (
  receipt_id uuid not null references public.client_receipts (id) on delete cascade,
  invoice_id uuid not null references public.sales_invoices (id) on delete cascade,
  firm_id uuid not null references public.firms (id) on delete cascade,
  amount_paise bigint not null check (amount_paise > 0),
  primary key (receipt_id, invoice_id)
);
create index receipt_allocations_invoice_idx on public.receipt_allocations (invoice_id);

-- ---------- Cost-head seeding ----------

create or replace function public.seed_cost_heads()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.cost_heads (firm_id, name, system_key, position)
  select new.id, h.name, h.key, h.pos
  from (values ('Material', 'material', 1), ('Labour', 'labour', 2), ('Contractor', 'contractor', 3),
               ('Transport', null, 4), ('Machinery', null, 5), ('Site expenses', null, 6),
               ('Design & consultancy', null, 7), ('Office & admin', null, 8)) h (name, key, pos)
  on conflict do nothing;
  return new;
end;
$$;
create trigger firms_seed_cost_heads after insert on public.firms for each row execute function public.seed_cost_heads();

insert into public.cost_heads (firm_id, name, system_key, position)
select f.id, h.name, h.key, h.pos
from public.firms f
cross join (values ('Material', 'material', 1), ('Labour', 'labour', 2), ('Contractor', 'contractor', 3),
                   ('Transport', null, 4), ('Machinery', null, 5), ('Site expenses', null, 6),
                   ('Design & consultancy', null, 7), ('Office & admin', null, 8)) h (name, key, pos)
on conflict do nothing;

-- ---------- Helpers ----------

create or replace function public.can_view_accounts(p_firm uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select public.has_permission(p_firm, 'money.view') or public.has_permission(p_firm, 'accounts.manage') $$;

create or replace function public.can_view_spend(p_firm uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select public.can_view_accounts(p_firm) or public.has_permission(p_firm, 'budgets.manage')
          or public.has_permission(p_firm, 'expenses.view') $$;

create or replace function public.can_view_expense(p_expense uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.expenses e
    where e.id = p_expense and public.is_firm_member(e.firm_id)
      and (e.submitted_by = auth.uid() or public.has_permission(e.firm_id, 'expenses.view')
           or public.has_permission(e.firm_id, 'approvals.approve') or public.has_permission(e.firm_id, 'accounts.manage')))
$$;

-- Indian financial year label for a date: 1 April to 31 March, e.g. '2026-27'.
create or replace function public.fy_of(p_date date)
returns text language sql immutable set search_path = ''
as $$
  select case when extract(month from p_date) >= 4
    then extract(year from p_date)::int || '-' || lpad(((extract(year from p_date)::int + 1) % 100)::text, 2, '0')
    else (extract(year from p_date)::int - 1) || '-' || lpad((extract(year from p_date)::int % 100)::text, 2, '0') end
$$;

-- ---------- RLS ----------

alter table public.cost_heads enable row level security;
alter table public.project_budgets enable row level security;
alter table public.vendor_bank_details enable row level security;
alter table public.vendor_files enable row level security;
alter table public.expenses enable row level security;
alter table public.petty_cash_moves enable row level security;
alter table public.purchase_orders enable row level security;
alter table public.purchase_order_lines enable row level security;
alter table public.goods_receipts enable row level security;
alter table public.goods_receipt_lines enable row level security;
alter table public.purchase_bills enable row level security;
alter table public.purchase_bill_lines enable row level security;
alter table public.vendor_payment_allocations enable row level security;
alter table public.vendor_settlements enable row level security;
alter table public.doc_counters enable row level security;
alter table public.sales_invoices enable row level security;
alter table public.sales_invoice_lines enable row level security;
alter table public.billing_milestones enable row level security;
alter table public.client_receipts enable row level security;
alter table public.receipt_allocations enable row level security;

create policy cost_heads_select on public.cost_heads for select to authenticated using (public.is_firm_member(firm_id));
create policy project_budgets_select on public.project_budgets for select to authenticated
  using (public.can_view_spend(firm_id) and public.can_view_project(project_id));
create policy vendor_bank_details_select on public.vendor_bank_details for select to authenticated
  using (public.can_view_accounts(firm_id));
create policy vendor_files_select on public.vendor_files for select to authenticated
  using (public.can_view_accounts(firm_id) or public.has_permission(firm_id, 'materials.buy'));
create policy expenses_select on public.expenses for select to authenticated using (public.can_view_expense(id));
create policy petty_cash_moves_select on public.petty_cash_moves for select to authenticated
  using (public.is_firm_member(firm_id) and (user_id = auth.uid() or public.has_permission(firm_id, 'accounts.manage')));
create policy purchase_orders_select on public.purchase_orders for select to authenticated
  using (public.can_view_accounts(firm_id) or public.has_permission(firm_id, 'materials.buy'));
create policy purchase_order_lines_select on public.purchase_order_lines for select to authenticated
  using (public.can_view_accounts(firm_id) or public.has_permission(firm_id, 'materials.buy'));
create policy goods_receipts_select on public.goods_receipts for select to authenticated
  using (public.can_view_accounts(firm_id) or public.has_permission(firm_id, 'materials.buy'));
create policy goods_receipt_lines_select on public.goods_receipt_lines for select to authenticated
  using (public.can_view_accounts(firm_id) or public.has_permission(firm_id, 'materials.buy'));
create policy purchase_bills_select on public.purchase_bills for select to authenticated
  using (public.can_view_accounts(firm_id) or public.has_permission(firm_id, 'materials.buy'));
create policy purchase_bill_lines_select on public.purchase_bill_lines for select to authenticated
  using (public.can_view_accounts(firm_id) or public.has_permission(firm_id, 'materials.buy'));
create policy vendor_payment_allocations_select on public.vendor_payment_allocations for select to authenticated
  using (public.can_view_accounts(firm_id));
create policy vendor_settlements_select on public.vendor_settlements for select to authenticated
  using (public.can_view_accounts(firm_id));
-- Counters are touched only inside RPCs; the guard wants a policy on every table.
create policy doc_counters_none on public.doc_counters for select to authenticated using (false);
create policy sales_invoices_select on public.sales_invoices for select to authenticated using (public.can_view_accounts(firm_id));
create policy sales_invoice_lines_select on public.sales_invoice_lines for select to authenticated using (public.can_view_accounts(firm_id));
create policy billing_milestones_select on public.billing_milestones for select to authenticated using (public.can_view_accounts(firm_id));
create policy client_receipts_select on public.client_receipts for select to authenticated using (public.can_view_accounts(firm_id));
create policy receipt_allocations_select on public.receipt_allocations for select to authenticated using (public.can_view_accounts(firm_id));

drop policy payments_select on public.payments;
create policy payments_select on public.payments for select to authenticated
  using (case when party = 'vendor' then public.can_view_accounts(firm_id)
              else public.can_view_pay(firm_id) or public.is_person_self(worker_id, contractor_id) end);

grant execute on function public.can_view_accounts(uuid) to authenticated;
grant execute on function public.can_view_spend(uuid) to authenticated;
grant execute on function public.can_view_expense(uuid) to authenticated;
grant execute on function public.fy_of(date) to authenticated;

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

-- Public bucket for the firm logo (shown on public invoice links). Path: {firm_id}/logo.png
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('firm-public', 'firm-public', true, 1048576, array['image/png', 'image/jpeg'])
on conflict (id) do nothing;

create or replace function public.can_write_firm_public(p_name text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.try_uuid(split_part(coalesce(p_name, ''), '/', 1));
begin
  return v_firm is not null and public.has_permission(v_firm, 'firm.settings') and public.firm_write_mode(v_firm) = 'full';
end;
$$;
grant execute on function public.can_write_firm_public(text) to authenticated;

create policy firm_public_read on storage.objects for select to authenticated using (bucket_id = 'firm-public');
create policy firm_public_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'firm-public' and public.can_write_firm_public(name));
create policy firm_public_update on storage.objects for update to authenticated
  using (bucket_id = 'firm-public' and public.can_write_firm_public(name))
  with check (bucket_id = 'firm-public' and public.can_write_firm_public(name));
create policy firm_public_delete on storage.objects for delete to authenticated
  using (bucket_id = 'firm-public' and public.can_write_firm_public(name));

-- ---------- Audit ----------

create trigger audit_expenses after insert or update or delete on public.expenses for each row execute function public.audit_row();
create trigger audit_purchase_bills after insert or update or delete on public.purchase_bills for each row execute function public.audit_row();
create trigger audit_sales_invoices after insert or update or delete on public.sales_invoices for each row execute function public.audit_row();
create trigger audit_client_receipts after insert or update or delete on public.client_receipts for each row execute function public.audit_row();
create trigger audit_project_budgets after insert or update or delete on public.project_budgets for each row execute function public.audit_row();
create trigger audit_vendor_settlements after insert or update or delete on public.vendor_settlements for each row execute function public.audit_row();
