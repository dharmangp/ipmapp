# IPMAPP Stage 8 (AI) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the five AI features of spec §6.15: AI project setup, AI DPR draft, bill reading, AI material request and Ask IPMAPP. Each feature has a per-plan monthly limit and per-firm usage logging.

**Architecture:**
- One Edge Function, `ai`, serves all five features. It is called from the app with the user's own JWT, so every read runs under the user's RLS.
  - It reserves a usage slot through an RPC, calls the Claude API with the `npm:@anthropic-ai/sdk` package, records the tokens used, and returns a draft.
  - It never writes business data.
- The app shows each draft in the existing forms. The person edits it, then saves through the existing RPCs. AI project setup is the exception: it saves through one new RPC, so the proposal lands in a single transaction.

**Tech Stack:**
- Supabase: Postgres, pgTAP, Edge Functions on Deno.
- `npm:@anthropic-ai/sdk` (Claude API).
- Flutter with Riverpod and go_router; `supabase_flutter`'s `functions.invoke`.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md`: §6.15 (the features and limits), §8 and §9 (the stack, and the rule that the API key never reaches the client), §11 (the model choice is left to the builder).

## Global Constraints

- AI is called only from Edge Functions. `ANTHROPIC_API_KEY` exists only in the function environment and is never sent to the client (spec §8).
- AI never saves anything without a person confirming it (spec §6.15). The `ai` function performs no inserts or updates outside `ai_usage`.
- Usage is limited per plan per month, the owner sets the limit, and usage is logged per firm (spec §6.15).
- Model: `claude-opus-5-5` for every feature, with `output_config.effort` set per feature (see Task 3).
  - Every call uses `client.beta.messages.create` with `betas: ['server-side-fallback-2026-07-01']` and `fallbacks: 'default'`.
  - Thinking is left at its default (adaptive). Never send `budget_tokens`, `temperature` or a forced `tool_choice`.
- Months are IST calendar months: `date_trunc('month', now() at time zone 'Asia/Kolkata')`.
- Money is in paise (bigint), as everywhere else in the app.
- Every UI string goes into `app/lib/l10n/app_en.arb`. Use the `add_arb.py` helper from the workspace; it refuses keys that already exist.
- Migrations are forward-only, numbered `20261209000001…`. DB tests are `059…`.
- Never push. Ask before merging into `main`.

## Review Focus

1. **A firm at its limit sends two requests at once.** Only one gets the last slot; the other gets `ai_limit_reached`, with no call to Claude. The test for this goes in Task 1, `059`.
2. **Claude declines a request (`stop_reason: 'refusal'`) or returns JSON that fails the schema.** The function returns 422 `ai_failed` and the form stays as it was. The slot is still counted, and its tokens are recorded. The e2e test for this goes in Task 3.
3. **Ask IPMAPP is used by a person without money rights,** for example a site engineer asking about pending payments. The tool reads run as that person, so hidden columns stay hidden and the answer cannot reveal amounts. The e2e test for this goes in Task 4.
4. **A bill photo whose GSTIN matches no vendor, or two vendors.** The bill sheet prefills the fields and leaves the vendor for the person to pick; it never invents a vendor. The test for this goes in Task 6, in `ai_drafts_test`.
5. **A material line that matches no catalogue item.** It is shown as "Not in catalogue: <name>". The person must pick an item or drop the line before saving, because `replace_request_lines` needs an `item_id`. The test for this goes in Task 6.

---

### Task 0: Branch and workspace

- [ ] **Step 1:** `git checkout -b stage-8-ai` from `main` (at `e41b9c0`).
- [ ] **Step 2:** Create `.superpowers/sdd/2026-12-02-ipmapp-stage8-ai/` holding:
  - `progress.md` (the ledger)
  - `dbgate.sh [reset] [file]`, recreated: it puts Docker's `resources\bin` on PATH, optionally runs `npx supabase db reset`, then `npx supabase test db` and prints the tail
  - `apptest.sh [path]`, recreated: it sets `PUB_CACHE=C:\dev\pub-cache` and puts `C:\dev\flutter\bin` on PATH, then runs `flutter test [path]` in `app/`
  - `add_arb.py KEY VALUE [placeholders-json]`, recreated: it adds a key to `app/lib/l10n/app_en.arb` and exits 1 when the key already exists

  The 7B copies of these scripts were deleted with that workspace.
- [ ] **Step 3:** Commit the plan: `docs: stage 8 plan`.

### Task 1: AI limits and usage (DB)

**Files:**
- Create: `supabase/migrations/20261209000001_ai_usage.sql`
- Test: `supabase/tests/database/059_ai_usage.test.sql`

**Interfaces:**
- Produces the following.
  - Column `plans.ai_monthly_limit int not null default 0`, seeded with starter 100, growth 300, scale 1000.
  - Enum `ai_feature`: `'project_setup', 'dpr', 'bill', 'material', 'ask'`.
  - Table `ai_usage`:
    - Columns: `id uuid pk`, `firm_id`, `user_id`, `feature ai_feature`, `model text`, `input_tokens int`, `output_tokens int`, `ok boolean`, `created_at timestamptz default now()`.
    - Index on `(firm_id, created_at)`.
    - RLS: select only for firm members with `firm.settings` (admins). No grants for insert, update or delete.
  - `ai_begin(p_firm uuid, p_feature ai_feature) returns uuid` (SECURITY DEFINER, granted to authenticated). It does the following, in order:
    1. Locks the firm row with `for update`.
    2. Raises `not_authorized` unless the caller is an active member, and also:
       - `project_setup` needs `has_permission(p_firm, 'projects.create')`
       - `bill` needs `accounts.manage` or `materials.buy`
       - `material` needs `materials.request` or `materials.photo_request`
       - `dpr` and `ask` need membership only
    3. Calls `assert_firm_writable(p_firm, false)`.
    4. Raises `ai_limit_reached` when this IST month's row count for the firm is at or above the plan's `ai_monthly_limit`.
    5. Inserts a row with `ok = false` and returns its id.
  - `ai_finish(p_id uuid, p_model text, p_in int, p_out int, p_ok boolean) returns void`, granted to `service_role` only. It updates the row.
  - `ai_usage_month(p_firm uuid) returns jsonb` `{used, limit}`, open to any active member, for the counter on the Ask page.
  - `admin_set_plan_ai_limit(p_plan text, p_limit int) returns void`, platform admins only, with `p_limit` between 0 and 100000. It writes `audit_log`.
  - `admin_list_firms()` gains `ai_used_month int`. Redefine it by copying the latest body and appending the column.

- [ ] **Step 1: Write `059_ai_usage.test.sql`** (plan 14), with these checks:
  - `ai_begin` as a member returns a uuid, and the row has `ok = false`.
  - `ai_begin('project_setup')` as a site engineer throws `not_authorized`.
  - `ai_begin` as a non-member throws `not_authorized`.
  - With the plan limit set to 2 and two rows already this month, `ai_begin` throws `ai_limit_reached`.
  - A row dated in the previous IST month does not count. Insert it as superuser with `created_at = date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 minute'`.
  - A read-only firm (status `read_only`) throws on `ai_begin`.
  - `ai_finish` as authenticated throws `permission denied`; as `service_role`, it sets the tokens.
  - `ai_usage_month` returns `{"used": 2, "limit": 2}`.
  - A member without `firm.settings` sees 0 `ai_usage` rows; the admin sees them all.
  - `admin_set_plan_ai_limit` by a non-admin throws `not_authorized`; by a platform admin, it updates the plan.
  - `admin_list_firms()` includes `ai_used_month = 2` for the test firm.
  - The concurrency guard: `ai_begin` takes the firm row lock. Assert with `pg_locks`, or assert in the function's source that `for update` is present on firms. Pick the first that works and note the choice in the ledger.
- [ ] **Step 2:** Run `dbgate.sh reset 059`. Expect FAIL: the function does not exist.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run `dbgate.sh 059`, then the full suite. Expect PASS: 929 + 14 checks.
- [ ] **Step 5:** Commit: `feat(db): AI usage limits and logging`.

### Task 2: DPR work-done text and AI project proposal saving (DB)

**Files:**
- Create: `supabase/migrations/20261209000002_ai_targets.sql`
- Test: `supabase/tests/database/060_ai_targets.test.sql`

**Interfaces:**
- Produces: column `dprs.work_done text`.
  - `save_dpr` accepts the key `work_done` with the same `case when v ? …` pattern as the other notes. Redefine it from its latest body.
  - `dpr_sections` and `get_dpr` return `work_done` beside `manpower_note`. Redefine both by copying their latest bodies.
- Produces: `create_project_from_proposal(p_firm uuid, p_name text, p_details jsonb, p_proposal jsonb) returns uuid` (SECURITY DEFINER, granted to authenticated). `p_proposal` has this shape:

  ```json
  { "template_id": "uuid|null",
    "skip_codes": ["A12"],
    "days": {"A03": 5},
    "add": [{"phase_no": 3, "name": "Wallpaper", "days": 2}],
    "budget": [{"cost_head_id": "uuid", "amount_paise": 1500000}] }
  ```

  It does the following, in order:
  1. `v := create_project(p_firm, p_name, p_details, template_id)`. This carries the permission check, the project slot check and the writable check.
  2. Deletes the activities whose `code` is in `skip_codes`. Unknown codes raise `invalid_input`.
  3. Sets `default_days` from `days`, where each value is between 1 and 365. Anything else raises `invalid_input`.
  4. Inserts each `add` entry into the phase at that `position`, with code `'X' || n` and `position` after the phase's last activity. A missing phase raises `invalid_input`.
  5. Calls `schedule_project(v)`.
  6. If `budget` is a non-empty array, calls `set_project_budgets(v, budget)`. That function checks its own rights, so a caller without them fails the whole save. The app sends `budget` only when the person holds `budgets.manage`.
  7. Returns `v`.

- [ ] **Step 1: Write `060_ai_targets.test.sql`** (plan 10), with these checks:
  - `save_dpr(..., '{"work_done":"Tiling done"}')` stores the text, and `get_dpr` returns it.
  - `save_dpr` without the key keeps the old `work_done`.
  - `create_project_from_proposal` with one skip, one `days` change, one `add` and one budget row gives:
    - the template's activity count − 1 + 1
    - the changed activity's `planned_end - planned_start + 1 = 5`
    - the added activity in phase 3
    - `project_budgets` with 1 row
  - An unknown skip code throws `invalid_input`, and no project is left behind.
  - `days` 0 throws `invalid_input`.
  - A designer without `projects.create` throws `not_authorized`.
  - A budget sent by someone without `budgets.manage` throws `not_authorized`, and no project is left behind.
- [ ] **Step 2:** Run it. Expect FAIL.
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** Run `dbgate.sh 060`, then the full suite. Expect PASS.
- [ ] **Step 5:** Commit: `feat(db): DPR work-done text and AI project proposal save`.

### Task 3: `ai` Edge Function core, project setup and bill reading

**Files:**
- Create: `supabase/functions/_shared/claude.ts`
- Create: `supabase/functions/ai/index.ts`
- Create: `supabase/functions/ai/features.ts`
- Modify: `supabase/functions/.env.test` (add `ANTHROPIC_API_KEY=test` and `ANTHROPIC_BASE_URL=http://host.docker.internal:54398`)
- Modify: `scripts/test-functions.mjs` (add an Anthropic stub on port 54398, plus the AI checks)

**Interfaces:**
- `_shared/claude.ts`:
  - `export const MODEL = 'claude-opus-5-5'`
  - `export function claude(): Anthropic` returns `new Anthropic()`. The SDK reads `ANTHROPIC_API_KEY` and `ANTHROPIC_BASE_URL` itself.
  - `export async function draft(opts: { system: string; content: Anthropic.Beta.BetaContentBlockParam[]; schema: object; effort: 'low'|'medium'|'high'; maxTokens?: number }): Promise<{ data: unknown; usage: { input: number; output: number }; model: string }>`
    - It sends `output_config: { format: { type: 'json_schema', schema }, effort }`, plus the fallbacks.
    - It throws `AiFailed` when `stop_reason` is `refusal` or `max_tokens`, or when the text is not JSON.
    - `max_tokens` defaults to 16000.
- `ai/index.ts`: handles `POST` with body `{ feature, firm_id, ...input }`.
  1. A missing or invalid bearer token returns 401 `unauthorized`.
  2. It builds a user client with `createClient(URL, ANON, { global: { headers: { Authorization } } })`.
  3. It calls `ai_begin` as the user, mapping errors to status codes: `not_authorized` → 403, `ai_limit_reached` → 429, `firm_read_only` and similar → 403 with the error message.
  4. It runs the feature, then calls `ai_finish` with the service client in a `finally` block, with `ok` true or false.
  5. It returns `{ draft }` with 200, or `{ error: 'ai_failed' }` with 422, or `{ error: 'bad_input' }` with 400 on validation failure.
  6. The body is capped at 12 MB, and anything larger returns 400 `bad_input`.
- `ai/features.ts` exports one async function per feature, `(userClient, firmId, input) => draft`. In this task:
  - **`projectSetup`**
    - Input: `{ brief: string (10–4000 chars), template_id?: uuid }`.
    - It reads `template_activities` (code, name, phase_no, phase_name, optional, default_days) and `cost_heads` (id, name) through the user client.
    - Schema output: `{ skip_codes: string[], days: {code: int}, add: [{phase_no, name, days}], budget: [{cost_head_id, amount_paise}], notes: string }`.
    - Effort: `medium`.
    - The system prompt says three things:
      - Only optional activities may be skipped unless the brief clearly excludes the work.
      - Budget amounts must add up to the brief's budget when one is given.
      - Use only the codes and cost-head ids supplied.
    - The function then drops any code or cost head that is not in the lists it read.
  - **`bill`**
    - Input: `{ file: { mime: 'image/jpeg'|'image/png'|'application/pdf', base64 } }`.
    - Content: an image block or a `document` block, then the instruction.
    - Schema output: `{ vendor_name, gstin|null, bill_no, bill_date 'YYYY-MM-DD'|null, lines: [{description, qty, rate_paise, gst_rate (0|5|12|18|28)}], taxable_paise, tax_paise, total_paise }`.
    - Effort: `medium`.
    - After the call, it looks up `vendors` by `gstin` for the firm through the user client and sets `vendor_id` only when exactly one vendor matches.
- Test stub (in `test-functions.mjs`):
  - An HTTP server on 54398 answers `POST /v1/messages` with a canned Messages API JSON, chosen by a marker word in the last user text (`#refuse`, `#badjson`, or else the feature's happy-path JSON).
  - It records each request body so the checks can assert on `model` and `fallbacks`.

- [ ] **Step 1:** Add the e2e checks to `test-functions.mjs`:
  - With no Authorization header, `ai` returns 401.
  - A site engineer calling `project_setup` gets 403.
  - An admin calling `project_setup` gets 200, with the draft's `skip_codes` coming only from template codes. The stub also returns one unknown code, `ZZ9`, which must be dropped.
  - The stub received `model === 'claude-opus-5-5'` and `fallbacks === 'default'`.
  - `bill` with a 1×1 PNG returns 200. A vendor seeded with the stub's GSTIN gives `vendor_id` set; with two vendors sharing that GSTIN, `vendor_id` is null.
  - The `#refuse` brief gives 422 `ai_failed`, and the `ai_usage` row has `ok = false` with tokens recorded.
  - With the limit set to the current count, the next call gives 429, and the stub received no new request.
  - The `ai_usage` rows count matches the calls that passed `ai_begin`.
- [ ] **Step 2:** Run `node scripts/test-functions.mjs`. Expect the new checks to FAIL (404 or no function) and the old 13 to pass.
- [ ] **Step 3:** Implement `_shared/claude.ts`, `ai/index.ts`, and `ai/features.ts` (`projectSetup` and `bill`).
- [ ] **Step 4:** Run `node scripts/test-functions.mjs`. Expect everything to PASS.
- [ ] **Step 5:** Commit: `feat(functions): ai function with project setup and bill reading`.

### Task 4: `ai` features: DPR draft, material request and Ask IPMAPP

**Files:**
- Modify: `supabase/functions/ai/features.ts`
- Modify: `scripts/test-functions.mjs`

**Interfaces:**
- **`dpr`**
  - Input: `{ project_id, date 'YYYY-MM-DD', notes?: string }`.
  - It calls `rpc('get_dpr', {p_project, p_date})` as the user; that RPC already enforces visibility.
  - It downloads at most 6 of that day's `activity_updates` photos (from `project_files` in the `project-files` bucket) through the user client's storage and sends them as images.
  - Schema output: `{ work_done: string, hindrances: string }`.
  - Effort: `low`.
- **`material`**
  - Input: `{ project_id, text?: string, photos?: [{mime, base64}] (max 4) }`. At least one of `text` and `photos` is required.
  - It reads `catalog_items` (id, name, unit) for the firm through the user client, at most 800 rows ordered by name. The list goes in the system prompt with `cache_control: {type: 'ephemeral'}`.
  - Schema output: `{ lines: [{ item_id: uuid|null, name: string, qty: number, unit: string }] }`.
  - An `item_id` that is not in the list it read becomes `null`.
  - Effort: `low`.
- **`ask`**
  - Input: `{ question: string (3–500 chars), history?: [{role, text}] (max 10) }`.
  - It runs a manual tool loop, with at most 6 tool rounds, using one tool, `query`:
    - Input schema, `strict: true`: `{ table: enum, select: string, filters: [{column, op: 'eq'|'neq'|'gt'|'gte'|'lt'|'lte'|'ilike'|'is', value}], order?: {column, ascending}, limit (1–200) }`.
    - It executes as a PostgREST `select` through the **user client**, so RLS and column grants apply. Only reads are possible.
  - The table enum is: `projects`, `activities`, `issues`, `snags`, `variations`, `material_requests`, `purchase_bills`, `payments`, `sales_invoices`, `client_receipts`, `expenses`, `vendors`, `dprs`, `leads`, `boq_lines`.
  - Query errors go back to Claude as `is_error` tool results, never thrown.
  - The final output is `{ answer: string }`, the last text block.
  - Effort: `medium`.
  - The system prompt names the firm id and today's IST date. It says to filter by `firm_id`, to answer only from query results, and to say so when the data is not visible to this user.

- [ ] **Step 1:** Add the e2e checks:
  - `dpr` returns `work_done` and `hindrances`, and the stub request contains an image block when the seeded update has a photo.
  - `dpr` for a project the caller cannot see gives 422 or 403, never a draft.
  - `material` returns lines, and an unknown `item_id` from the stub comes back `null`.
  - `material` with neither text nor photos gives 400.
  - `ask`: the stub first answers with a `tool_use` on `purchase_bills` selecting `total_paise`, then with text. As a site engineer, the tool result sent back to the stub is an error or has no `total_paise` value (Review Focus 3).
  - `ask` stops after 6 tool rounds when the stub always asks for tools, and returns 422 `ai_failed`.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement the three features.
- [ ] **Step 4:** Run. Expect PASS.
- [ ] **Step 5:** Commit: `feat(functions): AI DPR draft, material request and Ask IPMAPP`.

### Task 5: App AI core, project setup page and owner limit

**Files:**
- Create: `app/lib/features/ai/data/ai_repository.dart`
- Create: `app/lib/features/ai/models/ai.dart`
- Create: `app/lib/features/ai/state/ai_providers.dart`
- Create: `app/lib/features/ai/ui/ai_project_setup_page.dart`
- Modify: `app/lib/core/errors/app_error.dart` (add `aiLimitReached('ai_limit_reached')` and `aiFailed('ai_failed')`)
- Modify: `app/lib/features/projects/ui/create_project_page.dart` (add the entry button)
- Modify: `app/lib/features/owner_console/ui/owner_firms_page.dart` (AI use per firm, and a plan limit editor)
- Modify: `app/lib/core/router/…` (add the route `/projects/new/ai`)
- Test: `app/test/features/ai/ai_core_test.dart`
- Create: `app/test/helpers/fake_ai_repository.dart`

**Interfaces:**
- `AiRepository`:
  - `Future<Map<String, dynamic>> draft(String feature, String firmId, Map<String, dynamic> input)` calls `functions.invoke('ai', body: {...})`. A non-200 status becomes an `AppException`, whose code comes from the body's `error`.
  - `Future<AiUsage> usage(String firmId)` calls `ai_usage_month`.
  - `Future<String> createProjectFromProposal(String firmId, String name, Map<String, dynamic> details, Map<String, dynamic> proposal)`.
  - `Future<void> setPlanAiLimit(String plan, int limit)`.
- `AiUsage { int used; int limit; }`
- `AiProposal.fromJson`, with `skipCodes`, `days`, `add`, `budget` and `notes`.
- The page (`AiProjectSetupPage`) works in two steps.
  - Step 1: the project form (reuse `ProjectForm`) plus a brief field, `Key('ai.brief')`, then `Key('ai.propose')`.
  - Step 2: the review, with these controls:
    - a list of template activities, each with a checkbox `Key('ai.act.{code}')` (unchecked when skipped) and an editable days field `Key('ai.days.{code}')`
    - the added activities, each removable with `Key('ai.add.remove.{i}')`
    - budget rows, shown only with `budgets.manage`, each with `Key('ai.budget.{costHeadId}')`
    - the notes
    - `Key('ai.save')`, which calls `createProjectFromProposal` and goes to `/projects/{id}`

- [ ] **Step 1:** Write `ai_core_test.dart` with these widget tests:
  - The propose flow sends `('project_setup', firm, {brief, template_id: null})`, and the review shows a skipped activity unchecked.
  - Re-checking a skipped activity and saving sends a proposal without that code.
  - The budget rows are hidden without `budgets.manage`, and the proposal is saved without `budget`.
  - `ai_limit_reached` shows the ARB text "Your firm has used this month's AI requests."
  - The owner page shows "AI 12 / 100" for a firm, and editing the starter limit calls `setPlanAiLimit('starter', 150)`.
- [ ] **Step 2:** Run `apptest.sh test/features/ai`. Expect FAIL.
- [ ] **Step 3:** Implement the repository, models, page, route, button, owner UI and ARB keys.
- [ ] **Step 4:** Run `flutter analyze` and `apptest.sh`. Expect PASS, with the full app suite green.
- [ ] **Step 5:** Commit: `feat(app): AI core and AI project setup`.

### Task 6: App drafts in the DPR, bill and material request forms

**Files:**
- Modify: `app/lib/features/dpr/ui/dpr_page.dart`: add a `work_done` field `Key('dpr.work_done')` and a `Key('dpr.ai')` button that fills `work_done` and `hindrances` in the form without saving.
- Modify: `app/lib/features/dpr/models/dpr.dart`, the DPR repository and `dpr_pdf.dart`: `workDone` in the model, in `save_dpr`'s map, and as the PDF's first section.
- Modify: `app/lib/features/accounts/ui/bill_sheet.dart`: a `Key('bill.ai')` button that picks a photo or PDF (`Pickers.photos(max: 1)` or `Pickers.document()`) and prefills the bill number, date, lines and vendor (when `vendor_id` is set). It shows the read GSTIN and vendor name as hint text when no vendor matched.
- Modify: `app/lib/features/materials/ui/request_edit_page.dart`: a `Key('request.ai')` button that opens a sheet with a text field (the OS keyboard's mic gives voice input) and up to 4 photos, then prefills the lines. Unmatched lines show "Not in catalogue: {name}" with an item picker, and saving stays disabled until each is matched or removed.
- Test: `app/test/features/ai/ai_drafts_test.dart`

- [ ] **Step 1:** Write the widget tests:
  - The DPR AI button fills both fields, and `saveDpr` is not called until Save is tapped. Then it sends `work_done`.
  - The bill AI button with a matched vendor prefills the vendor and 2 lines. With `vendor_id` null, the vendor stays empty and the hint shows the GSTIN (Review Focus 4).
  - The request AI sheet with an unmatched line keeps Save disabled. Picking an item enables Save (Review Focus 5).
  - An existing DPR test still passes with the new field.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement the changes and ARB keys.
- [ ] **Step 4:** Run `flutter analyze` and the full app suite. Expect PASS.
- [ ] **Step 5:** Commit: `feat(app): AI drafts for DPR, bills and material requests`.

### Task 7: Ask IPMAPP page

**Files:**
- Create: `app/lib/features/ai/ui/ask_page.dart`, at route `/ask`
- Modify: `app/lib/features/home/ui/home_page.dart`: an app-bar icon `Key('home.ask')`
- Test: `app/test/features/ai/ask_test.dart`

**Interfaces:**
- `AskPage` holds a local list of `(question, answer)` pairs, a text field `Key('ask.input')` and a send button `Key('ask.send')`, which is disabled while a request is in flight.
- It sends `('ask', firm, {question, history: last 10 as {role, text}})`.
- A header shows "{used} of {limit} AI requests this month", from `usage`, refreshed after each answer.
- There is no persistence. That is a shortcut, recorded in the ledger: chat history isn't kept, until someone asks for it.

- [ ] **Step 1:** Write the tests:
  - Sending shows the question, then the answer, and the second send includes the first pair in `history`.
  - At the limit, the input is disabled and the limit message shows.
  - `ai_failed` shows "Couldn't answer that. Try rephrasing." and keeps the question in the field.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter analyze` and the full suite. Expect PASS.
- [ ] **Step 5:** Commit: `feat(app): Ask IPMAPP`.

### Task 8: Review, acceptance and finish

- [ ] **Step 1:** Run a final whole-branch review with a fresh opus reviewer (`review-package`). Fix each critical and important finding with a test that fails first; record the minor ones in the ledger.
- [ ] **Step 2:** Scripted acceptance, `accept8.sql` plus the functions e2e run with the stub:
  - Asha is at the limit.
  - Sunil cannot read money through Ask.
  - A proposal saves in one transaction.
- [ ] **Step 3: Live check (needs the owner's key).** Ask the user for permission and an `ANTHROPIC_API_KEY` in `supabase/functions/.env.local` (git-ignored), never in chat logs or the repo. Then run each feature once on the acceptance data in the web app and record the results. If there is no key, record "live call not tried".
- [ ] **Step 4:** Do the following:
  - Web check at localhost:3000.
  - Build the MSIX and check its signature.
  - Write `docs/acceptance/stage-8.md`.
  - Copy the ledger to `.superpowers/ledgers/stage-8/`.
  - Run `npx supabase db reset`.
  - Update memory.
- [ ] **Step 5:** Run superpowers:finishing-a-development-branch. Ask before merging into `main`, and never push.
