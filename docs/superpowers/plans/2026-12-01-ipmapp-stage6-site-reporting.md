# IPMAPP Stage 6 (Site reporting) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Firms can report from site and stay on top of exceptions:
- transport, machine and tool requests go through approval, vendor assignment, and pickup/drop with proof photos, and their vendor bills link back
- a daily progress report (DPR) per project per day reuses attendance, plans, activity updates, deliveries and issues, records material used, and exports to PDF
- each role gets a dashboard on Home
- exception alerts land in an in-app inbox and, by preference, by email
- standard reports export to PDF and Excel, and can be emailed on a daily, weekly or monthly schedule

**Architecture:**
- Same model as Stages 1–5: firm-scoped tables, RLS reads, `security definer` RPC writes.
- **One generic report shape** (`report_table`: title, columns, rows) feeds both the app's PDF/Excel export and the scheduled email PDFs.
- **Alerts:**
  - Raised in SQL, by triggers on the events and an hourly sweep.
  - Each lands as a row in `notifications` (one per recipient, de-duplicated by a key).
  - An email is queued in `email_outbox` when the person's preferences say so.
- **Edge Functions** (Deno, TypeScript) do two things: drain the outbox through Resend, and build the scheduled report PDFs (pdf-lib). `pg_cron` + `pg_net` call them in staging and production.

**Tech Stack:**
- The Stage 1–5 stack.
- Supabase Edge Functions on Deno 2, using `npm:@supabase/supabase-js@2` and `npm:pdf-lib@1.17.1`.
- Resend's HTTPS API for email.
- Supabase Realtime for the inbox badge.
- No new Flutter packages.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md`:
- §6.12 (transport and machines)
- §6.13 (DPR)
- §6.17 (dashboards, exception alerts, reports)
- §6.20 (notifications: in-app inbox and email; users choose)
- §8 (Edge Functions, `pg_cron`, Realtime)

The Global Constraints of Stages 1–5 apply.

**Owner decisions (1 Dec 2026):**
- **Push (FCM) is not in this stage.** The in-app inbox and email come now; push comes in a follow-up once the owner's Firebase project exists.
- **Email goes through Resend.**
- **The Edge Runtime image may be pulled** for local function tests.

**Branch:** `stage-6-site-reporting`, cut from `main`.

## Global Constraints

- **Stage 1–5 rules still apply:**
  - RLS on every table
  - RPCs granted explicitly
  - `assert_firm_writable` on every write
  - money in `bigint` paise
  - every UI string in `app_en.arb`
  - repositories watch `signedInScopeProvider`
  - lists use `order(..., ascending: true)` unless newest-first is meant
  - enum values added with `alter type … add value` go in their own migration
  - pgTAP tests call internal helpers (`ist_date`, …) as superuser
- **Dates are IST.** A "day" is `public.ist_date(...)`. Weeks start on **Monday**; months start on the **1st**.
- **Requests waiting:** "waiting more than 2 days" means submitted more than **48 h** ago and still pending approval.
- **Transport numbers:** `TM-0001`, per firm. Stock transfers already use `TR-`.
- **Email:**
  - **Secrets:** `RESEND_API_KEY` and `EMAIL_FROM` (e.g. `IPMAPP <reports@yourdomain>`).
  - **Optional `RESEND_API_URL`:** default `https://api.resend.com/emails`; tests point it at a stub.
  - **No key:** outbox rows are marked `skipped`, never sent.
  - **Retries:** an email is tried at most **5** times, then marked `failed`.
- **Notification categories** (enum `alert_kind`): `budget_crossed`, `off_site_punch`, `missed_punch_out`, `low_stock`, `overdue_snag`.
  - Each user chooses per category: **in-app** (default on) and **email** (default off).
  - "Overdue follow-ups" (spec §6.17) belong to CRM leads, Stage 7.

**Permissions** (new keys, with default roles; admin holds all):

| Key | Description | Default roles |
|---|---|---|
| `dpr.submit` | Fill and submit daily progress reports | `{project_manager, site_engineer}` |
| `reports.manage` | Report schedules and recipients | `{project_manager, accountant}` |

- **Transport requests** reuse the material-request keys:
  - raise: `materials.request`
  - approve: `approvals.approve`
  - assign a vendor: `materials.buy`
  - pickup and drop: the assigned rider, or `materials.buy`
- **Reopening a submitted DPR** needs `approvals.approve`.

**New error code:** `already_submitted`: "This report is already submitted." Reopen it first.

**Storage** (in `project-files`):
- `{firm}/transport/{request_id}/{uuid}.jpg`: read by whoever can see the request; write by the raiser, the assigned rider or `materials.buy`.
- A new private bucket `reports` holds `{firm}/{run_id}.pdf`. It has no client policies; only Edge Functions use it.

**Routes:**
- `/transport` (list), `/transport/new?project=&activity=`, `/transport/:id`
- `/dpr?project=&date=` (one project-day)
- `/inbox` and `/settings/notifications`
- `/reports` (reports, exports and schedules)
- Nav gains **Reports** for core roles. An inbox bell with an unread badge sits in the app bar.

## Calls made in this plan (the owner can override)

- **Transport, machine and tool** are one table with a `kind`.
  - Statuses: `draft → pending_approval → approved → assigned → in_progress (picked up) → completed`, plus `rejected` and `cancelled`.
  - The spec's "Open" covers draft through assigned.
- **The DPR reuses facts instead of retyping them:**
  - manpower comes from the daily plan and attendance
  - work done comes from the day's activity progress updates (Stage 2) and their photos
  - materials received come from the day's deliveries
  - issues come from issues raised that day plus a hindrances note
  - tomorrow's plan comes from the next day's daily plan plus a note
- **Material used is entered in the DPR** and posts a stock `consumption` movement, so stock falls as material is used.
- **Submitting a DPR stores a snapshot** of its computed sections, so later edits elsewhere don't change a submitted report. A submitted DPR can be reopened by an approver.
- **"Shareable to the client portal"** is a `shared_with_client` flag set by an approver. The portal that shows it is Stage 7.
- **Offline DPR drafts:** the DPR's text fields are cached on the device (like Stage 4's labour cache) and saved when back online. Photos go through the existing activity-update flow.
- **Alerts:**
  - **Off-site punches, missed punch-outs and low stock** are raised by triggers as they happen.
  - **Budget crossed and overdue snags** are raised by an hourly sweep, `raise_alerts()`.
  - Each alert is raised **once** per thing: per punch, per day, per item and location crossing, per project × head crossing, per snag.
- **Recipients** are active members holding the category's permission who can see the project:

  | Category | Permission |
  |---|---|
  | budget crossed | `budgets.manage` or `money.view` |
  | off-site punch | `attendance.mark` |
  | missed punch-out | `attendance.correct` |
  | low stock | `stock.adjust`, plus the people watching that item |
  | overdue snag | the snag owner, plus `approvals.approve` |

  Admins get every category.
- **Scheduled reports:**
  - Kinds: `dpr` (daily, one project), `project_summary` and `payments` (weekly or monthly).
  - Each email carries the PDF as an attachment.
  - Recipients are typed email addresses: owners often send to partners and clients who have no login.
- **Reports in the app:** project summary, spend by project and head, payments register, attendance summary (month), and the DPR. Each exports to PDF and Excel from the same `report_table`.
- **Dashboards** are server-computed by `dashboard(firm)`. Home shows a section for each role the person holds; the Stage 4–5 alert cards stay.

## Review Focus

1. **Material used vs stock and lock.**
   - Using more than the site holds gives `insufficient_stock`.
   - Recording use on a day whose DPR is submitted gives `already_submitted`.
   - A submitted DPR's snapshot doesn't change after a later activity update for that day.

   Test: Task 3.
2. **Alert duplicates and leaks.**
   - The same off-site punch, low-stock crossing, over-budget head or overdue snag notifies each recipient once, even if the sweep runs twice.
   - A site engineer not on the project gets nothing.
   - Another firm gets nothing.

   Test: Task 5.
3. **Schedule timing.**
   - A daily schedule is due once per IST day.
   - A weekly schedule is due once per Monday-starting week.
   - A monthly schedule is due once per month.
   - Two sweeps in the same period claim it once. A run reports the period just ended: yesterday, last week, last month.

   Test: Task 7.
4. **Outbox delivery.**
   - A failed send is retried and gives up after 5 tries.
   - A row claimed by one run isn't sent again by a second, overlapping run (a lease of 10 minutes).
   - With no API key, rows are `skipped`.

   Test: Task 7 (SQL) and Task 8 (function).
5. **Visibility.**
   - Transport requests and DPRs are seen only by project viewers.
   - A person sees only their own notifications.
   - `report_table('payments')` needs `money.view` or `accounts.manage`.
   - `report_table('attendance')` needs `payroll.manage` or `labour.manage`.

   Test: Task 1, Task 4 and Task 6.

---

## File Structure

```
supabase/migrations/20261206000001_site_enums.sql        # add 'consumption' to stock_move_kind
  …0002_site_schema.sql       # enums, tables, permissions, helpers, RLS, storage, realtime publication
  …0003_transport.sql         # transport / machine / tool requests; bills link
  …0004_dpr.sql               # DPR assembly, drafts, submit/reopen, material use, sharing
  …0005_notifications.sql     # inbox, preferences, notify(), email enqueue
  …0006_alerts.sql            # triggers + raise_alerts() sweep (+ pg_cron)
  …0007_dashboards.sql        # dashboard(firm)
  …0008_reports.sql           # report_table(), schedules, due/claim/complete runs, outbox claim/mark (+ cron → functions)
supabase/functions/send-emails/index.ts
supabase/functions/scheduled-reports/index.ts
supabase/functions/_shared/{client.ts, pdf.ts, resend.ts}
scripts/test-functions.mjs      # local e2e: Resend stub + function calls + DB checks
supabase/tests/database/040_site_rls … 047_reports (.test.sql)
app/lib/features/transport/ {models, data, state, ui}
app/lib/features/dpr/       {models, data, state, logic/dpr_pdf.dart, ui}
app/lib/features/notifications/ {models, data, state, ui}
app/lib/features/reports/   {models, data, state, logic/table_export.dart, ui}
app/lib/features/home/ui/dashboard_sections.dart
```

---

### Task 0: Branch, ledger, Edge Runtime
- [ ] `git checkout -b stage-6-site-reporting main`. Run `sdd-workspace` on this plan. Commit the plan (`docs: stage 6 plan`).
- [ ] Baseline: `npx supabase db reset && npx supabase test db` and `cd app; flutter analyze; flutter test`. Expected: PASS (670 checks in 40 files / 222 tests).
- [ ] Create `supabase/functions/hello/index.ts`, returning `{ok:true}`. Restart with `npx supabase stop && npx supabase start`; this pulls the Edge Runtime image, as the owner approved.
  - Run `curl -s http://127.0.0.1:54321/functions/v1/hello -H "Authorization: Bearer <anon key>"`. Expected: `{"ok":true}`.
  - Delete `hello` afterwards.
  - Ruling if the image can't start: function tests run on staging only.

### Task 1: Schema, visibility, RLS, storage

**Files:** `…0001_site_enums.sql`, `…0002_site_schema.sql`, `040_site_rls.test.sql`

- **`…0001`:** `alter type public.stock_move_kind add value 'consumption';`

**Enums:**

| Enum | Values |
|---|---|
| `transport_kind` | `transport, machine, tool` |
| `transport_status` | `draft, pending_approval, approved, assigned, in_progress, completed, rejected, cancelled` |
| `dpr_status` | `draft, submitted` |
| `alert_kind` | `budget_crossed, off_site_punch, missed_punch_out, low_stock, overdue_snag` |
| `outbox_status` | `queued, sending, sent, failed, skipped` |
| `report_kind` | `dpr, project_summary, payments, spend, attendance` |
| `report_frequency` | `daily, weekly, monthly` |

**Tables** (each has `id uuid pk` and `firm_id`):

| Table | Columns |
|---|---|
| `transport_requests` | `number int` (unique per firm), `project_id`, `activity_id null`, `kind`, `status`, `title 1..200`, `details`, `from_location`, `to_location`, `qty numeric null`, `needed_on date`, `days numeric null` (machines/tools), `requested_by`, `submitted_at`, `approved_by`, `approved_at`, `reject_reason`, `vendor_id null`, `rider_id null`, `amount_paise bigint null` (agreed), `pickup_photos text[]`, `drop_photos text[]`, `picked_up_at`, `completed_at`, `created_at`, `updated_at` |
| `dprs` | `project_id`, `date`; unique `(project_id, date)`; `status`, `manpower_note`, `hindrances`, `safety`, `tomorrow_note`, `weather`, `snapshot jsonb null`, `shared_with_client bool default false`, `submitted_by`, `submitted_at`, `updated_by`, `updated_at` |
| `notifications` | `user_id`, `kind alert_kind`, `title 1..200`, `body`, `link text` (an app route), `project_id null`, `dedupe_key text`, `read_at null`, `created_at`; unique `(user_id, dedupe_key)` |
| `notification_prefs` | pk `(user_id, firm_id, kind)`, `in_app bool default true`, `email bool default false` |
| `email_outbox` | `to_email`, `subject`, `html`, `attachment_path null`, `attachment_name null`, `status outbox_status default 'queued'`, `attempts int default 0`, `lease_until timestamptz null`, `last_error`, `provider_id`, `notification_id null`, `report_run_id null`, `created_at`, `sent_at` |
| `report_schedules` | `kind`, `frequency`, `project_id null`, `recipients text[]` (1..20 emails), `send_hour int 0..23` (IST), `active bool`, `created_by`, `created_at` |
| `report_runs` | `schedule_id`, `period_start date`, `period_end date`, `status text` (`claimed`, `done`, `failed`), `pdf_path`, `error`, `created_at`; unique `(schedule_id, period_start)` |

- `purchase_bills` gains `transport_request_id uuid null → transport_requests`.

**Permissions:** insert `dpr.submit` and `reports.manage`.

**Helpers** (`stable security definer`):
- `can_view_transport(p_id uuid) returns boolean`: `can_view_project(project_id)`. Granted.
- `user_has_permission(p_firm uuid, p_user uuid, p_key text) returns boolean`: `has_permission`'s logic for any user. Internal.
- `user_sees_project(p_user uuid, p_project uuid) returns boolean`: active member, and either a project member or holding a role in `{admin, accountant, purchase_manager}`. Internal.

**Read policies:**

| Table | Policy |
|---|---|
| `transport_requests` | `can_view_transport(id)` |
| `dprs` | `can_view_project(project_id)` |
| `notifications`, `notification_prefs` | `user_id = auth.uid()` |
| `email_outbox`, `report_runs` | `using (false)` (server only) |
| `report_schedules` | `has_permission(firm_id, 'reports.manage')` |

- **Realtime:** `alter publication supabase_realtime add table public.notifications;`
- **Storage:**
  - Add a `transport` branch to `can_access_project_file`, as in Global Constraints. Redefine the Stage 5 (`0002_money_schema`) version, keeping every branch.
  - Create the bucket `reports` (private, 10 MB, `application/pdf`) with no policies.
- **Audit triggers** on `transport_requests`, `dprs` and `report_schedules`.

- [ ] **Step 1: Write `040_site_rls.test.sql`.**
  - The guard (001) still passes.
  - Sunil (site engineer on Sharma) sees a seeded transport request and DPR for Sharma.
  - SE2 (not on Sharma) sees 0 of each.
  - Another firm sees 0.
  - Asha sees her own notification row and not Sunil's.
  - No signed-in user selects any row from `email_outbox` or `report_runs`.
  - Storage: Sunil can write `{firm}/transport/{request}/a.jpg` for his request; SE2 can't read it.
- [ ] **Step 2:** Run `npx supabase db reset && npx supabase test db`. Expected: FAIL in 040 only.
- [ ] **Step 3:** Write both migrations.
- [ ] **Step 4:** Run it. Expected: PASS, guard tests included.
- [ ] **Step 5:** Commit `feat(db): site reporting schema, visibility and storage`.

### Task 2: Transport, machine and tool requests

**Files:** `…0003_transport.sql`, `041_transport.test.sql`

| RPC | Rule |
|---|---|
| `create_transport_request(p_project uuid, p jsonb) returns uuid` | `materials.request` and `can_view_project`. Keys: `kind`, `title`, `details`, `activity_id?` (must be the project's), `from_location`, `to_location`, `qty`, `needed_on` (≥ IST today, else `invalid_dates`), `days`. Number from `next_doc_number(firm, 'transport_requests')`; extend Stage 5 `next_doc_number` with that table. Status `draft`. |
| `update_transport_request(p_id uuid, p jsonb) returns void` | The raiser, while `draft` (else `invalid_state`). |
| `submit_transport_request(p_id uuid)` | The raiser: `draft → pending_approval`, sets `submitted_at`. |
| `decide_transport_request(p_id uuid, p_approve boolean, p_reason text)` | `approvals.approve`: `pending_approval → approved` or `rejected`; rejecting needs a reason. |
| `assign_transport(p_id uuid, p_vendor uuid, p_rider uuid, p_amount bigint)` | `materials.buy`: `approved → assigned`. The vendor must belong to the firm; the rider must be an active member or null; amount ≥ 0 or null. |
| `start_transport(p_id uuid, p_photos text[])` | The rider or `materials.buy`: `assigned → in_progress`. At least one photo, each under `{firm}/transport/{id}/` and existing in storage. Sets `picked_up_at`. |
| `complete_transport(p_id uuid, p_photos text[])` | The same rights and photo rule: `in_progress → completed`, sets `completed_at`. |
| `cancel_transport(p_id uuid)` | The raiser before approval; `materials.buy` or `approvals.approve` up to `assigned`. |
| `list_transport_requests(p_firm uuid, p_filter text) returns setof jsonb` | Filters: `mine`, `to_approve`, `open` (pending_approval through in_progress), `all`. Visible rows only, newest first, with project, activity, vendor and rider names. |
| `record_purchase_bill(p jsonb)` | Redefined from the Stage 5 fix migration: an optional `transport_request_id` (a completed or in-progress request of that vendor) is stored on the bill. |

- [ ] **Step 1: Write `041_transport.test.sql`.**
  - Sunil raises a machine request (`kind machine`, "Concrete mixer", `days 2`, `needed_on` tomorrow): number 1, `draft`.
  - Submit: `pending_approval`.
  - Sunil deciding his own request: `not_authorized`. Ravi approves: `approved`.
  - Priya assigns vendor Steel House and rider Raju at ₹3,000: `assigned`.
  - Raju starts with no photo: `invalid_input`. With a stored photo: `in_progress`.
  - Raju completes with a drop photo: `completed`.
  - A bill with `transport_request_id` stores the link; the same link with another vendor gives `invalid_input`.
  - `needed_on` yesterday: `invalid_dates`.
  - Rejecting without a reason: `invalid_input`.
  - SE2 `list_transport_requests(…, 'all')` returns 0.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): transport, machine and tool requests`.

### Task 3: Daily progress report

**Files:** `…0004_dpr.sql`, `042_dpr.test.sql`

**Interfaces (produced):**
- `get_dpr(p_project uuid, p_date date) returns jsonb`
  - Header: `id` (null when none yet), `status`, the text fields, `shared_with_client`, `submitted_by_name`, `submitted_at`.
  - `sections`: the stored `snapshot` when submitted, otherwise `dpr_sections(p_project, p_date)`.
  - Needs `can_view_project`.
- `dpr_sections(p_project uuid, p_date date) returns jsonb` (internal):
  - `manpower`:
    - `planned` = work plans that day (workers + contractors + Σ chowk_count)
    - `present` = attendance days at the project with `day_units > 0`, + Σ confirmed contractor headcounts that day, + Σ chowk headcount that day
    - `rows` [{name, kind, planned bool, day_type}]
  - `work`: activity updates that day, [{activity_code, activity_name, status, progress_pct, note, author, photo_count}]
  - `received`: deliveries at the project that day, [{item, unit, qty, request_number}]
  - `used`: consumption movements that day, [{id, item, unit, qty, note}]
  - `issues`: issues created that day, plus open issues, [{title, status, owner}]
  - `tomorrow`: work plans for date + 1, [{name, kind}]
  - `transport`: transport requests needed that day, [{number, title, status}]

| RPC | Rule |
|---|---|
| `save_dpr(p_project uuid, p_date date, p jsonb) returns uuid` | `dpr.submit` and `can_view_project`. Upserts the row with keys `manpower_note`, `hindrances`, `safety`, `tomorrow_note`, `weather`. A submitted DPR gives `already_submitted`. `p_date` in the future gives `invalid_dates`. |
| `submit_dpr(p_project uuid, p_date date) returns void` | Same rights. Saves `snapshot = dpr_sections(...)`, `status submitted`, `submitted_by` and `submitted_at`. |
| `reopen_dpr(p_dpr uuid) returns void` | `approvals.approve`: back to `draft`, clears the snapshot. |
| `share_dpr(p_dpr uuid, p_share boolean) returns void` | `approvals.approve`, submitted DPRs only (`invalid_state`). |
| `record_material_use(p_project uuid, p_date date, p_item uuid, p_qty numeric, p_note text) returns uuid` | `dpr.submit` and `can_view_project`. Details below. |
| `delete_material_use(p_movement uuid) returns void` | Same rights, the same day's DPR not submitted, and only `consumption` movements. |
| `list_dprs(p_project uuid, p_from date, p_to date) returns setof jsonb` | Date, status, shared flag, and present/planned counts. |

`record_material_use` details:
- `qty > 0`, else `invalid_input`.
- The DPR for that date submitted: `already_submitted`.
- `qty` greater than `stock_qty(item, project, null)`: `insufficient_stock`.
- Inserts a `stock_movements` row with `kind consumption`, `qty = -p_qty`, `reason = p_note`, and `created_at` at noon IST of `p_date`. A backdated use lands on its own day.

- [ ] **Step 1: Write `042_dpr.test.sql`.** The fixture has, on day D:
  - a plan for Ramesh and Mason, plus 2 chowk helpers
  - attendance for Ramesh (present) and Mason (absent)
  - 1 chowk entry of 2
  - a delivery of 30 cement
  - an activity update to 40 % with 1 photo
  - an issue "Water leak"
  - Ramesh planned for D+1

  Checks:
  - `get_dpr(p, D)`:
    - `manpower.planned = 4`, `present = 3`
    - `work[0].progress_pct = 40` and `photo_count = 1`
    - `received[0].qty = 30`
    - `issues` holds "Water leak"
    - `tomorrow` has 1 row
  - **Review Focus 1:**
    - Using 40 cement: `insufficient_stock`.
    - Using 10: stock goes to 20, and `used` has 1 row.
    - Submit: `status submitted`.
    - A new activity update on D afterwards: `get_dpr` still shows 1 work row (the snapshot).
    - `record_material_use` on D: `already_submitted`.
    - `save_dpr` on D: `already_submitted`.
  - Ravi reopens it: `draft`, and `get_dpr` now shows 2 work rows.
  - `share_dpr` on a draft: `invalid_state`.
  - Sunil `reopen_dpr`: `not_authorized`.
  - Labour user `save_dpr`: `not_authorized`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS. Stage 3's `019_stock` is unchanged; stock reads sum signed movements.
- [ ] **Step 5:** Commit `feat(db): daily progress report with material use and snapshots`.

### Task 4: Notifications inbox and preferences

**Files:** `…0005_notifications.sql`, `043_notifications.test.sql`

**Interfaces (produced, used by Tasks 5 and 7):**
- `notify(p_firm uuid, p_user uuid, p_kind alert_kind, p_title text, p_body text, p_link text, p_project uuid, p_dedupe text) returns boolean`. Internal.
  - Inserts into `notifications` unless `(user, dedupe)` exists, or the user's pref turns `in_app` off for that kind.
  - When the pref has `email` on and the user has an email, it also enqueues an `email_outbox` row: subject = title, html = a small template with the body and a link to `${app_url}/#${link}`, where `app_url` comes from `platform_settings` key `app_url`.
  - Returns true when it inserted.
- `alert_recipients(p_firm uuid, p_project uuid, p_kind alert_kind) returns setof uuid`. Internal. The table in "Calls made", via `user_has_permission` and `user_sees_project`.

| RPC | Rule |
|---|---|
| `list_notifications(p_firm uuid, p_unread_only boolean) returns setof notifications` | Own rows, newest first, limit 100. |
| `unread_count(p_firm uuid) returns int` | Own unread count. |
| `mark_read(p_ids uuid[])` and `mark_all_read(p_firm uuid)` | Own rows only. |
| `get_notification_prefs(p_firm uuid) returns table(kind alert_kind, in_app boolean, email boolean)` | Every kind, defaults filled in. |
| `set_notification_pref(p_firm uuid, p_kind alert_kind, p_in_app boolean, p_email boolean)` | Upsert own row. |

- [ ] **Step 1: Write `043_notifications.test.sql`.** As superuser:
  - `notify(f, asha, 'low_stock', 'Cement low', …, 'k1')` returns true; the same again returns false (Review Focus 2).
  - Asha's `unread_count` = 1; `mark_all_read` sets it to 0.
  - Asha turns email on for `low_stock`; the next notify queues 1 `email_outbox` row to her email, `queued`.
  - With `in_app` off for `budget_crossed`, notify returns false and inserts nothing.
  - `alert_recipients(f, sharma, 'off_site_punch')` contains Asha and Sunil (on the project) and not SE2.
  - `get_notification_prefs` returns 5 rows.
  - Sunil `mark_read` on Asha's row changes nothing.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run it. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): notification inbox, preferences and email queue`.

### Task 5: Exception alerts

**Files:** `…0006_alerts.sql`, `044_alerts.test.sql`

| Trigger or job | Raises |
|---|---|
| `after insert on punches` when `off_site` | `off_site_punch` to `alert_recipients(project)`. Title "Off-site punch · {person}"; body "{distance} m from {project}"; link `/labour?tab=today`; dedupe `off_site:{punch_id}`. |
| `after insert or update of day_type on attendance_days` when the new value is `missed_punch_out` | `missed_punch_out`. Dedupe `missed:{day_id}`. |
| `after insert on stock_movements` with `qty < 0` | When the location's stock drops below its threshold (it was ≥ before this row): `low_stock` to recipients + item watchers. Dedupe `low:{item}:{location}:{movement_id}`, so a later crossing alerts again. |
| `raise_alerts() returns int` (hourly; returns how many it raised) | `budget_crossed` for each project × head where `head_spent > budget`. Dedupe `budget:{project}:{head}:{budget_amount}`, so raising the budget re-arms it. `overdue_snag` for snags open with `due_date < ist today`. Dedupe `snag:{id}`. |

- `pg_cron`: schedule `raise-alerts` at `17 * * * *`, guarded like Stage 4.

- [ ] **Step 1: Write `044_alerts.test.sql`.**
  - Inserting an off-site punch for Ramesh at Sharma gives 1 notification each for Asha and Sunil, and 0 for SE2 and for another firm's admin.
  - A missed-punch-out day notifies the `attendance.correct` holders on the project.
  - With a threshold of 25 at Sharma and stock 30, consuming 10 raises `low_stock` once; consuming 1 more raises nothing.
  - Head over budget: `raise_alerts()` twice gives 1 notification per recipient (Review Focus 2). Raising the budget and overspending again raises a new one.
  - A snag due yesterday gives 1 `overdue_snag` for its owner, even after 2 sweeps.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS, with Stage 3–5 tests unchanged (alerts only add rows).
- [ ] **Step 5:** Commit `feat(db): exception alerts`.

### Task 6: Role dashboards

**Files:** `…0007_dashboards.sql`, `045_dashboards.test.sql`

`dashboard(p_firm uuid) returns jsonb`: one key per role the caller holds, among `owner`, `pm`, `site`, `accounts`. An admin gets all four.

| Key | Contents |
|---|---|
| `owner` | `projects` [{id, name, health, pct, budget_paise, spent_paise}] (active projects, red first); `payments` {vendor_due_7d_paise, client_balance_due_paise, to_confirm}; `expenses` {month_paise, to_approve}; `approvals` {material_requests, transport_requests, expenses, contractor_requests}; `stock_low`; `waiting_2d` [{kind, number, title, days}] (material and transport requests pending approval for more than 48 h) |
| `pm` | `projects` (where a member); `slipping` [{project, code, name, planned_end, days_late}] (top 10, not done, planned_end < today); `approvals` |
| `site` | `today_plan` [{project, name, kind}] (own projects, today); `attendance` {planned, present} today on own projects; `open_issues` [{project, title, days_open}] |
| `accounts` | `dues` {vendor_outstanding_paise, vendor_overdue_paise, client_balance_due_paise}; `unverified` {vendor, labour} (pending_verification counts); `bills_missing` {gst_missing, bill_pending_requests} (`missing_gst_bills` count + requests in `delivered_bill_pending`) |

- Money figures are included only with `money.view` or `accounts.manage`. Without them, those keys are null.

- [ ] **Step 1: Write `045_dashboards.test.sql`.**
  - Asha's dashboard has the 4 keys.
  - Sunil's has only `site`, with `today_plan` from a seeded plan and `open_issues` with 1 row.
  - Ravi's `pm.slipping` lists an overdue activity with `days_late` > 0.
  - A request submitted 3 days ago is in `owner.waiting_2d`; one submitted 1 day ago is not.
  - The accountant's `accounts.unverified.vendor` = 1 for a `pending_verification` vendor payment.
  - Ravi (PM, no money.view) has `owner` absent and no money in `pm`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run it. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): role dashboards`.

### Task 7: Report tables, schedules, runs and the outbox

**Files:** `…0008_reports.sql`, `046_reports.test.sql`

**Interfaces (produced, used by Task 8 and the app):**
- `report_table(p_firm uuid, p_kind report_kind, p_project uuid, p_from date, p_to date) returns jsonb`. Shape: `{title, subtitle, columns:[text], rows:[[text]], totals:[text]?}`. Values are strings, already formatted: money as `₹1,18,000`, Indian grouping.

| Kind | Rows | Who may read |
|---|---|---|
| `project_summary` | project, status, health, % complete, budget, spent, client balance due | spend columns need `can_view_spend`; client balance needs `can_view_accounts` (otherwise blank) |
| `spend` | project × head: budget, spent, committed, over | `can_view_spend` |
| `payments` | date, party, kind, mode, reference, amount: money out (vendor + labour, marked paid / confirmed) and money in (receipts) in the range, with totals | `can_view_accounts` |
| `attendance` | person, days present, half days, absent, OT hours for the range | `payroll.manage` or `labour.manage` |
| `dpr` | section, item, detail, for `p_project` on `p_from`, from `get_dpr` | `can_view_project` |

| RPC | Rule |
|---|---|
| `upsert_report_schedule(p_firm uuid, p jsonb) returns uuid` | `reports.manage`. Keys: `id?`, `kind`, `frequency`, `project_id` (required for `dpr`), `recipients` (1..20 valid emails, lowercased), `send_hour`, `active`. `dpr` must be daily; the others weekly or monthly. Otherwise `invalid_input`. |
| `delete_report_schedule(p_id uuid)` | `reports.manage`. |
| `list_report_schedules(p_firm uuid) returns setof report_schedules` | `reports.manage`. |
| `report_period(p_frequency report_frequency, p_now timestamptz) returns table(period_start date, period_end date)` | Immutable helper, IST: daily = yesterday; weekly = the previous Monday to Sunday; monthly = the previous calendar month. Internal. |
| `claim_due_reports(p_now timestamptz) returns setof jsonb` | Service only (granted to `service_role`). Details below. |
| `complete_report_run(p_run uuid, p_pdf_path text, p_error text)` | Service only. On success it enqueues one `email_outbox` row per recipient: subject "{title} · {period}", the attachment, and the name `{kind}-{period_start}.pdf`. Otherwise marks the run `failed`. |
| `claim_email_batch(p_limit int) returns setof email_outbox` | Service only. Details below. |
| `mark_email(p_id uuid, p_status outbox_status, p_provider_id text, p_error text)` | Service only. `sent` sets `sent_at`. A `failed` with attempts < 5 goes back to `queued`. |

`claim_due_reports` details:
- Takes active schedules whose `send_hour <= IST hour(p_now)` and which have no run for the current `report_period`.
- Inserts a `report_runs` row (`claimed`); a unique clash means another sweep already took it, so it is skipped.
- Returns `{run_id, schedule_id, firm_id, kind, project_id, period_start, period_end, recipients, table}`, where `table` = `report_table(...)` evaluated **as the schedule's creator** (permissions at creation).
  - To do that, set `request.jwt.claims` to `{sub: created_by, role: 'authenticated'}` with `set_config(…, true)` around the call, and restore it afterwards.
  - A creator who has since lost access gets the run marked `failed` with `not_authorized`, and nothing is sent.

`claim_email_batch` details:
- Picks `queued` rows, plus `sending` rows whose `lease_until < now()`, oldest first, `for update skip locked`.
- Sets them `sending`, `attempts + 1`, `lease_until = now() + 10 min`.
- A row reaching attempts > 5 is marked `failed` instead of returned.

- **`pg_cron` → Edge Functions** (guarded; it runs only when the vault holds `functions_url` and `service_role_key`):
  - `send-emails` every 5 minutes
  - `scheduled-reports` at minute 2 every hour

  Both via `net.http_post`.

- [ ] **Step 1: Write `046_reports.test.sql`.**
  - `report_table(f, 'payments', null, from, to)` as the accountant has a row for a ₹10,000 UPI vendor payment and the totals row. As Sunil: `not_authorized`.
  - **`report_period`:**
    - `report_period('daily', '2026-12-02 06:00+05:30')` = (2026-12-01, 2026-12-01)
    - weekly on Wednesday 2026-12-02 = (2026-11-23, 2026-11-29)
    - monthly = (2026-11-01, 2026-11-30)
  - **Review Focus 3:** a weekly schedule with `send_hour 7`:
    - `claim_due_reports('2026-12-02 06:00 IST')` returns 0
    - at 08:00 it returns 1
    - a second call at 09:00 returns 0
  - `complete_report_run(run, 'f/run.pdf', null)` with 2 recipients queues 2 outbox rows carrying the attachment.
  - **Review Focus 4:**
    - `claim_email_batch(10)` returns 2, then 0 straight away (leased).
    - `mark_email(id, 'failed', …)` puts it back to `queued`.
    - After 5 claims it is `failed`.
  - `upsert_report_schedule` with `kind dpr` and no project: `invalid_input`. With an email `x@`: `invalid_input`.
  - `authenticated` can't execute `claim_email_batch`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS (≈ 48 files).
- [ ] **Step 5:** Commit `feat(db): report tables, schedules, runs and email outbox`.

### Task 8: Edge Functions

**Files:** `supabase/functions/_shared/client.ts`, `_shared/resend.ts`, `_shared/pdf.ts`, `send-emails/index.ts`, `scheduled-reports/index.ts`, `supabase/functions/.env.example`, `scripts/test-functions.mjs`, `docs/operations.md` (a section on secrets, cron and vault)

**Interfaces:**
- **`_shared/client.ts`:** `serviceClient()`, a supabase-js client using `SUPABASE_URL` + `SUPABASE_SERVICE_ROLE_KEY` (provided by the runtime). `requireService(req)` returns 401 unless the bearer token is the service role key.
- **`_shared/resend.ts`:** `sendEmail({to, subject, html, attachment?: {filename, content: Uint8Array}}): Promise<{id?: string, skipped?: true}>`.
  - Posts to `RESEND_API_URL ?? 'https://api.resend.com/emails'` with `EMAIL_FROM`, sending the attachment as base64.
  - Throws on a non-2xx response.
  - Returns `{skipped: true}` when there is no `RESEND_API_KEY`.
- **`_shared/pdf.ts`:** `tablePdf(t: {title, subtitle, columns, rows, totals?}, firmName: string): Promise<Uint8Array>`, built with pdf-lib.
  - A4 landscape; Helvetica, with `₹` replaced by `Rs.` (Stage 3 ruling).
  - Column widths share the page; text wraps; rows break across pages, with the header repeated.
- **`send-emails`:** `requireService`, then `claim_email_batch(20)`.
  - For each row: download the attachment from the `reports` bucket (if any), `sendEmail`, then `mark_email(sent | skipped | failed)`.
  - Returns `{sent, skipped, failed}`.
- **`scheduled-reports`:** `requireService`, then `claim_due_reports(now)`.
  - For each run: `tablePdf`, upload to `reports/{firm}/{run_id}.pdf`, `complete_report_run`.
  - On error, `complete_report_run(run, null, message)`.
  - Then calls `send-emails` once. Returns `{runs, failed}`.

- [ ] **Step 1: Write `scripts/test-functions.mjs`** (Node 20, no packages).
  1. Start a Resend stub on `127.0.0.1:54399` that records POST bodies and answers `{id:'stub-n'}`. One configurable failure.
  2. Read keys from `npx supabase status -o json`.
  3. Seed through `docker exec … psql`: a firm, project, payment and weekly schedule (send_hour 0, 2 recipients), plus 1 queued plain email.
  4. Run `npx supabase functions serve --env-file supabase/functions/.env.test` in the background. `.env.test` sets `RESEND_API_KEY=test`, `RESEND_API_URL=http://host.docker.internal:54399/emails` and `EMAIL_FROM=IPMAPP <test@example.com>`.
  5. Call `scheduled-reports` with the service key.

  Expected:
  - The response is `{runs:1}`.
  - The stub received 3 emails: the 2 report emails carry an attachment whose base64 decodes to bytes starting `%PDF`.
  - Outbox rows are `sent`.
  - A second call gives `{runs:0}` and no new stub hits.
  - With the stub failing once, the row is retried and `sent` on the next `send-emails`.
  - Without `RESEND_API_KEY` (a second env file), a queued row becomes `skipped`.
  - It prints `ALL FUNCTION CHECKS PASSED`.
- [ ] **Step 2:** Run `node scripts/test-functions.mjs`. Expected: FAIL (no functions).
- [ ] **Step 3:** Write the functions and the shared modules. `.env.example` documents `RESEND_API_KEY`, `EMAIL_FROM` and `RESEND_API_URL`. `docs/operations.md` says how to set function secrets, and the vault entries `functions_url` and `service_role_key`, on staging and production.
- [ ] **Step 4:** Run it. Expected: `ALL FUNCTION CHECKS PASSED`.
- [ ] **Step 5:** Commit `feat(functions): email outbox sender and scheduled report PDFs`.

### Task 9: App core: models, repositories, exports, DPR PDF

**Files:**
- Create:
  - `features/transport/{models/transport.dart, data/transport_repository.dart, state/transport_providers.dart}`
  - `features/dpr/{models/dpr.dart, data/dpr_repository.dart, state/dpr_providers.dart, logic/dpr_pdf.dart, logic/dpr_draft_cache.dart}`
  - `features/notifications/{models/notification.dart, data/notifications_repository.dart, state/notifications_providers.dart}`
  - `features/reports/{models/report.dart, data/reports_repository.dart, state/reports_providers.dart, logic/table_export.dart}`
  - fakes in `test/helpers/` for each repository
- Modify: `app_error.dart` (`already_submitted`), `app_en.arb`
- Test: `test/features/site/site_core_test.dart`

**Interfaces (produced):**
- **Repositories:** one method per RPC from Tasks 2–7, named in lower camel case. Also:
  - `uploadTransportPhoto(firmId, requestId, index, bytes) → path`
  - `NotificationsRepository.unreadStream(firmId) → Stream<int>`: Realtime on `notifications` filtered to the user, re-counting on each change; it falls back to `unreadCount` polling every 60 s if the channel errors
- **Models:**
  - `TransportRequest`, `TransportKind`, `TransportStatus`
  - `Dpr` (with `DprSections`, `ManpowerRow`, `WorkRow`, `StockRow`, `IssueRow`, `PlanRow`)
  - `AppNotification`, `AlertKind`, `NotificationPref`
  - `ReportTable {title, subtitle, columns, rows, totals}`, `ReportKind`, `ReportSchedule`, `Dashboard` (nullable sections)
- **`table_export.dart`:**
  - `Future<Uint8List> tablePdf(ReportTable t, String firmName)` (landscape, `Rs.` for `₹`)
  - `Uint8List tableXlsx(ReportTable t)`
  - Stage 5 `ledger_export` stays as it is.
- **`dpr_pdf.dart`:** `Future<Uint8List> dprPdf(AppLocalizations l10n, Dpr d, String projectName, String firmName)`, with the six numbered sections in spec order.
- **`dpr_draft_cache.dart`:** `DprDraftCache` (Prefs and Memory implementations), keyed `dpr:{project}:{date}`, holding the five text fields. `dprDraftCacheProvider`.

- [ ] **Step 1: Write `site_core_test.dart`.**
  - `ReportTable.fromJson` of a 3-column payload round-trips into `tableXlsx`, read back with `readXlsx`: header row, 2 data rows, totals row.
  - `tablePdf` and `dprPdf` bytes start with `%PDF`.
  - `Dpr.fromJson` reads `sections.manpower.present = 3`.
  - `DprDraftCache` (Memory) round-trips the 5 fields per key.
  - `TransportStatus.fromDb('in_progress')` maps correctly.
  - Every `AlertKind` has a label (no exception).
  - Each fake repository records calls.
- [ ] **Step 2:** Run `flutter test test/features/site/site_core_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the test, then `flutter analyze`. Expected: PASS, no issues.
- [ ] **Step 5:** Commit `feat(app): site reporting models, repositories, exports and DPR PDF`.

### Task 10: App: transport and DPR screens

**Files:** `transport/ui/{transport_list_page.dart, transport_edit_page.dart, transport_detail_page.dart}`, `dpr/ui/dpr_page.dart`, router entries, and the project page (a **Reports** strip on the Plan tab: "Today's DPR", "Request transport / machine"). Test: `test/features/site/transport_dpr_test.dart`.

**Transport:**
- **List:** filter chips `mine`, `to_approve`, `open`, `all`; rows show `TM-0001 · kind · title · status`.
- **Edit:** kind chips, title, details, from/to (transport), qty, needed-on date (≥ today), days (machine/tool), activity picker. Save draft; Submit.
- **Detail:**
  - The status timeline and the actions by permission: Approve/Reject (reason), Assign (vendor, rider, amount), Picked up (camera photos, uploaded to `{firm}/transport/{id}/` before `start_transport`), Completed (drop photos), Cancel.
  - Photo thumbnails.

**DPR page** (`/dpr?project=&date=`):
- A date stepper (no future dates).
- The six sections in spec order, read-only from `get_dpr`, except:
  - **Manpower note**, **Hindrances**, **Safety**, **Tomorrow note** and **Weather**: text fields, saved with `save_dpr` and cached offline through `DprDraftCache`. Saving with no network keeps the draft and shows "Saved on this phone".
  - **Material used:** item picker (site stock list) + qty + note, then `record_material_use`, with a delete on each row.
  - **Work done:** a "Log progress" button opens the Stage 2 progress sheet for an activity.
- Buttons: Submit (asks for confirmation), Reopen (approvers), Share with client (toggle, approvers), PDF.
- Submitted: all fields read-only, and a "Submitted by … at …" line.

- [ ] **Step 1: Write `transport_dpr_test.dart`.**
  - The transport edit page with kind machine shows Days and hides From/To.
  - Save sends `kind: 'machine'` and `days: 2`.
  - The detail page as the assigned rider in `assigned` shows "Picked up". Its tap with no photo keeps Save disabled. With a photo, it calls `uploadTransportPhoto` before `startTransport`.
  - An approver sees Approve/Reject on `pending_approval`; a site engineer doesn't.
  - The DPR page shows "Planned 4 · Present 3" from a fixture, plus the work, received and issues rows.
  - Material use of 10 calls `recordMaterialUse`; an `insufficient_stock` failure shows the Stage 3 message.
  - Submit asks for confirmation, then calls `submitDpr`.
  - A submitted DPR shows no text fields.
  - Offline save: when `saveDpr` throws a network error, the fields are written to the cache and "Saved on this phone" shows. Reopening the page pre-fills from the cache.
  - The PDF button calls `saveFile` with a name ending `.pdf`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): transport requests and daily progress report screens`.

### Task 11: App: inbox, preferences, dashboards, reports

**Files:** `notifications/ui/{inbox_page.dart, notification_prefs_page.dart, inbox_bell.dart}`, `home/ui/dashboard_sections.dart`, `home/ui/home_page.dart`, `reports/ui/{reports_page.dart, schedule_sheet.dart}`, `core/layout/app_shell.dart` (bell + Reports nav), router. Test: `test/features/site/inbox_dashboard_reports_test.dart`.

**Inbox bell:**
- A bell icon in the app bar, with a badge from `unreadStream` (hidden at 0, "9+" above 9).
- Tap opens `/inbox`: a list (unread bold), and a tap marks it read and goes to its `link`. "Mark all read".
- The account menu gets "Notification settings": a switch per category for in-app and for email.

**Dashboards:**
- Home shows `dashboard(firm)` sections in this order: owner, pm, site, accounts. Each is a titled card group:
  - **owner:** project health list (a dot, %, spent of budget); payments, expenses and approvals tiles; "Waiting more than 2 days" list
  - **pm:** slipping activities
  - **site:** today's plan, attendance planned vs present, open issues
  - **accounts:** dues, unverified payments, bills missing
- Each row navigates where it belongs.
- The Stage 3–5 cards (stock watch, approvals, labour alerts, money alerts) stay below.

**Reports page:**
- A report picker (project summary, spend, payments, attendance, DPR), with a project picker where needed and a date range (default this month), then a preview table with PDF and Excel.
- **Schedules** section (`reports.manage`): list plus a sheet with kind, frequency (limited by kind), project (DPR), recipients (chips with email validation), send hour, active.

- [ ] **Step 1: Write `inbox_dashboard_reports_test.dart`.**
  - The bell shows "3" when `unreadStream` emits 3 and nothing at 0.
  - Tapping a notification calls `markRead([id])` and navigates to its link.
  - The prefs page toggling email for Low stock calls `setNotificationPref(f, low_stock, true, true)`.
  - Home for a site engineer shows "Today's plan" and no owner section.
  - Home for an admin shows the "Waiting more than 2 days" row "MR-0004 · 3 days".
  - The reports page shows the payments preview rows; Excel calls `saveFile` with `.xlsx`.
  - The schedule sheet with kind DPR offers only Daily and needs a project. An invalid email chip keeps Save disabled.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): notification inbox, role dashboards and reports`.

### Task 12: Final review and acceptance

- [ ] Final whole-branch review: a fresh opus reviewer, with this plan's Review Focus. Then one fix pass, RED→GREEN for each Critical and Important finding.
- [ ] Acceptance on the local stack (an `accept6.sql` in the style of Stage 5, results in `zz_accept`; `db reset` afterwards):
  1. Sunil raises a mixer request for tomorrow. Ravi approves it; Priya assigns Steel House and rider Raju; Raju picks up and drops with photos. Then a bill links to TM-0001.
  2. A DPR for today:
     - manpower planned vs present from the plan and attendance
     - Sunil's 40 % progress update with a photo
     - the day's cement delivery
     - 10 bags used, so stock falls by 10
     - an issue
     - tomorrow's plan
     - submit; the snapshot holds after a later update; Ravi reopens it and shares it
  3. An off-site punch notifies Asha and Sunil once. Low stock after use notifies once. `raise_alerts()` twice gives one budget alert.
  4. Asha turns email on for Low stock. The next alert queues an email; `send-emails` sends it to the Resend stub.
  5. A weekly payments schedule is claimed once; its PDF reaches 2 recipients via the stub.
  6. Dashboards: Asha sees 4 sections; Sunil sees only Site.
- [ ] Web run in the browser pane:
  - Asha: the bell badge, the inbox, Home dashboards, the reports page with Excel
  - Sunil: the DPR page and a transport request
- [ ] Windows MSIX build, signature checked.
- [ ] Write `docs/acceptance/stage-6.md` and commit `docs: stage 6 acceptance`. Then use superpowers:finishing-a-development-branch, asking before the merge.
