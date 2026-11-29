# IPMAPP Stage 2 (Projects) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Firms can do the following, on every platform:
- create projects from the 29-activity interior template, within their plan's active-project limit
- see the plan as a phase checklist on phones and as a draggable Gantt chart on web and desktop
- log progress with photos
- run the snag list (activity 28 cannot close while snags are open)
- track issues, variations, gallery, attachments and comments
- see each project's % complete and red/amber/green health

**Architecture:**
- Every table is firm-scoped (carries `firm_id`) and project-scoped.
- Reads go through RLS, using one helper: `can_view_project`.
- Every write is a `security definer` RPC that checks project rights and the firm's write mode.
- Scheduling (initial dates, dependency cascade), % complete and health are computed in SQL, so every client shows the same numbers.
- Files live in a private Storage bucket under `{firm_id}/projects/{project_id}/…`.

**Tech Stack:**
- Stage 1 stack: Flutter 3.50, Riverpod 3, go_router, Supabase Postgres/Auth/Storage, pgTAP.
- New packages: `image_picker` (camera and gallery, compressed on the device), `geolocator` (current location for the site pin).
- `file_picker` (already present) for attachments.
- `intl` `NumberFormat` (locale `en_IN`) for ₹ amounts.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md`, mainly §6.4. The Stage 1 plan's Global Constraints still apply: `docs/superpowers/plans/2026-11-29-ipmapp-stage1-foundation.md`.

**Branch:** `stage-2-projects`, cut from `stage-1-foundation`. Stage 1 isn't merged to `main` yet, so Stage 2 stacks on it.

## Global Constraints

Everything in the Stage 1 Global Constraints applies, plus:

- **New tables** carry `firm_id uuid not null → firms on delete cascade`, and also `project_id → projects on delete cascade` when they belong to a project.
- **RLS and guards.** Every new table has RLS. The Stage 1 guard tests 001 and 007 must stay green, which means:
  - anon can execute no function
  - internal helpers get no grant
  - client RPCs are granted to `authenticated` explicitly
- **Every write RPC** checks rights first, then calls `assert_firm_writable(firm, <free-role action>)`. A progress log, photo or issue from a caller whose roles are all free (`labour`, `contractor`, `client`) counts as a free-role action.
- **Money** is `bigint` paise. The UI takes rupees and shows ₹ with Indian grouping, for example 182000000 paise displays as `₹18,20,000`.
- **Dates** are `date` (no time) in calendar days, inclusive. Duration in days = `end − start + 1`.
- **Active-project limit** = `plans.active_project_limit + firms.extra_projects`. A `free_forever` firm has no limit. A trial uses `starter` (5). These statuses count toward the limit: `planning`, `active`, `on_hold`.
- **New error codes**, each mapped in `AppErrorCode` with an arb message:
  - `project_limit_reached`: "Your plan's active-project limit is reached. Finish or archive a project, or upgrade."
  - `dependency_cycle`: "That would make activities wait on each other in a loop."
  - `open_snags`: "Close every open snag before finishing Snag Rectification."
  - `invalid_dates`: "Check the dates: the end can't be before the start."
- **Project visibility** (spec §10, call 2):
  - Admin, Accountant and Purchase Manager see every project in the firm.
  - Everyone else sees only the projects they are a member of (`project_members`).
- **Project management rights** (structure, dates, members, variations, settings) belong to:
  - Admin
  - a project member who holds `project_manager` or `designer`
- **Progress updates** (status, %, notes, photos) are allowed for:
  - managers
  - project members with a core role
  - free-role members, only on activities they own (`owner_id`)
- **Storage path:** `{firm_id}/projects/{project_id}/{uuid}.{ext}`, in the private bucket `project-files`, with a 20 MB per-file limit.
- **Photos** are compressed on the device before upload: `image_picker` `maxWidth: 1920`, `imageQuality: 80`.
- **New routes:**
  - `/projects` (list)
  - `/projects/new`
  - `/projects/:id?tab=plan|snags|issues|variations|gallery|files|comments|team|settings`
  - `/projects/templates`
  - A "Projects" navigation destination sits between Home and Team.

## Default interior template (seeded for every firm)

The activity names, numbers and phases are from the owner (spec §6.4). The **durations and dependencies are defaults I chose**; firms can edit them per project. `opt` means "(if applicable)", so the activity can be skipped. `kind` marks the special activities.

| code | phase | name | days | depends on | opt | kind |
|---|---|---|---|---|---|---|
| 1 | 1 Site prep & MEP rough-ins | Site Cleaning & Preparation | 1 | – | | standard |
| 2 | 1 | Site Marking & Layout | 1 | 1 | | standard |
| 3 | 1 | Electrical Conduit Laying | 4 | 2 | | standard |
| 4 | 1 | Plumbing Line Laying | 3 | 2 | | standard |
| 5 | 1 | HVAC Line Laying | 3 | 2 | | standard |
| 6 | 2 Ceiling, walls & flooring | False Ceiling Framing | 4 | 3, 5 | | standard |
| 7 | 2 | False Ceiling Board Installation & Finishing | 5 | 6 | | standard |
| 8 | 2 | Wall Surface Preparation | 3 | 3, 4 | | standard |
| 9 | 2 | Primer & Base Coat Painting | 3 | 7, 8 | | standard |
| 10 | 2 | Electrical Switch & Light Point Box Fixing | 2 | 9 | | standard |
| 11 | 2 | Tile / Stone Flooring Laying | 6 | 4 | ✓ | standard |
| 12 | 2 | Bathroom Fixtures Installation | 2 | 8, 11 | | standard |
| 13 | 3 Carpentry & woodwork | Furniture Framework Marking & Measurement | 1 | 9 | | standard |
| 14 | 3 | Material Procurement for Carpentry | 5 | 13 | | standard |
| 15 | 3 | Plywood Structure Framing & Base Work | 8 | 14 | | standard |
| 16 | 3 | Laminate / Veneer Finishing | 6 | 15 | | standard |
| 17 | 3 | Shutter & Drawer Fixing | 4 | 16 | | standard |
| 18 | 3 | Hardware Installation | 2 | 17 | | standard |
| 20 | 3 | Furniture Polishing | 3 | 18 | ✓ | standard |
| 21 | 4 Finishing & installations | Final Cleaning & Inspection (pre-paint) | 1 | 18, 20 | | standard |
| 22 | 4 | Painting Final Coat | 4 | 21 | | standard |
| 19 | 4 | Soft Furnishings (Curtains, Upholstery) | 2 | 22 | | standard |
| 23 | 4 | Light Fixture Installation | 2 | 22 | | standard |
| 24 | 4 | AC Installation | 1 | 22 | | standard |
| 25 | 4 | Appliance Installation | 1 | 22 | | standard |
| 26 | 5 Handover | Deep Cleaning | 1 | 19, 23, 24, 25 | | standard |
| 27 | 5 | Client Walkthrough & Snag List | 1 | 26 | | snag_walkthrough |
| 28 | 5 | Snag Rectification | 3 | 27 | | snag_rectification |
| 29 | 5 | Final Handover | 1 | 28 | | handover |

Rows are listed in position order, and every dependency points to an earlier row. Scheduling walks the rows in that order:
- `start = max(project.start_date, latest end of non-skipped dependencies + 1 day)`
- `end = start + days − 1`

With a start of 1 Dec 2026 and nothing skipped, the plan ends on **29 Jan 2027**: 60 days on the critical path 1-2-3-6-7-9-13-14-15-16-17-18-20-21-22-23-26-27-28-29. (Checked by calculation: activity 3 runs 3–6 Dec, 6 runs 7–10 Dec, 7 runs 11–15 Dec.)

## Calls made in this plan (the owner can override)

- **Client details** are text fields on the project: name, mobile and email. Proper client records and portal invitations come with the client portal (Stage 7).
- **Site pin:** latitude and longitude are set with "Use my current location", or typed in. The visual map picker comes in Stage 4, with the Google Maps key, when attendance needs the geofence.
- **Final Handover (29):** in Stage 2 a manager marks it done. The client's digital sign-off is added in Stage 7.
- **Health** uses the schedule only for now. Budget use is added in Stage 5, when costs exist.
- **Offline photo uploads** (spec §6.20) are built with the offline queue in Stage 4. In Stage 2, uploads need a connection.
- **Dependencies are not enforced** when logging progress. Sites often overlap activities, so dependencies only drive dates and arrows. The one hard rule is the snag rule on 28.
- **Templates are edited** by building a project the way you want, then using "Save as template", which can replace an existing template. There is no separate template editor.

## Review Focus

1. **A firm member who is not on a project** (a site engineer on another job, a contractor elsewhere, a client) opens a project link, or reads its files from Storage. They expect to see nothing. Tests: Task 1 (tables) and Task 6 (storage).
2. **A dependency loop.** For example, A waits on B, B waits on A, or an activity waits on itself. It must be refused with `dependency_cycle` and never hang rescheduling. Test: Task 4.
3. **Snags reopened, or added, after Snag Rectification is already Done.** The person expects activity 28 to stop showing "Done" (it reverts to In progress), and it can't be marked Done again until every snag is closed. Test: Task 5.
4. **Hitting the active-project limit:**
   - a trial firm's 6th project is refused
   - finishing or archiving one frees a slot
   - reactivating an archived project while at the limit is refused
   - free-forever firms are never refused

   Tests: Task 3.
5. **Odd dates.** The person expects a clear `invalid_dates` error and no silent change when:
   - a target date is before the start date
   - an activity's end is dragged before its start
   - an activity is rescheduled before the project start

   Also, a project where every activity is skipped shows 0%, not an error. Tests: Tasks 3 and 4.

---

## File Structure

```
supabase/migrations/
  20261202000001_projects_schema.sql      # enums, tables, RLS helpers, RLS, grants
  20261202000002_templates.sql            # default template seed, firm trigger, backfill, template RPCs
  20261202000003_project_rpcs.sql         # create/update/status/members, limit, list, progress, health
  20261202000004_activity_rpcs.sql        # activities, phases, dependencies, reschedule, progress log
  20261202000005_snags_issues_variations.sql
  20261202000006_project_files.sql        # storage bucket + policies, file RPCs, comments
  20261202000007_owner_console_projects.sql  # active_projects in admin_list_firms + firm_status_summary
supabase/tests/database/
  008_projects_rls.test.sql  009_templates.test.sql  010_projects.test.sql
  011_activities.test.sql    012_snags_issues_variations.test.sql  013_project_files.test.sql
  014_owner_console_projects.test.sql
app/lib/core/money/money.dart
app/lib/features/projects/
  models/ project.dart activity.dart project_items.dart template.dart
  data/   projects_repository.dart project_files_repository.dart
  state/  projects_providers.dart
  logic/  gantt_math.dart file_paths.dart
  ui/     projects_list_page.dart create_project_page.dart project_detail_page.dart templates_page.dart
  ui/plan/ checklist_view.dart activity_tile.dart progress_sheet.dart activity_editor_sheet.dart gantt_view.dart
  ui/tabs/ snags_tab.dart issues_tab.dart variations_tab.dart gallery_tab.dart files_tab.dart
           comments_tab.dart project_team_tab.dart project_settings_tab.dart
app/test/features/projects/…  app/test/helpers/fake_projects_repository.dart
```

---

### Task 0: Branch and ledger

- [ ] **Step 1: Create the branch.** Run `git checkout -b stage-2-projects stage-1-foundation`.
- [ ] **Step 2: Start the ledger.** Run `sdd-workspace` on this plan to create its progress ledger. Its first line names this plan file.
- [ ] **Step 3: Check the starting point.** Run `npx supabase db reset && npx supabase test db` and `cd app; flutter test`. Expected: both PASS, as the Stage 1 baseline.

---

### Task 1: Projects schema, visibility helpers, RLS

**Files:**
- Create: `20261202000001_projects_schema.sql`
- Test: `008_projects_rls.test.sql`

**Interfaces.**

Enums:

| Enum | Values |
|---|---|
| `project_type` | `residential, commercial, office, retail, hospitality` |
| `project_status` | `planning, active, on_hold, completed, archived` |
| `activity_status` | `not_started, in_progress, on_hold, done, skipped` |
| `activity_kind` | `standard, snag_walkthrough, snag_rectification, handover` |
| `issue_status` | `open, in_progress, closed` |
| `snag_status` | `open, closed` |
| `variation_status` | `draft, approved, rejected` |
| `file_kind` | `photo, document` |

Tables. Every one has `id uuid pk default gen_random_uuid()` (unless a different key is shown) and `firm_id`.

| Table | Columns |
|---|---|
| `projects` | `name text check 2..120`, `client_name text`, `client_phone text`, `client_email citext`, `site_address text`, `lat numeric(9,6)`, `lng numeric(9,6)`, `geofence_m int not null default 70 check 20..1000`, `type project_type not null default 'residential'`, `area_sqft numeric(10,2)`, `budget_paise bigint check >= 0`, `start_date date not null`, `target_date date check target_date >= start_date`, `status project_status not null default 'active'`, `created_by uuid`, `created_at` |
| `project_members` | `project_id`, `user_id`, `added_at`; primary key `(project_id, user_id)` |
| `project_phases` | `project_id`, `position int`, `name text` |
| `activities` | `project_id`, `phase_id → project_phases on delete cascade`, `parent_id uuid null → activities` (sub-tasks), `code text`, `name text`, `position int`, `kind activity_kind`, `optional bool`, `default_days int check >= 1`, `status activity_status default 'not_started'`, `progress_pct int default 0 check 0..100`, `owner_id uuid null`, `planned_start date`, `planned_end date`, `actual_start date`, `actual_end date`, `rooms text[] default '{}'`, `notes text`, `updated_at`; `check planned_end >= planned_start` |
| `activity_dependencies` | `activity_id`, `depends_on_id` (both `→ activities on delete cascade`), `project_id`; primary key `(activity_id, depends_on_id)`; `check (activity_id <> depends_on_id)` |
| `activity_updates` | `project_id`, `activity_id`, `author_id`, `status activity_status`, `progress_pct int`, `note text`, `created_at` |
| `snags` | `project_id`, `activity_id` (the walkthrough activity), `title text`, `room text`, `owner_id uuid`, `due_date date`, `status snag_status default 'open'`, `created_by`, `created_at`, `closed_at`, `closed_by` |
| `issues` | `project_id`, `activity_id null`, `title`, `description`, `owner_id null`, `status issue_status default 'open'`, `created_by`, `created_at`, `closed_at` |
| `variations` | `project_id`, `activity_id null`, `title`, `description`, `amount_paise bigint not null` (may be negative), `status variation_status default 'draft'`, `created_by`, `created_at`, `decided_at` |
| `project_files` | `project_id`, `kind file_kind`, `path text unique`, `name`, `mime`, `size_bytes bigint`, `caption`, `activity_id null`, `update_id null → activity_updates`, `snag_id null`, `issue_id null`, `uploaded_by`, `created_at` |
| `project_comments` | `project_id`, `author_id`, `body text check 1..4000`, `created_at` |
| `project_templates` | `name`, `is_default bool`, `created_by`, `created_at`; partial unique index: one default per firm |
| `template_activities` | `template_id → project_templates on delete cascade`, `phase_no int`, `phase_name`, `position int`, `code`, `name`, `default_days`, `depends_on_codes text[]`, `optional`, `kind` |

**Functions.** All are `stable security definer set search_path = ''`.
- `project_firm(p_project_id uuid) returns uuid`. Internal.
- `can_view_project(p_project_id uuid) returns boolean`. Granted, because RLS uses it. It is true for a platform admin, or when `has_role(firm,'{admin,accountant,purchase_manager}')`, or when the caller has a `project_members` row and an active firm membership.
- `can_manage_project(p_project_id uuid) returns boolean`. Granted. It is true when `has_role(firm,'{admin}')`, or when the caller is a project member and `has_role(firm,'{project_manager,designer}')`.
- `can_update_activity(p_activity_id uuid) returns boolean`. Granted. It is true when the caller can manage the project, or is a project member holding a core role, or is a project member who owns the activity.
- `caller_is_free_role(p_firm_id uuid) returns boolean`. Internal. It is true when the caller's roles do not overlap `core_roles()`.

**Audit:** attach the Stage 1 `audit_row()` trigger (insert, update and delete) to `projects`, `project_members`, `activities`, `snags`, `issues` and `variations`. This covers spec §6.20: status, date and money changes are audited.

**Read policies** (`to authenticated`):
- `projects`: `using (can_view_project(id))`
- Every project-scoped table: `using (can_view_project(project_id))`
- `project_templates` and `template_activities`: `using (is_firm_member(firm_id))`

There are no write policies.

- [ ] **Step 1: Write the failing test** `008_projects_rls.test.sql`. Setup, as `postgres`:
  - firm F with admin A, accountant AC, site engineer SE1 (on project P1), site engineer SE2 (on no project), contractor C (on P1), client CL (on no project)
  - firm G with admin B
  - projects P1 and P2 in F, and PG in G
  - one row in every project-scoped table for P1 and for PG

  Assertions:
  - A and AC see P1 and P2.
  - SE1 sees only P1, and sees P1's activity, snag, issue, variation, file and comment rows.
  - **Review Focus #1:** SE2 sees 0 projects and 0 rows in each project table. CL sees 0 as well.
  - C sees P1.
  - B sees only PG, and A sees no row of PG.
  - `insert into public.projects …` as A throws `42501`.
  - Updating P1's status as postgres writes an `audit_log` row with `table_name = 'projects'`.
  - `has_function_privilege('authenticated','public.project_firm(uuid)','execute')` is false.
  - `can_view_project` is executable by authenticated.
- [ ] **Step 2: Run** `npx supabase test db supabase/tests/database/008_projects_rls.test.sql`. Expected: FAIL, because `projects` does not exist.
- [ ] **Step 3: Write the migration.** End it with the explicit `grant execute … to authenticated` lines for the three `can_*` helpers.
- [ ] **Step 4: Run** `npx supabase db reset && npx supabase test db`. Expected: PASS, including guard tests 001 and 007.
- [ ] **Step 5: Commit.** Message: `feat(db): projects schema and project-level visibility`.

---

### Task 2: Templates

**Files:**
- Create: `20261202000002_templates.sql`
- Test: `009_templates.test.sql`

**Interfaces:**
- `seed_default_template(p_firm_id uuid) returns uuid`. Internal. It inserts the template "Interior – full scope" (`is_default = true`) and the 29 rows of the table above.
- Trigger `seed_template_on_firm_insert`, after insert on `firms`, calls it.
- The migration also backfills every existing firm that has no template.
- `save_project_as_template(p_project_id uuid, p_name text, p_replace_template_id uuid default null) returns uuid`:
  - Requires `can_manage_project`. Replacing a template also requires the admin role.
  - Copies the phases, activities (code, name, position, `default_days = planned_end − planned_start + 1`, optional, kind) and dependencies as codes.
  - Leaves out skipped optional activities. Sub-tasks are copied as top-level rows.
- `set_default_template(p_template_id uuid) returns void`. Admin only.
- `delete_template(p_template_id uuid) returns void`. Admin only. Deleting the firm's last template raises `invalid_input`; deleting the default makes the oldest remaining template the default.

- [ ] **Step 1: Write the failing tests:**
  - A firm created through `create_firm` has exactly 1 template with `is_default`, with 29 activities, 5 distinct phases, and codes 1..29.
  - Code '28' has kind `snag_rectification`. Codes '11' and '20' are optional. Code '26' depends on `{19,23,24,25}`.
  - The row with code '19' sits after the row with code '22' (position order).
  - For every row, every `depends_on_codes` entry is at an earlier position.
  - `delete_template` on the only template throws `invalid_input`. A non-admin calling `set_default_template` throws `not_authorized`.
  - (The `save_project_as_template` round-trip is tested in Task 3.)
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration.** The seed data is a `values` list copied exactly from the table above.
- [ ] **Step 4: Run the full DB suite.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): default interior template, firm seeding, template RPCs`.

---

### Task 3: Project lifecycle, limit, % complete, health

**Files:**
- Create: `20261202000003_project_rpcs.sql`
- Test: `010_projects.test.sql`

**Interfaces:**
- `create_project(p_firm_id uuid, p_name text, p_details jsonb, p_template_id uuid default null) returns uuid`:
  - `p_details` keys: `client_name, client_phone, client_email, site_address, lat, lng, geofence_m, type, area_sqft, budget_paise, start_date, target_date`.
  - Requires `has_permission(firm,'projects.create')`, otherwise `not_authorized`. Then `assert_firm_writable(firm,false)`.
  - `start_date` is required (`invalid_input`). A `target_date` before `start_date` raises `invalid_dates`.
  - `client_phone` goes through `normalize_in_phone` when present.
  - Limit check: if the firm is not free-forever and `active_project_count(firm) >= active_project_limit(firm)`, it raises `project_limit_reached`.
  - A null template means the firm's default template.
  - It copies the phases, activities and dependencies (codes resolved to ids), schedules the activities with the rule from the template section, and adds the creator to `project_members`.
- `active_project_count(p_firm_id uuid) returns int` and `active_project_limit(p_firm_id uuid) returns int` (null means unlimited). Both internal.
- `update_project(p_project_id uuid, p_name text, p_details jsonb) returns void`. Requires `can_manage_project`. Uses the same validation. It does not reschedule activities.
- `set_project_status(p_project_id uuid, p_status project_status) returns void`. Requires `can_manage_project`. Moving from `completed`/`archived` to a counting status re-checks the limit.
- `set_project_members(p_project_id uuid, p_user_ids uuid[]) returns void`. Requires `can_manage_project`. Every id must be an active firm member (otherwise `invalid_input`). It replaces the member set, and the caller is always kept.
- `project_progress(p_project_id uuid) returns int`. Internal. Duration-weighted over non-skipped top-level activities:

  `round(sum(days × pct) / sum(days))`

  where `days = planned_end − planned_start + 1` and `pct` is 100 for done or `progress_pct` otherwise. It returns 0 when no activity counts.
- `project_health(p_project_id uuid, p_today date default current_date) returns text`. Internal. With *overdue* meaning a non-skipped activity that is not done and has `planned_end < p_today`, and *finish* meaning `max(planned_end)` of non-skipped activities:
  - `red`: `target_date < p_today` and status is not completed, OR `finish > target_date + 7`
  - `amber`: overdue count > 0, OR `finish > target_date`
  - `green`: otherwise. A project with no target date is judged only on overdue activities.
  - Budget use joins the health rule in Stage 5.
- `list_projects(p_firm_id uuid) returns table(id uuid, name text, status project_status, type project_type, client_name text, start_date date, target_date date, pct_complete int, health text, open_issues int, open_snags int)`. Granted. It returns only rows the caller can view.
- `get_project(p_project_id uuid) returns jsonb`. Granted. Requires `can_view_project`. It returns the project row plus `pct_complete`, `health`, `can_manage`, `members` (each with `user_id`, `full_name`, `roles`) and `phases` (each with ordered `activities`, and each activity with `depends_on` ids).

- [ ] **Step 1: Write the failing tests** (`010_projects.test.sql`):
  - Admin creates P with start 2026-12-01 and the default template:
    - 29 activities and 5 phases
    - activity '1' runs 2026-12-01 to 2026-12-01; activity '3' runs 2026-12-03 to 2026-12-06; activity '29' ends **2027-01-29**
    - `project_progress = 0` and `project_health(P, '2026-11-30') = 'green'`
  - Mark activities '1' and '2' done directly as postgres. Progress becomes `round(200/sum(days))`, asserted against the computed sum.
  - **Review Focus #5:**
    - With every activity set to skipped, `project_progress = 0`.
    - `create_project` with target 2026-11-30 and start 2026-12-01 throws `invalid_dates`.
    - A missing start throws `invalid_input`.
  - Health:
    - On '2026-12-10' with activity '3' not done: `amber`.
    - Target 2027-01-01 on '2026-11-30' (finish 2027-01-29, more than 7 days after the target): `red`.
    - Target 2027-01-25 on '2026-11-30' (finish 4 days after the target): `amber`.
    - Target 2027-02-05 on '2026-11-30' (finish before the target): `green`.
  - **Review Focus #4:**
    - A trial firm creates 5 projects; the 6th throws `project_limit_reached`.
    - `set_project_status(p1,'archived')` succeeds, and a 6th project can then be created.
    - `set_project_status(p1,'active')` throws `project_limit_reached`.
    - The same firm set to `free_forever` can create a 7th.
  - A site engineer (who lacks `projects.create`) calling `create_project` throws `not_authorized`.
  - `set_project_members` with a user from another firm throws `invalid_input`. After adding SE, `can_view_project` is true for SE.
  - `save_project_as_template(P, 'Kitchen only')` creates a template with 29 rows, and code '29' has `default_days` 1.
  - `list_projects` as SE (a member of P only) returns 1 row.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration.** The scheduler is a PL/pgSQL loop over activities ordered by `(phase.position, activity.position)`. It keeps a `jsonb` map from activity id to end date.
- [ ] **Step 4: Run the full DB suite.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): project lifecycle, active-project limit, progress and health`.

---

### Task 4: Activities, phases, dependencies, rescheduling, progress log

**Files:**
- Create: `20261202000004_activity_rpcs.sql`
- Test: `011_activities.test.sql`

**Interfaces.** Structure RPCs require `can_manage_project`; `log_activity_progress` requires `can_update_activity`.
- `add_phase(p_project_id uuid, p_name text) returns uuid`, added at the end. `rename_phase(p_phase_id uuid, p_name text) returns void`.
- `add_activity(p_phase_id uuid, p_name text, p_days int default 1, p_parent_id uuid default null) returns uuid`:
  - `code` is the next integer above the project's highest numeric code; position is last in the phase.
  - It is scheduled after the phase's last activity ends, or from the project start when the phase is empty.
- `update_activity(p_activity_id uuid, p_patch jsonb) returns void`:
  - Allowed keys: `name, rooms, owner_id, notes, optional`.
  - `owner_id` must be a project member (otherwise `invalid_input`).
- `delete_activity(p_activity_id uuid) returns void`. Only kind `standard` (otherwise `invalid_input`). Sub-tasks and dependencies cascade.
- `reorder_activities(p_phase_id uuid, p_activity_ids uuid[]) returns void`. The array must hold exactly that phase's top-level activities (otherwise `invalid_input`).
- `set_activity_dependencies(p_activity_id uuid, p_depends_on uuid[]) returns void`:
  - Every id must be in the same project.
  - Any path back to `p_activity_id`, found with a recursive CTE, raises `dependency_cycle`. So does depending on itself.
- `reschedule_activity(p_activity_id uuid, p_start date, p_end date) returns int`:
  - `p_end < p_start` or `p_start < project.start_date` raises `invalid_dates`.
  - It sets the dates, then cascades breadth-first: any dependant whose `planned_start <= predecessor.planned_end` moves to start at `predecessor.planned_end + 1`, keeping its duration. Repeat until stable, with at most `count(activities)` passes as a hang guard.
  - It returns the number of activities moved, counting itself.
- `log_activity_progress(p_activity_id uuid, p_status activity_status, p_progress_pct int, p_note text) returns uuid`:
  - Calls `assert_firm_writable(firm, caller_is_free_role(firm))`.
  - `skipped` needs `optional` and `can_manage_project` (otherwise `invalid_input`).
  - `done` forces pct 100, `actual_end = current_date`, and `actual_start = coalesce(actual_start, current_date)`.
  - `in_progress` sets `actual_start` when it is null.
  - pct must be 0..100 (otherwise `invalid_input`).
  - **For kind `snag_rectification`, `done` while any snag in the project is `open` raises `open_snags`.**
  - It inserts an `activity_updates` row and returns its id.

- [ ] **Step 1: Write the failing tests** (`011_activities.test.sql`), on a project created from the default template with start 2026-12-01:
  - `reschedule_activity('6', 2026-12-10, 2026-12-13)`: activity '6' moves. '7' (depends on '6') now starts 2026-12-14 and keeps its 5 days. '9' and later activities cascade. The return value is ≥ 3.
  - **Review Focus #5:** rescheduling with end before start throws `invalid_dates`, and so does starting before 2026-12-01.
  - **Review Focus #2:**
    - `set_activity_dependencies('1', '{<id of 2>}')` throws `dependency_cycle`, because '2' already depends on '1'.
    - Self-dependency throws `dependency_cycle`.
    - A dependency on an activity in another project throws `invalid_input`.
  - `add_activity(phase 2, 'Wallpaper', 2)` gets code '30'. Reordering phase 2 with its ids reversed sets positions to match.
  - Deleting '27' (snag walkthrough) throws `invalid_input`. Deleting '5' succeeds, and '6' then depends only on `{3}`.
  - A contractor member who owns activity '3' can log `in_progress` 40 on '3'; `actual_start` is set. The same contractor logging on '4' (not their activity) throws `not_authorized`.
  - Skipping '11' as PM succeeds. Skipping '3' (not optional) throws `invalid_input`.
  - On a firm in `free_roles_only`, the contractor's log succeeds, while the PM's `update_activity` throws `firm_read_only`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration.**
- [ ] **Step 4: Run the full DB suite.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): activity editing, dependencies, cascade reschedule, progress log`.

---

### Task 5: Snags, issues, variations

**Files:**
- Create: `20261202000005_snags_issues_variations.sql`
- Test: `012_snags_issues_variations.test.sql`

**Interfaces:**
- `create_snag(p_activity_id uuid, p_title text, p_room text, p_owner_id uuid, p_due_date date) returns uuid`:
  - The activity must be of kind `snag_walkthrough` (otherwise `invalid_input`).
  - Requires `can_update_activity`.
  - **If the project's `snag_rectification` activity is `done`, it is set back to `in_progress`, with pct 90.**
- `set_snag_status(p_snag_id uuid, p_status snag_status) returns void`:
  - Allowed for the snag owner or a manager.
  - Closing sets `closed_at` and `closed_by`.
  - **Reopening applies the same revert as `create_snag`.**
- `create_issue(p_project_id uuid, p_title text, p_description text, p_activity_id uuid default null, p_owner_id uuid default null) returns uuid`. Allowed for any project member. Free-role callers count as a free-role write.
- `set_issue_status(p_issue_id uuid, p_status issue_status) returns void`. Allowed for the owner, the creator or a manager. `closed` sets `closed_at`; a later move from `closed` to `open` clears it (reopen).
- `create_variation(p_project_id uuid, p_title text, p_description text, p_amount_paise bigint, p_activity_id uuid default null) returns uuid`. Manager only.
- `set_variation_status(p_variation_id uuid, p_status variation_status) returns void`. Manager only. `approved` and `rejected` set `decided_at`.

- [ ] **Step 1: Write the failing tests:**
  - Snags:
    - On activity '27': `create_snag` succeeds. On activity '3' it throws `invalid_input`.
    - With 1 open snag, logging '28' as `done` throws `open_snags`.
    - Close the snag, then log '28' as done: it succeeds.
  - **Review Focus #3:**
    - Reopen the snag: '28' now has status `in_progress` and pct 90.
    - Logging '28' done throws `open_snags` again.
    - Close the snag again, mark '28' done, then `create_snag` a new one: '28' is back to `in_progress`.
  - Issues: open, then `in_progress`, then `closed` (sets `closed_at`), then `open` (clears it). A non-member calling `create_issue` throws `not_authorized`.
  - Variations: as a manager, `create_variation(…, -500000)` succeeds (negative amounts are allowed). A site engineer (not a manager) calling it throws `not_authorized`. `set_variation_status(…,'approved')` sets `decided_at`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration.**
- [ ] **Step 4: Run the full DB suite.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): snag list with rectification rule, issues, variations`.

---

### Task 6: Project files (Storage), comments

**Files:**
- Create: `20261202000006_project_files.sql`
- Test: `013_project_files.test.sql`

**Interfaces:**
- Bucket `project-files`: `public = false`, `file_size_limit = 20971520`. Created in the migration with `insert into storage.buckets … on conflict do nothing`, and mirrored in `config.jsonc` `storage.buckets`.
- `try_uuid(p text) returns uuid`. Internal, immutable. Returns null when `p` is not a uuid.
- `can_upload_to_project(p_project_id uuid) returns boolean`. Granted. It is true when the caller is a project member or manager **and** the firm's write mode allows it (`full`, or `free_roles_only` with a free-role caller).
- Policies on `storage.objects` for `bucket_id = 'project-files'`, with path segments `f = storage.foldername(name)`:
  - select: `f[2] = 'projects' and can_view_project(try_uuid(f[3])) and f[1] = project_firm(try_uuid(f[3]))::text`
  - insert: the same check, with `can_upload_to_project` in place of `can_view_project`
  - delete: `owner = auth.uid() or can_manage_project(try_uuid(f[3]))`
- `register_project_file(p_project_id uuid, p_path text, p_name text, p_mime text, p_size_bytes bigint, p_kind file_kind, p_links jsonb default '{}') returns uuid`:
  - The path must start with `{firm}/projects/{project}/` (otherwise `invalid_input`).
  - `p_links` keys: `activity_id, update_id, snag_id, issue_id, caption`.
  - Requires `can_upload_to_project`.
- `delete_project_file(p_file_id uuid) returns text`. Allowed for the uploader or a manager. It deletes the row and returns the path, so the client can remove the object.
- `add_comment(p_project_id uuid, p_body text) returns uuid`. Allowed for any project member or manager; a free-role write.

- [ ] **Step 1: Write the failing tests.** Insert directly into `storage.objects` while authenticated.
  - SE1 (on P1) inserts `F/projects/P1/x.jpg`: allowed.
  - **Review Focus #1:** SE2 (not on P1) inserting the same path throws `42501`. SE2 selecting P1's objects gets 0 rows.
  - B (firm G) selecting gets 0. A path with a garbage project segment `F/projects/not-a-uuid/x.jpg` is denied, not an error.
  - `register_project_file` with path `G/projects/PG/x.jpg` on P1 throws `invalid_input`.
  - `delete_project_file` by a non-uploader who is not a manager throws `not_authorized`.
  - `add_comment` with an empty body throws `invalid_input`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration and the config bucket entry.**
- [ ] **Step 4: Run the full DB suite.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): project files bucket, storage policies, comments`.

---

### Task 7: Owner console and status summary know about projects

**Files:**
- Create: `20261202000007_owner_console_projects.sql`
- Test: `014_owner_console_projects.test.sql`
- Modify (app): `owner_console_repository.dart` (`OwnerFirm.activeProjects`), `owner_firms_page.dart` (column "Projects"), `firm_status_summary.dart` (`activeProjects`, `activeProjectLimit`), the Team page and the project list (seat line "Projects 2 / 5")

**Interfaces:**
- `admin_list_firms()` adds `active_projects int` after `core_users`. It is recreated with the same grant.
- `firm_status_summary(p_firm_id)` adds `active_projects int` and `active_project_limit int` (null means unlimited).

- [ ] **Step 1: Write the failing DB test.** With 2 active projects and 1 archived project, `active_projects = 2` in both functions, and `active_project_limit = 5` on a trial. Write the failing Flutter test: the owner firms page shows "Projects" with the value from the fake.
- [ ] **Step 2: Run both.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `npx supabase test db` and `flutter test`. Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat: active projects in owner console and status summary`.

---

### Task 8: App models, money, repository, providers

**Files:**
- Create: `core/money/money.dart`, `features/projects/models/*.dart`, `features/projects/data/projects_repository.dart`, `features/projects/state/projects_providers.dart`, `features/projects/logic/file_paths.dart`, `test/helpers/fake_projects_repository.dart`
- Modify: `core/errors/app_error.dart` and `app_en.arb` (4 new codes)
- Test: `test/core/money/money_test.dart`, `test/features/projects/models_test.dart`, `test/features/projects/file_paths_test.dart`, `test/core/errors/app_error_test.dart`

**Interfaces:**
- `String formatInr(int paise)` uses `NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0)`, and shows paise only when non-zero, as `₹1,234.50`.
- `int? rupeesToPaise(String input)`: trims, strips `,` and `₹`, accepts up to 2 decimals. Returns null when invalid or negative.
- Enums mirroring the DB enums, each with `fromDb` and `.db`: `ProjectType`, `ProjectStatus`, `ActivityStatus`, `ActivityKind`, `IssueStatus`, `SnagStatus`, `VariationStatus`, `FileKind`. There is also `Health { green, amber, red }`.
- Model classes, each with a `fromJson` that matches the RPC and row shapes in Tasks 3–6:
  - `ProjectSummary { id, name, status, type, clientName, startDate, targetDate, pctComplete, health, openIssues, openSnags }`
  - `ProjectDetail { …ProjectSummary fields, details fields, canManage, members: List<ProjectMember>, phases: List<Phase> }`
  - `Phase { id, name, position, activities: List<Activity> }`
  - `Activity { id, phaseId, parentId, code, name, position, kind, optional, status, progressPct, ownerId, plannedStart, plannedEnd, actualStart, actualEnd, rooms, notes, dependsOn: List<String> }`, with `int get days`
  - `Snag`, `Issue`, `Variation`, `ProjectFile`, `ProjectComment`, `ProjectTemplate { id, name, isDefault }`
- `String projectFilePath(String firmId, String projectId, String fileId, String fileName)` returns `'$firmId/projects/$projectId/$fileId.$ext'`, with `ext` lower-cased from `fileName` (default `bin`).
- `abstract interface class ProjectsRepository`, with one method per RPC from Tasks 2–6. Every method goes through `guarded`. Names:
  - `listProjects(firmId)`, `getProject(id)`, `createProject(firmId, name, details, templateId)`, `updateProject`, `setProjectStatus`, `setProjectMembers`
  - `addPhase`, `renamePhase`, `addActivity`, `updateActivity(id, patch)`, `deleteActivity`, `reorderActivities`, `setDependencies`, `reschedule(id, start, end) → int`, `logProgress(id, status, pct, note) → String`
  - `listSnags(projectId)`, `createSnag`, `setSnagStatus`, `listIssues`, `createIssue`, `setIssueStatus`, `listVariations`, `createVariation`, `setVariationStatus`
  - `listFiles(projectId, {FileKind? kind})`, `uploadFile(projectId, firmId, Uint8List bytes, String name, String mime, FileKind kind, Map links) → ProjectFile`, `deleteFile(id)`, `signedUrl(path) → String` (valid 1 hour)
  - `listComments`, `addComment`
  - `listTemplates(firmId)`, `saveAsTemplate`, `setDefaultTemplate`, `deleteTemplate`
- `uploadFile` uploads to Storage at `projectFilePath(...)`, then calls `register_project_file`. If registering fails, it removes the uploaded object.
- Providers:
  - `projectsListProvider` (family on firmId)
  - `projectDetailProvider` (family on projectId)
  - `snagsProvider`, `issuesProvider`, `variationsProvider`, `filesProvider` (family on `(projectId, FileKind?)`), `commentsProvider`
  - `templatesProvider` (family on firmId)

- [ ] **Step 1: Write the failing tests:**
  - `formatInr(182000000) == '₹18,20,000'`, `formatInr(0) == '₹0'`, `formatInr(123450) == '₹1,234.50'`.
  - `rupeesToPaise('18,20,000') == 182000000`, `rupeesToPaise('₹ 1234.5') == 123450`, `rupeesToPaise('12.345') == null`, `rupeesToPaise('-5') == null`, `rupeesToPaise('') == null`.
  - `projectFilePath('f','p','u','Site Photo.JPG') == 'f/projects/p/u.jpg'`.
  - `Activity.fromJson` of a sample row gives `days == 4` for 2026-12-03..2026-12-06.
  - `ProjectDetail.fromJson` of a 2-phase sample keeps the activity order and `dependsOn`.
  - `appErrorFrom(PostgrestException(message: 'open_snags'))` returns `openSnags`, and likewise for the other 3 new codes.
- [ ] **Step 2: Run** `flutter test test/core test/features/projects`. Expected: FAIL.
- [ ] **Step 3: Implement.** Run `flutter pub add image_picker geolocator`.
- [ ] **Step 4: Run.** Expected: PASS. Then run `flutter analyze`: clean.
- [ ] **Step 5: Commit.** Message: `feat(app): project models, money helpers, projects repository`.

---

### Task 9: Projects list and create-project page

**Files:**
- Create: `projects_list_page.dart`, `create_project_page.dart`
- Modify: `app_router.dart` (routes and a "Projects" destination at index 1), `app_shell.dart`, `home_page.dart` (a "Projects" tile with the top 3 by health, red first), `app_en.arb`
- Test: `test/features/projects/projects_list_page_test.dart`, `create_project_page_test.dart`

**Behaviour:**
- **List:**
  - Cards show name, client, a % bar, a health dot (green `#1E9E5A`, amber `#E8A317`, red `#D93636`) and the target date.
  - Filters: Active (planning/active/on_hold, the default), Completed, Archived, All.
  - A "New project" button appears only with `projects.create` (`myPermissionProvider`).
  - The seat line reads "Projects 2 / 5", or "/ unlimited".
- **Create:**
  - Fields: name, client name, client mobile, client email, site address, "Use my current location" (geolocator; fills lat/lng, and shows "Location set ✓ 19.0760, 72.8777"), geofence radius (default 70), type (chips), area in sq ft, budget in ₹, start date (required), target date, template (dropdown, default pre-selected).
  - Submit stays disabled until name (2–120 characters) and start date are valid.
  - A target date before the start date shows the `invalid_dates` message inline.
  - The budget goes through `rupeesToPaise`.
  - On success, go to `/projects/<id>?tab=plan`.
  - Server errors show `appErrorMessage`.

- [ ] **Step 1: Write the failing widget tests** (fake repository):
  - The list shows 3 projects. The filter "Completed" shows 1.
  - "New project" is hidden for a member without `projects.create`.
  - On create, submit is disabled while empty. Entering name "Sharma Residence", start 1 Dec 2026, budget "18,20,000", type commercial and submitting calls `createProject` with `details['budget_paise'] == 182000000`, `details['type'] == 'commercial'`, `details['start_date'] == '2026-12-01'`, and navigates to `/projects/new-id?tab=plan`.
  - A target before the start shows "Check the dates: the end can't be before the start." and keeps submit disabled.
  - When the fake throws `projectLimitReached`, the page shows "Your plan's active-project limit is reached. Finish or archive a project, or upgrade."
  - Dates are entered through a `DateField` test hook (a key plus a text input in `yyyy-mm-dd`) so tests don't need the date-picker dialog.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Add the location permissions:
  - Android: `ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION`
  - iOS and macOS: `NSLocationWhenInUseUsageDescription` "IPMAPP uses your location to pin the project site."
  - macOS entitlement: `com.apple.security.personal-information.location`
- [ ] **Step 4: Run** `flutter test`. Expected: PASS. Then `flutter analyze`: clean.
- [ ] **Step 5: Commit.** Message: `feat(app): projects list and create project`.

---

### Task 10: Project detail and the plan checklist

**Files:**
- Create: `project_detail_page.dart` (tabs as in Global Constraints, using `TabBar` scrollable on phones and `NavigationRail`-like side tabs at ≥ 1024), `plan/checklist_view.dart`, `plan/activity_tile.dart`, `plan/progress_sheet.dart`
- Test: `test/features/projects/checklist_view_test.dart`

**Behaviour:**
- The header shows name, client, status chip, % bar, health dot and dates.
- On a phone the plan shows the checklist; at ≥ 1024 px it shows the Gantt (Task 12). A toggle switches between them, and the choice is remembered per device under `plan_view`.
- The checklist groups activities by phase. Each phase header reads "Phase 2 Ceiling, walls & flooring 3/7", where the count is done or skipped out of the total. Phases with every activity done start collapsed.
- An activity tile shows:
  - the code and name
  - a status icon (○ not started, ● in progress with %, ⏸ on hold, ✓ done, ⤼ skipped, struck through)
  - the owner's name
  - planned dates (`d MMM`)
  - "Overdue" in red when not done and `plannedEnd < today`
  - room chips
- Tapping a tile opens the progress sheet:
  - status segmented buttons, filtered by rights (Skipped only when optional and the user can manage)
  - a % slider in steps of 10
  - a note
  - "Add photos": camera on mobile, file picker on desktop and web; up to 10, uploaded through `uploadFile(kind: photo, links: {activity_id, update_id})` after `logProgress` returns the update id
  - the photo log (previous updates with thumbnails)
- On a `snag_walkthrough` tile, the action "Open snag list" goes to the snags tab.

- [ ] **Step 1: Write the failing widget tests** with a fake detail holding 2 phases and 4 activities, where activity '3' is overdue on a fake "today" injected through `clockProvider`:
  - The phase header shows "1/2".
  - Activity '3' shows "Overdue".
  - Tapping activity '4', choosing Done and saving calls `logProgress('a4', ActivityStatus.done, 100, '')`.
  - When the fake throws `openSnags` on '28', the sheet shows "Close every open snag before finishing Snag Rectification."
  - The Skipped option is absent for a non-optional activity, and present for optional '11' when `canManage`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Add `clockProvider = Provider<DateTime Function()>((_) => DateTime.now)` in `core/clock.dart`.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): project detail and plan checklist with progress logging`.

---

### Task 11: Editing the plan (activities, dependencies, templates)

**Files:**
- Create: `plan/activity_editor_sheet.dart`, `templates_page.dart`
- Modify: `checklist_view.dart` (edit mode: drag handles to reorder, "+ Add activity" per phase, "+ Add phase")
- Test: `test/features/projects/activity_editor_test.dart`, `templates_page_test.dart`

**Behaviour.** Shown only when `canManage`.
- The editor holds name, rooms (chips plus free text), owner (project members), notes, an "Optional (can be skipped)" switch, "Depends on" (multi-select of the project's other activities, listed as `code name`, never itself), planned start and end, and Delete (hidden for special kinds).
- **Sub-tasks:** "+ Add sub-task" in the editor calls `addActivity(phaseId, name, days, parentId: id)`. The checklist shows sub-tasks indented under their parent, each with its own status. The parent's % stays its own: sub-tasks are a to-do list and don't change the roll-up.
- Saving calls `updateActivity` with only the changed keys, then `setDependencies` if the set changed, then `reschedule` if the dates changed.
- After a reschedule that moved more than 1 activity, a snackbar reads "Moved {n} activities to keep the order."
- A `dependency_cycle` error is shown inline.
- **Project menu, "Save as template":** a name field, plus "Replace an existing template" (admin only).
- **Templates page** (`/projects/templates`, linked from the projects list overflow menu): a list showing the default with a ★, "Make default" and "Delete" (admin), and the `invalid_input` message for deleting the last template, worded "Keep at least one template."

- [ ] **Step 1: Write the failing tests:**
  - The editor's dependency picker lists every other activity but not itself.
  - Changing only the name and saving calls `updateActivity(id, {'name': 'New'})` and nothing else.
  - Changing the dates calls `reschedule(id, start, end)`. When the fake returns 4, the snackbar reads "Moved 4 activities to keep the order."
  - A fake `dependencyCycle` shows "That would make activities wait on each other in a loop."
  - Delete is hidden for kind `snagRectification`.
  - "+ Add sub-task" named "Kitchen shutters" calls `addActivity('ph3', 'Kitchen shutters', 1, parentId: 'a17')`, and the checklist renders it indented under activity 17.
  - On the templates page, the default row shows ★, and "Make default" on another row calls `setDefaultTemplate`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): edit activities, dependencies and templates`.

---

### Task 12: Gantt timeline (web, desktop and tablet)

**Files:**
- Create: `logic/gantt_math.dart`, `plan/gantt_view.dart`
- Test: `test/features/projects/gantt_math_test.dart`, `gantt_view_test.dart`

**Interfaces:**
- `class GanttScale { GanttScale({required DateTime origin, required double dayWidth}); double xOf(DateTime d); DateTime dateAt(double x); }`. Days snap by rounding.
- `List<GanttRow> ganttRows(List<Phase> phases, {bool hideSkipped = false})` returns phase-header rows plus activity rows, in order, each with `rowIndex`.
- `({DateTime start, DateTime end}) dragResult(Activity a, double dxPixels, GanttDragMode mode, double dayWidth)`:
  - `move` shifts both dates by `round(dx / dayWidth)` days.
  - `resizeEnd` shifts the end only, never before the start.
  - `resizeStart` shifts the start only, never after the end.
- **View:**
  - a fixed 280 px left column with code and name
  - a scrollable timeline with a header row of weeks (`d MMM`) and a "Today" line
  - bars coloured by status, with progress fill
  - dependency arrows drawn as an L-shaped path from the end of the predecessor to the start of the successor
  - bars dragged by their body move, and dragged by their right edge (8 px) resize
  - on release, `reschedule` is called when the dates changed
  - read-only when `!canManage`
  - zoom buttons switch between day widths of 12, 24 and 40 px

- [ ] **Step 1: Write the failing tests:**
  - With an origin of 2026-12-01 and day width 24: `xOf(2026-12-03) == 48` and `dateAt(50) == 2026-12-03`.
  - `dragResult` for a 4-day activity (12-03..12-06), dx 70, move, gives 12-06..12-09.
  - `resizeEnd` with dx −200 gives an end equal to the start.
  - `ganttRows` of 2 phases × 2 activities gives 6 rows: header, a, a, header, a, a.
  - Widget: dragging the bar of `a3` by +72 px at day width 24 calls `reschedule('a3', 2026-12-06, 2026-12-09)`. With `canManage == false`, the drag calls nothing.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** with a `CustomPainter` for the grid and arrows, and positioned `GestureDetector` bars.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): Gantt timeline with drag to reschedule`.

---

### Task 13: Snags, issues and variations tabs

**Files:**
- Create: `tabs/snags_tab.dart`, `tabs/issues_tab.dart`, `tabs/variations_tab.dart`
- Test: `test/features/projects/project_items_tabs_test.dart`

**Behaviour:**
- **Snags:**
  - Open snags first, then closed ones (struck through).
  - Each shows title, room, owner, due date, photo thumbnails, and "Overdue" when open and `due < today`.
  - "Add snag" (title, room, owner, due date, photos) calls `createSnag` on the walkthrough activity, then uploads with `links {snag_id}`.
  - A checkbox closes or reopens the snag.
  - A banner reads "{n} open snags: Snag Rectification can't be finished yet."
- **Issues:** filter chips Open / In progress / Closed; create with title, description, linked activity, owner and photos; status menu.
- **Variations:** amounts in ₹ (negative shown as "−₹5,000"); a total of approved variations at the top; create (managers only) with title, description, amount, linked activity; Approve / Reject (managers).

- [ ] **Step 1: Write the failing tests:**
  - The snags banner shows "2 open snags: Snag Rectification can't be finished yet."
  - Ticking a snag calls `setSnagStatus(id, SnagStatus.closed)`.
  - Variations show "Approved total ₹1,20,000" for approved amounts 100000 and 20000 rupees, with a rejected one ignored.
  - A non-manager sees no "Add variation".
  - An issue created with title "Leak near sink" calls `createIssue(projectId, 'Leak near sink', …)`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): snags, issues and variations tabs`.

---

### Task 14: Gallery, files, comments, team and settings tabs

**Files:**
- Create: `tabs/gallery_tab.dart`, `tabs/files_tab.dart`, `tabs/comments_tab.dart`, `tabs/project_team_tab.dart`, `tabs/project_settings_tab.dart`
- Test: `test/features/projects/project_other_tabs_test.dart`

**Behaviour:**
- **Gallery:** a grid of photos, newest first, with signed-URL thumbnails. Tapping opens a full view with caption, uploader and activity. "Add photos".
- **Files:** a document list (name, size, uploader, date). Uploads go through `file_picker` (any type, 20 MB maximum, checked before upload with the message "Files must be 20 MB or smaller."). Opening a file uses its signed URL with `url_launcher`. Delete is allowed for the uploader or a manager.
- **Comments:** a chronological list with the author and time, plus a composer. Empty text is blocked.
- **Team:** project members with their roles. A manager can add or remove members from the firm's members (`setProjectMembers`).
- **Settings** (managers):
  - edit the project details (the create form reused, prefilled)
  - status (Planning / Active / On hold / Completed / Archived), with confirmation for Completed and Archived
  - the `project_limit_reached` message on reactivation

- [ ] **Step 1: Write the failing tests:**
  - Picking a 25 MB file shows "Files must be 20 MB or smaller." and never calls `uploadFile`.
  - Adding the comment "Tiles arrive Monday" calls `addComment(projectId, 'Tiles arrive Monday')`.
  - Team: adding a member calls `setProjectMembers` with the existing ids plus the new one.
  - Settings: choosing Archived shows a confirm dialog; Cancel makes no call. Reactivating with the fake throwing `projectLimitReached` shows the limit message.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Run `flutter pub add url_launcher`.
- [ ] **Step 4: Run** `flutter test` and `flutter analyze`. Expected: PASS and clean.
- [ ] **Step 5: Commit.** Message: `feat(app): gallery, files, comments, team and settings tabs`.

---

### Task 15: Stage 2 acceptance (local)

**Files:**
- Create: `docs/acceptance/stage-2.md`

- [ ] **Step 1: Run the automated suites.** Run `npx supabase db reset && npx supabase test db` and `cd app; flutter analyze; flutter test`. Expected: all pass. Record the counts.
- [ ] **Step 2: Web run** (`serve-web.mjs` on localhost:3000, local Supabase). Check each item and record pass or fail:
  1. The studio admin creates "Sharma Residence" (start 1 Dec 2026, budget ₹18,20,000). The plan shows 29 activities in 5 phases, ending 29 Jan 2027.
  2. Log activity 1 as Done with 2 photos. The photos appear in the activity log and the Gallery, and the project % rises.
  3. On a ≥ 1024 px window, the Gantt appears. Dragging activity 6 by 3 days moves 7 and later activities, and the snackbar shows the count.
  4. Add 2 snags on 27. Try finishing 28: it is blocked. Close the snags: it can be finished. Reopen one: 28 goes back to In progress.
  5. Add an issue with a photo; add a variation and approve it, and the total updates.
  6. Upload a PDF to Files and open it. Add a comment.
  7. Make SE (another test user) a member: SE sees only this project. A second site engineer, not a member, sees no projects.
  8. On a trial firm, the 6th project is blocked with the limit message.
  9. Save the project as the template "2BHK full", then create a new project from it.
- [ ] **Step 3: Windows run.** Run `./scripts/build-all.ps1 -Env local -Skip android`, then `Add-AppxPackage` the signed MSIX. Repeat items 1–3 there.
- [ ] **Step 4: Commit.** Message: `docs: stage 2 acceptance`.
