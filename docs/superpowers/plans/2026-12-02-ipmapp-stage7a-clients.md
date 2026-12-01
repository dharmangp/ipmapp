# IPMAPP Stage 7A (Clients: CRM, client portal, design approvals) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Firms win and keep clients in the app:
- leads move through a sales pipeline, with follow-up reminders, a call log, WhatsApp templates, CSV import and export, and a one-step conversion into a project that invites the client
- clients sign in to a portal that shows their projects' progress, photos, shared reports, invoices and balance. There they comment, decide variations, sign off the snag list and the handover, and answer design approvals
- designers send design approval items with options and revisions. An approved item is locked, and a later change becomes a variation. Pending approvals can block activities from starting

**Architecture:**
- The same model as Stages 1–6: firm-scoped tables, RLS for reads, and `security definer` RPCs for writes.
- **Clients never read firm tables directly.** A client-only member (roles = `{client}`) is removed from `can_view_project`. Everything the client sees comes through `portal_*` RPCs that pick out portal-safe fields.
- Reminders reuse the Stage 6 inbox and email outbox, through `notify()` and a new hourly sweep.

**Tech Stack:** the Stage 1–6 stack. No new Flutter packages. CSV is parsed by a small in-repo parser. WhatsApp uses a `https://wa.me/` link through `url_launcher`, which is already a dependency.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md`:
- §6.11 (CRM / leads)
- §6.14 (client portal)
- §6.18 (client design approvals)
- §6.4 (snag list, variations, Final Handover sign-off)
- §6.20 (notifications, offline)
- §10 call 5 (free-role grace: client comments)

**Scope split (a call in this plan):** the roadmap's Stage 7 is cut into two plans.
- **7A (this plan):** CRM, the client portal and design approvals.
- **7B (next plan):** BOQ import with Measurement Book and running bills, and the Tally export.

The two share nothing but the branch history.

**Branch:** `stage-7a-clients`, cut from `main` at `04888ae`.

## Global Constraints

- **Stage 1–6 rules still apply:**
  - RLS on every table
  - RPCs granted explicitly; service-only RPCs granted to `service_role` only
  - `assert_firm_writable` on every write. Client actions pass `p_free_role = true`, so they keep working during the 30-day grace (spec §10 call 5)
  - money in `bigint` paise
  - every UI string in `app_en.arb`
  - repositories watch `signedInScopeProvider`
  - lists use `order(..., ascending: true)` unless newest-first is meant
  - enum values added with `alter type … add value` go in their own migration
  - pgTAP tests call internal helpers as superuser
  - dates are IST through `public.ist_date`
- **Phones** are stored normalised with the Stage 1 `public.normalize_in_phone`, so `98200 12345`, `+91 9820012345` and `09820012345` are the same number. The lead duplicate check uses the normalised value.
- **New permissions** (admin holds all):

  | Key | Description | Default roles |
  |---|---|---|
  | `leads.manage` | Leads, follow-ups, calls, templates, conversion | `{project_manager,designer}` |
  | `design.approvals` | Create and send design approval items | `{project_manager,designer}` |

- **New error codes:**

  | Code | Message |
  |---|---|
  | `duplicate_lead` | A lead with this phone number already exists. |
  | `approvals_pending` | This activity waits for client approvals. |
  | `signoff_pending` | The client hasn't signed off the handover yet. |
  | `approval_locked` | This item is approved and locked. Raise a change instead. |

- **New `alert_kind` values:** `lead_follow_up`, `approval_pending` and `approval_overdue`. Defaults are as in Stage 6: in-app on, email off. The app's `AlertKind` gains them, and `fromDb` gets an `orElse` fallback, so an older app never crashes on a kind it doesn't know.
- **Storage** (bucket `project-files`):
  - Approval option files live at `{firm}/projects/{project}/approvals/{item}/{uuid}.{ext}` and are written with the existing project upload rule.
  - A portal client may **read** two kinds of file under `{firm}/projects/{project}/`, and nothing else:
    - a `project_files` photo of that project with `issue_id is null`
    - an approval option file of an item that has been sent (status not `draft`)
- **Routes:**
  - `/leads` (`?view=today|tomorrow|overdue|all`), `/leads/new`, `/leads/:id`, `/leads/:id/edit`, `/leads/import`
  - `/settings/message-templates`
  - `/approvals/:id` (firm editor)
  - `/portal/:project` (`?tab=progress|photos|reports|money|changes|approvals|handover|comments`) and `/portal/approvals/:id`
  - The project page gains an **Approvals** tab.
  - Nav gains **Leads** for `leads.manage` holders.
  - A client-only user's Home is the portal home. Their nav is Home and Team only, and the bell stays.

## Calls made in this plan (the owner can override)

- **Client isolation by RPC.**
  - `can_view_project` returns false for a caller whose only role in the firm is `client`. The new `is_portal_client(project)` is true for a project member who holds `client`.
  - This removes clients from every firm table and RPC at once, because they all go through `can_view_project`. The portal gets dedicated RPCs instead.
  - Someone who is both designer and client keeps the firm view.
- **Lead stages:** `new → contacted → site_visit → design_presented → quotation_sent → negotiation → won | lost`.
  - Logging a call on a `new` lead moves it to `contacted`.
  - `lost` needs a reason.
  - Converting sets `won` and links the project.
- **Follow-up reminders:**
  - One in-app notification on the follow-up day to the lead's owner (or its creator when there is no owner). Dedupe key `lead:{id}:{date}`.
  - Push is deferred with FCM (owner decision, Stage 6).
- **Conversion** creates the project with the caller's rights (`create_project` checks `projects.create`) and copies the lead's name, phone, email, type, area and location into it. Then:
  - If a firm member with the `client` role has that phone or email, they are added to the project.
  - Otherwise a `{client}` invitation is created carrying `project_ids`. `accept_pending_invitations` adds the person to those projects on first sign-in.
  - Creating a client invitation needs `leads.manage`, not `members.manage` (clients are free seats).
- **CSV import** takes rows already mapped in the app. Duplicates are reported back and not inserted: an existing phone in the firm, or a repeat within the file. Rows without a name or phone are invalid.
- **WhatsApp templates** are firm-level texts with `{name}` and `{firm}` placeholders. The app opens `https://wa.me/91XXXXXXXXXX?text=…`.
- **Design approvals:**
  - Item statuses: `draft → pending → approved`, or `changes_requested` / `rejected`, which go back to `pending` when the designer sends the next revision.
  - Revision `R1` is the first send. A client response of *changes* or *reject* bumps `revision` by 1, and the designer adds the next revision's options. Earlier revisions and their responses stay visible.
  - An approved item is locked (`approval_locked` on edit or response). `change_approved_item` creates a draft variation linked to the item and reopens it at the next revision.
  - An item with `blocks_activities` stops its linked activities from moving to `in_progress` or `done` until it is approved (`approvals_pending`, enforced by a trigger on `activities`).
- **Snag list and handover sign-off:**
  - The client signs off the snag list (accept, or reject with a comment) at any time. They sign off the handover (accept, or reject with a comment) only when no snag is open (`open_snags`).
  - The `handover` activity (template 29) can't become `done` without an accepted handover sign-off (`signoff_pending`).
- **Variations:**
  - A portal client approves or rejects a `draft` variation, and a rejection needs a comment. The firm can still decide on the client's behalf.
  - `decided_via` records who decided (`client` or `firm`), together with `decided_by` and `client_comment`.
- **Portal photos** are every project photo that isn't attached to an issue (issues are internal), newest first, up to 300.
- **Portal reports** are the Stage 6 DPRs with `shared_with_client`.
- **Portal money:**
  - issued tax invoices and credit notes, with their balances and public links (Stage 5)
  - receipts
  - the balance due from `client_summary`
- **Overdue approvals** (pending past their due date) show on Home in a card for `design.approvals` or `approvals.approve` holders. The Stage 6 `dashboard()` is left as it is.

## Review Focus

1. **Client isolation.**
   - A client-only member of project A reads 0 rows from every table that has a `project_id` column, and from `projects`.
   - `portal_project(B)` raises `not_authorized`.
   - Another firm's client sees nothing.
   - Firm staff still see project A (no regression).

   Test: Task 1 (generic table loop) and Task 4.
2. **Approval locking and revisions.**
   - Approving with an option from an older revision gives `invalid_input`.
   - Responding to an approved item gives `approval_locked`.
   - After *changes*, R1's options and response are still returned next to R2's.

   Test: Task 3.
3. **Lead duplicate check by normalised phone.**
   - `+91 98200 12345` after `09820012345` gives `duplicate_lead`.
   - An import with the same phone twice inserts 1 and reports 1 duplicate.
   - The same phone in another firm is not a duplicate.

   Test: Task 2.
4. **Activity gate and handover.**
   - A blocked activity can't start while its approval is pending, and starts once approved.
   - The handover can't be marked done without an accepted handover sign-off.
   - A handover sign-off with open snags gives `open_snags`.

   Test: Task 3 and Task 4.
5. **Client actions when the firm is read-only.**
   - A client's comment and variation decision work in `free_roles_only` mode, and fail with `firm_read_only` once the grace ends.
   - A designer's `send_approval` fails in `free_roles_only`.

   Test: Task 4.

---

## File Structure

```
supabase/migrations/20261207000001_growth_enums.sql      # alert_kind + 3 values (own migration)
  …0002_growth_schema.sql   # enums, tables, permissions, client-only visibility, RLS, storage branch, invitation project_ids, audit
  …0003_crm.sql             # leads, calls, templates, import, conversion, accept_pending_invitations
  …0004_approvals.sql       # approval items/options/responses, change → variation, activity gate trigger
  …0005_portal.sql          # portal_* reads, client decisions, sign-offs, handover gate
  …0006_growth_alerts.sql   # raise_growth_alerts() sweep + cron, overdue_approvals()
supabase/tests/database/048_growth_rls … 052_growth_alerts (.test.sql)
app/lib/core/import/csv.dart
app/lib/features/crm/        {models, data, state, logic/whatsapp.dart, ui}
app/lib/features/approvals/  {models, data, state, ui}
app/lib/features/portal/     {models, data, state, ui}
```

---

### Task 0: Branch and ledger

- [ ] Create `stage-7a-clients` from `main`. Run the full baseline: `npx supabase db reset && npx supabase test db` (expect 769 checks / 48 files), `flutter analyze`, and `flutter test` (expect 253). Commit the plan as `docs: stage 7a plan`.

### Task 1: Schema, client isolation, RLS, storage

**Files:** `…0001_growth_enums.sql`, `…0002_growth_schema.sql`, `048_growth_rls.test.sql`

**Enums:**

| Enum | Values |
|---|---|
| `lead_stage` | `new, contacted, site_visit, design_presented, quotation_sent, negotiation, won, lost` |
| `call_outcome` | `connected, no_answer, busy, callback, not_interested, wrong_number` |
| `approval_category` | `layout, render_3d, laminate, veneer, tile, stone, paint_shade, hardware, fabric, light_fixture, other` |
| `approval_status` | `draft, pending, approved, changes_requested, rejected` |
| `approval_response` | `approved, rejected, changes` |
| `signoff_kind` | `snag_list, handover` |

**Tables** (each has `id uuid pk`, `firm_id`, `created_at`):

| Table | Columns |
|---|---|
| `leads` | `name 1..120`, `phone` (normalised), `email citext`, `source text`, `project_type project_type null`, `area_sqft numeric null`, `budget_paise bigint null`, `location text`, `tags text[] default '{}'`, `stage lead_stage default 'new'`, `owner_id null`, `next_follow_up date null`, `follow_up_note`, `lost_reason`, `project_id null → projects`, `created_by`, `updated_at`; unique `(firm_id, phone)` where phone not null |
| `lead_calls` | `lead_id`, `outcome call_outcome`, `note`, `called_by` |
| `message_templates` | `name 1..80`, `body 1..1000`; unique `(firm_id, name)` |
| `approval_items` | `project_id`, `title 1..200`, `room`, `category`, `due_date null`, `status approval_status default 'draft'`, `revision int default 1`, `approved_option_id null`, `locked_at null`, `blocks_activities bool default false`, `created_by`, `updated_at` |
| `approval_options` | `item_id`, `revision int`, `label 1..120`, `code`, `brand`, `price_diff_paise bigint null`, `notes`, `position int` |
| `approval_option_files` | `option_id`, `path` (unique), `name`, `mime` |
| `approval_responses` | `item_id`, `revision`, `option_id null`, `response approval_response`, `comment`, `responded_by` |
| `approval_activity_links` | pk `(item_id, activity_id)`, `firm_id` |
| `client_signoffs` | `project_id`, `kind signoff_kind`, `accepted bool`, `comment`, `signed_by` |

- `variations` gains `decided_by uuid null`, `decided_via text null check in ('client','firm')`, `client_comment text null` and `approval_item_id uuid null → approval_items`.
- `invitations` gains `project_ids uuid[] not null default '{}'`.
- **Permissions:** insert `leads.manage` and `design.approvals` (table above).

**Helpers** (`stable security definer`):
- `is_client_only(p_firm uuid) returns boolean`: the caller's roles in the firm are exactly `{client}`. Internal.
- `is_portal_client(p_project uuid) returns boolean`: the caller is a project member holding `client` in the project's firm. Granted.
- `can_view_project(p_project_id uuid)`: redefined as the Stage 2 body `and not public.is_client_only(project_firm)`.
- `can_access_project_file`: redefined keeping every branch. In the final `projects` branch, `read` becomes `can_view_project(v_id) or (is_portal_client(v_id) and (photo rule or approval-file rule))`, per Global Constraints.

**Read policies:**

| Table | Policy |
|---|---|
| `leads`, `lead_calls`, `message_templates` | `has_permission(firm_id, 'leads.manage')` |
| `approval_*`, `client_signoffs` | `can_view_project(project_id)`, or via the item's project |

- **Audit triggers** on `leads`, `approval_items`, `approval_responses` and `client_signoffs`.

- [ ] **Step 1: Write `048_growth_rls.test.sql`.**
  - The guard (001) still passes.
  - Cleo (client-only, member of Sharma) reads 0 rows from `projects`. A `do` block counts, as Cleo, every `public` table that has a `project_id` column (with seeded rows in activities, issues, variations, project_files, dprs, transport_requests and expenses) and asserts the total is 0 (Review Focus 1).
  - Sunil (site engineer on Sharma) still reads Sharma and its activities.
  - Dev (designer + client) still reads Sharma.
  - `is_portal_client(sharma)` is true for Cleo and false for Sunil.
  - Storage: Cleo can read a Sharma photo path registered in `project_files` with no issue. She can't read an issue photo, or the path of an approval file on a `draft` item.
  - Leads are invisible to Sunil (no `leads.manage`) and visible to Ravi (PM).
- [ ] **Step 2:** Run `npx supabase db reset && npx supabase test db`. Expected: FAIL in 048 only.
- [ ] **Step 3:** Write both migrations.
- [ ] **Step 4:** Run it again. Expected: PASS. Every Stage 1–6 file is unchanged (none uses a client-only caller).
- [ ] **Step 5:** Commit `feat(db): growth schema and client-only visibility`.

### Task 2: CRM

**Files:** `…0003_crm.sql`, `049_crm.test.sql`

| RPC | Rule |
|---|---|
| `upsert_lead(p_firm uuid, p jsonb) returns uuid` | `leads.manage`. Keys: `id?`, `name`, `phone`, `email`, `source`, `project_type`, `area_sqft`, `budget_paise`, `location`, `tags`, `owner_id` (an active member or null), `next_follow_up`, `follow_up_note`. `phone` is normalised; an invalid one gives `invalid_phone`. An existing normalised phone on another lead gives `duplicate_lead`. A name or phone is required. |
| `set_lead_stage(p_lead uuid, p_stage lead_stage, p_reason text)` | `leads.manage`. `lost` needs a reason (`invalid_input`). A `won` lead with a `project_id` can't move back (`invalid_state`). |
| `log_lead_call(p_lead uuid, p_outcome call_outcome, p_note text, p_next_follow_up date) returns uuid` | `leads.manage`. Inserts the call. Sets `next_follow_up` when given. `new` becomes `contacted`. |
| `list_leads(p_firm uuid, p_view text, p_stage lead_stage) returns setof jsonb` | `leads.manage`. Views (IST today): `today` (follow-up = today), `tomorrow`, `overdue` (< today, stage not won or lost), `open` (not won or lost), `all`. Adds `owner_name`, `last_call` {outcome, at} and `calls`. Order: follow-up ascending with nulls last, then newest. |
| `list_lead_calls(p_lead uuid) returns setof jsonb` | Newest first, with the caller's name. |
| `import_leads(p_firm uuid, p_rows jsonb) returns jsonb` | `leads.manage`. Rows have the `upsert_lead` keys. Returns `{inserted, duplicates: [{row, phone}], invalid: [row]}`, where `row` is the 0-based index. Never fails on a single row. |
| `export_leads(p_firm uuid) returns setof jsonb` | The `all` view's rows, for CSV. |
| `upsert_message_template(p_firm uuid, p jsonb) returns uuid`, `delete_message_template(p_id uuid)` | `leads.manage`. |
| `convert_lead(p_lead uuid, p jsonb) returns uuid` | `leads.manage`, and `create_project` checks `projects.create`. `p`: `name?` (defaults to the lead's), `start_date`, `site_address`, `template_id?`. Creates the project with the client fields from the lead, then links or invites the client (see "Calls made"). Sets the lead to `won` with `project_id`. Converting a lead twice gives `invalid_state`. |
| `accept_pending_invitations()` | Redefined from Stage 1, keeping its logic. It also inserts `project_members` rows for `inv.project_ids` of the inviting firm (skipping deleted projects). |

- [ ] **Step 1: Write `049_crm.test.sql`.**
  - Ravi creates "Mrs Kapoor" with phone `09820012345`, which is stored as `+919820012345`.
  - A second lead with `+91 98200 12345` gives `duplicate_lead`.
  - Firm G creating the same phone succeeds (Review Focus 3).
  - `log_lead_call(…, 'connected', 'Wants 3BHK', tomorrow)`: stage `contacted`, `list_leads(f,'tomorrow',null)` has 1 row, and `today` has 0.
  - `set_lead_stage(…,'lost', null)` gives `invalid_input`.
  - `import_leads` with 3 rows (one new, the Kapoor phone, a row without a phone) returns inserted 1, duplicates `[{row:1}]`, invalid `[2]`.
  - `convert_lead`: the project exists with client name and phone, the lead is `won` with `project_id`, and there is 1 invitation with roles `{client}` and `project_ids = {project}`. A second convert gives `invalid_state`.
  - A user created with that phone calls `accept_pending_invitations()`: they become a client member of the firm and a member of the project, and `is_portal_client(project)` is true for them.
  - Sunil `upsert_lead` gives `not_authorized`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): leads, follow-ups, import and conversion`.

### Task 3: Design approvals

**Files:** `…0004_approvals.sql`, `050_approvals.test.sql`

| RPC | Rule |
|---|---|
| `upsert_approval_item(p_project uuid, p jsonb) returns uuid` | `design.approvals` and `can_view_project`. Keys: `id?`, `title`, `room`, `category`, `due_date`, `blocks_activities`, `activity_ids` (the project's; it replaces the links). Editable unless `pending` (`invalid_state`) or `approved` (`approval_locked`). |
| `add_approval_option(p_item uuid, p jsonb) returns uuid` | Same rights and states. Keys: `label`, `code`, `brand`, `price_diff_paise`, `notes`, `files: [{path, name, mime}]`. Each path must be under `{firm}/projects/{project}/approvals/{item}/` and exist in storage. Stored on the item's current `revision`. |
| `delete_approval_option(p_option uuid)` | Current revision only, item not pending or approved. |
| `send_approval(p_item uuid)` | `draft`, `changes_requested` or `rejected` → `pending`. Needs ≥ 1 option in the current revision. Notifies each portal client of the project: `approval_pending`, title "Approval needed · {title}", link `/portal/approvals/{id}`, dedupe `appr:{id}:r{revision}`. |
| `respond_approval(p_item uuid, p_option uuid, p_response approval_response, p_comment text)` | The portal client of the project, `pending` only (`approval_locked` when approved, `invalid_state` otherwise). `approved` needs an option of the current revision (`invalid_input`); `rejected` and `changes` need a comment. Records the response. `approved` sets `approved_option_id` and `locked_at`. `changes` and `rejected` set the status and `revision + 1`. `assert_firm_writable(firm, true)`. |
| `change_approved_item(p_item uuid, p_reason text, p_amount_paise bigint) returns uuid` | `design.approvals`, approved items only. Creates a `draft` variation "Change: {title}" with `approval_item_id` and the amount (≥ 0). Reopens the item as `changes_requested`, `revision + 1`, and clears the lock. Returns the variation id. |
| `list_approval_items(p_project uuid) returns setof jsonb` | `can_view_project`. Each item with `options` (all revisions), `responses`, `activity_ids` and `overdue` (pending and `due_date < ist today`). |
| `get_approval_item(p_item uuid) returns jsonb` | The same shape for one item, for `can_view_project` or `is_portal_client`. Clients don't see `draft` items (`not_authorized`). |

- **Trigger** `before update of status on activities`: when the new status is `in_progress` or `done` and the old one wasn't, and a linked item with `blocks_activities` is not `approved`, raise `approvals_pending`.

- [ ] **Step 1: Write `050_approvals.test.sql`.**
  - Dev (designer) creates "Kitchen laminate" (category laminate, linked to activity 16, blocks), and adds 2 options with stored files.
  - Sending with 0 options in the revision gives `invalid_input`. With 2 options it gives `pending`, and Cleo gets 1 `approval_pending` notification.
  - Moving activity 16 to `in_progress` gives `approvals_pending` (Review Focus 4).
  - Cleo responds `changes` "Darker please": `changes_requested`, revision 2.
  - Dev adds 1 R2 option and sends again.
  - Cleo approving with an R1 option gives `invalid_input`; approving with the R2 option gives `approved`, locked.
  - `get_approval_item` returns 3 options across 2 revisions and 2 responses (Review Focus 2).
  - Cleo responds again: `approval_locked`.
  - `upsert_approval_item` on the approved item gives `approval_locked`.
  - Activity 16 can now move to `in_progress`.
  - `change_approved_item(…, 'Client wants matt', 250000)` creates a draft variation of ₹2,500 linked to the item, and the item is `changes_requested` at revision 3.
  - Sunil `upsert_approval_item` gives `not_authorized`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS. Stage 2's activity tests are unchanged (no links exist there).
- [ ] **Step 5:** Commit `feat(db): design approvals with revisions, locking and activity gate`.

### Task 4: Client portal

**Files:** `…0005_portal.sql`, `051_portal.test.sql`

| RPC | Rule |
|---|---|
| `portal_projects() returns setof jsonb` | Every project, in any firm, where the caller is a portal client: `{id, firm_id, firm_name, name, status, pct, next_activity: {name, planned_start}?, pending_approvals}`. |
| `portal_project(p_project uuid) returns jsonb` | `is_portal_client(p)` or `can_view_project(p)` (firm preview); otherwise `not_authorized`. The keys are listed below. |
| `portal_dpr(p_dpr uuid) returns jsonb` | The `get_dpr` shape, for a DPR with `shared_with_client` of a portal project only. |
| `client_decide_variation(p_variation uuid, p_approve boolean, p_comment text)` | The portal client, `draft` only (`invalid_state`). A rejection needs a comment. Sets `status`, `decided_at`, `decided_by`, `decided_via 'client'` and `client_comment`. `assert_firm_writable(firm, true)`. |
| `set_variation_status` | Redefined, keeping its body, and also setting `decided_by` and `decided_via 'firm'`. |
| `client_signoff(p_project uuid, p_kind signoff_kind, p_accept boolean, p_comment text) returns uuid` | The portal client. A rejection needs a comment. An accepted `handover` with any open snag gives `open_snags`. `assert_firm_writable(firm, true)`. |
| `add_comment` | Unchanged: portal clients are project members. |

`portal_project` keys:
- `project` {name, firm_name, start_date, target_date, pct, status}
- `phases` [{name, pct, activities: [{code, name, status, planned_start, planned_end}]}]
- `upcoming` (the next 5 activities not done, by planned start)
- `photos` [{path, caption, created_at}] (portal photo rule, newest first, limit 300)
- `reports` [{id, date}] (shared DPRs, newest first)
- `money` {invoices: [{id, number, kind, issue_date, total_paise, balance_paise, public_token}], receipts: [{received_on, amount_paise, mode}], balance_due_paise}
- `variations` [{id, title, description, amount_paise, status, decided_via, client_comment, decided_at}]
- `snags` [{title, room, status, due_date}]
- `signoffs` {snag_list, handover}: the latest of each, as {accepted, comment, at, by_name}, or null
- `approvals` [{id, title, room, category, status, revision, due_date}], excluding `draft`
- `comments` [{author_name, body, created_at, mine}], the last 100 in time order

- **Handover gate:** the activities trigger from Task 3 is extended (the same function, redefined). A `handover` activity moving to `done` needs an accepted `handover` sign-off, else `signoff_pending`.

- [ ] **Step 1: Write `051_portal.test.sql`.**
  - Cleo's `portal_projects()` has Sharma only. `portal_project(other project)` gives `not_authorized`. A client of firm G sees 0 (Review Focus 1).
  - `portal_project(sharma)` for Cleo:
    - `photos` has the plain photo and not the issue photo
    - `reports` has the shared DPR only
    - `money.balance_due_paise` matches `client_summary`
    - `approvals` excludes the draft item
  - Ravi (firm) can call `portal_project(sharma)` (preview).
  - Cleo rejecting a variation without a comment gives `invalid_input`. Approving it gives `approved`, `decided_via client`.
  - Ravi's `set_variation_status` on another variation sets `decided_via firm`.
  - Cleo `client_signoff(handover, true)` with an open snag gives `open_snags`. Closing the snag makes it succeed.
  - Marking the handover activity `done` before the sign-off gives `signoff_pending`; after it, it succeeds (Review Focus 4).
  - **Review Focus 5:** with the firm set to `free_roles_only`, Cleo's `add_comment` and `client_decide_variation` succeed, and Dev's `send_approval` gives `firm_read_only`. With the firm `read_only` (grace over), Cleo's comment gives `firm_read_only`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): client portal reads, decisions and sign-offs`.

### Task 5: Growth reminders and overdue approvals

**Files:** `…0006_growth_alerts.sql`, `052_growth_alerts.test.sql`

| Function | Rule |
|---|---|
| `raise_growth_alerts() returns int` | Internal (hourly). Returns how many it raised. Three kinds of alert, listed below. |
| `overdue_approvals(p_firm uuid) returns setof jsonb` | `design.approvals` or `approvals.approve`: pending items with `due_date < today` on projects the caller can view, as `{id, project_id, project, title, days_overdue}`, most overdue first. |

`raise_growth_alerts` raises:
- **`lead_follow_up`** for leads with `next_follow_up <= ist today` and a stage other than won or lost:
  - to the owner, or else the creator
  - title "Follow up · {name}", body = the note, link `/leads/{id}`
  - dedupe `lead:{id}:{next_follow_up}`
- **`approval_overdue`** for pending items past their due date:
  - to members of the project holding `design.approvals`, plus admins
  - link `/approvals/{id}`
  - dedupe `appr_overdue:{id}:r{revision}`
- **`approval_pending`** for the same items:
  - a reminder to the portal clients
  - dedupe `appr_remind:{id}:r{revision}`

- `pg_cron`: schedule `raise-growth-alerts` at `23 * * * *`, guarded like Stage 6.

- [ ] **Step 1: Write `052_growth_alerts.test.sql`.**
  - A lead owned by Ravi with a follow-up today: two sweeps give 1 `lead_follow_up` to Ravi and 0 to Sunil. Moving the follow-up to tomorrow and then to today (the next day's key) raises a new one.
  - A pending item due yesterday: two sweeps give 1 `approval_overdue` to Dev and to the admin, and 1 `approval_pending` reminder to Cleo.
  - `overdue_approvals(f)` as Dev lists it with `days_overdue = 1`. Sunil gets `not_authorized`.
  - `get_notification_prefs` returns 8 rows.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the whole DB suite. Expected: PASS.
- [ ] **Step 5:** Commit `feat(db): lead follow-up and approval reminders`.

### Task 6: App core

**Files:**
- Create:
  - `core/import/csv.dart`
  - `features/crm/{models/lead.dart, data/crm_repository.dart, state/crm_providers.dart, logic/whatsapp.dart}`
  - `features/approvals/{models/approval.dart, data/approvals_repository.dart, state/approvals_providers.dart}`
  - `features/portal/{models/portal.dart, data/portal_repository.dart, state/portal_providers.dart}`
  - fakes in `test/helpers/`
- Modify:
  - `app_error.dart` (the 4 codes)
  - `notifications/models/notification.dart` (3 kinds + `fromDb` `orElse` falling back to `budgetCrossed`)
  - `notification_labels.dart`
  - `app_en.arb`
- Test: `test/features/growth/growth_core_test.dart`

**Interfaces (produced):**
- **Repositories:** one method per RPC from Tasks 2–5, named in lower camel case, plus:
  - `ApprovalsRepository.uploadOptionFile(firmId, projectId, itemId, name, bytes, mime) → path`
  - `PortalRepository.photoUrl(path) → String`
- **Models:**
  - `Lead`, `LeadStage` (with `flow` = the 6 open stages), `CallOutcome`, `LeadCall`, `MessageTemplate`, `ImportResult {inserted, duplicates, invalid}`
  - `ApprovalItem`, `ApprovalStatus`, `ApprovalCategory`, `ApprovalOption`, `ApprovalResponse` (a recorded response) with `ApprovalResponseKind` (`approved`, `rejected`, `changes`), `OverdueApproval`
  - `PortalProjectCard`, `PortalProject` with sub-records for each `portal_project` key, `SignoffKind` (`snagList`, `handover`)
- **`csv.dart`:**
  - `List<List<String>> parseCsv(String text)`: RFC 4180, with quoted commas, quotes and newlines; CRLF or LF; a BOM is stripped.
  - `String toCsv(List<List<String>> rows)`: quotes when needed, CRLF line ends.
  - `SheetData csvSheet(String name, String text)`, so the Stage 5 column-mapping page is reused.
- **`whatsapp.dart`:**
  - `Uri whatsappLink(String phone, String text)`: digits only, so `+919820012345` gives `https://wa.me/919820012345?text=<encoded>`.
  - `String fillTemplate(String body, {required String name, required String firm})`.

- [ ] **Step 1: Write `growth_core_test.dart`.**
  - `parseCsv('name,phone\r\n"Kapoor, Mrs","98200 12345"\n"He said ""hi""",1\n')` returns 3 rows, with the comma and the doubled quote kept.
  - `toCsv` of that round-trips.
  - A BOM is stripped.
  - `whatsappLink('+919820012345', 'Hi Mrs Kapoor & co')` gives `https://wa.me/919820012345?text=Hi%20Mrs%20Kapoor%20%26%20co`.
  - `fillTemplate('Hi {name}, {firm} here', name: 'Asha', firm: 'Mehta')`.
  - `Lead.fromJson` reads the stage, `last_call` and tags.
  - `ApprovalItem.fromJson` groups options by revision: `optionsFor(2)` has 1.
  - `PortalProject.fromJson` reads `money.balance_due_paise` and the signoffs (one null).
  - `AlertKind.fromDb('approval_overdue')` works, and an unknown kind doesn't throw.
  - Each fake records calls.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the test and `flutter analyze`. Expected: PASS, no issues.
- [ ] **Step 5:** Commit `feat(app): growth models, repositories, CSV and WhatsApp helpers`.

### Task 7: App: leads

**Files:** `crm/ui/{leads_page.dart, lead_edit_page.dart, lead_detail_page.dart, lead_import_page.dart, templates_page.dart, crm_labels.dart}`, router, the app shell (Leads nav for `leads.manage`). Test: `test/features/growth/crm_test.dart`.

- **List:** view chips Today, Tomorrow, Overdue, Open and All (default Today); stage filter chips; and a search field that filters on the client side by name, phone or tag. Each row shows name, stage, follow-up date (red when overdue) and last call. There are New, Import CSV and Export CSV actions.
- **Edit:** the lead fields, with tags as chips and an owner picker. A duplicate shows the `duplicate_lead` message.
- **Detail:**
  - a stage stepper (tap a stage; Lost asks for a reason) and the follow-up date with a note
  - "Log call", a sheet with outcome chips, note and next follow-up
  - the call history
  - Call (`tel:`), and WhatsApp, which picks a template, fills it and opens `whatsappLink`
  - "Convert to project", a dialog with name, start date, address and template, which goes to `/projects/{id}` afterwards
- **Import:** pick a `.csv` file through `Pickers.document`, then the Stage 5 column-mapping page with targets name, phone, email, source, location and tags. The mapping is remembered under purpose `leads`. The result shows "{inserted} added · {duplicates} duplicates · {invalid} skipped", with the duplicate rows listed.
- **Templates page:** list, add, edit and delete.

- [ ] **Step 1: Write `crm_test.dart`.**
  - The list on Overdue shows a lead with a red follow-up date.
  - Log call: picking `connected`, a note and tomorrow calls `logLeadCall(id, CallOutcome.connected, 'Wants 3BHK', tomorrow)`.
  - Lost with no reason keeps Save disabled.
  - WhatsApp with template "Intro" calls `launchUrl` with the `wa.me` link (an injectable launcher provider).
  - Convert calls `convertLead` and navigates to `/projects/p9`.
  - Import of a 3-row CSV calls `importLeads` with mapped rows and shows "1 added · 1 duplicates · 1 skipped".
  - Export calls `saveFile` with `leads-….csv`.
  - A `duplicate_lead` error shows its message.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): leads pipeline, follow-ups, WhatsApp, import and conversion`.

### Task 8: App: design approvals (firm side) and Home card

**Files:** `approvals/ui/{approvals_tab.dart, approval_editor_page.dart, approval_labels.dart}`, the project detail page (Approvals tab), `home/ui/home_page.dart` (overdue approvals card). Test: `test/features/growth/approvals_test.dart`.

- **Tab:** items grouped by status with the revision (`R2`), the due date (red when overdue) and a lock icon when approved. Has a New item button.
- **Editor:**
  - title, room, category chips, due date, the "Block linked activities" switch and an activity multi-select
  - options for the current revision: label, code, brand and price difference, with files from `Pickers.photos` or `document`, uploaded before `addApprovalOption`
  - earlier revisions read-only below, each with its client response and comment
  - Send (disabled with no options in this revision)
  - on an approved item: "Change after approval" (reason and amount), which shows the created variation
- **Home card:** "{n} approvals overdue", one row per item, each opening `/approvals/{id}`. It shows only for `design.approvals` or `approvals.approve` holders.

- [ ] **Step 1: Write `approvals_test.dart`.**
  - Send is disabled with 0 options. After adding an option with a photo, `uploadOptionFile` is called before `addApprovalOption`, then Send calls `sendApproval`.
  - An approved item shows the lock and no Send; "Change after approval" calls `changeApprovedItem(id, 'Matt finish', 250000)`.
  - R1 with a `changes` response "Darker" is shown read-only above R2.
  - The Home card lists "Kitchen laminate · 2 days overdue" for a designer, and doesn't show for a site engineer.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): design approval items, revisions and overdue card`.

### Task 9: App: client portal

**Files:** `portal/ui/{portal_home.dart, portal_project_page.dart, portal_approval_page.dart, portal_tabs/*.dart}`, `home/ui/home_page.dart` (a client-only user gets `PortalHome`), `core/layout/app_shell.dart` (client-only nav), router. Test: `test/features/growth/portal_test.dart`.

- **Portal home:** cards per project (firm name, % complete, next activity, a pending-approvals badge). One project opens straight into it.
- **Project page tabs:**
  - Progress: phases with %, and upcoming activities
  - Photos: a grid with a full-screen viewer
  - Reports: shared DPRs, opening a read-only DPR view with PDF (the Stage 6 `dprPdf`)
  - Money: invoices with balance, each opening its public invoice page; receipts; balance due
  - Changes: variations with Approve and Reject (a reason)
  - Approvals
  - Handover: the snag list with the Accept or Reject sign-off, and the handover sign-off, disabled with "Snags still open" while any is open
  - Comments: thread and composer
- **Approval page:**
  - the current revision's options with images and PDFs (tap to open)
  - Approve (picks an option), Ask for changes or Reject, both needing a comment
  - earlier revisions and responses below
  - an approved item shows "Approved {date} · {option}" and no actions

- [ ] **Step 1: Write `portal_test.dart`.**
  - A client-only session shows the portal home with "Sharma Residence · 40 %" and no firm nav items (no Projects, Materials or Money).
  - The Changes tab: Reject with no reason keeps Confirm disabled; Approve calls `clientDecideVariation('v1', true, null)`.
  - The Handover tab with an open snag disables the handover sign-off; the snag-list Accept calls `clientSignoff('p1', SignoffKind.snagList, true, null)`.
  - The approval page: Approve without picking an option keeps Confirm disabled; picking option B calls `respondApproval('a1', 'o2', ApprovalResponseKind.approved, null)`; Ask for changes needs a comment.
  - The Money tab shows "Balance due ₹56,200", and an invoice row navigates to `/i/{token}`.
  - The Comments composer calls `addComment('p1', 'Looks great')` on the projects repository.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(app): client portal`.

### Task 10: Final review and acceptance

- [ ] Final whole-branch review: a fresh opus reviewer, with this plan's Review Focus. Then one fix pass, RED→GREEN for each Critical and Important finding.
- [ ] Acceptance on the local stack (an `accept7a.sql` in the style of `.superpowers/ledgers/stage-6/accept6.sql`; `db reset` afterwards):
  1. Ravi adds the lead "Mrs Kapoor" (`09820012345`) with a follow-up today; the sweep notifies him once. He logs a call, which makes the stage Contacted. A duplicate phone is refused. Importing a 3-row CSV gives 1 added, 1 duplicate and 1 skipped.
  2. Ravi converts Kapoor into "Kapoor Residence". The invitation carries the project. Cleo (the Kapoor phone) signs in and accepts, and becomes a portal client of Kapoor Residence only.
  3. Cleo reads 0 rows from the firm tables. `portal_project` shows phases, photos without issue photos, the shared DPR and money.
  4. Dev sends "Kitchen laminate" with 2 options, blocking activity 16. Cleo asks for changes. R2 is sent. Cleo approves R2's option. The item locks and activity 16 can start. A change after approval creates a ₹2,500 variation, which Cleo approves.
  5. Cleo signs off the snag list. The handover sign-off is refused with an open snag and accepted after it closes. Activity 29 can then be marked done.
  6. With the firm in `free_roles_only`, Cleo's comment works and Dev's send fails.
- [ ] **Web run** in the browser pane (`scripts/build-all.ps1 -Env local -Skip android`, then `node scripts/serve-web.mjs 3000`):
  - Ravi: the leads list (Today), lead detail with the call log, and convert
  - Dev: an approval item with R1 and R2
  - Cleo: the portal home, the project tabs, approving an option, and the Money tab
- [ ] Windows MSIX built, signature checked.
- [ ] Write `docs/acceptance/stage-7a.md` and commit `docs: stage 7a acceptance`. Copy the ledger and accept script to `.superpowers/ledgers/stage-7a/`, update the memory note, then use superpowers:finishing-a-development-branch, asking before the merge.
