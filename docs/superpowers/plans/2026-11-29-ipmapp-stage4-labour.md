# IPMAPP Stage 4 (Labour) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Firms can run labour on every platform:
- workers and contractors punch in and out with a selfie, a location check and a work photo, even offline
- site engineers mark crews without phones, confirm contractor headcounts and correct days with a reason
- day types turn into wages, and monthly salary sheets go draft → approved → paid, with advances recovered
- contractor payment requests and chowk labour become payments
- periods are settled and locked
- a daily plan shows who goes where and flags double bookings

**Architecture:**
- Same model as Stages 1–3: every table is firm-scoped, reads go through RLS, writes go through `security definer` RPCs.
- A **punch** is the raw event and carries a client-made UUID, so an offline retry is a no-op. An **attendance day** (one per person per date) is derived from punches unless the office set it.
- Pay is computed in SQL from attendance days and the pay profile.
- A single `payments` table holds wage, advance, contractor and chowk payments. Stage 5 extends it to vendors and clients.

**Tech Stack:**
- The Stage 1–3 stack. `pdf` (added in Stage 3) is used for the payslip, monthly report and ledger PDFs.
- No new packages.
- The offline queue stores JSON in `SharedPreferencesAsync`, with photos base64-encoded at 640 px, quality 60.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md` §6.6, §10.3 (workers without phones) and §10.5 (free roles keep punching in the grace period). Workflow detail is in `IPMAPP-study.md` §3.2–3.3. The Global Constraints of Stages 1–3 apply.

**Branch:** `stage-4-labour`, cut from `main`.

## Global Constraints

- Everything in the Stage 1–3 Global Constraints applies:
  - RLS on every table
  - RPCs granted explicitly
  - `assert_firm_writable` on every write
  - money in `bigint` paise
  - every UI string in `app_en.arb`
  - repositories watch `signedInScopeProvider`
  - lists use `order(..., ascending: true)` unless newest-first is meant
- **Geofence:** the project's `geofence_m`, default **70 m**. The server recomputes the distance with haversine from the project's `lat/lng`.
  - An off-site punch is allowed after a **10-second** countdown in the app, and the server flags it `off_site`.
  - A punch with no location fix is allowed and flagged `no_fix`.
  - Punches happen at project sites only. Store attendance is a later call.
- **Missed punch-out:** a punch-in left open for more than **12 h** is closed as `missed_punch_out`, worth **0.5 day** until an office role confirms the day.

**Day types** (`attendance_day_type`):

| Value | Paid units for daily-wage staff | Paid units for monthly staff |
|---|---|---|
| `present` | 1 | 1 |
| `half` | 0.5 | 0.5 |
| `present_1_5` | 1.5 (1 worked day, paid 1.5×) | 1.5 |
| `present_2` | 2 | 2 |
| `present_ot` | 1, plus OT hours × OT rate once approved | same |
| `paid_leave` | 0 | 1 |
| `week_off` | 0 | 1 |
| `holiday` | 0 | 1 |
| `absent` | 0 | 0 |
| `missed_punch_out` | 0.5 | 0.5 |

- A worked week-off or holiday is paid once, as a normal day (`present`).
- A day the office set (`set_by_office`) is never overridden by a punch.
- **Monthly pay** is salary ÷ days in the month × paid units. Weekly-off days and firm holidays with no attendance row count as `week_off` / `holiday` for monthly staff.

**Permissions** (new keys, with default roles; admin holds all):

| Key | Description | Default roles |
|---|---|---|
| `attendance.mark` | Mark crew attendance, confirm contractor headcount | `{project_manager, site_engineer}` |
| `attendance.correct` | Correct attendance with a reason | `{project_manager, site_engineer, accountant}` |
| `labour.manage` | Workers, contractors, pay profiles, chowk labour | `{project_manager, accountant}` |
| `payroll.manage` | Salary sheets, payments, settlements | `{accountant}` |
| `plan.manage` | Daily plan | `{project_manager, site_engineer}` |

- Confirming a payment (`pending_verification` → `confirmed`) needs `payroll.manage` and someone other than the person who marked it paid, unless that person is an admin.

**New error codes**, each with an arb message:
- `period_settled`: "That date is in a settled period and is locked."
- `advance_limit`: "That would take the advance over this person's limit."
- `already_punched_in`: "You're already punched in."
- `not_punched_in`: "Punch in first."
- `invalid_time`: "Check the phone's date and time."

**Storage:** `{firm}/attendance/{punch_id}/{uuid}.jpg` in `project-files`.
- `write`: a firm member, in a firm that allows the write (free roles included). The punch must not exist yet, or must belong to the caller.
- `read`: `can_view_punch`, or the uploader when the punch isn't recorded yet.

**Routes:**
- `/me/attendance`: punch screen, calendar and earnings, for anyone linked to a worker or contractor record.
- `/labour?tab=…`: tabs Today, Plan, People, Payments, Salary.
- The Labour nav item sits after Materials, shown to members holding any labour permission or a linked record.

## Calls made in this plan (the owner can override)

- **Work assigned to a contractor** reuses activities whose owner is the contractor's login (Stage 2). The contractor's "My work" lists them. There's no new task table.
- **Leave requests with approval** and **late-day counts** wait for a later stage. Paid leave is entered as an office correction.
- **Alerts** stay in the app as Home cards (off-site punches today, missed punch-outs, double bookings tomorrow). Push notifications come in Stage 6.
- **Payments** record money only; money moves outside the app.
  - Statuses: `requested` (contractor asked) → `pending` → `pending_verification` (marked paid, with mode and reference) → `confirmed`. `rejected` is also possible.
  - The vendor and client sides, and the full ledger, come in Stage 5.
- **Attendance becomes a site labour expense** in Stage 5. Stage 4 computes earnings but doesn't post expenses.
- **Store attendance** isn't included: punches are for project sites only.

## Review Focus

1. **A punch synced twice** (a timeout, then a retry, or two flushes racing). Expected: one punch, and the second call returns the same id. Test: Task 3 (SQL) and Task 8 (queue).
2. **Out-of-order punches and a wrong phone clock.**
   - Punch-out with no open punch-in gives `not_punched_in`.
   - A second punch-in while one is open gives `already_punched_in`.
   - A time more than 10 minutes in the future or more than 7 days old gives `invalid_time`.
   - Test: Task 3.
3. **Changing a settled period.** Correcting a day, recording a payment or adding chowk labour dated on or before the settled date gives `period_settled`. Test: Task 4 and Task 5.
4. **Advances.**
   - A payment that takes the advance over `max_advance_paise` gives `advance_limit`.
   - An overpayment becomes an advance that the next salary sheet recovers, and the net pay is never negative.
   - Test: Task 5 and Task 6.
5. **Visibility.**
   - A worker sees only their own days and earnings, never overtime.
   - A contractor sees only their own gang.
   - A site engineer not on the project sees nothing of it.
   - Another firm sees nothing, including selfies in Storage.
   - Test: Task 1 and Task 4.

---

## File Structure

```
supabase/migrations/20261204000001_labour_schema.sql     # enums, tables, helpers, RLS, permissions, storage branch
  …0002_people.sql            # workers, contractors, holidays, links
  …0003_punches.sql           # record_punch, crew marking, headcount, day derivation, missed punch-outs (+pg_cron)
  …0004_corrections.sql       # corrections, flags, OT approval, boards, my_attendance
  …0005_pay.sql               # day pay, earnings, payments, contractor requests, chowk, settlements
  …0006_salary.sql            # salary sheets
  …0007_plan.sql              # daily plan, conflicts, wrong-site flag
supabase/tests/database/022_labour_rls … 028_plan (.test.sql)
app/lib/features/labour/
  models/   labour.dart (enums, Worker, Contractor, Punch, AttendanceDay, Payment, SalarySheet…)
  data/     labour_repository.dart
  logic/    punch_queue.dart  geo.dart  labour_pdf.dart
  state/    labour_providers.dart
  ui/       my_attendance_page.dart punch_sheet.dart labour_hub_page.dart today_tab.dart plan_tab.dart
            people_tab.dart payments_tab.dart salary_tab.dart worker_sheet.dart
app/test/features/labour/… and test/helpers/fake_labour_repository.dart
```

---

### Task 0: Branch and ledger
- [ ] `git checkout -b stage-4-labour main`. Run `sdd-workspace` on this plan.
- [ ] Baseline: `npx supabase db reset && npx supabase test db` and `cd app; flutter analyze; flutter test`. Expected: PASS (401 / 162).

### Task 1: Schema, visibility, RLS, storage

**Files:** `20261204000001_labour_schema.sql`, `022_labour_rls.test.sql`

**Enums:**

| Enum | Values |
|---|---|
| `pay_type` | `daily, monthly` |
| `punch_kind` | `in, out` |
| `attendance_day_type` | the 10 values above |
| `payment_party` | `worker, contractor, chowk` |
| `payment_kind` | `wage, advance, contractor_request, chowk, salary` |
| `payment_status` | `requested, pending, pending_verification, confirmed, rejected` |
| `payment_mode` | `bank, upi, cash, cheque` |
| `contractor_request_kind` | `material, small_work, contract` |
| `request_stage` | `running, final` |
| `salary_sheet_status` | `draft, approved, paid` |

**Tables** (all have `id uuid pk` and `firm_id`):

| Table | Columns |
|---|---|
| `workers` | `user_id uuid null` (unique per firm), `name 2..120`, `phone`, `trade`, `pay_type`, `daily_wage_paise`, `monthly_salary_paise`, `ot_rate_paise` (per hour), `allowances_paise`, `deductions_paise` (monthly, fixed), `max_advance_paise default 0`, `weekly_off int[] default '{0}'` (0 = Sunday), `contractor_id null`, `active` |
| `contractors` | `user_id null` (unique per firm), `name`, `phone`, `trade`, `active` |
| `firm_holidays` | `date`, `name`; unique `(firm_id, date)` |
| `punches` | `id` (client UUID, no default), `worker_id null`, `contractor_id null` (exactly one), `project_id`, `kind`, `at timestamptz`, `lat`, `lng`, `accuracy_m`, `distance_m int null`, `off_site bool`, `no_fix bool`, `wrong_site bool`, `headcount int null`, `headcount_confirmed int null`, `confirmed_by`, `photo_paths text[]`, `marked_by uuid` (null when self-punched), `created_by`, `created_at` |
| `attendance_days` | `worker_id`/`contractor_id` (exactly one), `project_id`, `date`, `day_type`, `ot_hours numeric(4,1) default 0`, `ot_approved bool default false`, `set_by_office bool`, `flagged bool`, `flag_reason`, `reason`, `updated_by`, `updated_at`; unique `(worker_id, contractor_id, date)` with nulls not distinct |
| `work_plans` | `date`, `project_id`, `worker_id null`, `contractor_id null`, `chowk_trade text null`, `chowk_count int null` (exactly one kind), `note`, `created_by` |
| `chowk_entries` | `project_id`, `date`, `trade`, `headcount > 0`, `rate_paise >= 0`, `days numeric(4,1) > 0`, `amount_paise` (generated: headcount × rate × days, rounded), `payment_id`, `created_by` |
| `payments` | `party`, `worker_id`/`contractor_id`/`chowk_entry_id` (matching `party`), `project_id null`, `kind`, `status`, `amount_paise > 0`, `request_kind null`, `stage null`, `note`, `paid_on date`, `mode null`, `reference`, `marked_paid_by`, `confirmed_by`, `salary_sheet_id null`, `created_by`, `created_at` |
| `labour_settlements` | `worker_id`/`contractor_id` (at most one; both null = the firm's chowk labour), `up_to date`, `balance_paise` (positive: the firm owes), `written_off bool`, `reason`, `created_by`, `created_at` |
| `salary_sheets` | `month date` (the 1st), `status`, `approved_by`, `approved_at`, `paid_at`; unique `(firm_id, month)` |
| `salary_sheet_lines` | `sheet_id → cascade`, `worker_id`, `paid_units numeric`, `gross_paise`, `ot_paise`, `allowances_paise`, `deductions_paise`, `advance_recovered_paise`, `net_paise >= 0` |

**Helpers** (`stable security definer`, all granted):
- `my_worker_id(p_firm uuid) returns uuid` and `my_contractor_id(p_firm uuid) returns uuid`.
- `can_view_person(p_worker uuid, p_contractor uuid) returns boolean`. True for:
  - the person themself
  - the worker's own contractor
  - `labour.manage` or `payroll.manage`
  - a core member who shares an active project with the person through `project_members`, or through punches or plans at a project they can view
- `can_view_punch(p_punch uuid) returns boolean`. True when `can_view_person` holds and the caller can view the punch's project; also true for the person themself.
- `can_view_pay(p_firm uuid) returns boolean`: `payroll.manage` or `money.view`.

**Read policies:**

| Table | Policy |
|---|---|
| `workers`, `contractors` | `can_view_person` (pay columns go through RPCs only: Task 2 `get_worker`) |
| `punches` | `can_view_punch` |
| `attendance_days` | `can_view_person`, and for non-office callers through `my_attendance` only (Task 4). Policy: `can_view_person and (not caller_is_free_role(firm) or person is self)` |
| `payments`, `labour_settlements` | `can_view_pay`, or the party is self |
| `salary_sheets`, `salary_sheet_lines` | `can_view_pay` |
| `work_plans` | core members of the firm, or the person themself |
| `chowk_entries` | `can_view_project(project_id)` and core member |
| `firm_holidays` | `is_firm_member` |

Audit triggers go on `workers`, `contractors`, `punches`, `attendance_days`, `payments`, `labour_settlements` and `salary_sheets`.

Extend `can_access_project_file` with an `attendance` branch, per Global Constraints.

- [ ] **Test** (`022`). Firm F has an admin, accountant AC, a site engineer SE1 on P1, a site engineer SE2 on no project, a labour member L linked to worker W1, and a contractor member C linked to contractor K1 with gang worker W2. Firm G has admin B. As postgres, insert punches for W1, W2 and K1 at P1, attendance days with `ot_hours` 2, a W1 payment and a selfie object at `F/attendance/<p>/a.jpg`. Assert:
  - AC sees all three people, all punches and the payment.
  - SE1 sees P1 punches.
  - **Review Focus #5:**
    - SE2 sees 0 punches and 0 objects.
    - L sees only W1's punches and day.
    - C sees K1 and W2 but not W1.
    - B sees nothing.
    - L can't read W2's selfie.
  - The guard tests still pass.
- [ ] Run: FAIL. Write the migration. `npx supabase db reset && npx supabase test db`: PASS. Commit: `feat(db): labour schema with person visibility`.

### Task 2: Workers, contractors, holidays

**Files:** `…0002_people.sql`, `023_people.test.sql`

**Interfaces** (granted):
- `upsert_worker(p_firm uuid, p_worker jsonb) returns uuid`. Requires `labour.manage`.
  - Keys: `id?`, `name`, `phone`, `trade`, `pay_type`, `daily_wage_paise`, `monthly_salary_paise`, `ot_rate_paise`, `allowances_paise`, `deductions_paise`, `max_advance_paise`, `weekly_off`, `contractor_id`, `user_id`, `active`.
  - `user_id` must be an active member of the firm and not linked to another worker. The pay for the chosen `pay_type` is required.
- `upsert_contractor(p_firm uuid, p_contractor jsonb) returns uuid`. Same rules.
- `get_worker(p_worker uuid) returns jsonb`. The worker row. Pay fields are null unless the caller has `can_view_pay`, is self, or has `labour.manage`.
- `list_people(p_firm uuid) returns setof jsonb`. Workers and contractors the caller can view, each with a `kind` and with pay masked as in `get_worker`.
- `set_holiday(p_firm uuid, p_date date, p_name text)`: a null name deletes it. Requires `payroll.manage`.
- `my_labour_profile(p_firm uuid) returns jsonb`: `{worker_id, contractor_id, name}` or null.

- [ ] **Test:**
  - An accountant creates daily worker "Ramesh" at ₹700/day; a site engineer calling the same throws `not_authorized`.
  - A monthly worker without a salary throws `invalid_input`.
  - Linking two workers to one user throws `invalid_input`.
  - `my_labour_profile` as the linked labour user returns their worker id.
  - `get_worker` as an unrelated site engineer on the same project has `daily_wage_paise` null.
- [ ] RED, then implement, then GREEN on the full suite. Commit: `feat(db): workers, contractors and holidays`.

### Task 3: Punches, crews, headcount, day derivation, missed punch-outs

**Files:** `…0003_punches.sql`, `024_punches.test.sql`

**Interfaces** (granted unless noted):
- `record_punch(p_punch jsonb) returns uuid`.
  - Keys: `id` (UUID, required), `firm_id`, `project_id`, `kind`, `at`, `lat?`, `lng?`, `accuracy_m?`, `photo_paths`, `headcount?`.
  - The caller punches as their own worker or contractor record (`my_*_id`). They must be on the project (`project_members`) or planned there that day.
  - **Idempotent:** if the id exists and belongs to the caller, return it unchanged.
  - Rules:
    - `at` within `now() - 7 days` .. `now() + 10 min`, otherwise `invalid_time`.
    - `in` while the person has an open punch-in (no `out` after it, within 12 h) gives `already_punched_in`.
    - `out` with no open `in` gives `not_punched_in`.
    - `in` needs ≥ 1 photo (the selfie) and `out` needs ≥ 1 photo (the work). Otherwise `invalid_input`.
    - `headcount` is required (≥ 1) for contractors on `in`.
  - Server sets:
    - `distance_m` by haversine to the project
    - `off_site = distance_m > geofence_m`
    - `no_fix = lat is null`
    - `wrong_site` when a plan exists for the person that day at another project (the plan table comes from Task 1)
  - Calls `assert_firm_writable(firm, true)`, so free roles can punch in the grace period. Then calls `derive_day`.
- `derive_day(p_worker uuid, p_contractor uuid, p_date date)`. Internal, not granted.
  - Unless the row is `set_by_office`, upsert `attendance_days` as follows:
    - `present` when the day has an `in` and an `out`
    - unchanged when only an `in` exists (open)
    - `project_id` from the first `in`
  - Dates are IST: `(at at time zone 'Asia/Kolkata')::date`.
- `mark_crew_attendance(p_project uuid, p_worker_ids uuid[], p_date date, p_day_type attendance_day_type, p_photo_path text, p_lat numeric, p_lng numeric) returns int`.
  - Requires `attendance.mark` and a view of the project. Each worker must be in the firm.
  - Writes one `in` punch per worker (`marked_by` = caller, sharing the group photo) and sets the day with `set_by_office = true`.
  - Returns the count.
- `confirm_headcount(p_punch uuid, p_count int)`. Requires `attendance.mark` on the punch's project; sets `headcount_confirmed` and `confirmed_by`.
- `close_missed_punchouts() returns int`. Internal.
  - For each `in` older than 12 h with no later `out` and no closing row yet, set that day to `missed_punch_out` (unless `set_by_office`).
  - Returns the count.
  - Scheduled hourly with `cron.schedule('close-missed-punchouts', '7 * * * *', …)`, inside a block that runs only if the `pg_cron` extension is available.

- [ ] **Test:**
  - Linked worker W1 on P1, which is at (19.1, 72.85) with 70 m:
    - an `in` at distance ~10 m → `off_site` false; then an `out` → day `present`
    - an `in` the next day ~500 m away → `off_site` true and `distance_m` > 400
    - an `in` without lat → `no_fix` true
  - **Review Focus #1:** `record_punch` with the same id twice returns the same id, and the count of punches is 1.
  - **Review Focus #2:** an `out` with no open `in` → `not_punched_in`; a second `in` → `already_punched_in`; `at` = now + 1 h → `invalid_time`.
  - Selfie and work photo:
    - an `in` with no photo → `invalid_input`
  - Contractor:
    - a contractor `in` without headcount → `invalid_input`
    - with headcount 8 it records; the SE's `confirm_headcount(…, 7)` sets 7
  - Crew marking: `mark_crew_attendance` for W3 and W4 as SE returns 2, with both days `present` and `set_by_office`. As labour it throws `not_authorized`.
  - An office-set `absent` day is not changed by a later punch.
  - Missed punch-out: an `in` at now − 13 h, then `close_missed_punchouts()` returns 1 and the day is `missed_punch_out`.
  - Grace period: the firm in the trial grace period (`free_roles_only`) still accepts W1's punch.
- [ ] RED, then implement, then GREEN. Commit: `feat(db): punches, crews, headcount and missed punch-outs`.

### Task 4: Corrections, flags, OT, boards

**Files:** `…0004_corrections.sql`, `025_corrections.test.sql`

**Interfaces** (granted):
- `correct_attendance(p_worker uuid, p_contractor uuid, p_date date, p_day_type attendance_day_type, p_reason text, p_ot_hours numeric default 0, p_project uuid default null)`.
  - Requires `attendance.correct`, a view of the person, and that the caller is not the person. A reason is required.
  - Dates on or before the person's latest settlement give `period_settled`.
  - Sets `set_by_office`.
  - Flags `flagged = true`, with reason `'absent_to_present'`, when the old type was `absent` (or no row) and the new type pays ≥ 1 unit.
- `clear_attendance_flag(p_day uuid)`: admin only.
- `approve_ot(p_day uuid, p_approved boolean)`: requires `attendance.correct`.
- `attendance_board(p_project uuid, p_date date) returns setof jsonb`. One row per person with a punch, plan or day there that date: name, kind, day type, punches (time, `off_site`, `wrong_site`, distance, headcount and confirmed), flags. It shows `ot_hours` only to office roles.
- `my_attendance(p_firm uuid, p_month date) returns jsonb`: the caller's own days for the month, with OT fields left out, plus `open_punch` (the open `in`, if any). Task 5 adds the money totals.

- [ ] **Test:**
  - SE corrects W1's absent day to `present` with reason "Forgot to punch": the day is `flagged`.
  - SE `clear_attendance_flag` throws `not_authorized`; the admin's works.
  - Correcting without a reason → `invalid_input`.
  - L correcting their own day → `not_authorized`.
  - **Review Focus #3:** after a settlement up to the 5th (inserted as postgres), correcting the 3rd → `period_settled`.
  - **Review Focus #5:** `my_attendance` as L returns days with no `ot_hours` key; `attendance_board` as SE2 (not on P1) → `not_authorized`.
- [ ] RED, then implement, then GREEN. Commit: `feat(db): attendance corrections, flags and boards`.

### Task 5: Pay, payments, contractor requests, chowk, settlements

**Files:** `…0005_pay.sql`, `026_pay.test.sql`

**Interfaces:**
- `day_pay_paise(p_worker uuid, p_day attendance_days) returns bigint`. Internal. Uses the day-type table and the pay profile; OT counts only when `ot_approved`.
- `worker_earnings(p_worker uuid, p_from date, p_to date) returns bigint`. Granted; requires `can_view_pay`, self, or `labour.manage`.
  - The sum of `day_pay_paise`.
  - For monthly staff, weekly-off days and holidays with no row count as `week_off` / `holiday`.
- `person_balance(p_worker uuid, p_contractor uuid, p_before date default null) returns table(earned bigint, paid bigint, in_process bigint, advance bigint)`. Granted, same rule. It counts everything after the last settlement and, when `p_before` is set, only dates before it.
  - `earned`: for a worker, earnings plus the carried balance; for a contractor, the sum of approved request amounts plus the carried balance.
  - `paid`: confirmed payments, by `paid_on`.
  - `in_process`: pending and pending_verification payments.
  - `advance`: `max(paid + in_process − earned, 0)`.
- Task 4's `my_attendance` is redefined here to add `earned_paise`, `paid_paise`, `in_process_paise` and `advance_paise` from `person_balance`.
- `record_payment(p_firm uuid, p_payment jsonb) returns uuid`. Requires `payroll.manage`.
  - Keys: `party`, `worker_id`/`contractor_id`, `kind` (`wage` | `advance`), `amount_paise`, `paid_on`, `mode`, `reference`, `project_id?`, `note`.
  - Creates `pending_verification`.
  - `paid_on` on or before the settlement → `period_settled`.
  - For a worker, if paid + in process + this amount − earned (from `person_balance`) is over `max_advance_paise` → `advance_limit`. Any overpayment is an advance, whatever the `kind`.
- `create_contractor_request(p_firm uuid, p_project uuid, p_amount bigint, p_kind contractor_request_kind, p_stage request_stage, p_note text) returns uuid`.
  - Only by the contractor (`my_contractor_id`) on a project they belong to.
  - Status `requested`, party `contractor`, kind `contractor_request`.
  - Allowed in the grace period (free-role action).
- `decide_contractor_request(p_payment uuid, p_approve boolean, p_reason text)`. Requires `approvals.approve` or `payroll.manage`. `requested` → `pending` / `rejected`; a reason is required to reject.
- `mark_payment_paid(p_payment uuid, p_paid_on date, p_mode payment_mode, p_reference text)`. Requires `payroll.manage`. `pending` → `pending_verification`; sets `marked_paid_by`; the settled-period check applies.
- `confirm_payment(p_payment uuid)`. Requires `payroll.manage`, and the caller is not `marked_paid_by` unless admin. `pending_verification` → `confirmed`. Other states give `invalid_state`.
- `add_chowk_entry(p_project uuid, p_date date, p_trade text, p_headcount int, p_rate bigint, p_days numeric) returns uuid`.
  - Requires `labour.manage` or `attendance.mark` on the project.
  - Creates the entry and a `pending` chowk payment of `amount_paise`.
  - The settled-period check applies, against the firm's latest chowk settlement: `labour_settlements` with both person columns null is allowed for chowk at firm level.
- `settle_party(p_worker uuid, p_contractor uuid, p_up_to date, p_write_off boolean, p_reason text) returns uuid`. Requires `payroll.manage`; write-off is admin only and needs a reason.
  - Stores `balance_paise` = earned − paid up to the date, or 0 when written off.
  - `up_to` must be after the previous settlement.
- `list_payments(p_firm uuid, p_filter text) returns setof jsonb`. `p_filter`: `to_approve`, `to_pay`, `to_confirm`, `all`. Includes the party name, project and status.

- [ ] **Test:**
  - Daily W1 at ₹700 with OT ₹100/h. Days: present, half, `present_1_5`, `present_ot` with 2 h not approved, `missed_punch_out`. `worker_earnings` = 700 + 350 + 1050 + 700 + 350 = ₹3,150. After `approve_ot` it is ₹3,350.
  - Monthly worker at ₹30,000 for Nov 2026 (30 days), weekly off Sunday, 25 present days, no other rows: earnings = 30000/30 × (25 + 5 Sundays) = ₹30,000.
  - **Review Focus #4:** W1's `max_advance` is ₹2,000 and earnings ₹3,350. A payment of ₹5,000 is accepted (advance 1,650). A further ₹500 → `advance_limit`.
  - `my_attendance` as L has no `ot_hours` key and shows `advance_paise` 165000 (**Review Focus #5**).
  - Contractor flow:
    - K1 raises ₹50,000 running → `requested`
    - PM approves → `pending`
    - AC marks it paid by UPI → `pending_verification`
    - AC confirming → `not_authorized` (same person); the admin confirms → `confirmed`
  - Chowk: 3 masons × ₹900 × 2 days gives a ₹5,400 pending payment.
  - **Review Focus #3:** `settle_party(W1, up_to the 10th)`, then a payment dated the 9th → `period_settled`.
  - Write-off: as AC → `not_authorized`; as the admin with a reason → balance 0.
- [ ] RED, then implement, then GREEN. Commit: `feat(db): earnings, payments, contractor requests, chowk and settlements`.

### Task 6: Salary sheets

**Files:** `…0006_salary.sql`, `027_salary.test.sql`

**Interfaces** (granted; `payroll.manage`):
- `generate_salary_sheet(p_firm uuid, p_month date) returns uuid`.
  - Creates the sheet, or regenerates a `draft`; `approved`/`paid` gives `invalid_state`.
  - One line per active worker with attendance in the month or a monthly salary:
    - `gross` = `worker_earnings` for the month without OT
    - `ot` = approved OT
    - `allowances` and `deductions` from the profile
    - `due` = gross + ot + allowances − deductions
    - `advance_recovered` = `min(advance from person_balance(p_before = month start), due)`
    - `paid_in_month` = this worker's non-rejected payments dated in the month (a new column on `salary_sheet_lines`)
    - `net` = `max(due − advance_recovered − paid_in_month, 0)`
- `approve_salary_sheet(p_sheet uuid)`: `draft` → `approved`; afterwards the month's days can't be corrected (`period_settled`).
- `mark_salary_paid(p_sheet uuid, p_paid_on date, p_mode payment_mode)`: `approved` → `paid`, creating one `salary` payment (`pending_verification`) per line with net > 0.
- `get_salary_sheet(p_sheet uuid) returns jsonb`: the sheet plus lines with worker names.

- [ ] **Test:**
  - Daily worker W5 at ₹700 (max advance ₹2,000), paid an advance of ₹1,650 on 31 Oct with no October days, then November days giving gross ₹3,350 (as in Task 5): the line has `advance_recovered` 165000 and `net` 170000.
  - A worker with an advance bigger than the gross has `net` 0 and recovers only the gross (**Review Focus #4**).
  - Regenerating a draft gives the same totals.
  - `approve`, then `generate` → `invalid_state`.
  - `correct_attendance` in that month → `period_settled`.
  - `mark_salary_paid` creates 2 payments.
- [ ] RED, then implement, then GREEN. Commit: `feat(db): monthly salary sheets with advance recovery`.

### Task 7: Daily plan

**Files:** `…0007_plan.sql`, `028_plan.test.sql`

**Interfaces** (granted):
- `set_day_plan(p_firm uuid, p_date date, p_project uuid, p_entries jsonb) returns int`.
  - Requires `plan.manage` and a view of the project.
  - Replaces that project's entries for the date. Entries: `{worker_id}` | `{contractor_id}` | `{chowk_trade, chowk_count}`, each with an optional note.
- `day_plan(p_firm uuid, p_date date) returns setof jsonb`: entries with names and the project name, for visible projects. A person sees their own.
- `plan_conflicts(p_firm uuid, p_date date) returns table(worker_id uuid, contractor_id uuid, name text, project_names text[])`: people booked at more than one project that date.

- [ ] **Test:**
  - Plan W1 at P1 and P2 for tomorrow: `plan_conflicts` returns W1 with 2 projects.
  - W1 (a member of P1 and P2) punching at P2 when planned only at P1 → `wrong_site` true.
  - Labour calling `set_day_plan` → `not_authorized`.
  - `day_plan` as W1 shows only their own entries.
- [ ] RED, then implement, then GREEN. Commit: `feat(db): daily plan and double-booking check`.

### Task 8: App models, repository, offline punch queue, geo

**Files:**
- Create: `features/labour/models/labour.dart`, `data/labour_repository.dart`, `logic/punch_queue.dart`, `logic/geo.dart`, `state/labour_providers.dart`, `test/helpers/fake_labour_repository.dart`
- Modify: `app_error.dart` and arb (5 codes)
- Test: `test/features/labour/{models_test,punch_queue_test,geo_test}.dart`

**Interfaces:**
- Enums mirroring the DB enums, with `.db`/`fromDb`. `AttendanceDayType` has `double unitsFor(PayType)`, using the Global Constraints table.
- Models: `Worker`, `Contractor`, `Person` (sealed: `WorkerPerson`/`ContractorPerson`), `Punch`, `AttendanceDay`, `BoardRow`, `MyAttendance`, `Payment`, `SalarySheet`, `SalaryLine`, `PlanEntry`, `PlanConflict`, `ChowkEntry`, `LabourProfile`.
- `abstract interface class LabourRepository`: one method per granted RPC, named in lower camel case. It also has `uploadPunchPhoto(firmId, punchId, bytes) → path`.
- `double distanceMetres(double lat1, double lng1, double lat2, double lng2)`: haversine with R = 6371000.
- `class PendingPunch { String id; Map<String,Object?> json; List<Uint8List> photos; DateTime queuedAt; }`
- `class PunchQueue`:
  - `PunchQueue(LabourRepository repo, QueueStore store)`
  - `Future<void> enqueue(PendingPunch p)`
  - `Future<int> flush()`: for each queued punch, upload its photos, call `recordPunch`, and remove it on success; returns how many synced. Errors stop the flush:
    - `AppErrorCode.network`: the punch stays queued.
    - A server refusal: the punch is moved to `failed` with its code, shown to the user.
  - `Stream<int> pending`
- `QueueStore`: `SharedPrefsQueueStore` (key `punch_queue.<userId>`; at most 20 entries, oldest dropped with a warning) and `MemoryQueueStore` for tests.
- Flush triggers: after enqueue, on app resume (`AppLifecycleListener`) and every 30 s while items wait.

- [ ] **Test:**
  - `distanceMetres(19.1,72.85,19.1045,72.85)` ≈ 500 (±5).
  - `AttendanceDayType.weekOff.unitsFor(PayType.daily) == 0` and `unitsFor(PayType.monthly) == 1`.
  - Queue:
    - **Review Focus #1:** with the fake repo throwing `network` once, `flush` returns 0 and 1 stays pending. A second `flush` returns 1, the fake saw `recordPunch` twice with the same id, and the photo uploaded to the same punch path.
    - A `not_punched_in` from the fake moves the punch to `failed`.
  - `appErrorFrom` maps the 5 new codes.
- [ ] RED, then implement, then GREEN (`flutter test`, `flutter analyze`). Commit: `feat(app): labour models, repository and offline punch queue`.

### Task 9: My attendance and the punch sheet

**Files:** `ui/my_attendance_page.dart`, `ui/punch_sheet.dart`, router, shell; test `test/features/labour/my_attendance_page_test.dart`

**Behaviour:**
- `/me/attendance` shows a big "Punch in" or "Punch out" button, based on the open punch from `my_attendance`, plus a month calendar coloured by day type, a "Waiting to sync: n" chip, and totals: earned, paid, advance, in process.
- **Punch in:**
  1. Front-camera selfie (`Pickers.photos(camera: true)`), required.
  2. A location fix (`currentLocation()`), with an 8 s timeout giving no fix.
  3. If the distance to the project is over the geofence, show "You're {d} m from the site." with a "Punch anyway (10)" countdown button.
  4. Contractors enter a headcount (required, ≥ 1).
  5. Projects come from the caller's projects. A wrong-site warning comes from today's plan.
  6. Enqueue, then flush.
- **Punch out:** a camera-only work photo (required), then enqueue.

- [ ] **Test** (fake repo, pickers and location):
  - When not punched in, the "Punch in" button shows. After a selfie and a fix 10 m away, `enqueue` gets kind `in` with 1 photo.
  - A fix 500 m away shows "You're 500 m from the site." The confirm stays disabled until the 10 s countdown (`tester.pump(Duration(seconds: 10))`).
  - A contractor can't confirm without a headcount.
  - With the fake queue holding 2 items, "Waiting to sync: 2" shows.
  - When punched in, "Punch out" requires a work photo.
- [ ] RED, then implement, then GREEN. Commit: `feat(app): self punch with selfie, geofence countdown and offline queue`.

### Task 10: Labour hub: Today and Plan tabs

**Files:** `ui/labour_hub_page.dart`, `ui/today_tab.dart`, `ui/plan_tab.dart`; tests `today_tab_test.dart`, `plan_tab_test.dart`

**Today tab** (project and date pickers): `attendance_board` rows show the name, day type chip, punch times, and red "Off-site {d} m" / "Wrong site" / "Flagged" chips.
- "Confirm headcount" (with `attendance.mark`)
- "Correct" sheet: day type, OT hours, reason required
- "Approve OT"
- "Clear flag" (admin)
- "Mark crew": multi-select workers, day type, group photo (required)

**Plan tab** (date picker, default tomorrow): per project, add workers, contractors and chowk trade × count, then save (`set_day_plan`). A red banner lists the `plan_conflicts` names and their projects.

- [ ] **Test:**
  - A board row with `off_site` 480 shows "Off-site 480 m".
  - Correct with an empty reason keeps Save disabled; `present` with reason "Forgot" calls `correctAttendance(w1, null, date, present, 'Forgot', 0)`.
  - Mark crew with no photo is disabled.
  - The plan conflict for W1 at "Sharma Residence" and "Kapoor Villa" shows the banner "Ramesh is booked at Sharma Residence and Kapoor Villa".
- [ ] RED, then implement, then GREEN. Commit: `feat(app): attendance board, crew marking, corrections and daily plan`.

### Task 11: People and Payments tabs

**Files:** `ui/people_tab.dart`, `ui/worker_sheet.dart`, `ui/payments_tab.dart`; tests `people_tab_test.dart`, `payments_tab_test.dart`

**People tab:** workers and contractors (search).
- The worker sheet holds the pay profile: daily or monthly, wage or salary, OT rate, allowances, deductions, max advance, weekly offs, contractor, and a linked member.
- The person detail shows the balance (`person_balance`) and buttons for "Pay / advance", "Settle up to…", "Ledger PDF".

**Payments tab:** filter chips To approve, To pay, To confirm, All.
- Contractor requests get Approve and Reject (reason).
- "Mark paid" asks for the date, mode and reference.
- "Confirm" is hidden when the caller marked the payment paid, unless admin.
- "Add chowk labour" asks for the project, date, trade, headcount, rate and days, with the amount shown live.

- [ ] **Test:**
  - A monthly worker without a salary keeps Save disabled.
  - A fake `advance_limit` shows "That would take the advance over this person's limit."
  - Chowk with 3 × ₹900 × 2 shows "₹5,400" and calls `addChowkEntry(p1, date, 'Mason', 3, 90000, 2)`.
  - On a payment marked by me, Confirm is hidden.
- [ ] RED, then implement, then GREEN. Commit: `feat(app): people, pay profiles, payments and chowk labour`.

### Task 12: Salary tab, PDFs, Home cards

**Files:** `ui/salary_tab.dart`, `logic/labour_pdf.dart`, home page; tests `salary_tab_test.dart`, `labour_pdf_test.dart`, home cards test

**Interfaces:**
- `Future<Uint8List> payslipPdf(AppLocalizations, SalarySheet, SalaryLine, String firmName)`
- `Future<Uint8List> monthlyLabourReportPdf(AppLocalizations, String firmName, DateTime month, List<AttendanceDay>, List<Punch>)`: calendar and punch table
- `Future<Uint8List> ledgerPdf(AppLocalizations, String personName, List<Payment>, int earnedPaise)`
- Amounts read "Rs." (the Stage 3 font ruling).

**Behaviour:**
- **Salary tab:** month picker, then Generate, Approve and Mark paid; a lines table (paid units, gross, OT, allowances, deductions, advance recovered, net); a "Payslip" action per line.
- **Home cards:** "{n} off-site punches today", "{n} missed punch-outs" and "{n} double bookings tomorrow", each hidden at 0 and tapping through to Labour. The Labour nav item and the hub route are added here if not already.

- [ ] **Test:**
  - Each PDF starts with `%PDF`.
  - The salary tab with a fake draft: tapping Approve calls `approveSalarySheet`, and a line shows net "₹1,700" and advance "₹1,650".
  - Home with 2 off-site punches shows "2 off-site punches today".
- [ ] RED, then implement, then GREEN. Commit: `feat(app): salary sheets, payslip and ledger PDFs, labour home cards`.

### Task 13: Stage 4 acceptance (local)

- [ ] Run both suites and record the counts.
- [ ] **Web run** with seed users (admin, accountant, site engineer, labour linked to a worker, contractor). Steps that need a camera go through the same RPCs as that user, as in Stage 3.
  1. Worker punches in near the site, then out → Present.
  2. A punch 500 m away is flagged off-site, and the board shows it.
  3. Contractor with headcount 8, confirmed as 7.
  4. Crew marking for 2 workers.
  5. Missed punch-out closes.
  6. Absent → Present correction is flagged; the admin clears it.
  7. Plan conflict banner.
  8. Contractor request through to confirmed.
  9. Chowk entry.
  10. Salary sheet with advance recovery, then payslip.
  11. Settle, and see an edit refused.
  12. **Offline:** in the browser, block the network, punch, restore it, and the punch syncs once.
- [ ] Windows: build the signed MSIX.
- [ ] Write `docs/acceptance/stage-4.md`, then commit: `docs: stage 4 acceptance`.
