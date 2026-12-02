# IPMAPP Stage 7B (BOQ, Measurement Book, running bills, Tally export) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Firms run contracts from the client's BOQ and hand their books to the accountant's Tally:
- a BOQ `.xlsx` is imported with column mapping, and its lines become project activities or sub-tasks that hold unit, quantity and rate
- Measurement Book entries record the work done per line, and change orders are recorded against lines
- contract value is compared with work done, per line and in total
- work done is billed as a running bill, which is a Stage 5 sales invoice draft
- the accountant exports Purchase, Payment, Receipt, Sales and Journal (labour wages) vouchers as TallyPrime XML, with ledger names mapped once per firm and an export log that stops double exports, plus an Excel day book

**Architecture:**
- The same model as Stages 1–7A: firm-scoped tables, RLS for reads, `security definer` RPCs for writes.
- The server builds the voucher data (`tally_vouchers`). The app renders it as Tally XML and Excel, so the format can change without a migration.
- Running bills go through the Stage 5 `save_invoice_draft`, extended with a BOQ line reference and an over-billing check.

**Tech Stack:** the Stage 1–7A stack. No new Flutter packages. XML is built as text by an in-repo writer, and Excel uses the existing `writeXlsx`.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md`:
- §6.10 (BOQ import)
- §6.16 (Tally export)
- §6.4 (variations as change orders)
- §6.8 (GST sales invoices)
- §6.2 (Designer: BOQ; Accountant: Tally export)

**Branch:** `stage-7b-boq-tally`, cut from `main` at `bb4826d`.

## Global Constraints

- **Stage 1–7A rules still apply:**
  - RLS on every table
  - RPCs granted explicitly
  - `assert_firm_writable` on every write
  - money in `bigint` paise and quantities in `numeric(12,3)`
  - every UI string in `app_en.arb`
  - repositories watch `signedInScopeProvider`
  - clients are excluded through `can_view_project` (Stage 7A)
- **New permissions** (admin holds all):

  | Key | Description | Default roles |
  |---|---|---|
  | `boq.manage` | Import BOQs, record change orders, raise running bills | `{project_manager,designer}` |
  | `boq.measure` | Record Measurement Book entries | `{project_manager,designer,site_engineer}` |

  - Tally export and ledger mapping need `accounts.manage`.
  - Running bills also need `create_invoice`'s rights (Stage 5).
- **BOQ money:** `rate_paise` and `amount_paise` are contract (sale) prices. They are visible only with `can_view_project_money(project)`; RPCs return them as null otherwise, and column grants hide them on the table.
- **New error code:** `over_billed`: "More than the measured quantity would be billed."
- **Tally amounts** follow TallyPrime import: a debit entry is `ISDEEMEDPOSITIVE` Yes with a negative `AMOUNT`, and a credit entry is No with a positive `AMOUNT`. Amounts are in rupees with 2 decimals. Dates are `YYYYMMDD`.
- **Routes:**
  - The project page gains a **BOQ** tab (`?tab=boq`).
  - `/money/tally` (export) and `/money/tally/ledgers` (mapping), for `accounts.manage`.
  - The Money hub gets a "Tally export" action.

## Calls made in this plan (the owner can override)

- **BOQ lines are their own table, linked to the activity each creates.** At import the person picks one target for the whole file:
  - **under an activity:** each line becomes a sub-task of it, for example lines under "16 Laminate / Veneer Finishing"
  - **into a phase:** each line becomes an activity there
  - **a new "BOQ items" phase:** the default
- **Import maths:** `amount` is optional. Without a rate, `rate = amount ÷ qty` (rounded to paise). With both, the rate wins and a mismatch over ₹1 is reported back per row, not refused. A row needs item, unit and qty > 0, otherwise it is invalid and skipped.
- **Measurement Book:** entries are additions (qty > 0) with a date and a note. A wrong entry is deleted, not edited. The linked activity's progress follows `min(100, round(measured ÷ (contract qty + change-order qty) × 100))`. Its status becomes `in_progress`, or `done` at 100 %. The Stage 7A approvals gate still applies.
- **Change orders** are Stage 2 variations with `boq_line_id` and `qty_change`, which may be negative. They need the client's decision like any variation (Stage 7A). Approved ones count in the line's contract qty and value.
- **Contract vs done per line:**
  - contract qty = qty + approved change-order qty
  - contract value = contract qty × rate
  - done = measured qty × rate
  - billed = Σ qty on running-bill lines of non-cancelled invoices (draft or issued)
  - billable = measured − billed
- **Running bill:**
  - `create_running_bill` builds a draft through `save_invoice_draft`. Client details and place of supply come from the project's latest invoice, or the project and the firm's state when there is none. The GST rate defaults to 18 % per line.
  - Billing more than measured gives `over_billed`, also when someone edits the draft later.
- **Tally vouchers** (date range on the voucher date; only items not already exported unless asked):

  | Type | Source | Entries |
  |---|---|---|
  | Sales | issued tax invoices and credit notes (`issue_date`) | Dr client (project) total; Cr Sales taxable; Cr Output CGST/SGST or IGST; round-off. A credit note is the reverse. |
  | Purchase | non-cancelled purchase bills (`bill_date`) | Dr the cost head's ledger taxable; Dr Input CGST/SGST (vendor GSTIN state = firm state) or IGST; Cr vendor total |
  | Payment | confirmed payments (`paid_on`), any party, and approved expenses (`spent_on`) | Dr the party (vendor, worker, contractor, or the Chowk labour ledger) or the cost head; Cr Bank, or Cash for `cash` mode and petty cash |
  | Receipt | non-cancelled client receipts (`received_on`) | Dr Bank or Cash; Cr client (project) |
  | Journal | approved or paid salary sheet lines, dated the month's last day | Dr Wages (gross + OT + allowances); Cr worker (that − deductions − advance recovered); Cr Staff advances (advance recovered); Cr Salary deductions (deductions) |

- **Ledger names:**
  - Every ledger has a default (the vendor's, worker's, contractor's or cost head's name, the project's client name, or a fixed name such as "Output CGST" or "Bank"), which the firm's mapping overrides.
  - Each ledger carries a Tally parent group in the XML masters: Sundry Creditors, Sundry Debtors, Sales Accounts, Indirect Expenses, Duties & Taxes, Bank Accounts, Cash-in-Hand, Loans & Advances (Asset).
  - Unmapped ledgers are listed before export, but don't block it.
- **Export log:** each exported source row is recorded with its voucher type. Re-exporting skips them unless "include exported" is ticked, which is meant for a re-import. The log lists date, type, range and count.

## Review Focus

1. **Over-billing.**
   - The running bill and any later draft edit can never bill more than measured on a line, counting all non-cancelled invoices.
   - A cancelled invoice frees its quantity.

   Test: Task 3.
2. **Voucher balance.** Every generated voucher's entries sum to 0 paise, including GST splits with odd paise and round-off.

   Test: Task 4.
3. **Double export.**
   - After `record_tally_export`, the same items don't appear again by default.
   - Two exports of overlapping ranges log each source row once.
   - Another firm's rows never appear.

   Test: Task 4.
4. **BOQ money visibility.**
   - A site engineer measuring work sees quantities but no rates or amounts, from both the table and the RPCs.
   - A portal client sees no BOQ at all.

   Test: Task 1 and Task 2.
5. **Import edge cases.**
   - Rows with qty 0 or a text qty are invalid.
   - Amount-only rows get a rate.
   - A rate and amount mismatch is reported.
   - A second import into the same target appends, never duplicates activity codes.

   Test: Task 2.

---

## File Structure

```
supabase/migrations/20261208000001_boq_tally_schema.sql   # enums, tables, columns, permissions, RLS, column grants, audit
  …0002_boq.sql            # import_boq, MB entries, change orders, boq_summary, progress sync
  …0003_running_bills.sql  # save_invoice_draft (boq_line_id + over-billing), create_running_bill
  …0004_tally.sql          # ledger map, tally_vouchers, record/list exports, day book
supabase/tests/database/054_boq_tally_rls … 057_tally (.test.sql)
app/lib/features/boq/   {models, data, state, ui}
app/lib/features/tally/ {models, data, state, logic/{tally_xml.dart, day_book.dart}, ui}
```

---

### Task 0: Branch and ledger

- [ ] Create `stage-7b-boq-tally` from `main`. Run the baseline: DB 863 checks / 54 files, analyze clean, app 283. Commit the plan as `docs: stage 7b plan`.

### Task 1: Schema, visibility, RLS

**Files:** `…0001_boq_tally_schema.sql`, `054_boq_tally_rls.test.sql`

- **Enum `tally_voucher_type`:** `sales, purchase, payment, receipt, journal`.
- **Tables** (each has `id uuid pk`, `firm_id`, `created_at`):

  | Table | Columns |
  |---|---|
  | `boq_lines` | `project_id`, `activity_id null → activities (set null)`, `position int`, `code text`, `item 1..300`, `category`, `description`, `room`, `unit 1..20`, `qty numeric(12,3) > 0`, `rate_paise bigint ≥ 0`, `amount_paise bigint` (qty × rate, kept by the RPCs), `created_by` |
  | `mb_entries` | `boq_line_id → boq_lines (cascade)`, `measured_on date`, `qty numeric(12,3) > 0`, `note`, `measured_by` |
  | `tally_ledger_map` | `kind text` (vendor, worker, contractor, client, cost_head, bank, cash, sales, output_cgst, output_sgst, output_igst, input_cgst, input_sgst, input_igst, round_off, wages, staff_advances, salary_deductions, chowk), `source_id uuid null`, `ledger_name 1..100`; unique `(firm_id, kind, coalesce(source_id, '00000000-…'))` |
  | `tally_exports` | `voucher_type`, `from_date`, `to_date`, `item_count int`, `exported_by` |
  | `tally_export_items` | `export_id → tally_exports (cascade)`, `voucher_type`, `source_table text`, `source_id uuid`; unique `(firm_id, voucher_type, source_table, source_id)` |

- **Columns:**
  - `variations` gains `boq_line_id uuid null → boq_lines (set null)` and `qty_change numeric(12,3) null`.
  - `sales_invoice_lines` gains `boq_line_id uuid null → boq_lines (set null)`.
- **Permissions:** insert `boq.manage` and `boq.measure` (Global Constraints).
- **Read policies:**
  - `boq_lines` and `mb_entries`: `can_view_project` of the line's project.
  - `tally_*`: `has_permission(firm_id, 'accounts.manage')`.
- **Column grants:** revoke select on `boq_lines` and grant every column except `rate_paise` and `amount_paise` (the Stage 6 transport pattern). Money comes from RPCs.
- **Audit triggers** on `boq_lines`, `mb_entries` and `tally_ledger_map`.

- [ ] **Step 1: Write `054_boq_tally_rls.test.sql`.**
  - Sunil (site engineer on Sharma) reads Sharma's BOQ lines and MB entries.
  - `select rate_paise from boq_lines` as Sunil gives `42501` (Review Focus 4).
  - SE2 (not on Sharma) reads 0 lines.
  - Cleo (portal client) reads 0 lines and 0 MB entries.
  - Another firm reads 0.
  - `tally_ledger_map` and `tally_exports` are readable by the accountant only (Ravi the PM reads 0).
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): BOQ and Tally schema`.

### Task 2: BOQ import, Measurement Book, change orders, summary

**Files:** `…0002_boq.sql`, `055_boq.test.sql`

| RPC | Rule |
|---|---|
| `import_boq(p_project uuid, p jsonb) returns jsonb` | `boq.manage` and `can_view_project`. `p`: `target` {`kind`: `activity` \| `phase` \| `new_phase`, `id`?}, `lines` [{code, item, category, description, room, unit, qty, rate_paise?, amount_paise?}]. Each valid row gets a `boq_lines` row and an activity via the Stage 2 `add_activity(phase, item, 1, parent)`, named `{code} {item}` or `{item}`, linked by `activity_id`. A `new_phase` target reuses an existing "BOQ items" phase. Returns `{inserted, invalid: [row], mismatched: [{row, rate_paise, amount_paise}]}`. A target of another project gives `invalid_input`. |
| `record_mb_entry(p_line uuid, p_date date, p_qty numeric, p_note text) returns uuid` | `boq.measure` and `can_view_project`. `qty > 0` and the date not in the future (IST), else `invalid_input` / `invalid_dates`. Syncs the activity's progress and status (Calls made). |
| `delete_mb_entry(p_entry uuid)` | `boq.measure` and the entry's author, or `boq.manage`. Re-syncs progress. A measured qty that would fall below the billed qty gives `over_billed`. |
| `record_change_order(p_line uuid, p jsonb) returns uuid` | `boq.manage`. Keys: `title?` (default "Change: {item}"), `description`, `qty_change` (≠ 0), `amount_paise?` (default `qty_change × rate`, rounded). Creates a `draft` variation with `boq_line_id`, `qty_change` and `activity_id`. |
| `boq_summary(p_project uuid) returns jsonb` | `can_view_project`. `{lines: [{id, code, item, category, room, unit, qty, change_qty, contract_qty, measured_qty, billed_qty, billable_qty, rate_paise, contract_paise, done_paise, billed_paise, activity_id, pct}], totals: {contract_paise, done_paise, billed_paise}}`. Money keys are null without `can_view_project_money`. Change qty counts only approved change orders. |
| `list_mb_entries(p_line uuid) returns setof jsonb` | `can_view_project`, newest first, with the author's name. |

- [ ] **Step 1: Write `055_boq.test.sql`.**
  - Dev imports 4 rows into a new phase:
    - "Kitchen shutters" sqm 12 @ ₹4,200
    - "Wardrobe" amount-only (qty 2, amount ₹90,000)
    - a row with qty 0
    - a row with rate ₹100 and amount ₹500 for qty 2
  - Result: `{inserted: 3, invalid: [2], mismatched: [{row: 3, …}]}`. The Wardrobe rate is ₹45,000. A "BOQ items" phase exists with 3 activities.
  - A second import with 1 row into the same new phase reuses it: 4 activities, 1 phase.
  - Importing under activity 16 makes a sub-task with `parent_id` = activity 16.
  - Sunil records 6 sqm on the shutters: the activity is 50 % `in_progress`. Another 6: 100 % `done`. Qty 0 gives `invalid_input`. A future date gives `invalid_dates`.
  - A change order of +3 sqm (default amount ₹12,600) is a draft and contract qty stays 12. After Ravi approves it, contract qty is 15 and the activity drops to 80 %.
  - `boq_summary`: the shutters line has measured 12, contract ₹63,000, done ₹50,400. Totals add up. As Sunil, every money key is null (Review Focus 4).
  - Sunil `import_boq` gives `not_authorized`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): BOQ import, Measurement Book and change orders`.

### Task 3: Running bills

**Files:** `…0003_running_bills.sql`, `056_running_bills.test.sql`

| RPC | Rule |
|---|---|
| `save_invoice_draft(p jsonb)` | Redefined from Stage 5, keeping its body. Each line may carry `boq_line_id`, which must belong to the invoice's project and be a `tax_invoice` line. It is stored, and then for each referenced line: Σ qty on non-cancelled invoices' lines (this draft included) must be ≤ measured qty, else `over_billed`. |
| `create_running_bill(p_project uuid, p jsonb) returns uuid` | `boq.manage`. Invoice rights are checked inside `save_invoice_draft`. `p`: `lines` [{boq_line_id, qty, gst_rate?}] (qty > 0), `issue_hint?`. Builds a `tax_invoice` draft: each line's description is `{code} {item} (BOQ)`, with unit, rate = line rate and `boq_line_id`, and client fields and place of supply as in "Calls made". Returns the invoice id. |
| `running_bill_lines(p_project uuid) returns setof jsonb` | `boq.manage` or `accounts.manage`: lines with `billable_qty > 0` (from `boq_summary`). |

- [ ] **Step 1: Write `056_running_bills.test.sql`.**
  - With the shutters measured at 12: `create_running_bill` with 8 gives a draft whose line has qty 8, rate ₹4,200 and `boq_line_id`. `boq_summary` shows billed 8 and billable 4.
  - A second running bill with 5 gives `over_billed`. With 4 it succeeds.
  - Editing the first draft to 9 gives `over_billed`.
  - Cancelling the second invoice frees its 4, and a new bill of 4 succeeds (Review Focus 1).
  - Deleting an MB entry that takes measured below billed gives `over_billed`.
  - Sunil `create_running_bill` gives `not_authorized`.
  - Stage 5's `035`–`039` tests are unchanged (no `boq_line_id`).
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): running bills from measured BOQ lines`.

### Task 4: Tally vouchers, ledger mapping, export log

**Files:** `…0004_tally.sql`, `057_tally.test.sql`

| RPC | Rule |
|---|---|
| `list_tally_ledgers(p_firm uuid) returns setof jsonb` | `accounts.manage`: one row per ledger source with `{kind, source_id, default_name, ledger_name (mapped or null), group}`, covering every vendor, worker, contractor, cost head, project (client) and fixed ledger. |
| `set_tally_ledger(p_firm uuid, p_kind text, p_source uuid, p_name text)` | `accounts.manage`. Upsert; an empty name removes the mapping. The kind must be known and `p_source` must belong to the firm, else `invalid_input`. |
| `tally_vouchers(p_firm uuid, p_type tally_voucher_type, p_from date, p_to date, p_include_exported boolean) returns jsonb` | `accounts.manage`. Returns `{company, vouchers: [{source_table, source_id, date, number, narration, entries: [{ledger, group, amount_paise}]}], ledgers: [{name, group}], unmapped: [{kind, source_id, name}]}`. `amount_paise` > 0 is a debit and < 0 a credit; each voucher sums to 0. Rules as in "Calls made". |
| `record_tally_export(p_firm uuid, p_type tally_voucher_type, p_from date, p_to date, p_items jsonb) returns jsonb` | `accounts.manage`. Items `[{source_table, source_id}]`. Inserts the log and items, skipping ones already logged for that type (`on conflict do nothing`). Returns `{export_id, logged, skipped}`. |
| `list_tally_exports(p_firm uuid) returns setof jsonb` | `accounts.manage`, newest first, with the exporter's name. |

- [ ] **Step 1: Write `057_tally.test.sql`.**
  - The fixture firm has state 27, with:
    - a GST bill from an MH vendor (taxable ₹10,000.01 + GST 18 %)
    - a bill from a KA vendor
    - an issued invoice (₹1,18,000), a credit note and a receipt
    - a confirmed vendor UPI payment, a cash labour payment and an approved petty-cash expense
    - a paid salary sheet line (gross 21,000, OT 1,000, deductions 500, advance recovered 2,000)
  - Every voucher of every type sums to 0 (Review Focus 2).
  - Purchase MH has CGST = SGST (odd paise balanced into SGST); KA has IGST.
  - The Sales invoice Cr Sales ₹1,00,000, Output CGST ₹9,000 and SGST ₹9,000; Dr the client ₹1,18,000. The credit note is the reverse.
  - The Payment cash labour entry credits "Cash", and the UPI payment credits "Bank".
  - The Journal: Dr Wages 22,000; Cr worker 19,500; Cr Staff advances 2,000; Cr Salary deductions 500.
  - Mapping the vendor to "Shree Traders (Creditor)" changes the ledger name. `unmapped` lists the unmapped vendor.
  - `record_tally_export` of the purchase items, then `tally_vouchers(…, false)`, gives 0 purchase vouchers; with `true` they come back. Recording again gives `skipped = 2` (Review Focus 3).
  - Another firm's bill never appears.
  - Ravi (PM) `tally_vouchers` gives `not_authorized`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): Tally vouchers, ledger mapping and export log`.

### Task 5: App core

**Files:**
- Create:
  - `features/boq/{models/boq.dart, data/boq_repository.dart, state/boq_providers.dart}`
  - `features/tally/{models/tally.dart, data/tally_repository.dart, state/tally_providers.dart, logic/tally_xml.dart, logic/day_book.dart}`
  - fakes in `test/helpers/`
- Modify: `app_error.dart` (`over_billed`), `app_en.arb`
- Test: `test/features/contracts/contracts_core_test.dart`

**Interfaces (produced):**
- Repositories: one method per RPC from Tasks 2–4, named in lower camel case.
- Models:
  - `BoqLine`, `BoqSummary {lines, totals}`, `MbEntry`, `BoqImportResult`
  - `TallyVoucherType`, `TallyVoucher {sourceTable, sourceId, date, number, narration, entries}`, `TallyEntry {ledger, group, amountPaise}`, `TallyData {company, vouchers, ledgers, unmapped}`, `TallyLedger`, `TallyExportLog`
- **`String tallyXml(TallyData d, TallyVoucherType type)`:**
  - a TallyPrime import envelope: `ENVELOPE/HEADER/TALLYREQUEST` = `Import Data`
  - `BODY/IMPORTDATA/REQUESTDESC/REPORTNAME` = `All Masters` for the ledger masters, then a second `IMPORTDATA` with `Vouchers`, and `STATICVARIABLES/SVCURRENTCOMPANY` = company
  - one `LEDGER NAME=… ACTION="Create"` with `PARENT` per ledger
  - one `VOUCHER VCHTYPE="{Sales|Purchase|Payment|Receipt|Journal}" ACTION="Create"` per voucher, with `DATE`, `VOUCHERNUMBER`, `NARRATION` and `ALLLEDGERENTRIES.LIST` (`LEDGERNAME`, `ISDEEMEDPOSITIVE`, `AMOUNT`) per Global Constraints
  - XML-escapes `& < > " '`
- **`Uint8List dayBookXlsx(TallyData d, String title)`:** a sheet with Date, Type, Number, Ledger, Debit and Credit (rupees, 2 decimals), one row per entry.

- [ ] **Step 1: Write `contracts_core_test.dart`.**
  - `BoqSummary.fromJson` with null money keeps quantities and gives null money.
  - `tallyXml` for a 2-entry purchase voucher contains `<VOUCHER VCHTYPE="Purchase"`, `<DATE>20261201</DATE>`, `<ISDEEMEDPOSITIVE>Yes</ISDEEMEDPOSITIVE>` with `<AMOUNT>-11800.00</AMOUNT>`, and the credit as `11800.00`. A ledger `R&D "A"` comes out as `R&amp;D &quot;A&quot;`. The ledger masters come before the vouchers.
  - `dayBookXlsx` reads back with a header and 2 rows, the debit in the Debit column.
  - `TallyVoucherType.fromDb('journal')` maps correctly.
  - The fakes record calls.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the test and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): BOQ and Tally models, repositories, XML and day book`.

### Task 6: App: BOQ tab

**Files:** `boq/ui/{boq_tab.dart, boq_import_page.dart, boq_sheets.dart}`, the project page (a **BOQ** tab after FF&E), router. Test: `test/features/contracts/boq_test.dart`.

- **Tab:**
  - totals (Contract, Done, Billed; hidden without money)
  - lines grouped by category: code, item, room, `measured / contract unit` with a progress bar, and the money columns
  - actions: Import BOQ (`boq.manage`), Running bill (`boq.manage`, when any line is billable)
  - per line: Measure (`boq.measure`), Change order (`boq.manage`), MB history
- **Import page:**
  - pick an `.xlsx` (`Pickers.spreadsheet`), then the Stage 5 column-mapping page with purpose `boq`, targets item*, unit*, quantity*, code, category, description, room, rate and amount
  - then a target chooser: New "BOQ items" phase (default), Into phase (dropdown), Under activity (dropdown)
  - then import, with a result of "{inserted} added · {invalid} skipped · {mismatched} rate ≠ amount"
- **Measure sheet:** qty (with the unit), date (today, no future) and note; then `recordMbEntry`.
- **Change order dialog:** title, qty change (±) and amount (pre-filled qty × rate when money is visible); then `recordChangeOrder`.
- **Running bill sheet:** billable lines with a qty field each (default = billable, max = billable) and GST % (default 18). Then `createRunningBill`, which opens `/money/invoice/{id}`.

- [ ] **Step 1: Write `boq_test.dart`.**
  - The tab shows "Kitchen shutters · 12 / 15 sqm" and the contract total for an admin. For a site engineer (no money) there's no ₹ text and no Import.
  - Measure 6 calls `recordMbEntry(line, today, 6, null)`. A qty of 0 keeps Save disabled.
  - Import maps a 3-column sheet and, with target New phase, calls `importBoq(p1, {target: {kind: new_phase}, lines: [...]})`, showing "2 added · 1 skipped · 0 rate ≠ amount".
  - Running bill with qty 8 on a line billable 12 calls `createRunningBill(p1, {lines: [{boq_line_id, qty: 8, gst_rate: 18}]})` and navigates to `/money/invoice/i9`. A qty of 13 keeps Create disabled.
  - An `over_billed` error shows its message.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): BOQ tab, import, Measurement Book and running bills`.

### Task 7: App: Tally export and ledger mapping

**Files:** `tally/ui/{tally_page.dart, tally_ledgers_page.dart}`, the Money hub (a Tally action for `accounts.manage`), router. Test: `test/features/contracts/tally_test.dart`.

- **Export page:**
  - date range (default last month) and voucher-type chips
  - an "Include already exported" switch
  - a preview: count, totals, and the unmapped ledgers with a link to the mapping page
  - "Export Tally XML": `saveFile('tally-{type}-{from}-{to}.xml')`, then `recordTallyExport` with the vouchers' items
  - "Day book (Excel)": `saveFile('daybook-{from}-{to}.xlsx')` for all five types
  - the export log below
- **Ledgers page:** grouped by kind, with a text field per ledger. The hint is the default name. Saving calls `setTallyLedger` (an empty value clears it).

- [ ] **Step 1: Write `tally_test.dart`.**
  - Picking Purchase loads `tallyVouchers(f1, purchase, from, to, false)` and shows "2 vouchers" and "1 ledger not mapped".
  - Export saves `tally-purchase-….xml`, whose bytes contain `<VOUCHER VCHTYPE="Purchase"`, then calls `recordTallyExport` with 2 items.
  - With 0 vouchers, Export is disabled.
  - The ledgers page: typing "Shree Traders (Creditor)" and saving calls `setTallyLedger(f1, 'vendor', v1, 'Shree Traders (Creditor)')`.
  - The Money hub shows the Tally action only with `accounts.manage`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): Tally export and ledger mapping`.

### Task 8: Final review and acceptance

- [ ] A fresh opus whole-branch review with this plan's Review Focus. Then one fix pass, RED→GREEN for each Critical and Important finding.
- [ ] Acceptance on the local stack (`accept7b.sql`; `db reset` afterwards):
  1. Dev imports a 5-line BOQ into a new phase.
  2. Sunil measures two lines. Progress follows.
  3. A change order is approved by the client and the contract value moves.
  4. Ravi bills 8 of 12 measured. Over-billing is refused. The draft is issued.
  5. The accountant previews all five voucher types, and each balances. She maps a vendor and exports Purchase twice; the second export logs nothing new.
- [ ] **Web run:** the BOQ tab (admin and site engineer), import with mapping, measure, a running bill opening the invoice, the Tally page with an XML export and the day book.
- [ ] MSIX built, signature checked.
- [ ] Write `docs/acceptance/stage-7b.md`, commit, copy the ledger and accept script to `.superpowers/ledgers/stage-7b/`, update memory, then finishing-a-development-branch, asking before the merge.
