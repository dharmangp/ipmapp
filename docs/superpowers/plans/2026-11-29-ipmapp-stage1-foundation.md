# IPMAPP Stage 1 (Foundation) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to carry out this plan task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** At the end of Stage 1, firms can do the following on Android, web, Windows (and iOS/macOS once a Mac is available):
- sign up, sign in, and switch between the firms they belong to
- invite their team with roles
- run on a trial / active / read-only / free-forever status

The platform owner manages every firm from an owner console. The owner's studio runs free-forever in production.

**Architecture:**
- **Client:** one Flutter app in `app/`, with five platform targets.
- **Backend:** Supabase, in `supabase/`: Postgres, Auth and Storage.
- **Tenancy:** each business row carries `firm_id`. Row-level security allows a row only to members of that firm.
- **Writes:** all writes that carry rules (limits, roles, read-only status) go through `security definer` RPC functions.
- **Client state:** the app keeps the active firm locally and filters every query by it. RLS is the real guard.

**Tech stack:**
- Flutter (latest stable), Dart ≥ 3.5
- `supabase_flutter`, `flutter_riverpod`, `go_router`
- `flutter_localizations` + `intl` (gen-l10n), `shared_preferences`
- `sentry_flutter`, `flutter_launcher_icons`, `flutter_native_splash`, `msix`
- Supabase CLI + Docker (local stack), pgTAP for database tests
- Firebase Hosting for the web build

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md`. Workflow detail is in `IPMAPP-study.md`.

## Global Constraints

**Platforms and region**
- Flutter targets: `android`, `ios`, `web`, `windows`, `macos`. All five folders exist from Task 6.
- Supabase region: Mumbai `ap-south-1`.
- Two Supabase projects: **staging** and **production**. Migrations go forward only and are applied to staging first.

**Database rules**
- Every table in schema `public` has RLS enabled. A guard test enforces this (Task 2).
- Firm-scoped tables have a `firm_id uuid not null` column, referencing `public.firms(id)` with `on delete cascade`.
- Every storage object path starts with `{firm_id}/`.
- Write RPCs are declared `security definer` and `set search_path = ''`. Their first line calls `public.assert_firm_writable(p_firm_id, <is_free_role_action>)`. Admin and owner-console RPCs call `public.assert_platform_admin()` instead.
- Money (Stage 5 onward) is stored as `bigint` paise.

**Errors.** RPC errors are raised as `raise exception '<code>'`. The codes are exactly:
- `not_authorized`
- `firm_read_only`
- `core_seat_limit_reached`
- `last_admin`
- `invalid_gstin`
- `invalid_phone`
- `invalid_input`

The Dart side maps them in `AppErrorCode`.

**Roles.** The `app_role` enum values, exactly:
`admin, project_manager, designer, purchase_manager, site_engineer, accountant, rider, labour, contractor, client`.
- Core (paid) roles: `admin, project_manager, designer, purchase_manager, site_engineer, accountant, rider`.
- Free roles: `labour, contractor, client`.

**Firm status and time limits**
- Firm status enum: `trial, active, past_due, suspended, free_forever`.
- Trial lasts **14 days**. During the trial a firm gets the `starter` plan's limits.
- The free-role grace period is **30 days**.

**Plan seed data**

| id | name | core users | projects | price |
|---|---|---|---|---|
| `starter` | Starter | 3 | 5 | null (set in Stage 9) |
| `growth` | Growth | 6 | 12 | null |
| `scale` | Scale | 12 | 30 | null |

**Validation**
- Phone numbers are stored as E.164 `+91XXXXXXXXXX`, where the 10 digits start with 6–9.
- GSTIN must match `^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$` and pass the mod-36 checksum. It is stored upper-case. `state_code` is the first 2 characters.

**Brand**
- Colours: cyan `#00C8FF`, blue `#0A3BFF`, violet `#7B00FF`, magenta `#FF2BD6`, navy text `#0B1530`.
- Font: Inter, bundled as an asset.
- Light and dark themes.
- Every user-visible string lives in `app/lib/l10n/app_en.arb`. None are hard-coded in widgets.

**Secrets**
- The client ships only the Supabase URL, the anon key and the Sentry DSN, through `--dart-define`.
- The service-role key and other secrets never go in the client or in git.
- `.env.*` files are gitignored.

**Commits** end with:
`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`

## Owner actions needed (the agent cannot create accounts)

| # | Action | Needed by |
|---|---|---|
| O1 | Install toolchain, with the owner's approval: Flutter SDK, Android Studio, Visual Studio 2022 "Desktop development with C++", Docker Desktop (WSL2), Scoop + Supabase CLI | Task 0 |
| O2 | Create Supabase projects `ipmapp-staging` (Free) and `ipmapp-prod` (**Pro**, needed for daily backups and PITR), both in Mumbai. Share project refs and anon keys. | Task 12 |
| O3 | Google Cloud OAuth client (web + Android + iOS) for Google sign-in | Task 12 |
| O4 | Firebase project (Hosting now, FCM later) | Task 12 |
| O5 | Sentry account with one project (Flutter) | Task 12 |
| O6 | Google Play Console account | Task 12 |
| O7 | Domain, e.g. `app.<domain>` for the web app | Task 12 |
| O8 | SMS provider (MSG91 or Twilio) + DLT registration. **Start now; approval takes weeks.** Until then, phone OTP uses Supabase test numbers. | Task 12 |

## Review Focus

1. **A table added in a later stage without RLS** silently leaks across firms. Task 2's guard test fails for any `public` table without RLS enabled and at least one policy.
2. **The admin removes their own admin role, or the last admin is removed.** The firm must never be left without an admin. `update_member_roles` / `remove_member` raise `last_admin` (tests in Task 4).
3. **The same phone number written differently.** `+91 98765 43210`, `09876543210` and `9876543210` must all be one person. Supabase stores auth phones as `919876543210`, with no plus sign, so an invitation must still match after OTP sign-in. Tests are in Task 4 (SQL) and Task 7 (Dart).
4. **A double tap or a retry on first sign-in** must create exactly one firm, not two. `bootstrap_firm_from_signup()` is idempotent (test in Task 3).
5. **A person removed from a firm, or a firm id saved on a shared device that is no longer theirs,** must never show that firm. The router sends them to `/select-firm` (test in Task 9). RLS returns nothing for that firm (test in Task 4).

---

## File Structure

```
E:\IPMA\
├─ .gitignore, README.md
├─ .github/workflows/ci.yml
├─ brand/ipmapp-logo.webp, ipmapp-logo.png, ipmapp-icon-1024.png, ipmapp-icon-fg-1024.png
├─ scripts/
│  ├─ make-brand-assets.mjs        # webp → png icon + logo (sharp)
│  ├─ deploy-db.ps1                # -Env staging|production → supabase db push
│  ├─ build-all.ps1                # web, apk/aab, windows msix
│  └─ bootstrap_owner.sql          # make owner a platform admin + studio free-forever
├─ supabase/
│  ├─ config.toml
│  ├─ seed.sql                     # LOCAL ONLY: tests.* helpers
│  ├─ migrations/
│  │  ├─ 20261201000001_extensions.sql
│  │  ├─ 20261201000002_identity_schema.sql
│  │  ├─ 20261201000003_helpers_and_rls.sql
│  │  ├─ 20261201000004_firm_lifecycle.sql
│  │  ├─ 20261201000005_members.sql
│  │  └─ 20261201000006_owner_console.sql
│  └─ tests/database/
│     ├─ 001_rls_guard.test.sql
│     ├─ 002_isolation.test.sql
│     ├─ 003_firm_lifecycle.test.sql
│     ├─ 004_members.test.sql
│     └─ 005_owner_console.test.sql
└─ app/                            # Flutter project "ipmapp", org "app.ipmapp"
   ├─ pubspec.yaml, l10n.yaml, analysis_options.yaml
   ├─ assets/fonts/Inter-*.ttf, assets/brand/logo.png
   ├─ lib/
   │  ├─ main.dart, bootstrap.dart, app.dart
   │  ├─ l10n/app_en.arb
   │  ├─ core/config/env.dart
   │  ├─ core/theme/brand_colors.dart, app_theme.dart
   │  ├─ core/layout/adaptive_scaffold.dart
   │  ├─ core/router/app_router.dart, redirect.dart
   │  ├─ core/errors/app_error.dart
   │  ├─ core/validation/gstin.dart, phone.dart, email.dart
   │  ├─ core/supabase/supabase_providers.dart
   │  └─ features/
   │     ├─ auth/data/auth_repository.dart
   │     ├─ auth/ui/sign_in_page.dart, sign_up_page.dart, otp_page.dart, check_email_page.dart
   │     ├─ firm/models/app_role.dart, firm.dart, firm_status_summary.dart, membership.dart
   │     ├─ firm/data/firm_repository.dart
   │     ├─ firm/state/session_controller.dart, active_firm_controller.dart
   │     ├─ firm/ui/select_firm_page.dart, create_firm_page.dart, firm_switcher.dart, firm_status_banner.dart
   │     ├─ home/ui/home_page.dart
   │     ├─ team/data/team_repository.dart
   │     ├─ team/ui/team_page.dart, invite_member_sheet.dart, edit_roles_sheet.dart, role_permissions_page.dart
   │     └─ owner_console/data/owner_console_repository.dart
   │        owner_console/ui/owner_firms_page.dart, owner_firm_detail_page.dart, platform_settings_page.dart
   └─ test/  (mirrors lib/)
```

---

### Task 0: Toolchain, repo, brand assets

**Files:**
- Create: `.gitignore`, `README.md`, `scripts/make-brand-assets.mjs`
- Create: `brand/ipmapp-logo.png`, `brand/ipmapp-icon-1024.png`, `brand/ipmapp-icon-fg-1024.png`

**Interfaces:**
- Produces: PNG brand assets used by Task 6.

- [ ] **Step 1: Ask the owner to approve the O1 installs, then install them.**
  - `winget install --id=Google.AndroidStudio`
  - `winget install --id=Docker.DockerDesktop`
  - Visual Studio 2022 Community with the "Desktop development with C++" workload
  - Flutter SDK into `C:\dev\flutter`, added to PATH
  - Scoop: `scoop bucket add supabase https://github.com/supabase/scoop-bucket.git; scoop install supabase`
- [ ] **Step 2: Verify the toolchain.**
  - Run: `flutter doctor`. Expected: ✓ for Flutter, Windows toolchain, Android toolchain, Chrome. Xcode is ✗, which is fine on Windows.
  - Run: `supabase --version` and `docker info`. Expected: both print versions and give no error.
- [ ] **Step 3: Create the git repository.**
  - Run `git init` in `E:\IPMA`.
  - `.gitignore` covers: Flutter defaults (`app/build/`, `.dart_tool/`, `*.iml`, `app/.flutter-plugins*`), `.env*`, `supabase/.temp/`, `supabase/.branches/`, `*.jks`, `key.properties`, `node_modules/`.
- [ ] **Step 4: Write `scripts/make-brand-assets.mjs`** (Node + `sharp`, installed with `npm i -D sharp` in the repo root `package.json`). It produces three files:
  - `brand/ipmapp-logo.png`: full logo, lossless.
  - `brand/ipmapp-icon-1024.png`: the "P" mark only (no wordmark) on white. Crop it from the source: start near `left 300, top 100, width 760, height 850`, then adjust by eye. Centre it on a 1024×1024 white square, with the mark at about 80% of the height.
  - `brand/ipmapp-icon-fg-1024.png`: the same mark on a transparent background at about 66% scale, for the Android adaptive icon foreground.
- [ ] **Step 5: Check the result.** Run `node scripts/make-brand-assets.mjs`, then open each PNG. Expected: the P mark is centred, nothing is clipped, and no wordmark appears in the icons.
- [ ] **Step 6: Commit.** Message: `chore: init repo, toolchain notes, brand assets`. The README lists the toolchain, the O1–O8 owner actions and how to run things.

---

### Task 1: Supabase project and test harness

**Files:**
- Create: `supabase/config.toml` (via `supabase init`), `supabase/seed.sql`
- Create: `supabase/migrations/20261201000001_extensions.sql`
- Test: `supabase/tests/database/000_harness.test.sql`

**Interfaces:**
- Produces (local only, in `seed.sql`, never pushed to remote databases):
  - `tests.create_user(p_email text, p_phone text default null, p_meta jsonb default '{}') returns uuid`. Inserts into `auth.users` with confirmed email and phone. The phone is stored without `+`, as Supabase does.
  - `tests.authenticate_as(p_user uuid) returns void`. Sets `role` to `authenticated` and sets `request.jwt.claims` to `{"sub":p_user,"role":"authenticated"}`, both local to the transaction.
  - `tests.clear_authentication() returns void`. Resets the role to `postgres`.

- [ ] **Step 1: Initialise and configure.** Run `supabase init` in `E:\IPMA`. Edit `config.toml`:
  - `[auth] site_url = "http://localhost:3000"`
  - `[auth.email] enable_confirmations = true`
  - `[auth.sms] enable_signup = true`
  - `[auth.sms.test_otp] 919999900001 = "123456"` and `919999900002 = "123456"`
  - `[auth.external.google] enabled = true`, with `client_id` and `secret` taken from `env(GOOGLE_CLIENT_ID)` / `env(GOOGLE_CLIENT_SECRET)`
- [ ] **Step 2: Write the extensions migration.** It creates `pgtap` in schema `extensions`, `citext` and `pgcrypto`.
- [ ] **Step 3: Write `seed.sql`** with the three `tests.*` functions above, in schema `tests`.
- [ ] **Step 4: Write the failing harness test.**

```sql
begin; select plan(2);
select isnt(tests.create_user('a@x.in'), null, 'creates a user');
select tests.authenticate_as((select id from auth.users where email='a@x.in'));
select is(auth.uid(), (select id from auth.users where email='a@x.in'), 'auth.uid() is the impersonated user');
select * from finish(); rollback;
```

- [ ] **Step 5: Run the test.** Run `supabase start`, then `supabase test db`. Expected: `000_harness` PASS (2/2).
- [ ] **Step 6: Commit.** Message: `chore(db): supabase project, pgtap harness`.

---

### Task 2: Identity schema, helper functions, RLS, audit

**Files:**
- Create: `supabase/migrations/20261201000002_identity_schema.sql`, `20261201000003_helpers_and_rls.sql`
- Test: `supabase/tests/database/001_rls_guard.test.sql`, `002_isolation.test.sql`

**Interfaces.** Tables in `public`. Column names are fixed, because later tasks use them.

| Table | Columns |
|---|---|
| `profiles` | `id uuid pk → auth.users on delete cascade`, `full_name text`, `email text`, `phone text`, `created_at timestamptz default now()` |
| `platform_admins` | `user_id uuid pk → auth.users` |
| `plans` | `id text pk`, `name text`, `core_user_limit int`, `active_project_limit int`, `monthly_price_paise bigint null`, `yearly_price_paise bigint null`, `is_active bool default true` (seeded per Global Constraints) |
| `firms` | `id uuid pk default gen_random_uuid()`, `name text not null check (char_length(name) between 2 and 120)`, `gstin text null check (gstin ~ '<regex>')`, `state_code text null`, `status firm_status not null default 'trial'`, `plan_id text not null default 'starter' → plans`, `extra_core_users int not null default 0`, `extra_projects int not null default 0`, `trial_ends_at timestamptz not null default now() + interval '14 days'`, `past_due_since timestamptz null`, `created_by uuid → auth.users`, `created_at timestamptz default now()` |
| `firm_memberships` | `id uuid pk`, `firm_id`, `user_id uuid → auth.users`, `roles app_role[] not null check (cardinality(roles) >= 1)`, `status membership_status not null default 'active'` (enum `active, removed`), `created_at`, `unique(firm_id, user_id)` |
| `invitations` | `id uuid pk`, `firm_id`, `email citext null`, `phone text null`, `roles app_role[] not null`, `invited_by uuid`, `created_at`, `accepted_at timestamptz null`, `accepted_by uuid null`, `check (email is not null or phone is not null)` |
| `permission_catalog` | `key text pk`, `description text`, `default_roles app_role[]`. Seed rows: `members.manage`→{admin}, `firm.settings`→{admin}, `projects.create`→{admin,project_manager}, `approvals.approve`→{admin,project_manager}, `money.view`→{admin,accountant}, `rates.view`→{admin,purchase_manager,accountant,project_manager}, `expenses.view`→{admin,accountant,project_manager} |
| `role_permissions` | `firm_id`, `role app_role`, `permission_key text → permission_catalog`, `allowed bool not null`, `pk(firm_id, role, permission_key)`. Holds overrides only. |
| `platform_settings` | `key text pk`, `value jsonb`, `updated_at`. Seed keys: `seller_legal_name`, `seller_gstin`, `seller_state_code`, all with value `null`. |
| `audit_log` | `id bigint generated always as identity pk`, `firm_id uuid null`, `actor_id uuid null`, `table_name text`, `row_id text`, `action text`, `old_data jsonb`, `new_data jsonb`, `at timestamptz default now()` |

Functions, all `stable security definer set search_path = ''`:
- `public.is_platform_admin() returns boolean`
- `public.is_firm_member(p_firm_id uuid) returns boolean`: true when there is an `active` membership for `auth.uid()`.
- `public.has_role(p_firm_id uuid, p_roles app_role[]) returns boolean`: true when the membership roles overlap `p_roles`.
- `public.has_permission(p_firm_id uuid, p_key text) returns boolean`:
  - `admin` → always true.
  - Otherwise true if any of the user's roles has an override with `allowed = true`, or has no override and is in the catalog's `default_roles`.
- `public.assert_platform_admin() returns void`: raises `not_authorized` when the caller is not a platform admin.
- `public.audit_row() returns trigger`: writes one `audit_log` row with `firm_id` (taken from `NEW/OLD.firm_id`, or from `id` for `firms`), `auth.uid()`, the table name, the row id, `TG_OP`, and old and new rows as jsonb.
- Trigger `on_auth_user_created` on `auth.users` after insert: inserts the `profiles` row. `full_name` comes from `raw_user_meta_data->>'full_name'`, and `phone` is normalised to `+…`.

RLS policies (for `authenticated`):

| Table | select | insert / update / delete |
|---|---|---|
| `profiles` | self, anyone sharing an active firm, or platform admin | update: self only |
| `firms` | `is_firm_member(id) or is_platform_admin()` | none (RPCs only) |
| `firm_memberships` | `is_firm_member(firm_id) or is_platform_admin()` | none |
| `invitations` | `has_permission(firm_id,'members.manage') or is_platform_admin()` | none |
| `role_permissions` | `is_firm_member(firm_id)` | none |
| `plans`, `permission_catalog` | all authenticated | none |
| `platform_settings` | `is_platform_admin()` | none |
| `platform_admins` | `user_id = auth.uid()` | none |
| `audit_log` | `has_role(firm_id, '{admin}') or is_platform_admin()` | none |

Audit triggers go on `firms`, `firm_memberships`, `invitations` and `role_permissions`.

- [ ] **Step 1: Write the failing guard test** (`001_rls_guard.test.sql`):

```sql
begin; select plan(2);
select is_empty($$ select c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r' and not c.relrowsecurity $$, 'every public table has RLS enabled');
select is_empty($$ select c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r'
  and not exists (select 1 from pg_policies p where p.schemaname='public' and p.tablename=c.relname) $$,
  'every public table has at least one policy');
select * from finish(); rollback;
```

- [ ] **Step 2: Write the failing isolation test** (`002_isolation.test.sql`).
  - Setup: users A and B. As `postgres`, insert firm FA (member A, roles `{admin}`) and firm FB (member B, roles `{admin}`), plus one `audit_log` row for each firm.
  - Assertions, authenticated as A:
    - `select count(*) from firms` = 1, and the row is FA
    - `select count(*) from firm_memberships where firm_id = FB` = 0
    - `select count(*) from audit_log where firm_id = FB` = 0
    - `select count(*) from profiles where id = B` = 0
    - `insert into firms(name) values ('X')` throws (no policy)
  - Assertions, authenticated as B: the mirror image.
  - Assertions on helpers: `has_permission(FA,'money.view')` is true for A. For a user C with roles `{site_engineer}` in FA it is false. After inserting an override `(FA, site_engineer, money.view, true)` it is true.
- [ ] **Step 3: Run `supabase test db`.** Expected: FAIL (tables missing).
- [ ] **Step 4: Write both migrations** as specified in the Interfaces block. Create the enums `app_role`, `firm_status` and `membership_status` in the first migration.
- [ ] **Step 5: Run.** Run `supabase db reset && supabase test db`. Expected: 000–002 PASS.
- [ ] **Step 6: Commit.** Message: `feat(db): identity schema, tenancy RLS, audit log`.

---

### Task 3: Firm lifecycle RPCs and write mode

**Files:**
- Create: `supabase/migrations/20261201000004_firm_lifecycle.sql`
- Test: `supabase/tests/database/003_firm_lifecycle.test.sql`

**Interfaces.** All functions are `security definer set search_path = ''`.
- `public.firm_write_mode(p_firm_id uuid, p_at timestamptz default now()) returns text`. Returns `'full'`, `'free_roles_only'` or `'none'`:

| status | condition | result |
|---|---|---|
| `free_forever`, `active` | always | `full` |
| `trial` | `p_at < trial_ends_at` | `full` |
| `trial` | `p_at < trial_ends_at + 30 days` | `free_roles_only` |
| `trial` | otherwise | `none` |
| `past_due` | `p_at < past_due_since + 30 days` | `free_roles_only` |
| `past_due` | otherwise | `none` |
| `suspended` | always | `none` |

- `public.assert_firm_writable(p_firm_id uuid, p_free_role_action boolean) returns void`. Raises `firm_read_only` when the mode is `none`, or when the mode is `free_roles_only` and `not p_free_role_action`.
- `public.create_firm(p_name text, p_gstin text default null) returns uuid`:
  1. Validates the name length and the GSTIN (`public.is_valid_gstin`). On failure raises `invalid_gstin` / `invalid_input`.
  2. Upper-cases the GSTIN and sets `state_code` to its first 2 characters.
  3. Inserts the firm: `trial`, `trial_ends_at = now() + 14 days`, `created_by = auth.uid()`.
  4. Inserts the membership with `roles = '{admin}'`.
  5. Returns the firm id.
- `public.is_valid_gstin(p_gstin text) returns boolean` (immutable): regex plus the mod-36 checksum. Algorithm, over characters 1–14:
  - Charset is `0-9A-Z`; a character's value is its index.
  - The factor alternates 1, 2, 1, 2…, starting with 1.
  - For each character, take `v*f`; add `(v*f)/36 + (v*f)%36` to the sum.
  - The check character is `charset[(36 - sum % 36) % 36]`.
- `public.bootstrap_firm_from_signup() returns uuid`:
  - If the caller already has any active membership, return the id of the firm they created first (null if they have none of their own).
  - Otherwise call `create_firm` with `raw_user_meta_data->>'firm_name'` and `->>'gstin'` from `auth.users`.
  - If there is no `firm_name` in the metadata, return null.
- `public.update_firm_profile(p_firm_id uuid, p_name text, p_gstin text) returns void`:
  - Requires `has_permission(p_firm_id,'firm.settings')`, otherwise `not_authorized`.
  - Calls `assert_firm_writable(p_firm_id, false)`.
- `public.core_user_count(p_firm_id uuid) returns int`: active memberships whose roles overlap the core roles.
- `public.core_user_limit(p_firm_id uuid) returns int`: null for `free_forever`; otherwise `plans.core_user_limit + extra_core_users`.
- `public.firm_status_summary(p_firm_id uuid) returns table(status firm_status, write_mode text, plan_id text, trial_ends_at timestamptz, grace_ends_at timestamptz, core_users int, core_user_limit int)`. Members only, otherwise `not_authorized`. `grace_ends_at` is `trial_ends_at + 30d` for a trial, `past_due_since + 30d` for past-due, and null otherwise.

- [ ] **Step 1: Write the failing tests** (`003_firm_lifecycle.test.sql`):
  - `is_valid_gstin('27AAPFU0939F1ZV')` and `is_valid_gstin('29AAGCB7383J1Z4')` are true.
  - `is_valid_gstin('07AAACH7409R1ZZ')` is false (bad checksum). `is_valid_gstin('27aapfu0939f1zv')` is false (lower case before normalising).
  - As a new user U: `create_firm('Studio O21','27aapfu0939f1zv')` returns an id. The firm has `gstin='27AAPFU0939F1ZV'`, `state_code='27'`, `status='trial'`, and `trial_ends_at` within 1 minute of `now()+14 days`. U's roles are `{admin}`.
  - `create_firm('Bad', '07AAACH7409R1ZZ')` throws `invalid_gstin`.
  - **Review Focus #4.** User V with metadata `{"firm_name":"Sharma Interiors"}`: the 1st call to `bootstrap_firm_from_signup()` returns id X; the 2nd call returns X; there is exactly 1 firm named 'Sharma Interiors'.
  - Write mode, using `p_at` (trial ends at T):
    - `T - 1 day` → `full`
    - `T + 1 day` → `free_roles_only`
    - `T + 31 days` → `none`
    - status `free_forever` with T in the past → `full`
    - `suspended` → `none`
    - `past_due` with `past_due_since = now()-10d` → `free_roles_only`
  - `assert_firm_writable` on a `free_roles_only` firm: throws `firm_read_only` with `false`, and passes with `true`.
  - `update_firm_profile` by a non-admin member throws `not_authorized`.
- [ ] **Step 2: Run `supabase test db`.** Expected: FAIL, with the functions undefined.
- [ ] **Step 3: Write the migration** as specified.
- [ ] **Step 4: Run** `supabase db reset && supabase test db`. Expected: all PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): firm creation, signup bootstrap, write mode`.

---

### Task 4: Team members, invitations, permissions

**Files:**
- Create: `supabase/migrations/20261201000005_members.sql`
- Test: `supabase/tests/database/004_members.test.sql`

**Interfaces.** All RPCs are `security definer`. Each requires `has_permission(p_firm_id,'members.manage')`, otherwise `not_authorized`, and calls `assert_firm_writable(p_firm_id, false)`.
- `public.normalize_in_phone(p_raw text) returns text` (immutable):
  1. Strip everything except digits.
  2. Strip a leading `91` when 12 digits remain, or a leading `0` when 11 remain.
  3. The result must be 10 digits starting 6–9. Return `'+91'||digits`; otherwise raise `invalid_phone`.
- `public.invite_member(p_firm_id uuid, p_email text, p_phone text, p_roles app_role[]) returns uuid`:
  - Normalises the phone and lower-cases the email.
  - If the roles include a core role and `core_user_limit` is not null and `core_user_count + 1 > limit`, raises `core_seat_limit_reached`.
  - If an existing user already matches the email or phone, it creates or updates the membership straight away and marks the invitation accepted.
- `public.accept_pending_invitations() returns int`. Takes no permission check (it acts on the caller's own invitations):
  - Matches unaccepted invitations by `lower(auth.users.email)`, or by `normalize_in_phone(auth.users.phone)` (Supabase stores the phone without `+`).
  - Upserts the memberships, merging roles.
  - Returns the count accepted.
- `public.update_member_roles(p_firm_id uuid, p_user_id uuid, p_roles app_role[]) returns void`:
  - Raises `last_admin` if the change would leave zero active admins.
  - Re-checks the seat limit when a core role is being added to someone who holds no core role.
- `public.remove_member(p_firm_id uuid, p_user_id uuid) returns void`: sets `status='removed'`, with the same `last_admin` guard.
- `public.set_role_permission(p_firm_id uuid, p_role app_role, p_key text, p_allowed boolean) returns void`:
  - Upserts the override.
  - Raises `invalid_input` when `p_role = 'admin'`, because admin always holds every permission.

- [ ] **Step 1: Write the failing tests** (`004_members.test.sql`):
  - **Review Focus #3.** `normalize_in_phone` returns `+919876543210` for each of `'+91 98765 43210'`, `'09876543210'`, `'9876543210'` and `'919876543210'`. `normalize_in_phone('12345')` throws `invalid_phone`.
  - The admin of firm F invites phone `'98765 43210'` with role `{contractor}`. Then user W is created with phone `'919876543210'` (no plus) and authenticated, and `accept_pending_invitations()` is called. It returns 1, and W has roles `{contractor}` in F.
  - Seat limit: firm F is on a trial, which gets Starter's limit of 3. With the admin plus 2 core invites accepted, a 4th `{site_engineer}` invite throws `core_seat_limit_reached`. A `{labour}` invite still succeeds.
  - The same firm switched to `free_forever` → a 4th core invite succeeds.
  - **Review Focus #2.** `update_member_roles(F, admin_id, '{project_manager}')` throws `last_admin` when they are the only admin. `remove_member(F, admin_id)` throws `last_admin`.
  - **Review Focus #5.** After `remove_member(F, W)`, W (authenticated) sees `select count(*) from firms where id=F` = 0.
  - `set_role_permission(F,'admin','money.view',false)` throws `invalid_input`.
  - A non-admin member calling `invite_member` throws `not_authorized`.
  - On a `free_roles_only` firm, `invite_member` throws `firm_read_only`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration.**
- [ ] **Step 4: Run** `supabase db reset && supabase test db`. Expected: all PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): invitations, roles, seat limits, permission overrides`.

---

### Task 5: Owner console RPCs and owner bootstrap

**Files:**
- Create: `supabase/migrations/20261201000006_owner_console.sql`, `scripts/bootstrap_owner.sql`
- Test: `supabase/tests/database/005_owner_console.test.sql`

**Interfaces.** Every function begins with `perform public.assert_platform_admin();`.
- `public.admin_list_firms() returns table(id uuid, name text, status firm_status, plan_id text, core_users int, members_total int, storage_bytes bigint, owner_email text, created_at timestamptz, trial_ends_at timestamptz)`.
  - `storage_bytes` is the sum of `(metadata->>'size')::bigint` over `storage.objects` where `name like id::text || '/%'`. It is 0 when there are none.
- `public.admin_set_firm_status(p_firm_id uuid, p_status firm_status) returns void`. Moving to `past_due` sets `past_due_since = now()`; moving to any other status clears it.
- `public.admin_extend_trial(p_firm_id uuid, p_days int) returns void`:
  - `trial_ends_at = greatest(trial_ends_at, now()) + p_days days`, and status becomes `trial`.
  - `p_days` must be between 1 and 90, otherwise `invalid_input`.
- `public.admin_set_plan(p_firm_id uuid, p_plan_id text, p_extra_core_users int, p_extra_projects int) returns void`.
- `public.admin_export_firm(p_firm_id uuid) returns jsonb`:
  - Covers every `public` table that has a `firm_id` column, discovered from `information_schema.columns` at run time.
  - Output: `{ "<table>": [rows…] }` plus `"firm": {…}`.
- `public.admin_set_platform_setting(p_key text, p_value jsonb) returns void`. Only the seeded keys are allowed, otherwise `invalid_input`.
- `scripts/bootstrap_owner.sql`, run once per environment in the SQL editor, with `:owner_email` and `:studio_name` filled in:
  1. Inserts the owner into `platform_admins`.
  2. If the studio firm does not exist, creates it with the owner as admin.
  3. Sets its status to `free_forever`.

- [ ] **Step 1: Write the failing tests:**
  - As a non-admin user, each `admin_*` function throws `not_authorized`.
  - As a platform admin, `admin_list_firms()` returns all firms. With 2 firms seeded, the count is 2 and `core_users` is correct.
  - `admin_extend_trial(F, 10)` on a firm expired 5 days ago sets `trial_ends_at` to about `now()+10d` and status `trial`. `admin_extend_trial(F, 0)` throws `invalid_input`.
  - `admin_set_firm_status(F,'past_due')` sets `past_due_since`; switching back to `active` clears it.
  - `admin_export_firm(F)` has keys `firm`, `firm_memberships` and `invitations`, and contains no rows belonging to another firm.
  - `admin_set_platform_setting('seller_gstin','"27AAPFU0939F1ZV"')` succeeds. `admin_set_platform_setting('nope','1')` throws `invalid_input`.
  - Each status change by the admin writes an `audit_log` row with `table_name='firms'`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration and `bootstrap_owner.sql`.**
- [ ] **Step 4: Run** `supabase db reset && supabase test db`. Expected: all PASS (000–005).
- [ ] **Step 5: Commit.** Message: `feat(db): owner console RPCs, owner bootstrap script`.

---

### Task 6: Flutter app scaffold, brand, theme, i18n, error reporting

**Files:**
- Create: the `app/` project via `flutter create --org app.ipmapp --project-name ipmapp --platforms android,ios,web,windows,macos app`
- Create: `app/lib/{main,bootstrap,app}.dart`, `core/config/env.dart`, `core/theme/{brand_colors,app_theme}.dart`, `core/supabase/supabase_providers.dart`, `l10n.yaml`, `lib/l10n/app_en.arb`
- Modify: `app/pubspec.yaml`, which adds the Inter fonts, `flutter_launcher_icons` and `flutter_native_splash` config
- Test: `app/test/core/theme/app_theme_test.dart`, `app/test/app_boot_test.dart`

**Interfaces:**
- `class Env`, reading `String.fromEnvironment`: `supabaseUrl` (`SUPABASE_URL`), `supabaseAnonKey` (`SUPABASE_ANON_KEY`), `sentryDsn` (`SENTRY_DSN`, may be empty), `appEnv` (`APP_ENV`: `local|staging|production`).
- `abstract final class BrandColors`: constants `cyan`, `blue`, `violet`, `magenta`, `navy` (hex per Global Constraints), and `static const LinearGradient brandGradient` (cyan→blue→violet→magenta, top-left to bottom-right).
- `ThemeData buildLightTheme()` and `ThemeData buildDarkTheme()`: Material 3, `ColorScheme.fromSeed(seedColor: BrandColors.blue)` with `primary = BrandColors.blue` and `tertiary = BrandColors.magenta`, and `fontFamily: 'Inter'`.
- `Future<void> bootstrap()`:
  1. `SentryFlutter.init`, skipped when the DSN is empty.
  2. `Supabase.initialize(url, anonKey)`.
  3. `runApp(ProviderScope(child: IpmApp()))`.
- `final supabaseClientProvider = Provider<SupabaseClient>`.
- `class IpmApp extends ConsumerWidget`: `MaterialApp.router`, titled `IPMAPP`, with both themes, `ThemeMode.system`, localization delegates and `routerConfig` from Task 9. Until Task 9 it uses a placeholder `GoRouter` with a `/` route.

- [ ] **Step 1: Create the project and add packages:** `flutter pub add supabase_flutter flutter_riverpod go_router shared_preferences sentry_flutter intl`, `flutter pub add flutter_localizations --sdk=flutter`, and `flutter pub add -d flutter_launcher_icons flutter_native_splash msix`.
- [ ] **Step 2: Bundle the assets.**
  - Download the Inter TTFs (Regular, Medium, SemiBold, Bold) from the official rsms/inter release into `app/assets/fonts/`.
  - Copy `brand/ipmapp-logo.png` to `app/assets/brand/logo.png`.
- [ ] **Step 3: Configure icons and splash.**
  - Icons: `image_path` is `../brand/ipmapp-icon-1024.png`. The Android adaptive foreground is `../brand/ipmapp-icon-fg-1024.png` on a white background. Generate for android, ios, web, windows and macos.
  - Splash: white, with the logo. In dark mode, navy `#0B1530`.
  - Run `dart run flutter_launcher_icons` and `dart run flutter_native_splash:create`.
- [ ] **Step 4: Write the failing tests.**

```dart
test('brand colors match spec', () {
  expect(BrandColors.cyan, const Color(0xFF00C8FF));
  expect(BrandColors.blue, const Color(0xFF0A3BFF));
  expect(BrandColors.violet, const Color(0xFF7B00FF));
  expect(BrandColors.magenta, const Color(0xFFFF2BD6));
  expect(BrandColors.navy, const Color(0xFF0B1530));
});
test('themes use Inter and brand primary', () {
  for (final t in [buildLightTheme(), buildDarkTheme()]) {
    expect(t.textTheme.bodyMedium!.fontFamily, 'Inter');
    expect(t.colorScheme.primary, BrandColors.blue);
  }
});
testWidgets('app boots and shows title from l10n', (t) async { /* pump IpmApp with an overridden placeholder router; expect find.text('IPMAPP') */ });
```

- [ ] **Step 5: Run `cd app; flutter test`.** Expected: FAIL.
- [ ] **Step 6: Implement** `brand_colors.dart`, `app_theme.dart`, `env.dart`, `bootstrap.dart`, `app.dart` and `main.dart` (which calls `bootstrap()`). `app_en.arb` gets `appTitle: "IPMAPP"`.
- [ ] **Step 7: Run `flutter test` and `flutter analyze`.** Expected: PASS, and "No issues found".
- [ ] **Step 8: Smoke-run on each platform.** Run `flutter run -d windows` and `flutter run -d chrome`, each with `--dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_ANON_KEY=<local anon key from supabase status>`. Expected: the window opens with the IPMAPP title, the brand icon shows in the taskbar and the browser tab, and the splash appears.
- [ ] **Step 9: Commit.** Message: `feat(app): flutter scaffold, brand theme, icons, i18n, sentry`.

---

### Task 7: Validators and error mapping (Dart)

**Files:**
- Create: `app/lib/core/validation/{gstin,phone,email}.dart`, `app/lib/core/errors/app_error.dart`
- Test: `app/test/core/validation/*_test.dart`, `app/test/core/errors/app_error_test.dart`

**Interfaces:**
- `bool isValidGstin(String input)`: upper-cases and trims the input, then applies the regex and the checksum. Same algorithm as Task 3.
- `String? normalizeIndianPhone(String raw)`: returns `+91XXXXXXXXXX`, or null. Same rules as `normalize_in_phone`.
- `bool isValidEmail(String s)`.
- `enum AppErrorCode { notAuthorized, firmReadOnly, coreSeatLimitReached, lastAdmin, invalidGstin, invalidPhone, invalidInput, network, unknown }`.
- `AppErrorCode appErrorFrom(Object error)`:
  - For a `PostgrestException`, maps `message` (exact code strings from Global Constraints).
  - Maps `SocketException` and `ClientException` to `network`.
  - Anything else becomes `unknown`.
- `String appErrorMessage(AppLocalizations l10n, AppErrorCode code)`: one arb string per code.

- [ ] **Step 1: Write the failing tests:**
  - `isValidGstin` is true for `'27AAPFU0939F1ZV'`, `' 29aagcb7383j1z4 '` and `'27aapfu0939f1zv'`. It is false for `'07AAACH7409R1ZZ'`, `''` and `'27AAPFU0939F1Z'`.
  - **Review Focus #3:** `normalizeIndianPhone` returns `'+919876543210'` for each of `'+91 98765 43210'`, `'09876543210'`, `'9876543210'`, `'919876543210'` and `'98765-43210'`. It returns null for `'12345'`, `'5876543210'` and `''`.
  - `appErrorFrom(PostgrestException(message: 'core_seat_limit_reached'))` returns `AppErrorCode.coreSeatLimitReached`. The same pattern holds for every code.
  - `appErrorFrom(Exception('x'))` returns `unknown`.
- [ ] **Step 2: Run `flutter test test/core`.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): GSTIN/phone/email validation, error mapping`.

---

### Task 8: Authentication screens

**Files:**
- Create: `app/lib/features/auth/data/auth_repository.dart`
- Create: `app/lib/features/auth/ui/{sign_in_page,sign_up_page,otp_page,check_email_page}.dart`
- Test: `app/test/features/auth/sign_up_page_test.dart`, `sign_in_page_test.dart`

**Interfaces.** `class AuthRepository`, constructed with a `SupabaseClient` and exposed as `authRepositoryProvider`:
- `Stream<AuthState> authChanges()`
- `Future<void> signUpWithEmail({required String fullName, required String firmName, required String email, required String phone, String? gstin, required String password})`
  - Calls `auth.signUp` with `data: {'full_name', 'phone' (normalised), 'firm_name', 'gstin'}`.
  - Sets the email redirect for web.
- `Future<void> signInWithEmail(String email, String password)`
- `Future<void> sendPhoneOtp(String phoneE164)` and `Future<void> verifyPhoneOtp(String phoneE164, String code)`
- `Future<void> signInWithGoogle()`:
  - Web uses `signInWithOAuth(OAuthProvider.google)`.
  - Android and iOS use the native `google_sign_in` id token → `signInWithIdToken`.
  - Windows and macOS use `signInWithOAuth` with an external browser and the deep-link redirect `app.ipmapp://login-callback`.
- `Future<void> signOut()`
- `Future<void> sendPasswordReset(String email)`

**Screens.**
- **Sign in:** tabs **Email** and **Mobile OTP**, a "Continue with Google" button, and links to Sign up and Forgot password.
- **Sign up:** the spec §6.1 fields: owner name, firm name, email, mobile, GSTIN (optional), password, confirm password.
  - The submit button stays disabled until the form is valid.
  - On success, go to `/check-email`.
- **OTP page:** 6-digit code, resend after 30 s.

- [ ] **Step 1: Write the failing widget tests** with a fake `AuthRepository`:
  - Sign up: the submit button is disabled while the form is empty.
  - An invalid GSTIN `'07AAACH7409R1ZZ'` shows the `invalidGstin` message. An empty GSTIN is allowed.
  - Mismatched passwords show an error. A password shorter than 8 characters shows an error.
  - A valid form calls `signUpWithEmail` once with the phone normalised to `+91…`, then navigates to `/check-email`.
  - Sign in: the Mobile OTP tab with `'98765 43210'` calls `sendPhoneOtp('+919876543210')`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** the repository and the screens. Strings go in `app_en.arb`. Add the `google_sign_in` package, and add the deep-link scheme `app.ipmapp` on Android (intent filter), iOS/macOS (`CFBundleURLTypes`) and Windows (via the `app_links` package and a registry protocol in the MSIX config).
- [ ] **Step 4: Run** `flutter test test/features/auth`. Expected: PASS.
- [ ] **Step 5: Manual check against local Supabase.**
  1. Sign up with email. The confirmation mail appears in Inbucket at `http://127.0.0.1:54324`.
  2. Confirm, then sign in.
  3. Phone OTP with `9999900001` and code `123456` signs in.
- [ ] **Step 6: Commit.** Message: `feat(app): email, mobile OTP and Google sign-in`.

---

### Task 9: Firm session, routing, adaptive shell, status banner

**Files:**
- Create: `app/lib/features/firm/models/*.dart`, `data/firm_repository.dart`, `state/{session_controller,active_firm_controller}.dart`
- Create: `app/lib/features/firm/ui/{select_firm_page,create_firm_page,firm_switcher,firm_status_banner}.dart`
- Create: `app/lib/core/router/{redirect,app_router}.dart`, `app/lib/core/layout/adaptive_scaffold.dart`, `app/lib/features/home/ui/home_page.dart`
- Test: `app/test/core/router/redirect_test.dart`, `app/test/core/layout/adaptive_scaffold_test.dart`, `app/test/features/firm/firm_status_banner_test.dart`

**Interfaces:**
- `enum AppRole` with values matching the SQL enum. Use `AppRole.fromDb(String)` and `.db`, and `bool get isCore`.
- `enum FirmStatus { trial, active, pastDue, suspended, freeForever }` with `fromDb`.
- `enum WriteMode { full, freeRolesOnly, none }`.
- `class FirmSummary { String id; String name; List<AppRole> roles; }`
- `class FirmStatusSummary { FirmStatus status; WriteMode writeMode; String planId; DateTime trialEndsAt; DateTime? graceEndsAt; int coreUsers; int? coreUserLimit; }`
- `class FirmRepository`:
  - `Future<List<FirmSummary>> myFirms()`: memberships with `status='active'` joined to firms.
  - `Future<String> createFirm(String name, String? gstin)`
  - `Future<String?> bootstrapFromSignup()`
  - `Future<int> acceptPendingInvitations()`
  - `Future<FirmStatusSummary> statusSummary(String firmId)`
  - `Future<bool> isPlatformAdmin()`: a select on `platform_admins`.
- `class SessionSnapshot { bool loading; bool signedIn; bool isPlatformAdmin; List<String> firmIds; String? activeFirmId; }`
- `sessionControllerProvider` (an `AsyncNotifier<SessionSnapshot>`). After sign-in it runs, in order:
  1. `acceptPendingInvitations()`
  2. `bootstrapFromSignup()`
  3. `myFirms()`
  4. `isPlatformAdmin()`
  5. If there is exactly one firm, it auto-selects it.
- `activeFirmControllerProvider`: persists the active firm id in `shared_preferences` under the key `active_firm_id`.
- `String? resolveRedirect(SessionSnapshot s, String location)`. Public routes are `{'/sign-in','/sign-up','/otp','/check-email','/forgot-password'}`. Rules, applied in order:
  1. `loading` → `'/splash'`, unless the location is already `/splash`.
  2. Signed out and not on a public route → `'/sign-in'`. Signed out on a public route → null.
  3. Signed in on a public route or `/splash` → `'/'`.
  4. A location starting with `/owner` without being a platform admin → `'/'`.
  5. `firmIds` empty: platform admin on `/owner*` → null; otherwise → `'/onboarding/create-firm'`, unless the location is already there.
  6. `activeFirmId` null or not in `firmIds`, and the location is not `/select-firm` → `'/select-firm'`.
  7. Otherwise → null.
- `class AdaptiveScaffold extends StatelessWidget { List<NavDestination> destinations; int selectedIndex; ValueChanged<int> onSelect; Widget body; Widget? titleAction; }`:
  - Width < 600 → `NavigationBar` (bottom).
  - 600–1023 → `NavigationRail`.
  - ≥ 1024 → `NavigationRail(extended: true)`.
  - The `FirmSwitcher` goes in the app bar (rail header on wide screens). It is visible only when the user has 2 or more firms.
- `FirmStatusBanner(FirmStatusSummary s)` uses arb strings:
  - trial with `full` → "Trial: {n} days left"
  - `freeRolesOnly` → "Read-only: renew your plan. Site staff can keep working until {date}."
  - `none` → "Read-only: renew your plan to continue."
  - `suspended` → "Account suspended: contact support."
  - `active` / `freeForever` → no banner
- The Stage 1 home page shows the banner, the firm name, a "Team" tile and, for platform admins, an "Owner console" tile.
- Routes: `/splash`, the public routes, `/onboarding/create-firm`, `/select-firm`, `/` (home), `/team`, `/team/permissions`, `/owner`, `/owner/firms/:id`, `/owner/settings`.

- [ ] **Step 1: Write the failing redirect tests.** One `test` per rule above. These cases are required:
  - **Review Focus #5:** signed in, `firmIds=['a','b']`, `activeFirmId='z'` (stale), location `/` → `'/select-firm'`.
  - signed in, `firmIds=['a']`, `activeFirmId='a'`, location `/owner` with no admin rights → `'/'`.
  - platform admin, `firmIds=[]`, location `/owner` → null.
  - signed out, location `/team` → `'/sign-in'`.
- [ ] **Step 2: Write the failing layout tests.** At surface widths 400, 800 and 1200, `AdaptiveScaffold` shows a `NavigationBar`, a `NavigationRail` with `extended == false`, and a `NavigationRail` with `extended == true`.
- [ ] **Step 3: Write the failing banner tests.**
  - A trial ending in 5 days shows text containing "5 days left".
  - `freeForever` shows `SizedBox.shrink` (no banner text).
  - `freeRolesOnly` with grace until 2027-01-10 shows text containing "10 Jan 2027". Dates use `DateFormat('d MMM y', 'en_IN')`.
- [ ] **Step 4: Run.** Expected: FAIL.
- [ ] **Step 5: Implement** the models, the repository, the controllers, `resolveRedirect`, `app_router.dart` (GoRouter with `refreshListenable` on the session), the scaffold, the select and create firm pages, the switcher, the banner and the home page.
- [ ] **Step 6: Run** `flutter test`. Expected: PASS.
- [ ] **Step 7: Manual check, local.**
  1. A new email user signs up with a firm name, confirms and signs in. They land on Home, the banner shows "Trial: 14 days left", and one firm exists.
  2. Sign out and in again. Still one firm.
  3. A user who belongs to 2 firms sees the switcher, and switching changes the firm name shown.
- [ ] **Step 8: Commit.** Message: `feat(app): firm session, routing, adaptive shell, status banner`.

---

### Task 10: Team management screens

**Files:**
- Create: `app/lib/features/team/data/team_repository.dart`
- Create: `app/lib/features/team/ui/{team_page,invite_member_sheet,edit_roles_sheet,role_permissions_page}.dart`
- Test: `app/test/features/team/invite_member_sheet_test.dart`, `role_permissions_page_test.dart`

**Interfaces.** `class TeamRepository`:
- `Future<List<Member>> members(String firmId)`. Each member has `userId, fullName, email, phone, roles, status`.
- `Future<List<Invitation>> pendingInvitations(String firmId)`
- `Future<void> invite(String firmId, {String? email, String? phone, required List<AppRole> roles})`
- `Future<void> updateRoles(String firmId, String userId, List<AppRole> roles)`
- `Future<void> remove(String firmId, String userId)`
- `Future<Map<(AppRole, String), bool>> effectivePermissions(String firmId)`: catalog defaults merged with the overrides.
- `Future<void> setPermission(String firmId, AppRole role, String key, bool allowed)`

All methods map errors through `appErrorFrom`.

**Team page**
- Lists members and pending invitations.
- Shows a seat counter: "Core users 2 / 3", or "2 / unlimited" for a free-forever firm.
- An "Invite" button, and an "Edit roles" action on each row.
- A "Role permissions" link, shown only with `members.manage`.

**Invite sheet**
- Email or mobile (at least one), and role chips grouped "Paid seats" and "Free".
- Shows a seat-cost hint when a core role is picked.

**Permissions page**
- A grid of roles (columns, excluding admin) × permission keys (rows) with switches.
- The admin column is shown locked as all on.

- [ ] **Step 1: Write the failing tests:**
  - The invite sheet's submit stays disabled with neither email nor phone, and with no role selected.
  - `'98765 43210'` with `{contractor}` calls `invite(firmId, phone: '+919876543210', roles: [AppRole.contractor])`.
  - When the fake repository throws `coreSeatLimitReached`, the sheet shows the arb message "Your plan's core-user limit is reached. Add a seat or upgrade."
  - When `edit_roles` throws `lastAdmin`, it shows "A firm needs at least one admin."
  - On the permissions page, flipping (site_engineer, money.view) calls `setPermission(firmId, AppRole.siteEngineer, 'money.view', true)`. The admin column has no enabled switches.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test`. Expected: PASS.
- [ ] **Step 5: Manual check, local.**
  1. Invite `9999900002` as contractor.
  2. Sign in on Chrome with that phone and OTP `123456`. The firm appears with the contractor role.
  3. A 4th core invite on a trial firm shows the seat-limit message.
- [ ] **Step 6: Commit.** Message: `feat(app): team members, invitations, role permissions`.

---

### Task 11: Owner console screens

**Files:**
- Create: `app/lib/features/owner_console/data/owner_console_repository.dart`
- Create: `app/lib/features/owner_console/ui/{owner_firms_page,owner_firm_detail_page,platform_settings_page}.dart`
- Test: `app/test/features/owner_console/owner_firms_page_test.dart`

**Interfaces.** `class OwnerConsoleRepository` wraps each `admin_*` RPC from Task 5 one-to-one:
- `listFirms()`
- `setStatus(id, FirmStatus)`
- `extendTrial(id, int days)`
- `setPlan(id, planId, extraCoreUsers, extraProjects)`
- `exportFirm(id) → Map<String, dynamic>`
- `setSetting(key, value)`
- `getSettings()`: a select on `platform_settings`

**Firms page.** A searchable table (it becomes a list on phones) with columns name, status chip, plan, core users, members, storage (MB), owner email, created, trial ends. There is a filter by status.

**Firm detail page**
- Actions: Extend trial (7 / 14 / 30 days), Set status (with a confirm dialog), Change plan + extras, and Export data.
- Export saves a JSON file: a download on web, and `FilePicker.saveFile` on desktop and mobile.

**Settings page.** Seller legal name, seller GSTIN (validated with `isValidGstin`) and seller state code.

- [ ] **Step 1: Write the failing tests** with a fake repository:
  - 3 firms are rendered. Filtering by `freeForever` shows 1.
  - Tapping "Extend trial → 14 days" calls `extendTrial(id, 14)`.
  - Setting status `suspended` shows a confirm dialog, and cancelling makes no call.
  - An invalid seller GSTIN blocks Save.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Add the `file_picker` package.
- [ ] **Step 4: Run** `flutter test`. Expected: PASS.
- [ ] **Step 5: Manual check, local.**
  1. Run `bootstrap_owner.sql` against the local database for the test owner.
  2. The Owner console tile appears.
  3. The studio shows as free-forever with no banner.
  4. Extending another firm's trial updates its "trial ends" date.
- [ ] **Step 6: Commit.** Message: `feat(app): owner console`.

---

### Task 12: Environments, CI, distribution, backups

**Files:**
- Create: `scripts/deploy-db.ps1`, `scripts/build-all.ps1`, `.github/workflows/ci.yml`, `app/firebase.json`, `docs/operations.md`
- Modify: `app/pubspec.yaml` (`msix_config`), `app/android/app/build.gradle` (release signing from `key.properties`)

**Interfaces:**
- `deploy-db.ps1 -Env staging|production`:
  1. Reads the project ref from `.env.<env>` (gitignored, keys `SUPABASE_PROJECT_REF`, `SUPABASE_DB_PASSWORD`).
  2. Runs `supabase link --project-ref`, then `supabase db push`.
  3. For production, it requires typing `PRODUCTION` to confirm, and refuses to run unless the same migrations are already on staging (it compares `supabase migration list` for both).
- `build-all.ps1 -Env staging|production` reads `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SENTRY_DSN` from `.env.<env>`, passes `--dart-define`s, and builds:
  - `flutter build web --release`
  - `flutter build appbundle --release`
  - `flutter build windows --release`
  - `dart run msix:create`
- CI (`ci.yml`), on push and PR, has two jobs:
  - `app`: `flutter analyze` and `flutter test`
  - `db`: `supabase start` and `supabase test db`

- [ ] **Step 1: Wait for O2–O7 from the owner, then link staging.**
  1. Create `.env.staging`.
  2. Run `scripts/deploy-db.ps1 -Env staging`.
  3. In the staging dashboard, set the Auth site URL and redirect URLs (`https://staging.<domain>`, `app.ipmapp://login-callback`), add the Google provider keys, and add test phone numbers until O8 is done.
- [ ] **Step 2: Check staging.** Run `supabase migration list --linked`. Expected: all 6 migrations are applied on remote.
- [ ] **Step 3: Production.**
  1. Create `.env.production` and run `deploy-db.ps1 -Env production`.
  2. Confirm that **daily backups and PITR are enabled** on the Pro plan in the dashboard.
  3. Run `scripts/bootstrap_owner.sql` in the production SQL editor with the owner's email and the studio name.
- [ ] **Step 4: Run a restore drill.**
  1. In staging, create a test firm.
  2. Trigger a backup, or use PITR on production in a branch if the plan allows it. Restore to a new project.
  3. Confirm the firm is present.
  4. Record the steps and the date in `docs/operations.md`.
- [ ] **Step 5: Release builds.**
  - Create the Android upload keystore. It goes outside git; record the backup location in `docs/operations.md`.
  - Configure `msix_config`: `display_name: IPMAPP`, `publisher_display_name`, `identity_name: app.ipmapp.desktop`, the logo, and `protocol_activation: app.ipmapp`.
  - Run `scripts/build-all.ps1 -Env staging`. Expected: `build/web`, an `.aab` and an `.msix` are all produced.
- [ ] **Step 6: Distribute.**
  - Deploy web to Firebase Hosting: the staging site and the production site on `app.<domain>`.
  - Upload the `.aab` to the Play Console internal-testing track.
  - Install the MSIX on this PC.
- [ ] **Step 7: Sentry.** Throw a test error from a hidden debug action on staging. Expected: the event appears in Sentry, tagged `staging`.
- [ ] **Step 8: Commit.** Message: `chore: environments, CI, release builds, ops runbook`.

---

### Task 13: Stage 1 acceptance on real devices

**Files:**
- Create: `docs/acceptance/stage-1.md`, a checklist with a result per item

- [ ] **Step 1: Run the checklist against staging** on Chrome, the Windows MSIX and an Android phone (internal track). Record pass or fail for each item:
  1. Sign up a firm by email and confirm it. The trial banner reads "14 days left".
  2. Sign in by Google (web and Android) and by test-number OTP.
  3. Invite a contractor by phone and a site engineer by email. Each signs in and lands in the firm with the right role.
  4. A 4th core invite on a trial is blocked with the seat message.
  5. The firm switcher works for a user in 2 firms.
  6. The owner console lists the firms. Extend trial, suspend (the banner shows suspended) and reactivate all work.
  7. Export firm data downloads JSON.
  8. Firm B's user sees nothing of firm A. This is a spot check; the pgTAP tests are the proof.
- [ ] **Step 2: Check production.**
  1. The owner signs into production.
  2. The studio firm shows **no banner** (free-forever), and the Owner console is visible.
  3. Invite one real studio team member.
- [ ] **Step 3: Commit** the checklist results. Message: `docs: stage 1 acceptance`.

---

## Roadmap: Stages 2–9

Each stage gets its own detailed plan file (`docs/superpowers/plans/<date>-ipmapp-stage<N>-<name>.md`), written when the previous stage passes acceptance. Each stage:
- adds tables that carry `firm_id`, RLS and write RPCs that call `assert_firm_writable`
- adds its permission keys to `permission_catalog`
- ships to staging, then production, for the studio to use

| Stage | Spec sections | Key deliverables |
|---|---|---|
| 2. Projects | §6.4 | `projects` (site address, map pin, geofence radius default 70 m, active-project limit), `project_templates` + the seeded 29-activity interior template, `activities` (codes, phases, status, %, dates, dependencies, rooms), checklist + Gantt, issues, snag list with the 28/29 rules, variations, gallery and attachments (Storage `{firm_id}/projects/...`), health roll-up; add `active_projects` to `admin_list_firms` |
| 3. Materials | §6.5, §6.19 | Item catalogue + Excel import, `stores`, indent → approve → buy → deliver → verify state machine, computed stock ledger, transfers, adjustments, low-stock alerts (FCM), FF&E schedule and its link to procurement |
| 4. Labour | §6.6 | Worker and contractor records (with or without a login), selfie + geofence punch with an offline queue, day types, crew marking by the supervisor, pay profiles, wages, advances, salary sheet, chowk labour, daily plan, settlements and locks, payslip / ledger PDFs |
| 5. Money | §6.7–6.9 | Cost heads and budgets, expenses / petty cash, vendors, PO → GRN → bill → payment, payment verification flow, ledgers, GST sales invoices (CGST/SGST vs IGST, FY numbering, public link), client billing milestones |
| 6. Site reporting | §6.12, §6.13, §6.17 | DPR (auto-filled), transport and machine requests, role dashboards, exception alerts, scheduled PDF email reports (`pg_cron` + Edge Function) |
| 7. Growth | §6.10, §6.11, §6.14, §6.16, §6.18 | CRM/leads with automatic reminders → convert to project, client portal, client design approvals with revisions and locking, BOQ Excel import with column mapping + MB + variations, Tally XML export with ledger mapping and an export log |
| 8. AI | §6.15 | Edge Functions calling the Claude API: project setup from a brief, DPR draft, bill reading, material request from a photo or voice note, "Ask IPMAPP" (read-only, firm-scoped); per-firm usage caps and logs |
| 9. Commercial | §6.3 | Plan prices in the owner console, Razorpay Subscriptions + webhooks, pro-rata add-ons and upgrades, downgrade at renewal, subscription GST invoices from seller settings, firm self-service data export and account deletion (DPDP, spec §5), store listings (Play, App Store, Microsoft Store), iOS/macOS builds via Codemagic |
