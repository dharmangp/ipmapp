# IPMAPP Stage 5 (Money) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Firms can run their money on every platform:
- every expense, petty-cash slip, purchase bill and payment is tagged to a project and a cost head, against a budget per project per cost head, with over-budget and over-cap flags
- material requests produce purchase orders and goods received notes; vendor bills are matched to them, paid through the verification flow and aged
- the client side has billing milestones, GST sales invoices (tax invoice, proforma, credit note), receipts, balance due and a public read-only invoice link
- ledgers (PDF and Excel) for vendors, contractors, workers, clients and projects

**Architecture:**
- Same model as Stages 1–4: every table is firm-scoped, reads go through RLS, writes go through `security definer` RPCs with `set search_path = ''`.
- **No separate purchasing flow.** A purchase order is created by Stage 3's `assign_purchase` (one PO per vendor on the request), and a GRN by Stage 3's `record_delivery` (one per PO). Bills, payments and ledgers hang off those.
- Stage 4's `payments` table gains the `vendor` party. Money out keeps one status flow: `pending → pending_verification → confirmed` (or `rejected`). Money in (client receipts) is its own table.
- **Spend is computed, never typed:**
  - approved expenses
  - purchase bills
  - labour cost from attendance days and chowk entries
  - contractor requests
- GST amounts are computed in SQL when an invoice is saved. The app mirrors the same arithmetic only for the live preview.

**Tech Stack:** the Stage 1–4 stack. `pdf` makes the invoice, receipt and ledger PDFs; the Stage 3 `writeXlsx` makes the ledger Excel. No new packages.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md` §6.7 (finance), §6.8 (GST sales invoices), §6.9 (vendors), and §6.4 (health from budget use; variations can be billed). The Global Constraints of Stages 1–4 apply.

**Branch:** `stage-5-money`, cut from `main`.

## Global Constraints

- Everything in the Stage 1–4 Global Constraints applies:
  - RLS on every table
  - RPCs granted explicitly to `authenticated` (and the one public RPC to `anon`)
  - `assert_firm_writable` on every write
  - money in `bigint` paise
  - every UI string in `app_en.arb`
  - repositories watch `signedInScopeProvider`
  - lists use `order(..., ascending: true)` unless newest-first is meant
- **Enum values added with `alter type … add value` go in a migration file of their own (`…0001`).** Postgres can't use a new value inside the transaction that adds it.
- **Financial year:** 1 April to 31 March, by the IST date (`public.ist_date`). The label is `2026-27`.
- **Document numbers:**
  - Format `{PREFIX}/{FY}/{0001}`. The prefixes are `INV` (tax invoice), `PI` (proforma), `CN` (credit note) and `RC` (receipt).
  - Each kind has its own series per firm per FY.
  - A number is given only when the document is issued, so drafts never leave gaps.
  - PO and GRN numbers are per firm: `PO-0001` and `GRN-0001`, like Stage 3's `MR-0001`.
- **GST arithmetic** (the SQL is the source of truth):
  - Line taxable = `round(qty × rate_paise)`.
  - Intra-state (place of supply = firm `state_code`): CGST = SGST = `round(taxable × rate / 200)` each.
  - Inter-state: IGST = `round(taxable × rate / 100)`.
  - Totals are sums of the lines.
  - `round_off = round(pre / 100) × 100 − pre`, where `pre` = taxable + all tax. Total = `pre + round_off`.
  - `round()` is half away from zero, which is Postgres `round(numeric)`.
- **Allowed GST rates:** `0, 0.25, 3, 5, 12, 18, 28, 40`. The default for a new line is **18**.
- **Amount in words**, Indian system: "Rupees One Lakh Eighteen Thousand Only"; with paise, "… and Fifty Paise Only".
- **PDF money:** reads "Rs." (Stage 3 note: the built-in PDF fonts have no ₹ sign).

**Permissions** (new keys, with default roles; admin holds all):

| Key | Description | Default roles |
|---|---|---|
| `accounts.manage` | Purchase bills, vendor payments, invoices, receipts and petty cash | `{accountant}` |
| `expenses.submit` | Record expenses and petty-cash slips | `{project_manager, designer, purchase_manager, site_engineer, accountant}` |
| `budgets.manage` | Cost heads, project budgets and billing milestones | `{project_manager, accountant}` |

- Approving an expense needs `approvals.approve` (Stage 1).
- `mark_payment_paid`, `confirm_payment` and `reject_payment` need `accounts.manage` for vendor payments and `payroll.manage` for the others. The "not the person who marked it paid, unless admin" rule stays.
- **Reading:**
  - `can_view_accounts(firm)` = `money.view` or `accounts.manage`. This covers bills, vendor payments, invoices, receipts, milestones, ledgers and ageing.
  - POs and GRNs are also readable with `materials.buy`.
  - Budgets and spend are also readable with `budgets.manage` or `expenses.view`.
  - Expenses: the submitter, `expenses.view`, `approvals.approve` or `accounts.manage`.
  - Vendor bank details: `can_view_accounts` only.

**New error codes**, each with an arb message:
- `firm_profile_incomplete`: "Add the firm's GSTIN, state and address in Firm settings first."
- `invoice_locked`: "An issued invoice can't be edited. Cancel it or raise a credit note."
- `over_allocated`: "That is more than what's due."
- `duplicate_bill`: "This vendor's bill number is already entered."

**Storage:**
- `project-files` bucket:
  - `{firm}/expenses/{expense_id}/{n}.jpg`: write by the submitter before the expense is recorded (the id is client-made); read by whoever can read the expense.
  - `{firm}/bills/{bill_id}/{n}.jpg`: write and read for `accounts.manage` or `materials.buy`.
  - `{firm}/vendors/{vendor_id}/{uuid}.{ext}`: write `catalog.manage` or `accounts.manage`; read `can_view_accounts` or `materials.buy`.
- **New public bucket** `firm-public`, holding `{firm}/logo.png`. Anyone can read it (it appears on public invoices); only `firm.settings` can write it.

**Routes:**
- `/money?tab=expenses|purchases|vendors|invoices`: tabs shown by permission.
- `/money/invoice/:id`: invoice editor and view.
- `/ledger/:kind/:id`: kinds `vendor`, `contractor`, `worker`, `client` (= project id), `project`.
- `/settings/firm`: the firm's billing profile.
- `/i/:token`: the public invoice, **no sign-in**.
- The project page gains a **Money** tab.
- **Money** nav item after Labour, for core members holding any of `money.view`, `accounts.manage`, `expenses.submit`, `budgets.manage` or `approvals.approve`.

## Calls made in this plan (the owner can override)

- **Purchase orders come only from material requests.** There is no free-standing PO screen. A purchase manager raises a request; a store purchase is a request for a store.
  - Lines with no vendor get no PO: they are cash buys, entered as an expense.
- **One GRN per PO.** A part delivery already becomes a new request in Stage 3, which then gets its own PO and GRN.
- **Bills without a PO** (services, transport) are allowed: a vendor, project, cost head and lines.
- **"Daily check for GST purchases with no bill"** is computed on read: a PO whose request says `bill_type = 'gst'`, delivered more than 24 h ago, with no purchase bill. It shows on Home and the Purchases tab. There is no cron job; the result is the same.
- **Payments carry project and cost head through what they pay** (a bill, a contractor request, a day's wage), not through columns of their own. A vendor advance has an optional `project_id`.
- **Labour cost** of a project = day pay of attendance days at that project (Stage 4 `day_units × day_rate_paise`) + chowk entries there. It goes under the `labour` cost head. Approved contractor requests go under `contractor`.
- **Alerts** stay as Home cards. Push notifications come in Stage 6.
- **Client receipts** are recorded and can be cancelled with a reason. They have no verification step (money in, not out).
- **Tax invoices need the firm's GSTIN and state.** A firm without a GSTIN can still raise proformas and receipts.
- **Project health** (Stage 2) now also looks at budget use. Spend over the project budget is red; over 90 % is amber. The worse of schedule and budget wins.
- **Tally export** is Stage 7, and the **client portal view** of invoices is Stage 7.

## Review Focus

1. **Rounding.** Lines with odd paise give CGST = SGST exactly. Totals equal the sum of the lines. The round-off is within ±50 paise. Example: 3 × ₹333.33 at 18 %. Expected:
   - taxable 99999
   - CGST 9000 and SGST 9000
   - pre 117999, round-off +1, total 118000

   Test: Task 7 SQL and Task 10 `gst_test`.
2. **Numbering.** Two invoices issued one after the other get 0001 and 0002. A deleted draft leaves no gap. An invoice issued on 31 Mar 23:00 IST is in 2025-26; one on 1 Apr 00:30 IST is in 2026-27 and starts again at 0001. Test: Task 7.
3. **Over-allocation.**
   - Allocating more than a bill's outstanding or an invoice's balance gives `over_allocated`.
   - A rejected vendor payment frees its allocation.
   - A cancelled receipt frees its allocation.

   Test: Task 5 and Task 8.
4. **Visibility.**
   - A site engineer sees only their own expenses, and no bills, invoices or bank details.
   - Another firm sees nothing.
   - `public_invoice` returns only invoice fields, and only for an issued invoice. An unknown, reset or cancelled token gives null.

   Test: Task 1 and Task 7.
5. **Changes after a lock.**
   - Editing an issued invoice gives `invoice_locked`.
   - A bill or vendor payment dated on or before a vendor settlement gives `period_settled`.
   - An approved expense can't be edited.

   Test: Task 3, Task 5 and Task 7.

---

## File Structure

```
supabase/migrations/20261205000001_money_enums.sql      # alter type … add value (payment_party, payment_kind)
  …0002_money_schema.sql     # enums, tables, firm/vendor columns, permissions, cost-head seeding, helpers, RLS, storage
  …0003_setup.sql            # firm profile, cost heads, budgets, vendor master + bank + files
  …0004_expenses.sql         # expenses, petty cash, approvals, flags
  …0005_purchases.sql        # POs and GRNs (assign_purchase / record_delivery hooks)
  …0006_bills.sql            # purchase bills, vendor payments, allocations, queue, ageing, settlements, missing GST bills
  …0007_spend.sql            # project_spend, budget flags, project_health, money_alerts
  …0008_invoices.sql         # sales invoices, numbering, GST maths, issue/cancel, credit notes, public link
  …0009_client.sql           # milestones, receipts, allocations, client summary
  …0010_ledgers.sql          # ledger() for every party kind
supabase/tests/database/030_money_rls … 038_ledgers (.test.sql)
app/lib/features/accounts/
  models/  accounts.dart
  data/    accounts_repository.dart
  logic/   gst.dart  amount_words.dart  invoice_pdf.dart  ledger_export.dart
  state/   accounts_providers.dart
  ui/      money_hub_page.dart expenses_tab.dart expense_sheet.dart purchases_tab.dart bill_sheet.dart
           vendors_tab.dart vendor_sheet.dart invoices_tab.dart invoice_page.dart receipt_sheet.dart
           project_money_tab.dart ledger_page.dart firm_profile_page.dart public_invoice_page.dart money_labels.dart
app/test/features/accounts/… and test/helpers/fake_accounts_repository.dart
```

---

### Task 0: Branch and ledger
- [ ] `git checkout -b stage-5-money main`. Run `sdd-workspace` on this plan.
- [ ] Baseline: `npx supabase db reset && npx supabase test db` and `cd app; flutter analyze; flutter test`. Expected: PASS (511 checks in 30 files / 189 tests).
- [ ] Commit the plan: `docs: stage 5 plan`.

### Task 1: Schema, visibility, RLS, storage

**Files:** `…0001_money_enums.sql`, `…0002_money_schema.sql`, `030_money_rls.test.sql`

**`…0001`:**
- `alter type public.payment_party add value 'vendor';`
- `alter type public.payment_kind add value 'vendor_bill'; … add value 'vendor_advance';`

**New enums:**

| Enum | Values |
|---|---|
| `expense_status` | `submitted, approved, rejected` |
| `po_status` | `open, received, cancelled` |
| `invoice_kind` | `tax_invoice, proforma, credit_note` |
| `invoice_status` | `draft, issued, cancelled` |
| `petty_move_kind` | `topup, return` |

**Changed tables:**
- `firms` gains: `legal_name`, `address`, `phone`, `email`, `bank_name`, `bank_account`, `bank_ifsc`, `upi_id`, `logo_path`, `invoice_terms`, and `expense_cap_paise bigint null` (≥ 0).
- `vendors` gains: `contact_name`, `email`, `address`, `state_code` (`^[0-9]{2}$`), `credit_days int default 0` (0..365), `rating smallint null` (1..5), `active bool default true`, `notes`.
- `payments` gains:
  - `vendor_id uuid null → vendors`
  - a check rewritten so that `party = 'vendor'` ⇔ `vendor_id` is set, and worker, contractor and chowk are null
  - an index `(vendor_id)`

**New tables** (all have `id uuid pk` unless stated, `firm_id`, and `created_at`/`created_by` where they're written by people):

| Table | Columns |
|---|---|
| `cost_heads` | `name 2..60`, `system_key text null` (`material`, `labour` or `contractor`; unique per firm when set), `position int`, `active bool`; unique `(firm_id, lower(name))` |
| `project_budgets` | `project_id`, `cost_head_id`, `amount_paise ≥ 0`; pk `(project_id, cost_head_id)` |
| `vendor_bank_details` | pk `vendor_id`, `bank_name`, `account_no`, `ifsc` (`^[A-Z]{4}0[A-Z0-9]{6}$`), `upi_id` |
| `vendor_files` | `vendor_id → cascade`, `path`, `name`, `mime` |
| `expenses` | `id` (client UUID, no default), `project_id not null`, `cost_head_id not null`, `amount_paise > 0`, `spent_on date`, `description 1..300`, `vendor_id null`, `petty_cash bool`, `photo_paths text[]`, `status`, `submitted_by`, `decided_by`, `decided_at`, `reject_reason`, `over_budget bool`, `over_cap bool` |
| `petty_cash_moves` | `user_id`, `kind petty_move_kind`, `amount_paise > 0`, `on_date`, `note` |
| `purchase_orders` | `number int` (unique per firm), `request_id → material_requests`, `vendor_id`, `project_id null`, `store_id null`, `status po_status`; unique `(request_id, vendor_id)` |
| `purchase_order_lines` | `po_id → cascade`, `request_line_id` unique, `item_id`, `qty`, `rate_paise` |
| `goods_receipts` | `number int` (unique per firm), `po_id` unique, `received_on date`, `has_variance bool` |
| `goods_receipt_lines` | `grn_id → cascade`, `po_line_id`, `ordered_qty`, `received_qty`, `variance_qty` generated (`received − ordered`) |
| `purchase_bills` | `vendor_id`, `po_id null`, `project_id null`, `cost_head_id`, `bill_no 1..40`, `bill_date`, `due_date`, `bill_type` (Stage 3 enum: `gst` or `non_gst`), `vendor_gstin`, `taxable_paise`, `gst_paise`, `total_paise`, `rate_mismatch bool`, `over_budget bool`, `photo_paths text[]`, `cancelled bool default false`, `cancel_reason`; unique `(vendor_id, lower(bill_no))` |
| `purchase_bill_lines` | `bill_id → cascade`, `position`, `po_line_id null`, `description`, `qty > 0`, `rate_paise ≥ 0`, `gst_rate numeric(5,2)`, `taxable_paise`, `gst_paise` |
| `vendor_payment_allocations` | `payment_id → payments cascade`, `bill_id`, `amount_paise > 0`; pk `(payment_id, bill_id)` |
| `vendor_settlements` | `vendor_id`, `up_to date`, `balance_paise`, `written_off bool`, `reason` |
| `doc_counters` | pk `(firm_id, prefix, fy)`, `last_no int` |
| `sales_invoices` | `kind`, `status`, `project_id not null`, `number text null`, `fy text null`, `issue_date`, `due_date null`, `client_name`, `client_gstin null`, `client_address`, `place_of_supply text` (`^[0-9]{2}$`), `intra_state bool`, `original_invoice_id null` (credit notes only), `taxable_paise`, `cgst_paise`, `sgst_paise`, `igst_paise`, `round_off_paise`, `total_paise`, `public_token text unique null`, `notes`, `cancel_reason`, `issued_by`, `issued_at` |
| `sales_invoice_lines` | `invoice_id → cascade`, `position`, `description 1..300`, `hsn_sac`, `qty > 0`, `unit`, `rate_paise ≥ 0`, `gst_rate`, `taxable_paise`, `tax_paise`, `variation_id null`, `milestone_id null` |
| `billing_milestones` | `project_id`, `position`, `name 1..120`, `amount_paise > 0`, `due_date null`, `activity_id null`, `invoice_id null` |
| `client_receipts` | `project_id`, `number text`, `fy`, `received_on`, `amount_paise > 0`, `mode pay_mode`, `reference`, `note`, `cancelled bool`, `cancel_reason` |
| `receipt_allocations` | `receipt_id → cascade`, `invoice_id`, `amount_paise > 0`; pk `(receipt_id, invoice_id)` |

**Permissions:** insert the 3 keys above into `permission_catalog`.

**Cost-head seeding:**
- Trigger `seed_cost_heads` after insert on `firms`, and a one-off insert for existing firms.
- Heads, in this order: Material (`material`), Labour (`labour`), Contractor (`contractor`), Transport, Machinery, Site expenses, Design & consultancy, Office & admin.

**Helpers** (`stable security definer`, granted):
- `can_view_accounts(p_firm uuid) returns boolean`
- `can_view_spend(p_firm uuid) returns boolean`
- `can_view_expense(p_expense uuid) returns boolean`
- `fy_of(p_date date) returns text`: `'2026-27'` for 2026-04-01 … 2027-03-31

**Read policies:**

| Table | Policy |
|---|---|
| `cost_heads` | firm member |
| `project_budgets` | `can_view_spend` and `can_view_project` |
| `vendor_bank_details` | `can_view_accounts` |
| `vendor_files` | `can_view_accounts` or `materials.buy` |
| `expenses` | `can_view_expense` |
| `petty_cash_moves` | own rows, or `accounts.manage` |
| `purchase_orders`, its lines, `goods_receipts`, its lines | `can_view_accounts` or `materials.buy` |
| `purchase_bills`, its lines | `can_view_accounts` or `materials.buy` (purchase managers enter bills) |
| `vendor_payment_allocations`, `vendor_settlements` | `can_view_accounts` |
| `sales_invoices`, its lines, `billing_milestones`, `client_receipts`, `receipt_allocations` | `can_view_accounts` |
| `doc_counters` | no policy (RPCs only) |

- The Stage 4 `payments` select policy gains: vendor rows need `can_view_accounts`.

**Storage:**
- Add branches `expenses`, `bills` and `vendors` to `can_access_project_file`, as listed in Global Constraints.
- Create bucket `firm-public` (`public = true`, 1 MB, `image/png` and `image/jpeg`), with an insert/update/delete policy: the first path segment is a firm where the caller has `firm.settings`.

**Audit triggers** on `expenses`, `purchase_bills`, `sales_invoices`, `client_receipts`, `project_budgets` and `vendor_settlements`.

- [ ] **Step 1: Write `030_money_rls.test.sql`.**
  - `001_rls_guard` still passes: RLS is on every new table.
  - Asha (admin) and Ac (accountant) see a seeded bill, invoice and bank row.
  - Sunil (site engineer) sees his own expense, not Ravi's, and 0 rows in `purchase_bills`, `sales_invoices` and `vendor_bank_details`.
  - A second firm's admin sees 0 rows of each.
  - `fy_of('2027-03-31') = '2026-27'` and `fy_of('2027-04-01') = '2027-28'`.
  - A new firm has 8 cost heads, three of them with a `system_key`.
  - Storage: Sunil can write `{firm}/expenses/{new uuid}/0.jpg`, and Ravi can't read it before Sunil's expense exists.
- [ ] **Step 2:** Run `npx supabase db reset && npx supabase test db`. Expected: FAIL in 030 only.
- [ ] **Step 3:** Write both migrations.
- [ ] **Step 4:** Run again. Expected: PASS, guard tests 001 and 007 included.
- [ ] **Step 5:** Commit `feat(db): money schema, visibility and storage`.

### Task 2: Firm profile, cost heads, budgets, vendor master

**Files:** `…0003_setup.sql`, `031_money_setup.test.sql`

| RPC | Rule |
|---|---|
| `update_firm_profile(p_firm uuid, p jsonb) returns void` | `firm.settings`. Keys: `legal_name`, `address`, `phone`, `email`, `gstin`, `state_code`, `bank_name`, `bank_account`, `bank_ifsc`, `upi_id`, `logo_path`, `invoice_terms`, `expense_cap_paise`. Validates the GSTIN with Stage 1 `is_valid_gstin`; when both are set, the state code must equal the GSTIN's first 2 digits, else `invalid_gstin`. |
| `get_firm_profile(p_firm uuid) returns jsonb` | Any firm member. Bank fields only when `can_view_accounts`. |
| `upsert_cost_head(p_firm uuid, p jsonb) returns uuid` | `budgets.manage`. Keys: `id?`, `name`, `position`, `active`. A head with a `system_key` can be renamed but not deactivated (`invalid_input`). |
| `set_project_budgets(p_project uuid, p_rows jsonb) returns void` | `budgets.manage` and `can_view_project`. `p_rows` = `{cost_head_id: amount_paise}`; replaces the project's rows; 0 deletes the row. |
| `upsert_vendor(p_firm uuid, p_vendor jsonb) returns uuid` | Redefined. Stage 3 keys plus the new columns; `catalog.manage`, `materials.buy` or `accounts.manage`. |
| `set_vendor_bank(p_vendor uuid, p jsonb) returns void` | `accounts.manage`. Keys `bank_name`, `account_no`, `ifsc`, `upi_id`; IFSC uppercased and validated, else `invalid_input`. |
| `add_vendor_file(p_vendor uuid, p_path text, p_name text, p_mime text) returns uuid` | Same rights as the storage write; the path must exist under `{firm}/vendors/{vendor}/`. |
| `list_vendors(p_firm uuid) returns table(id, name, phone, gstin, state_code, credit_days, rating, active, outstanding_paise)` | `outstanding_paise` is null unless `can_view_accounts` (filled in Task 5; here 0). |

- [ ] **Step 1: Write `031_money_setup.test.sql`.**
  - Asha sets the profile with GSTIN `27AAPFU0939F1ZV` and state `27`: OK.
  - With state `29`: `invalid_gstin`.
  - The accountant reading the profile sees `bank_account`; Sunil sees it null.
  - Ravi (project manager) sets Sharma's budgets `{Material: 10000000, Site expenses: 500000}`: 2 rows. Sending Material 0 leaves 1 row.
  - Deactivating the Labour head gives `invalid_input`.
  - `set_vendor_bank` with IFSC `hdfc0001234` stores `HDFC0001234`. As Priya (purchase manager): `not_authorized`.
  - `upsert_vendor` with `credit_days 30` and `rating 4` round-trips.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run it. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): firm profile, cost heads, budgets and vendor master`.

### Task 3: Expenses and petty cash

**Files:** `…0004_expenses.sql`, `032_expenses.test.sql`

| RPC | Rule |
|---|---|
| `record_expense(p jsonb) returns uuid` | `expenses.submit` and `can_view_project`. Keys: `id` (client UUID), `project_id`, `cost_head_id`, `amount_paise`, `spent_on`, `description`, `vendor_id?`, `petty_cash`, `photo_paths`. Details below. |
| `update_expense(p jsonb) returns void` | The submitter, while `submitted`; same checks. Otherwise `invalid_state`. |
| `decide_expense(p_expense uuid, p_approve boolean, p_reason text) returns void` | `approvals.approve`, not on one's own expense unless admin (`not_authorized`). A reason is required to reject. Sets `decided_by` and `decided_at`. |
| `add_petty_cash(p_firm uuid, p_user uuid, p_kind petty_move_kind, p_amount bigint, p_on date, p_note text) returns uuid` | `accounts.manage`. `p_user` must be an active member. |
| `petty_cash_balance(p_firm uuid, p_user uuid) returns bigint` | Self or `accounts.manage`. Top-ups − returns − petty-cash expenses not rejected. |
| `list_expenses(p_firm uuid, p_filter text) returns setof jsonb` | Filters: `mine`, `to_approve` (submitted, not own), `all`. Rows carry project, head, submitter names and both flags; ordered by `spent_on desc`. |

`record_expense` details:
- **Repeat calls:** a repeat with the same id returns it.
- **Photos:**
  - A petty-cash expense needs at least one photo.
  - Every path must exist under `{firm}/expenses/{id}/`, else `invalid_input`.
- **Dates:** `spent_on` must not be in the future or more than 90 days old, else `invalid_time`.
- **Flags:**
  - `over_cap = amount > firm.expense_cap_paise` (when the cap is set).
  - `over_budget` comes from `head_over_budget(project, head, amount)`, defined in Task 6. Here, add a stub returning false; Task 6 replaces it.

- [ ] **Step 1: Write `032_expenses.test.sql`.**
  - Sunil records a ₹600 petty-cash expense with a stored photo: `submitted`. The same call again returns the same id, and there is 1 row.
  - Petty cash with no photo, or with a photo outside the folder: `invalid_input`.
  - `spent_on` tomorrow: `invalid_time`.
  - With the cap set to ₹500, the expense has `over_cap = true`.
  - Sunil approving his own: `not_authorized`. Ravi approves: `approved`.
  - Sunil's `update_expense` after approval: `invalid_state`.
  - Rejecting without a reason: `invalid_input`.
  - The accountant tops up Sunil by ₹2,000. `petty_cash_balance` = 140000; after a rejected ₹300 slip it is still 140000.
  - `list_expenses(…, 'to_approve')` as Ravi lists Sunil's submitted expense and not Ravi's own.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run it. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): expenses, petty cash and approvals`.

### Task 4: Purchase orders and goods received notes

**Files:** `…0005_purchases.sql`, `033_purchases.test.sql`

**Interfaces:**
- Consumes: Stage 3 `assign_purchase(p_request_id, p_rider_id, p_line_vendors)` and `record_delivery(p_request_id, p_lines)`. Both are redefined here with the same signatures and behaviour, plus the PO/GRN side effects.
- Produces: `purchase_orders`, `goods_receipts`, and `next_doc_number(p_firm uuid, p_table text) returns int` (internal, locks the firm row; used for PO and GRN numbers).

**`assign_purchase`** (redefined, with its existing checks kept):
- After setting the line vendors, it creates one `purchase_orders` row per distinct vendor on the request (`open`). Its lines copy each line's `item_id`, `qty` and `rate_paise`.
- Lines with no vendor get no PO.

**`record_delivery`** (redefined, with its existing body kept):
- For each PO of the request, it inserts a `goods_receipts` row (`received_on` = IST today), plus a GRN line per PO line with `received_qty` = the line's `delivered_qty`.
- `has_variance = true` when any line's received quantity differs from what was ordered.
- The PO becomes `received`.

**`cancel_request`** (redefined): its open POs become `cancelled`.

**Reads:**
- `list_purchase_orders(p_firm uuid, p_filter text) returns setof jsonb`. Filters: `open`, `received`, `unbilled` (received, with no bill that isn't cancelled), `all`. Each row carries the number, vendor, location name, MR number, total (Σ qty × rate), GRN number and `has_variance`.
- `get_purchase_order(p_po uuid) returns jsonb`: header, lines, GRN lines and bills.

- [ ] **Step 1: Write `033_purchases.test.sql`.** Request MR with cement 50 @ ₹420 (vendor A) and TMT 200 @ ₹68 (vendor B).
  - `assign_purchase` gives 2 POs, numbered 1 and 2.
  - `record_delivery` with cement 30 and TMT 200 gives 2 GRNs:
    - cement's GRN has `variance_qty = -20` and `has_variance = true`
    - TMT's has `has_variance = false`
    - both POs are `received`
  - The balance draft MR-0002 has no PO until it's assigned.
  - Cancelling a request with an open PO makes the PO `cancelled`.
  - A line with no vendor makes no PO.
  - Sunil sees 0 POs; Priya sees 2.
  - Stage 3's `018_material_requests` and `019_stock` still pass.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): purchase orders and goods received notes`.

### Task 5: Purchase bills, vendor payments, queue, ageing, settlements

**Files:** `…0006_bills.sql`, `034_vendor_bills.test.sql`

| RPC | Rule |
|---|---|
| `record_purchase_bill(p jsonb) returns uuid` | `accounts.manage` or `materials.buy`. Details below. |
| `cancel_purchase_bill(p_bill uuid, p_reason text) returns void` | `accounts.manage`, and only with no allocations (`invalid_state`). |
| `create_vendor_payment(p_vendor uuid, p_amount bigint, p_allocations jsonb, p_project uuid, p_note text) returns uuid` | `accounts.manage`. Details below. |
| `mark_payment_paid`, `confirm_payment`, `reject_payment` | Redefined: the permission key comes from `payment_manage_key(party)` (`accounts.manage` for `vendor`, `payroll.manage` otherwise). Rejecting deletes the payment's allocations. Stage 4 behaviour is otherwise unchanged. |
| `list_payments(p_firm, p_filter)` | Redefined to return only `party <> 'vendor'` (it's the labour tab). |
| `list_vendor_payments(p_firm uuid, p_filter text) returns setof jsonb` | Same filters as Stage 4: `all`, `to_pay`, `to_confirm`. |
| `bill_outstanding(p_bill uuid) returns bigint` | Total − allocations of payments not rejected. |
| `vendor_payment_queue(p_firm uuid) returns table(bill_id, vendor_id, vendor_name, bill_no, bill_date, due_date, days_overdue int, outstanding_paise)` | Bills not cancelled with outstanding > 0, ordered by `due_date, bill_date`. |
| `vendor_ageing(p_firm uuid) returns table(vendor_id, vendor_name, not_due, d1_30, d31_60, d61_90, d90_plus, advance_paise, outstanding_paise)` | Buckets by days past `due_date` at IST today. `advance_paise` = unallocated amounts of vendor payments not rejected. |
| `settle_vendor(p_vendor uuid, p_up_to date, p_write_off boolean, p_reason text) returns uuid` | `accounts.manage`. Write-off is admin only and needs a reason. The balance is outstanding − advance up to the date. |
| `missing_gst_bills(p_firm uuid) returns table(po_id, po_number, vendor_name, request_number, delivered_at)` | `can_view_accounts` or `materials.buy`. Definition in "Calls made". |

`record_purchase_bill` details:
- **Keys:** `id` (client UUID), `vendor_id`, `po_id?`, `project_id?`, `cost_head_id`, `bill_no`, `bill_date`, `bill_type`, `photo_paths`, and `lines` `[{po_line_id?, description, qty, rate_paise, gst_rate}]`.
- **Project:** with a PO, the project comes from the PO; a store PO gives null.
- **Amounts:**
  - `due_date = bill_date + vendor.credit_days`.
  - Line `taxable = round(qty × rate)`.
  - Line `gst = round(taxable × gst_rate / 100)`, or 0 when the bill type is `non_gst`.
- **Flags:**
  - `rate_mismatch` when any line's `rate_paise` differs from its PO line's rate.
  - `over_budget` from `head_over_budget` (Task 6).
- **Errors:**
  - same vendor and same `bill_no` (case-insensitive): `duplicate_bill`
  - a `po_line_id` not on that PO: `invalid_input`
  - a bill dated on or before the vendor's last settlement: `period_settled`
  - a GST rate not in the allowed list: `invalid_input`

`create_vendor_payment` details:
- `p_allocations` = `{bill_id: amount_paise}`.
- Each bill must be the vendor's, and each amount ≤ `bill_outstanding`; the sum must be ≤ `p_amount`. Otherwise `over_allocated`.
- Creates a `payments` row: `party vendor`, `kind = vendor_bill` (or `vendor_advance` when allocations are empty), `status pending`.
- Today on or before the vendor's settlement: `period_settled`.

- [ ] **Step 1: Write `034_vendor_bills.test.sql`.** Use the Task 4 fixture, with vendor A on `credit_days 30`.
  - The accountant records bill A-17 against PO-0001: cement 30 @ ₹430, GST 18 %. Expected:
    - `rate_mismatch = true`
    - taxable 1290000, GST 232200, total 1522200
    - `due_date = bill_date + 30`
  - The same `bill_no` in other case (`a-17`): `duplicate_bill`.
  - A payment of ₹10,000 allocated ₹10,000: `bill_outstanding` = 512200.
  - Allocating 600000 more: `over_allocated`.
  - The accountant marks it paid. The accountant's own confirm: `not_authorized`. Asha's confirm: `confirmed`.
  - Another payment, rejected: its allocation is gone.
  - `vendor_payment_queue` lists A-17 with outstanding 512200.
  - With the bill date 45 days ago, `vendor_ageing` puts 512200 in `d1_30`.
  - A ₹5,000 advance payment with no allocations: `advance_paise` = 500000.
  - `settle_vendor` up to today, then a bill dated today: `period_settled`.
  - `missing_gst_bills`: after setting `bill_type = 'gst'` on the MR and backdating `delivered_at` by 2 days, PO-0002 (no bill) is listed and PO-0001 is not.
  - Stage 4's `026_pay` and `029_stage4_review_fixes` still pass.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): purchase bills, vendor payments, ageing and settlements`.

### Task 6: Spend, budgets, health, alerts

**Files:** `…0007_spend.sql`, `035_spend.test.sql`

| Function | Rule |
|---|---|
| `head_spent(p_project uuid, p_head uuid) returns bigint` | Internal. Approved expenses of the head + bills not cancelled of the head; plus, if the head's key is `labour`, labour cost (below); plus, if `contractor`, contractor-request payments for the project with status in `pending`, `pending_verification` or `confirmed`. |
| `project_labour_cost(p_project uuid) returns bigint` | Internal. Σ over the project's worker attendance days of `round(day_units × day_rate_paise)` (Stage 4 helpers) + Σ chowk `amount_paise` at the project. |
| `head_over_budget(p_project uuid, p_head uuid, p_extra bigint) returns boolean` | Internal. A budget row exists and `head_spent + p_extra > amount`. Replaces the Task 3 stub. Called by `record_expense` (on the amount), `decide_expense` (recomputes when approving, with `p_extra` 0) and `record_purchase_bill` (on the total). |
| `project_spend(p_project uuid) returns table(cost_head_id, name, system_key, budget_paise, spent_paise, committed_paise, over boolean)` | `can_view_spend` and `can_view_project`. Every active head. `committed` (material head only) = Σ lines of the project's POs that aren't cancelled and have no bill. |
| `project_health(p_project uuid, p_today date)` | Redefined: the worse of the Stage 2 schedule result and the budget result. Budget: red if Σ spent > `projects.budget_paise`, amber if > 90 %. |
| `money_alerts(p_firm uuid) returns jsonb` | Keys, each counted only when the caller may see it: `expenses_to_approve`, `over_budget` (project × head pairs over), `bills_due_7d`, `bills_overdue`, `missing_gst_bills`, `payments_to_confirm` (vendor, not marked by the caller), `invoices_overdue` (issued tax invoices past `due_date` with a balance; from Task 8, 0 until then). |

- [ ] **Step 1: Write `035_spend.test.sql`.** Sharma has a budget of Site expenses ₹5,000 and Material ₹10,000. Add 2 present days for a ₹700/day worker and 1 chowk entry of ₹1,800.
  - An approved ₹6,000 expense gives `over = true` for Site expenses, and that expense has `over_budget = true`.
  - The ₹15,222 bill gives Material spent 1522200 and `over = true`.
  - Labour spent = 140000 + 180000.
  - An unbilled PO line 200 × ₹68 gives Material `committed_paise` = 1360000.
  - With `projects.budget_paise` below the total spent, `project_health` = `red`.
  - `money_alerts` as Asha: `over_budget = 2` and `expenses_to_approve` = the count. As Sunil: `over_budget` is 0, because he can't see spend.
  - Stage 2's `010_projects` still passes, since the health of projects with no budget is unchanged.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): project spend against budgets, budget health and money alerts`.

### Task 7: GST sales invoices

**Files:** `…0008_invoices.sql`, `036_invoices.test.sql`

**Shared rules:**
- Every RPC needs `accounts.manage`. Reads use `can_view_accounts`.
- The internal `invoice_totals(p_invoice uuid)` recomputes line and header amounts with the GST arithmetic in Global Constraints. It runs after every line change and at issue (the firm's state can change between draft and issue).

| RPC | Rule |
|---|---|
| `save_invoice_draft(p jsonb) returns uuid` | Details below. |
| `delete_invoice_draft(p_invoice uuid) returns void` | Drafts only. |
| `issue_invoice(p_invoice uuid, p_issue_date date) returns text` | Details below. Returns the number. |
| `cancel_invoice(p_invoice uuid, p_reason text) returns void` | Issued only; a reason is required; refused with allocations or credit notes against it (`invalid_state`). Clears `public_token`. |
| `reset_invoice_link(p_invoice uuid) returns text` | Issued only; a new token. |
| `get_invoice(p_invoice uuid) returns jsonb` | Header, lines, firm profile snapshot, `balance_paise` (Task 8), and `amount_words` left to the app. |
| `list_invoices(p_firm uuid, p_project uuid, p_filter text) returns setof jsonb` | `p_project` null means all projects. Filters: `draft`, `issued`, `unpaid`, `all`. |
| `public_invoice(p_token text) returns jsonb` | **Granted to `anon` and `authenticated`.** Details below. |

`save_invoice_draft` details:
- **Keys:** `id?`, `project_id`, `kind`, `client_name`, `client_gstin?`, `client_address`, `place_of_supply`, `due_date?`, `notes`, `original_invoice_id?`, and `lines` `[{description, hsn_sac, qty, unit, rate_paise, gst_rate, variation_id?, milestone_id?}]`.
- Defaults come from the project: `client_name` and `client_address` (from the site address).
- Editing an issued or cancelled invoice gives `invoice_locked`.
- **Credit notes:** `original_invoice_id` must be an issued tax invoice of the same project, and the credit note's total (recomputed) must be ≤ that invoice's balance, else `over_allocated`.
- **Variations:** a `variation_id` must be an approved variation of the project that isn't on another invoice (draft or issued), else `invalid_input`.
- **Milestones:** a `milestone_id` must be the project's and not yet invoiced.

`issue_invoice` details:
- Drafts only.
- A tax invoice or credit note needs firm `gstin`, `state_code` and `address`, else `firm_profile_incomplete`.
- Sets `intra_state = (place_of_supply = firm.state_code)`, recomputes totals, and takes the next number from `doc_counters` under a row lock, for prefix `INV`, `PI` or `CN` and `fy = fy_of(p_issue_date)`.
- Sets `public_token = encode(extensions.gen_random_bytes(16), 'hex')`, plus `issued_by` and `issued_at`.
- Marks linked milestones `invoice_id`.
- `p_issue_date` more than 7 days ahead: `invalid_time`.

`public_invoice` details:
- Null unless the token matches an `issued` invoice.
- Returns only:
  - the firm's `legal_name` (or name), address, GSTIN, state code and logo public URL path
  - the invoice's kind, number, dates, client fields, place of supply and lines
  - the totals, and `balance_paise`
- No ids, no project internals.

- [ ] **Step 1: Write `036_invoices.test.sql`.** Firm state `27`.
  - A draft for Sharma with 1 line of ₹1,00,000 at 18 % and place of supply 27: CGST 900000, SGST 900000, IGST 0, total 11800000.
  - The same with place of supply 29: IGST 1800000.
  - **Rounding (Review Focus 1):** qty 3 × 33333 paise at 18 % intra:
    - taxable 99999
    - CGST 9000, SGST 9000
    - round-off 1, total 118000
  - `issue_invoice` gives `INV/2026-27/0001`; a second gives `0002`.
  - A deleted draft in between leaves no gap.
  - Issue date 2027-03-31 gives `INV/2026-27/…`; 2027-04-01 gives `INV/2027-28/0001`.
  - A proforma gives `PI/2026-27/0001` (its own series).
  - Editing an issued invoice: `invoice_locked`.
  - Firm GSTIN removed, then issue a tax invoice: `firm_profile_incomplete`; a proforma issues.
  - Credit note: ₹11,800 against `0001` issues as `CN/2026-27/0001`; one for more than the balance: `over_allocated`.
  - An approved variation billed on 2 drafts: `invalid_input` on the second.
  - Public link:
    - `public_invoice(token)` as anon returns the number, and has no key named `id` or `project_id`
    - after `reset_invoice_link` the old token returns null
    - after `cancel_invoice` the token returns null
  - Sunil `get_invoice`: `not_authorized`. Another firm's admin: `not_authorized`.
  - `007_privileges`: `public_invoice` is the only `public` function executable by `anon`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): gst sales invoices, numbering, credit notes and public link`.

### Task 8: Milestones, receipts, client balance

**Files:** `…0009_client.sql`, `037_client_billing.test.sql`

| RPC | Rule |
|---|---|
| `set_billing_milestones(p_project uuid, p_rows jsonb) returns void` | `budgets.manage` or `accounts.manage`. `p_rows` = `[{id?, name, amount_paise, due_date?, activity_id?}]`; replaces rows that have no `invoice_id`; an invoiced milestone can't be removed or changed (`invoice_locked`). |
| `invoice_balance(p_invoice uuid) returns bigint` | Total − receipt allocations of receipts not cancelled − totals of issued credit notes against it. Proforma and cancelled invoices: 0. |
| `record_receipt(p jsonb) returns uuid` | `accounts.manage`. Keys: `id` (client UUID), `project_id`, `received_on`, `amount_paise`, `mode`, `reference`, `note`, `allocations {invoice_id: amount}`. Each invoice must be an issued tax invoice of the project with amount ≤ `invoice_balance`, and Σ ≤ amount, else `over_allocated`. Number `RC/{fy}/{n}`. |
| `cancel_receipt(p_receipt uuid, p_reason text) returns void` | `accounts.manage`; a reason is required; allocations stop counting. |
| `client_summary(p_project uuid) returns jsonb` | `can_view_accounts`. Keys: `contract_paise` (Σ milestones), `invoiced_paise` (Σ issued tax invoices − Σ issued credit notes), `received_paise` (Σ receipts not cancelled), `balance_due_paise` (invoiced − allocated received), `unallocated_paise`, and `milestones` (each with `invoiced` and `paid`, where paid means its invoice balance is 0). |

- `money_alerts.invoices_overdue` now counts for real (redefine `money_alerts` here, with every other key unchanged).

- [ ] **Step 1: Write `037_client_billing.test.sql`.**
  - Milestones "Advance 40 %" ₹4,00,000 and "Carpentry" ₹6,00,000.
  - An invoice from the milestone "Advance" (₹4,00,000 + 18 %) is issued: `client_summary.invoiced_paise` = 47200000.
  - A receipt of ₹2,00,000 allocated to it: `balance_due` = 27200000. The receipt number is `RC/2026-27/0001`.
  - Allocating ₹3,00,000 more to that invoice: `over_allocated`.
  - Cancelling the receipt: balance back to 47200000.
  - Removing the invoiced milestone: `invoice_locked`.
  - The milestone shows `paid = true` once a receipt covers it.
  - `invoices_overdue = 1` when its `due_date` is in the past and the balance is > 0.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run it. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): billing milestones, receipts and client balance`.

### Task 9: Ledgers

**Files:** `…0010_ledgers.sql`, `038_ledgers.test.sql`

`ledger(p_firm uuid, p_kind text, p_id uuid, p_from date, p_to date) returns table(on_date date, ref text, description text, debit_paise bigint, credit_paise bigint)`

- The first row is `Opening balance` on `p_from`, carrying the net of everything before `p_from` in the column it falls in.
- Rows are ordered by date, then ref.
- The app computes the running balance.

| Kind | Who may read | Credit | Debit |
|---|---|---|---|
| `vendor` | `can_view_accounts` | bills not cancelled (`ref` = bill no) | vendor payments in `pending_verification` or `confirmed` (`ref` = mode + reference) |
| `worker` | `can_see_pay_of` (Stage 4) | day pay per attendance day (`ref` = day type) | payments not rejected; settlement write-offs |
| `contractor` | `can_see_pay_of` | contractor requests that are approved, i.e. not `requested` or `rejected` | payments marked paid or confirmed |
| `client` (`p_id` = project) | `can_view_accounts` | receipts not cancelled; credit notes | issued tax invoices |
| `project` | `can_view_spend` and `can_view_project` | client receipts | approved expenses, bills, labour cost per day, chowk entries, contractor requests |

- Any other kind: `invalid_input`.
- The Stage 4 `ledgerPdf` (person sheet) keeps working. Task 11 switches its button to the generic ledger page.

- [ ] **Step 1: Write `038_ledgers.test.sql`.**
  - Vendor A from the Task 5 fixture, from the 1st of the month: credit 1522200 and debit 1000000; Σcredit − Σdebit = 522200.
  - With `p_from` after the bill, the opening row carries credit 522200.
  - Client Sharma from the Task 8 fixture: debit 47200000 and credit 20000000.
  - Worker Ramesh: 2 credit rows of 70000.
  - Ramesh (labour role) reading his own `worker` ledger: rows. Reading `vendor`: `not_authorized`.
  - Kind `foo`: `invalid_input`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS (≈ 39 files).
- [ ] **Step 5:** Commit `feat(db): ledgers for vendors, people, clients and projects`.

### Task 10: App core: models, repository, GST, words, PDFs, Excel

**Files:**
- Create: `app/lib/features/accounts/models/accounts.dart`, `data/accounts_repository.dart`, `logic/gst.dart`, `logic/amount_words.dart`, `logic/invoice_pdf.dart`, `logic/ledger_export.dart`, `state/accounts_providers.dart`, `test/helpers/fake_accounts_repository.dart`
- Modify: `core/errors/app_error.dart` (the 4 new codes), `l10n/app_en.arb`
- Test: `test/features/accounts/accounts_core_test.dart`

**Interfaces (produced):**
- **Models:**
  - enums: `ExpenseStatus`, `PoStatus`, `InvoiceKind`, `InvoiceStatus`, `PettyMoveKind`
  - `CostHead`, `BudgetLine`, `FirmProfile`, `VendorRow`, `VendorBank`, `Expense`, `PurchaseOrder`, `PoLine`, `GrnLine`, `PurchaseBill`, `BillLine`, `QueueRow`, `AgeingRow`, `Invoice`, `InvoiceLine`, `Milestone`, `ClientSummary`, `Receipt`, `LedgerRow`, `MoneyAlerts`
  - each has `fromJson`; the ones that are sent also have `toJson`
- **`AccountsRepository`:** one method per RPC above, named in lower camel case (`recordExpense`, `decideExpense`, `projectSpend`, `saveInvoiceDraft`, `issueInvoice`, `publicInvoice`, `ledger`…). It also has:
  - `uploadExpensePhoto(String firmId, String expenseId, int index, Uint8List bytes) → Future<String>`
  - `uploadBillPhoto(...)`, with the same shape
  - `uploadLogo(String firmId, Uint8List png) → Future<String>`
  - `logoUrl(String path) → String`: the public URL
- **`gst.dart`:** `InvoiceMaths computeInvoice(List<({num qty, int ratePaise, num gstRate})> lines, {required bool intraState})`. The fields are `taxable`, `cgst`, `sgst`, `igst`, `roundOff`, `total` and per-line values, using the same arithmetic as SQL. `round` is half away from zero.
- **`amount_words.dart`:** `String amountInWords(int paise)`.
- **`invoice_pdf.dart`:**
  - `Future<Uint8List> invoicePdf(AppLocalizations l10n, Invoice inv, FirmProfile firm, Uint8List? logoPng)`. Title by kind ("Tax Invoice", "Proforma Invoice", "Credit Note"); CGST/SGST columns or IGST; HSN/SAC; round-off; amount in words; bank details; terms.
  - `receiptPdf(...)`
- **`ledger_export.dart`:**
  - `Future<Uint8List> ledgerExportPdf(l10n, String title, List<LedgerRow> rows)`
  - `Uint8List ledgerXlsx(l10n, String title, List<LedgerRow> rows)`, with columns Date, Ref, Description, Debit, Credit, Balance (running, debit-positive)
- **Providers:** `firmProfileProvider`, `costHeadsProvider`, `expensesProvider((firm, filter))`, `pettyBalanceProvider`, `purchaseOrdersProvider`, `billQueueProvider`, `vendorAgeingProvider`, `vendorPaymentsProvider`, `projectSpendProvider`, `invoicesProvider((firm, project?, filter))`, `invoiceProvider`, `clientSummaryProvider`, `ledgerProvider((kind, id, from, to))`, `moneyAlertsProvider`, `refreshMoney(ref)`.

- [ ] **Step 1: Write `accounts_core_test.dart`.**
  - `computeInvoice` on [3 × 33333 @ 18], intra: taxable 99999, cgst 9000, sgst 9000, roundOff 1, total 118000.
  - On [1 × 10000000 @ 18], inter: igst 1800000, total 11800000.
  - `amountInWords(11800000)` = "Rupees One Lakh Eighteen Thousand Only".
  - `amountInWords(123456789)` = "Rupees Twelve Lakh Thirty Four Thousand Five Hundred Sixty Seven and Eighty Nine Paise Only".
  - `amountInWords(0)` = "Rupees Zero Only".
  - `amountInWords(1000000000)` = "Rupees One Crore Only".
  - `ledgerXlsx` reads back through Stage 3 `readXlsx`: header row, and a balance column that ends at Σdebit − Σcredit.
  - `invoicePdf` bytes start with `%PDF`, for an intra and an inter invoice.
  - Each fake-repository method is wired: a `noSuchMethod` call records the method name.
  - `Invoice.fromJson` round-trips the `get_invoice` shape from a fixture map.
- [ ] **Step 2:** Run `flutter test test/features/accounts/accounts_core_test.dart`. Expected: FAIL (missing files).
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the test, then `flutter analyze`. Expected: PASS, no issues.
- [ ] **Step 5:** Commit `feat(app): accounts models, repository, gst maths, amount in words, invoice and ledger exports`.

### Task 11: App: Money hub (expenses, purchases, vendors)

**Files:** `ui/money_hub_page.dart`, `expenses_tab.dart`, `expense_sheet.dart`, `purchases_tab.dart`, `bill_sheet.dart`, `vendors_tab.dart`, `vendor_sheet.dart`, `ledger_page.dart`, `money_labels.dart`; router (`/money`, `/ledger/:kind/:id`); app shell nav; `labour/ui/people_tab.dart` (the Ledger button opens `/ledger/worker|contractor/:id`). Test: `test/features/accounts/money_hub_test.dart`.

**Expenses tab:**
- Filter chips: Mine, To approve, All (by permission).
- The petty-cash balance card shows for anyone with top-ups.
- An "Add expense" FAB opens `ExpenseSheet`:
  - fields: project, cost head, amount, date (picker, default today, max today), description, optional vendor, petty-cash switch, photos
  - camera or gallery; at least 1 photo when petty cash is on
- The sheet makes the expense id (UUID), uploads the photos to `{firm}/expenses/{id}/{i}.jpg`, then calls `recordExpense`.
- Rows show red "Over budget" and "Over cap" chips. Approve and Reject (with a reason dialog) show for approvers.

**Purchases tab:**
- Sections:
  - "Payment queue" (`vendor_payment_queue`, overdue in red)
  - "GST bills missing" (`missing_gst_bills`)
  - "Orders" (`list_purchase_orders` with `unbilled` and `all` chips; a variance chip on GRN mismatch)
  - "Vendor payments" (Stage 4-style actions: Mark paid, with a mode, reference and **date picker**; Void; Confirm)
- "Record bill" from a PO prefills `BillSheet` with its lines and rates. A rate changed from the PO's shows an amber "Rate differs from PO" hint.
- "Pay" on queue rows opens a pay dialog: amount, and allocations prefilled with outstanding amounts.

**Vendors tab:**
- An ageing table: vendor, not due, 1–30, 31–60, 61–90, 90+, advance, outstanding.
- Tapping a vendor opens `VendorSheet`:
  - master fields, plus bank details (accounts only), files and rating stars
  - buttons: Ledger, Settle

**Ledger page:**
- Kind and id from the route, a from/to date range (default the current FY), a table with a running balance.
- PDF and Excel buttons save through the Stage 3 `pickersProvider.saveFile`.

- [ ] **Step 1: Write `money_hub_test.dart`** with the fake repository.
  - A site engineer sees only the Expenses tab.
  - The accountant sees all four tabs.
  - `ExpenseSheet` with petty cash on and no photo: Save is disabled.
  - Save calls `uploadExpensePhoto` before `recordExpense`, with the same id.
  - An approver's Reject needs a reason.
  - `BillSheet` from a PO: changing the cement rate shows "Rate differs from PO" and sends `po_line_id`.
  - The pay dialog's allocation over the outstanding: Save is disabled.
  - The ledger page shows a running balance of 522200 for the vendor fixture, and the Excel button calls `saveFile` with a name ending `.xlsx`.
  - The person sheet's Ledger button pushes `/ledger/worker/<id>`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): money hub with expenses, purchases, vendors and ledgers`.

### Task 12: App: invoices, project Money tab, firm profile, public link, Home card

**Files:** `ui/invoices_tab.dart`, `invoice_page.dart`, `receipt_sheet.dart`, `project_money_tab.dart`, `firm_profile_page.dart`, `public_invoice_page.dart`; `projects/ui/project_page.dart` (add the tab); `home/ui/home_page.dart` (`_MoneyAlertsCard`); router (`/money/invoice/:id`, `/settings/firm`, `/i/:token` outside the auth redirect); account menu entry "Firm settings" (with `firm.settings`). Test: `test/features/accounts/invoices_test.dart`.

**Invoice page:**
- Editable while a draft:
  - kind, client fields, place of supply (Indian state picker with 2-digit codes), due date
  - lines with HSN/SAC, qty, unit, rate and GST rate (dropdown of the allowed rates, default 18)
  - "Add milestone" and "Add approved variation" pickers
- A live totals panel uses `computeInvoice`. It shows CGST/SGST or IGST, depending on place of supply vs firm state.
- Issue asks for confirmation, with the date.
- Issued view: number, amount in words, and these buttons:
  - PDF (logo fetched from `logoUrl`)
  - Copy public link (`{web origin}/#/i/{token}`)
  - Reset link
  - Cancel (with a reason)
  - Credit note (opens a new draft with `original_invoice_id`)
  - Record receipt

**Project Money tab:**
- **Budget vs spent** per cost head: a bar, red when over; committed shown for Material. An Edit budgets sheet for `budgets.manage`.
- **Client:** contract, invoiced, received, balance due; the milestones list with an edit sheet; invoices; receipts.
- Buttons: New invoice, Record receipt, Client ledger, Project ledger.

**Firm profile page:** profile fields, logo upload (png/jpg ≤ 1 MB, square crop not needed), expense cap.

**Public invoice page:**
- Calls `publicInvoice(token)` with no session. It shows the invoice read-only, with the logo, and a PDF download.
- For a null result: "This invoice link is no longer valid."

**Home `_MoneyAlertsCard`:** non-zero counts from `money_alerts`, each tapping through to the matching tab or filter.

**Nav:** Money, as in Global Constraints.

- [ ] **Step 1: Write `invoices_test.dart`.**
  - The invoice page with firm state 27 and place of supply 27 shows CGST and SGST rows; changing the place of supply to 29 shows IGST.
  - Totals update as the qty changes.
  - Issue calls `issueInvoice` after the confirmation.
  - An issued invoice shows no editable fields, and "Copy public link" puts a URL containing `/#/i/` on the clipboard.
  - The public page with a null result shows the invalid-link text and needs no session (pumped with a signed-out session).
  - The project Money tab marks an over-budget head red and shows "Balance due ₹2,72,000" from a fixture.
  - The receipt sheet's allocation over the invoice balance: Save is disabled.
  - The Home money card shows "2 heads over budget" and hides zero counts.
  - The firm profile save sends `state_code` and `gstin`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): invoices, project money tab, firm profile, public invoice link and money alerts`.

### Task 13: Final review and acceptance

- [ ] Final whole-branch review: a fresh opus reviewer, with this plan's Review Focus. Then one fix pass (RED→GREEN for each Critical and Important finding).
- [ ] Acceptance on the local stack, with seed data in the style of `accept4.sql` (results in `zz_accept`; `db reset` afterwards):
  1. Asha sets the firm profile (state 27, GSTIN) and Sharma's budgets: Site expenses ₹5,000, Material ₹10,000.
  2. Sunil records a ₹6,000 petty-cash expense with a slip. Ravi approves it. Site expenses shows over budget; Asha's Home card counts it.
  3. Priya buys MR-0001 from 2 vendors: PO-0001 and PO-0002. A 30-of-50 delivery gives GRN-0001 with a variance.
  4. The accountant records bill A-17 at ₹430 against PO rate ₹420: rate mismatch, and it's due in 30 days in the queue.
  5. A vendor payment is marked paid by the accountant and confirmed by Asha. Ageing and the vendor ledger update.
  6. A tax invoice, intra-state, ₹1,00,000 at 18 %: `INV/2026-27/0001`, CGST ₹9,000 + SGST ₹9,000, total ₹1,18,000, "Rupees One Lakh Eighteen Thousand Only". With place of supply 29: IGST ₹18,000.
  7. The public link opens in a signed-out browser tab. After Reset link, the old link says the link is no longer valid.
  8. A ₹50,000 receipt gives balance due ₹68,000. A credit note for ₹11,800 gives ₹56,200.
  9. Ledger PDF and Excel for the vendor and the client, opened and checked.
  10. A GST MR delivered 2 days ago with no bill appears under "GST bills missing".
- [ ] Web run in the browser pane for steps 2, 6, 7 and 8, as each person. Windows MSIX build with the signature checked.
- [ ] Write `docs/acceptance/stage-5.md` and commit `docs: stage 5 acceptance`. Then use superpowers:finishing-a-development-branch, asking before the merge.
