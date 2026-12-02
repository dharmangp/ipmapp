# IPMAPP Stage 9 (Free for all, release prep) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The owner decided on 2 Dec 2026 that there is no payment module: IPMAPP is free for every firm. This stage makes every firm free and unlimited, and prepares the release builds.

**Owner decision (overrides spec §6.3, §10.5 billing and §10.6):**
- No Razorpay, no subscriptions, no billing page and no subscription invoices.
- Every firm, new and existing, is `free_forever`: there is no trial expiry, no read-only wall and no user or project limit.
- The billing-based plan of an earlier draft of this file (commit `dc8aaa4`) is dropped. It stays in git history in case payments come back.

**Architecture:**
- Stage 1's lifecycle already treats `free_forever` as full write access with no limits (`firm_write_mode`, `core_user_limit` and `active_project_limit` return null).
- So "free for all" means two changes:
  - new firms start as `free_forever`
  - existing `trial` and `past_due` firms are moved to it
- The statuses, write modes and owner-console actions stay. The owner can still suspend a firm, which still makes it read-only, and payments could be added later without undoing anything.

**Tech Stack:** Supabase Postgres and pgTAP; Flutter.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md`, §6.1 and §9 (release targets), as amended by the owner decision above.

## Global Constraints

- Data is never deleted.
- `suspended` firms stay suspended; that is the owner's choice, not billing.
- The AI monthly limit (Stage 8) stays per plan, because AI calls cost the owner real money. It is the only limit left.
- Every UI string goes into `app_en.arb`. Migrations start at `20261210000001` and DB tests at `062`.
- Never push. Ask before merging into `main`.

## Review Focus

1. **A firm that was already read-only from a lapsed trial or past-due status.** It becomes fully writable again with all its data intact. The test goes in Task 1.
2. **The owner's "Extend trial" action on a free firm.** It must not turn a free firm back into a trial. The test goes in Task 1.
3. **Existing tests that relied on new firms starting as `trial`.** They must say so explicitly, not silently change meaning. Fix them in Task 1.

---

### Task 0: Branch and workspace

- [ ] Run `git checkout -b stage-9-free` from `main`. Recreate the workspace scripts (`dbgate.sh`, `apptest.sh`, `add_arb.py`) and the ledger.

### Task 1: Every firm free (DB)

**Files:**
- Create: `supabase/migrations/20261210000001_free_for_all.sql`
- Test: `supabase/tests/database/062_free_for_all.test.sql`
- Modify: any existing DB test that relies on the `trial` default. It must set `status = 'trial'` itself.

**Interfaces:**
- `firms.status` defaults to `'free_forever'`.
- `update public.firms set status = 'free_forever', past_due_since = null where status in ('trial', 'past_due')`
- `admin_extend_trial` raises `invalid_state` for a `free_forever` firm. Copy its latest body and add the check.

- [ ] **Step 1: Write `062`** with these checks:
  - A firm made by `create_firm` is `free_forever`, `firm_write_mode = 'full'`, and its core-user and project limits are null.
  - Adding a 20th core user and activating a 40th project succeed.
  - A firm set to `trial` with `trial_ends_at` 60 days ago, then moved with the migration's update statement (run in the test), becomes `full` and its data is still there (Review Focus 1).
  - `admin_extend_trial` on a free firm throws `invalid_state` (Review Focus 2).
  - A `suspended` firm stays `suspended` with write mode `none`.
- [ ] **Step 2:** Run it. Expect FAIL.
- [ ] **Step 3:** Write the migration. Run the full suite, and fix the tests that assumed a trial default by setting `status = 'trial'` where they test trial behaviour. Record each one in the ledger.
- [ ] **Step 4:** Run the full suite. Expect PASS.
- [ ] **Step 5:** Commit: `feat(db): every firm is free`.

### Task 2: App: no trial or limit prompts for free firms

**Files:**
- Check `firm_status_banner.dart`, the sign-up text, and the limit-error messages (`coreSeatLimitReached`, `projectLimitReached`) for any trial or plan wording that a free firm would now see. Change only what a free firm can actually reach.
- Test: `app/test/features/firm/free_for_all_test.dart`

- [ ] **Step 1:** Write the tests:
  - The status banner shows nothing for a `free_forever` firm.
  - The sign-up or create-firm page doesn't promise a "14-day trial", if it says so today.
- [ ] **Step 2:** Run. Expect FAIL, unless it already holds; if so, record that in the ledger and keep the test as a guard.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter analyze` and the suite. Expect PASS.
- [ ] **Step 5:** Commit: `feat(app): free for all`.

### Task 3: Store release prep

**Files:**
- `app/android/app/build.gradle(.kts)`: release signing from `android/key.properties` (git-ignored). Fall back to debug signing with a warning when it is missing.
- `app/pubspec.yaml`: version `1.0.0+1`.
- `app/lib/features/legal/legal_pages.dart`: in-app pages for privacy and terms (`/privacy`, `/terms`) with placeholder text the owner replaces, linked from the sign-in page.
- `docs/release.md`: a checklist for each target:
  - Play internal testing: upload key, app bundle, store listing, data safety form, privacy policy URL.
  - Production web on the domain.
  - Windows MSIX with a real signing certificate.
  - iOS and macOS through TestFlight once a Mac or cloud CI is available.
  - Production Supabase backups and a restore test.
  - The production Anthropic key for AI.
- Test: `app/test/features/legal/legal_test.dart`

- [ ] **Step 1:** Write the test: the sign-in page links to `/privacy` and `/terms`, and both render.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the suite, and `flutter build appbundle --release`, which must build with the fallback signing.
- [ ] **Step 5:** Commit: `chore(release): store release prep`.

### Task 4: Review, acceptance and finish

- [ ] Final whole-branch review by a fresh Opus reviewer. Fix each critical and important finding with a test that fails first; record the minor ones in the ledger.
- [ ] Acceptance: `accept9.sql` (a new firm is free, a lapsed-trial firm is writable again, a suspended firm stays read-only) and a web check of sign-in, privacy, terms and creating a firm. Then build the MSIX, write `docs/acceptance/stage-9.md`, copy the ledger to `.superpowers/ledgers/stage-9/`, run `db reset`, and update memory.
- [ ] Run finishing-a-development-branch. Ask before merging, and never push.
