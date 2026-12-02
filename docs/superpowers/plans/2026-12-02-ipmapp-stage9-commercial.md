# IPMAPP Stage 9 (Commercial) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Firms pay for IPMAPP through Razorpay Subscriptions. This stage adds:
- prices the owner edits
- pro-rata add-ons and upgrades
- downgrades at renewal
- a GST invoice for every charge
- a billing page for the firm admin
- a release-ready Android, web and Windows build

**Architecture:**
- Stage 1 already has most of the model: plans with limits, firm status (trial, active, past_due, suspended, free_forever), `firm_write_mode` with read-only and the 30-day grace for free roles, and seat and project limits. This stage builds on it.
- **New data:** prices per plan and billing cycle, add-on prices, one subscription row per firm, an idempotent webhook event log, and subscription invoices.
- **New server code:** two Edge Functions.
  - `billing` is called by the firm admin with their own token. It quotes, subscribes, changes and cancels through the Razorpay REST API.
  - `razorpay-webhook` verifies the signature and hands each event to one SECURITY DEFINER function, which moves the firm's status and issues invoices.
- **Payment pages:** the app opens Razorpay's hosted pages (the subscription `short_url`, or a payment link for pro-rata charges). There is no Razorpay SDK in the app, because there is none for web or Windows.

**Tech Stack:**
- Supabase: Postgres, pgTAP, Edge Functions on Deno.
- The Razorpay REST API, called with `fetch` and basic auth `key_id:key_secret`.
- Flutter with Riverpod; `urlLauncherProvider` from Stage 7A.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md`:
- §6.1 (trial, owner console)
- §6.3 (pricing and subscriptions)
- §8 (Razorpay webhooks in Edge Functions)
- §9 (release targets)
- §10.5 (read-only)
- §10.6 (billing changes)

## Global Constraints

- **Limits, not features.** Plans differ only by core users and active projects. Prices, limits and add-on prices are data the owner edits, not code (§6.3).
- **Billing cycles:** `monthly`, `quarterly`, `half_yearly` and `yearly`. 18% GST is added on top. Every charge gets a GST invoice: CGST 9% + SGST 9% when the firm's state matches the seller's state setting, otherwise IGST 18% (§10.6).
- **Billing changes:**
  - Add-ons and upgrades are charged pro-rata straight away.
  - Downgrades take effect at the next renewal, and only if usage fits the lower limits by then.
  - A price change applies only to new subscriptions.
- **Trial expiry or a failed payment → read-only.** Data is never deleted. The free roles' grace and the database enforcement already exist (`firm_write_mode`); keep them.
- **Free-forever firms** never see billing, and no limit applies to them.
- **Secrets:** `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET` and `RAZORPAY_WEBHOOK_SECRET` live only in the Edge Function environment.
  - Use test-mode keys until the owner says otherwise.
  - No real charge is made in this stage.
  - All automated tests use a local Razorpay stub on port 54397.
- **Money and dates:** money in paise; dates in IST; every UI string in `app_en.arb`. Migrations start at `20261210000001`, DB tests at `062`.
- Never push. Ask before merging into `main`.

## Review Focus

1. **The same webhook arrives twice, or out of order (charged before activated).** The firm's state must end up the same, and only one invoice may be issued per payment. The test goes in Task 2, `063`.
2. **A forged webhook (bad signature) or one for an unknown subscription.** It is rejected with 400 or ignored with 200, and nothing changes. The e2e test goes in Task 4.
3. **The owner changes a price while firms are subscribed.** Existing subscriptions keep their snapshot price on renewal. The test goes in Task 2, `063`.
4. **A downgrade is requested while usage is above the lower plan's limits, then usage is still too high at renewal.** The firm stays on the current plan, the admin is told why, and no data is touched. The test goes in Task 2, `063`.
5. **A non-admin member, or another firm's admin, calls `billing`.** They get 403, and no Razorpay call is made. The e2e test goes in Task 3.

---

### Task 0: Branch and workspace

- [ ] Run `git checkout -b stage-9-commercial` from `main`. Recreate the workspace scripts (`dbgate.sh`, `apptest.sh`, and `add_arb.py` keeping CRLF) the way Stage 8's ledger describes them. Commit the plan as `docs: stage 9 plan`.
- [ ] **Verify the Razorpay API before writing code.** Read Razorpay's docs for these:
  - Plans: create
  - Subscriptions: create, fetch, update with `schedule_change_at`, cancel
  - Payment Links: create, with `notes`
  - the webhook events `subscription.activated`, `subscription.charged`, `subscription.pending`, `subscription.halted`, `subscription.cancelled` and `payment_link.paid`
  - the `X-Razorpay-Signature` header, which is the HMAC-SHA256 of the raw body

  Write down in the ledger the exact field names this plan relies on: `short_url`, `current_start`, `current_end`, `charge_at`, `notes`, `payload.subscription.entity` and `payload.payment.entity`. Any difference becomes a ruling.

### Task 1: Prices, subscriptions and invoices (DB schema and owner pricing)

**Files:**
- Create: `supabase/migrations/20261210000001_billing_schema.sql`
- Test: `supabase/tests/database/062_billing_schema.test.sql`

**Interfaces:**
- **Enums:**
  - `billing_cycle`: `'monthly', 'quarterly', 'half_yearly', 'yearly'`
  - `addon_kind`: `'core_user', 'project'`
  - `subscription_status`: `'created', 'active', 'past_due', 'cancelled'`
- **Prices:**
  - `plan_prices (plan_id, cycle, price_paise bigint >= 0, primary key (plan_id, cycle))`
  - `addon_prices (kind, cycle, price_paise, primary key (kind, cycle))`
  - Both are readable by any authenticated user. Only `admin_*` RPCs write to them.
  - Seed placeholder prices in rupees for the owner to edit. Starter monthly 999, Growth 1999, Scale 3999. Quarterly is ×3, half-yearly ×6 and yearly ×10 of the monthly price. Add-ons per month: core user 299, project 199, with the same multipliers.
  - Drop the unused `plans.monthly_price_paise` and `plans.yearly_price_paise`, after checking that nothing reads them.
- **`subscriptions`**, one row per firm:
  - Identity: `firm_id pk`, `plan_id`, `cycle`.
  - Snapshot prices, so a later price change doesn't touch this firm: `plan_price_paise`, `user_addon_paise` and `project_addon_paise`.
  - Add-ons: `extra_core_users`, `extra_projects`.
  - Razorpay: `razorpay_subscription_id unique` and `razorpay_plan_id`.
  - State: `status`, `current_start`, `current_end`.
  - Pending downgrade: `pending_plan_id`, `pending_extra_core_users` and `pending_extra_projects`.
  - Timestamps: `created_at`, `updated_at`.
  - RLS: select for firm members with `plan.manage`. No direct writes.
- **Notification kind:** add `'billing'` to the `alert_kind` enum with `alter type ... add value`, in its own migration statement before anything uses it.
- **`billing_events`:** `(id text primary key` (the Razorpay event id)`, firm_id, type, payload jsonb, received_at)`. Service-role only.
- **`subscription_invoices`:**
  - Number and money: `id`, `firm_id`, `number` (unique), `fy`, `issue_date`, `description`, `taxable_paise`, `cgst_paise`, `sgst_paise`, `igst_paise`, `total_paise`.
  - Seller (snapshot): `seller_name`, `seller_gstin`, `seller_state`.
  - Buyer: `buyer_name`, `buyer_gstin`, `buyer_state`.
  - Link: `razorpay_payment_id unique`.
  - RLS: select for firm members with `plan.manage`.
- **Owner RPCs** (`assert_platform_admin`, each writing `audit_log`):
  - `admin_set_plan_price(p_plan text, p_cycle billing_cycle, p_price_paise bigint)`
  - `admin_set_addon_price(p_kind addon_kind, p_cycle billing_cycle, p_price_paise bigint)`
  - `admin_set_plan_limits(p_plan text, p_name text, p_core int, p_projects int)`, with limits of at least 1
- **`billing_quote(p_firm uuid, p_plan text, p_cycle billing_cycle, p_extra_users int, p_extra_projects int) returns jsonb`**
  - Needs `plan.manage`. A free-forever firm raises `not_billable`.
  - Returns `{recurring_paise, recurring_gst_paise, prorata_paise, prorata_gst_paise, effective: 'now'|'renewal', fits: bool}`, computed as follows.
  - `recurring_paise` = the plan price + extra users × user add-on + extra projects × project add-on, for the cycle, at today's prices.
  - When the firm has an active subscription and the new recurring amount is higher:
    - `prorata_paise` = round((new − old) × days left in the current period ÷ days in the period).
    - `effective` = `'now'`.
  - When it is lower: `effective` = `'renewal'` and `prorata_paise` = 0.
  - `fits` = whether current usage (`core_user_count`, `active_project_count`) fits the new limits.

- [ ] **Step 1: Write `062`** with these checks:
  - The seeded prices exist for 3 plans × 4 cycles and 2 add-ons × 4 cycles.
  - A non-owner calling `admin_set_plan_price` gets `not_authorized`; the owner's call updates the price and writes an audit row.
  - `admin_set_plan_limits` with 0 users gets `invalid_input`.
  - A quote for a trial firm (no subscription) on starter monthly with 1 extra user gives `recurring_paise = 99900 + 29900`, `prorata_paise = 0` and `effective = 'now'`.
  - With an active starter-monthly subscription from 1 Dec to 31 Dec (inserted as superuser) and today being 16 Dec, an upgrade to growth gives `prorata = round((199900 − 99900) × 16 ÷ 31)`. Freeze "today" with a `p_today date default ist_date(now())` parameter on `billing_quote`, so the test can pass `'2026-12-16'`.
  - A downgrade gives `effective = 'renewal'`.
  - `fits` is false when the firm has 4 core users and quotes starter, which allows 3.
  - A designer without `plan.manage` gets `not_authorized`.
  - A free-forever firm gets `not_billable`.
  - Members without `plan.manage` see no rows in `subscriptions` or `subscription_invoices`.
- [ ] **Step 2:** Run it. Expect FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the full DB suite. Expect PASS.
- [ ] **Step 5:** Commit: `feat(db): billing prices, subscriptions and quotes`.

### Task 2: Applying Razorpay events (DB)

**Files:**
- Create: `supabase/migrations/20261210000002_billing_events.sql`
- Test: `supabase/tests/database/063_billing_events.test.sql`

**Interfaces** (all SECURITY DEFINER, `service_role` only):
- **`billing_record_subscription(p_firm uuid, p jsonb) returns void`**
  - Called by `billing` after Razorpay creates or changes a subscription.
  - Upserts the `subscriptions` row: plan, cycle, the snapshot prices taken from the quote, extras, `razorpay_subscription_id`, `razorpay_plan_id`, and status `created`.
  - For a downgrade, it sets the `pending_*` fields instead.
- **`billing_apply_event(p_event jsonb) returns text`**
  - It returns `'applied' | 'duplicate' | 'ignored'`.
  - It inserts into `billing_events` with `on conflict do nothing`; a conflict returns `'duplicate'`.
  - It finds the subscription by `razorpay_subscription_id`, or for a payment link by `notes.firm_id`. If there is none, it returns `'ignored'`.
  - By event:
    - **`subscription.activated` / `subscription.charged`:**
      1. Set status `active` and `current_start`/`current_end` from the entity (epoch seconds converted to timestamptz).
      2. If a pending downgrade exists: apply it when usage fits; otherwise clear it and notify the firm's admins (kind `billing`, title "Downgrade not applied: usage is above the new plan's limits").
      3. Sync the firm's limits and status: `firms.plan_id`, `extra_core_users`, `extra_projects`, `status = 'active'`, `past_due_since = null`. This does not apply to free-forever firms.
      4. For `charged`, issue a subscription invoice for the payment (below).
    - **`subscription.pending` / `subscription.halted`:**
      - Subscription status becomes `past_due`.
      - Firm status becomes `past_due`, with `past_due_since = coalesce(past_due_since, now())`.
      - The existing write mode does the rest.
    - **`subscription.cancelled`:** status `cancelled`. The firm keeps access until `current_end`, then becomes `past_due`. This is checked in `firm_write_mode`: redefine it so an `active` firm whose cancelled subscription has passed `current_end` counts as `past_due` from `current_end`. Keep every existing branch.
    - **`payment_link.paid`** with `notes.kind = 'prorata'`: apply the upgrade or add-on stored in `notes` (`plan_id`, `extra_core_users`, `extra_projects`) straight away (subscription and firm limits), and issue an invoice for that payment.
- **`issue_subscription_invoice(p_firm, p_payment_id text, p_taxable bigint, p_description text) returns uuid`** (internal)
  - It is idempotent on `razorpay_payment_id`.
  - Number: `IPM/<fy>/<4-digit seq>`, using `doc_counters` with a platform firm id. Use the nil uuid as the counter key, plus a matching `firms`-less counter row, or a new `platform_doc_counters (prefix, fy, last_no)` table; pick the one that needs no fake firm and record the ruling.
  - Tax: CGST/SGST at 9% each when `firms.state_code = seller_state_code`, else IGST at 18%, using the `gst.dart` rounding rule mirrored in SQL (round half up on paise).
  - The total is taxable + tax, where taxable is the amount Razorpay charged ÷ 1.18, rounded.
- **`list_subscription_invoices(p_firm) returns jsonb`** and **`get_billing(p_firm) returns jsonb`**
  - Both need `plan.manage`.
  - `get_billing` returns `{subscription, plan, limits, usage: {core_users, active_projects}, prices}`, for the billing page.

- [ ] **Step 1: Write `063`** with these checks:
  - `activated` makes the firm `active` with its plan and extras synced.
  - Applying the same event id twice gives `'duplicate'` and exactly one invoice (Review Focus 1).
  - `charged` arriving before `activated` still ends up active, with one invoice.
  - `halted` makes the firm `past_due`, and `firm_write_mode` = `free_roles_only`.
  - `charged` after a price change keeps the subscription's snapshot price (Review Focus 3).
  - A pending downgrade that doesn't fit at `charged` is cleared and the admin gets a notification; one that fits is applied (Review Focus 4).
  - `payment_link.paid` with prorata notes raises the limits now and issues an invoice.
  - The invoice tax split: CGST/SGST for a same-state firm, IGST otherwise. Numbers are sequential.
  - `cancelled` followed by time passing (`firm_write_mode(firm, current_end + 1 day)`) gives `free_roles_only`.
  - An unknown subscription gives `'ignored'`.
  - The functions are not executable by authenticated users (42501).
- [ ] **Step 2:** Run it. Expect FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run the full suite. Expect PASS.
- [ ] **Step 5:** Commit: `feat(db): Razorpay events, subscription invoices and billing view`.

### Task 3: `billing` Edge Function

**Files:**
- Create: `supabase/functions/_shared/razorpay.ts`
- Create: `supabase/functions/billing/index.ts`
- Modify: `supabase/functions/.env.test` (`RAZORPAY_KEY_ID=rzp_test_x`, `RAZORPAY_KEY_SECRET=test`, `RAZORPAY_WEBHOOK_SECRET=whsec_test`, `RAZORPAY_API_URL=http://host.docker.internal:54397`)
- Modify: `scripts/test-functions.mjs` (a Razorpay stub on 54397, plus the checks)

**Interfaces:**
- **`_shared/razorpay.ts`:**
  - `rzp(path, method, body?)` uses `RAZORPAY_API_URL` (default `https://api.razorpay.com`) with basic auth, and throws on non-2xx.
  - `createPlan(cycle, amount_paise, name)` maps the cycle to `{period, interval}`: monthly → monthly/1, quarterly → monthly/3, half_yearly → monthly/6, yearly → yearly/1.
  - Also `createSubscription`, `updateSubscription(id, plan_id, schedule_change_at: 'cycle_end')`, `cancelSubscription(id, cancel_at_cycle_end: true)` and `createPaymentLink(amount_paise, description, notes)`.
  - Reuse Razorpay plans by amount and cycle through a `razorpay_plans (cycle, amount_paise, razorpay_plan_id)` cache table, written by `billing_record_subscription` or a small service-only RPC.
- **`billing/index.ts`:** POST `{action, firm_id, plan_id?, cycle?, extra_core_users?, extra_projects?}`, with the same CORS handling and user-JWT client as `ai`. It checks `plan.manage` through `billing_quote`, which raises when the right is missing. Actions:
  - **`quote`:** returns `billing_quote`.
  - **`subscribe`** (no active subscription):
    1. Create or reuse the Razorpay plan for the recurring amount + 18% GST.
    2. Create the subscription with `notes {firm_id}` and `total_count` = 120 cycles.
    3. Call `billing_record_subscription` with the service role.
    4. Return `{checkout_url: short_url}`.
  - **`change`:**
    - Higher amount: create a Razorpay plan for the new amount, update the subscription to it at `cycle_end`, create a payment link for the pro-rata amount + GST with `notes {firm_id, kind: 'prorata', plan_id, extra_core_users, extra_projects}`, and return `{checkout_url: link.short_url}`.
    - Lower amount: update at `cycle_end`, record the pending downgrade, and return `{scheduled: true, effective: current_end}`.
  - **`cancel`:** cancel at cycle end and return `{cancelled: true}`.
  - Errors come back as `{error}` with 400, 403 or 409. 409 is `already_subscribed` or `not_subscribed`.

- [ ] **Step 1:** Add the e2e checks:
  - A member without `plan.manage` gets 403, and the stub saw no calls (Review Focus 5).
  - `subscribe` creates one plan with amount = recurring + GST and one subscription with `notes.firm_id`, then returns the stub's `short_url`. The DB row has status `created`.
  - A second `subscribe` gets 409.
  - With the subscription made active through a webhook, `change` to growth creates a payment link for the pro-rata amount + GST with the right notes, and the subscription update uses `cycle_end`.
  - A downgrade schedules the change and creates no payment link.
  - `cancel` sends `cancel_at_cycle_end = 1`.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run. Expect PASS.
- [ ] **Step 5:** Commit: `feat(functions): billing function with Razorpay subscriptions and pro-rata links`.

### Task 4: `razorpay-webhook` Edge Function

**Files:**
- Create: `supabase/functions/razorpay-webhook/index.ts`
- Modify: `supabase/config.jsonc` (set `verify_jwt` false for this function only)
- Modify: `scripts/test-functions.mjs`

**Interfaces:**
- POST only. It reads the raw body and checks `X-Razorpay-Signature` against HMAC-SHA256(raw, `RAZORPAY_WEBHOOK_SECRET`) with a constant-time compare.
  - A bad or missing signature gets 400 and nothing is written.
  - Otherwise it calls `billing_apply_event(event json + {id: header 'x-razorpay-event-id'})` with the service role, and returns 200 `{result}`.
  - It always returns 200 for `duplicate` and `ignored`, so Razorpay stops retrying.

- [ ] **Step 1:** Add the e2e checks:
  - A forged signature gets 400, and the firm is unchanged (Review Focus 2).
  - A signed `subscription.activated` makes the firm `active`.
  - The same event again gives 200 `duplicate`.
  - A signed `subscription.charged` issues one invoice.
  - A signed `payment_link.paid` (prorata) raises `extra_core_users`.
  - `subscription.halted` makes the firm `past_due`.
  - An unknown subscription gives 200 `ignored`.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run. Expect PASS.
- [ ] **Step 5:** Commit: `feat(functions): Razorpay webhook`.

### Task 5: App billing page and limit prompts

**Files:**
- Create: `app/lib/features/billing/{data/billing_repository.dart, models/billing.dart, state/billing_providers.dart, ui/billing_page.dart, logic/subscription_invoice_pdf.dart}`
- Modify: the router (`/billing`), `firm_status_banner.dart` (a "Subscribe" or "Pay now" action to `/billing` for admins with `plan.manage`), and the places that show `coreSeatLimitReached` or `projectLimitReached` (a snackbar action "Add a user" or "Add a project" opening `/billing?add=user|project`)
- Test: `app/test/features/billing/billing_test.dart`, `app/test/helpers/fake_billing_repository.dart`

**Interfaces:**
- `BillingRepository`:
  - `getBilling(firmId)`
  - `quote(firmId, planId, cycle, extraUsers, extraProjects)`
  - `subscribe(...)` and `change(...)`, both returning `({String? checkoutUrl, DateTime? effective})`
  - `cancel(firmId)`
  - `listSubscriptionInvoices(firmId)`
  - `quote`, `subscribe`, `change` and `cancel` go through `functions.invoke('billing')` with the same error mapping as `AiRepository.draft`. The rest are RPCs.
- **`BillingPage`** (keys `billing.*`):
  - Current plan, cycle, status and next renewal, plus usage against limits ("3 of 3 core users").
  - A plan × cycle picker and steppers for extra users and projects. A live quote shows the recurring amount + GST, the amount due now (pro-rata), and "takes effect now" or "at renewal on {date}". A warning shows when `fits` is false.
  - `billing.go` opens `checkoutUrl` with `urlLauncherProvider`, or shows the scheduled date.
  - Cancel, with a confirmation dialog.
  - Invoices, each downloadable as a PDF (seller and buyer GSTIN, tax split, amount in words with `amount_words.dart`).
  - A free-forever firm sees "Free for life" and no controls.
- The query `?add=user` opens with extra users +1.

- [ ] **Step 1:** Write the widget tests:
  - It shows the usage, plan and renewal date.
  - Changing the plan and cycle re-quotes, and shows the amount due now and "at renewal" for a downgrade.
  - Subscribe opens the checkout URL with the launcher fake.
  - A limit error offers "Add a user", which opens `/billing?add=user` with +1 extra.
  - Free-forever shows no controls.
  - The invoice PDF bytes start with `%PDF` and the tax split shows IGST for another state.
  - The banner shows "Pay now" for `past_due` admins only.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter analyze` and the full suite. Expect PASS.
- [ ] **Step 5:** Commit: `feat(app): billing page, subscription invoices and limit prompts`.

### Task 6: Owner console pricing

**Files:**
- Modify: the owner console repository, add `ui/pricing_page.dart` at route `/owner/pricing`, and add a button on the firms page and the firm detail page (subscription status, Razorpay id, last invoice)
- Test: `app/test/features/owner_console/pricing_test.dart`

- [ ] **Step 1:** Write the tests:
  - The pricing page lists 3 plans × 4 cycles and 2 add-ons × 4 cycles.
  - Editing starter monthly to ₹1,099 calls `setPlanPrice('starter', monthly, 109900)`.
  - Editing the growth limits calls `setPlanLimits`.
  - A note says "Existing subscribers keep their price".
  - Firm detail shows the subscription status.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the suite. Expect PASS.
- [ ] **Step 5:** Commit: `feat(app): owner pricing`.

### Task 7: Store release prep

**Files:**
- `app/android/app/build.gradle(.kts)`: release signing from `android/key.properties` (git-ignored); fall back to debug signing with a printed warning when the file is missing.
- `app/pubspec.yaml`: set the version to `1.0.0+1`.
- `docs/release.md`: a step-by-step checklist for each target:
  - Play internal testing: upload key, app bundle, store listing, data safety form, privacy policy URL.
  - Production web on the domain: Supabase production URL and keys, `build-all.ps1 -Env production`.
  - Windows MSIX signing with a real certificate.
  - iOS and macOS through TestFlight once a Mac or cloud CI is available.
  - Razorpay live keys and the webhook URL.
  - Production Supabase backups and a restore test (§9).
- `app/lib/features/legal/`: in-app pages for privacy and terms (`/privacy`, `/terms`) with placeholder text the owner replaces, linked from sign-in and settings.

- [ ] **Step 1:** Write a widget test: the sign-in page links to `/privacy` and `/terms`, and they render.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement the pages, the signing config and the docs.
- [ ] **Step 4:** Run `flutter build appbundle --release` (debug-signed fallback, which must still build), plus the suite.
- [ ] **Step 5:** Commit: `chore(release): store release prep`.

### Task 8: Review, acceptance and finish

- [ ] Final whole-branch review by a fresh Opus reviewer. Fix each critical and important finding with a test that fails first; record the minor ones in the ledger.
- [ ] Scripted acceptance (`accept9.sql` plus the e2e stub run):
  - A trial firm subscribes; the activated and charged events make it active with invoice IPM/2026-27/0001.
  - Adding a user pro-rata.
  - A downgrade at renewal.
  - Halted → read-only, while Labour can still punch.
  - A price change leaves an existing subscriber's price alone.
- [ ] **Razorpay test mode, live (needs the owner).** Ask for the test-mode keys and webhook secret in `supabase/functions/.env.local`, and a tunnel for the webhook. Run one subscription with Razorpay's test card on the hosted page; the owner completes the checkout. If there are no keys, record "not tried".
- [ ] Web check, MSIX, `docs/acceptance/stage-9.md`, the ledger copied to `.superpowers/ledgers/stage-9/`, `db reset`, and memory.
- [ ] Run finishing-a-development-branch. Ask before merging, and never push.
