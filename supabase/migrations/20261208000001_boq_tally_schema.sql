-- Stage 7B: BOQ lines with Measurement Book entries (contract rates hidden from table reads), change-order and
-- running-bill links, and the Tally ledger map and export log.

create type public.tally_voucher_type as enum ('sales', 'purchase', 'payment', 'receipt', 'journal');

insert into public.permission_catalog (key, description, default_roles) values
  ('boq.manage', 'Import BOQs, record change orders, raise running bills', '{project_manager,designer}'),
  ('boq.measure', 'Record Measurement Book entries', '{project_manager,designer,site_engineer}');

create table public.boq_lines (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  project_id uuid not null references public.projects (id) on delete cascade,
  activity_id uuid references public.activities (id) on delete set null,
  position int not null,
  code text,
  item text not null check (char_length(item) between 1 and 300),
  category text,
  description text,
  room text,
  unit text not null check (char_length(unit) between 1 and 20),
  qty numeric(12, 3) not null check (qty > 0),
  rate_paise bigint not null default 0 check (rate_paise >= 0),
  amount_paise bigint not null default 0,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index boq_lines_project_idx on public.boq_lines (project_id, position);

create table public.mb_entries (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  boq_line_id uuid not null references public.boq_lines (id) on delete cascade,
  measured_on date not null,
  qty numeric(12, 3) not null check (qty > 0),
  note text,
  measured_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index mb_entries_line_idx on public.mb_entries (boq_line_id, measured_on);

create table public.tally_ledger_map (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  kind text not null check (kind in ('vendor', 'worker', 'contractor', 'client', 'cost_head', 'bank', 'cash', 'sales', 'output_cgst',
    'output_sgst', 'output_igst', 'input_cgst', 'input_sgst', 'input_igst', 'round_off', 'wages', 'staff_advances', 'salary_deductions', 'chowk')),
  source_id uuid,
  ledger_name text not null check (char_length(ledger_name) between 1 and 100),
  created_at timestamptz not null default now()
);
create unique index tally_ledger_map_key on public.tally_ledger_map (firm_id, kind, coalesce(source_id, '00000000-0000-0000-0000-000000000000'));

create table public.tally_exports (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  voucher_type public.tally_voucher_type not null,
  from_date date not null,
  to_date date not null,
  item_count int not null default 0,
  exported_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create table public.tally_export_items (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  export_id uuid not null references public.tally_exports (id) on delete cascade,
  voucher_type public.tally_voucher_type not null,
  source_table text not null,
  source_id uuid not null,
  created_at timestamptz not null default now(),
  unique (firm_id, voucher_type, source_table, source_id)
);

alter table public.variations
  add column boq_line_id uuid references public.boq_lines (id) on delete set null,
  add column qty_change numeric(12, 3);
alter table public.sales_invoice_lines add column boq_line_id uuid references public.boq_lines (id) on delete set null;
create index sales_invoice_lines_boq_idx on public.sales_invoice_lines (boq_line_id) where boq_line_id is not null;

alter table public.boq_lines enable row level security;
alter table public.mb_entries enable row level security;
alter table public.tally_ledger_map enable row level security;
alter table public.tally_exports enable row level security;
alter table public.tally_export_items enable row level security;

create policy boq_lines_select on public.boq_lines for select to authenticated using (public.can_view_project(project_id));
create policy mb_entries_select on public.mb_entries for select to authenticated
  using (exists (select 1 from public.boq_lines l where l.id = boq_line_id and public.can_view_project(l.project_id)));
create policy tally_ledger_map_select on public.tally_ledger_map for select to authenticated
  using (public.has_permission(firm_id, 'accounts.manage'));
create policy tally_exports_select on public.tally_exports for select to authenticated using (public.has_permission(firm_id, 'accounts.manage'));
create policy tally_export_items_select on public.tally_export_items for select to authenticated
  using (public.has_permission(firm_id, 'accounts.manage'));

-- Contract rates come from RPCs (money rights); the table hides them.
revoke select on public.boq_lines from authenticated, anon;
grant select (id, firm_id, project_id, activity_id, position, code, item, category, description, room, unit, qty, created_by, created_at)
  on public.boq_lines to authenticated;

create trigger audit_boq_lines after insert or update or delete on public.boq_lines for each row execute function public.audit_row();
create trigger audit_mb_entries after insert or update or delete on public.mb_entries for each row execute function public.audit_row();
create trigger audit_tally_ledger_map after insert or update or delete on public.tally_ledger_map for each row execute function public.audit_row();
