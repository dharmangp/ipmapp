# IPMAPP Stage 3 (Materials and FF&E) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Firms can do the following on every platform:
- run material requests from indent through approval, buying, rider delivery with photos, bill and verification
- see stock that is computed from deliveries, transfers and adjustments (never typed in), per project site and per store
- move stock between locations, get low-stock flags and keep a stock watchlist
- keep a catalogue (with Excel import and duplicate merge)
- run a room-by-room FF&E schedule that can order items in one step and is updated by deliveries

**Architecture:**
- Same model as Stages 1–2: every table is firm-scoped, reads go through RLS, writes go through `security definer` RPCs.
- A *location* is either a project site (`project_id`) or a firm store (`store_id`). Exactly one is set, on requests, stock movements, thresholds and transfers.
- Stock is the sum of signed `stock_movements`, so no stock quantity is ever stored.
- Request status changes happen only through one RPC per transition. Each RPC checks the current status, so a stale screen gets `invalid_state` and nothing happens twice.

**Tech Stack:**
- Stage 1–2 stack, plus `excel` (read and write `.xlsx`, pure Dart) and `pdf` (FF&E schedule PDF).
- Files are saved with `FilePicker.saveFile`.

**Spec:** `docs/superpowers/specs/2026-11-29-ipmapp-design.md` §6.5 (materials and stock) and §6.19 (FF&E schedule). Workflow detail is in `IPMAPP-study.md` §3.1. The Global Constraints of the Stage 1 and Stage 2 plans still apply.

**Branch:** `stage-3-materials`, cut from `main` (which already has Stages 1–2).

## Global Constraints

- Everything in the Stage 1 and Stage 2 Global Constraints applies:
  - RLS on every table
  - functions private unless granted to `authenticated`
  - write RPCs call `assert_firm_writable`
  - money in `bigint` paise
  - every UI string in `app_en.arb`
- **Quantities** are `numeric(12,3)`, so they can be decimal (8.2 T of TMT bar). Units are free text from the catalogue item (`bag`, `kg`, `box`, `nos`, `sqft`, `m`, `l`).
- **Request numbers** are per firm and shown as `MR-0042`; transfer numbers as `TR-0007`.
- **New permission keys** go into `permission_catalog` with these default roles. Admin always holds all of them.

  | Key | Description | Default roles |
  |---|---|---|
  | `materials.request` | Raise material requests | `{project_manager, designer, purchase_manager, site_engineer}` |
  | `materials.photo_request` | Send a photo material request | `{labour, contractor}` |
  | `materials.buy` | Buy, assign riders and vendors, record bills | `{purchase_manager}` |
  | `stock.adjust` | Adjust stock, set thresholds | `{purchase_manager}` |
  | `catalog.manage` | Edit the item catalogue and vendors | `{purchase_manager}` |
  | `ffe.manage` | Edit the FF&E schedule | `{project_manager, designer}` |

  The existing `approvals.approve` key (admin and project manager) approves requests.
- **Urgency:** `jet` = "Jet (1 hour)", `turbo` = "Turbo (4 hours)", `normal` = "Normal (about a day)".
- **Request statuses** and their display words, from spec §6.5:

  | `draft` | `pending_approval` | `approved` | `waiting_delivery` | `picked_up` | `delivered_bill_pending` | `delivered_bill_uploaded` | `verified` | `rejected` | `cancelled` |
  |---|---|---|---|---|---|---|---|---|---|
  | Draft | Pending Approval | Approved | Waiting Delivery | Picked Up | Delivered – Bill Pending | Delivered – Bill Uploaded | Verified | Rejected | Cancelled |

- **New error codes**, each with an arb message:
  - `insufficient_stock`: "Not enough stock at {location} for that."
  - `invalid_state`: "This request has moved on. Refresh and try again."
- **Request file storage path:** `{firm_id}/materials/{request_id}/{uuid}.{ext}` in the existing `project-files` bucket. Policies follow the request's visibility.
- **New routes:**
  - `/materials` (hub with tabs: requests, approvals, stock, catalogue, stores and vendors)
  - `/materials/requests/new?project=…&store=…&activity=…&ffe=…`
  - `/materials/requests/:id`
  - The "Materials" navigation destination sits after Projects.
- **Project detail** gets two new tabs after Plan: `materials` (requests and site stock for this project) and `ffe`.

## Calls made in this plan (the owner can override)

- **Vendors** start as a minimal list here (name, phone, GSTIN) so purchases can name a vendor. The full vendor master (credit days, ledger, PO/GRN) comes in Stage 5.
- **Voice notes** on requests come with the Stage 8 AI material request. Stage 3 requests carry photos and remarks.
- **Low-stock alerts** appear in the app (a flag on the Stock page and a "Stock watch" card on Home). Push notifications follow once Firebase (O4) is set up, in Stage 6.
- **Payments:** "payment marked advance or credit" is recorded on the request. The actual payable is created in Stage 5.
- **FF&E ↔ client approval items** (spec §6.18) link up in Stage 7. FF&E has no approval link field yet.
- **Sharing the FF&E schedule to the client portal** comes with the client portal in Stage 7. Stage 3 gives the Excel export and PDF, which can be sent by hand.
- **Verified requests are read-only for everyone** in the RPCs, admins included. Spec §6.5 makes the record admin-only after verification; here an admin corrects stock through `adjust_stock` with a reason, so every change leaves an audited movement instead of rewriting a delivery.
- **FF&E ordering** creates a material request only for lines with supply mode **Bought** and status **Approved**. In-house (carpentry) lines are built from raw materials that are ordered separately. Client-supplied lines are tracked only.
- **"Rate approved or wrong"** is a per-line flag the approver sets. A line marked wrong still allows approval, because the purchase manager sorts it out. The flag shows on the line.

## Review Focus

1. **A delivery recorded twice** (double tap, two devices) or a part delivery (50 bags ordered, 30 arrive). Expected: stock goes up by exactly 30, exactly one new draft for 20 bags is created, and the second "delivered" is refused with `invalid_state`. Test: Task 3.
2. **Moving or adjusting more stock than exists.** A transfer pickup of 40 bags from a site holding 25 is refused with `insufficient_stock`, and stock never goes negative from a transfer. An adjustment needs a reason. Test: Task 4.
3. **Changing a verified request.** A delivered quantity, its lines or its status can't be edited by anyone; the RPCs refuse with `invalid_state`. Corrections go through a stock adjustment with a reason. Test: Task 3.
4. **Merging duplicate catalogue items.** Request lines, stock movements, thresholds, watchlist entries and FF&E links move to the kept item, so site stock totals are unchanged by the merge. Test: Task 2.
5. **Visibility.** A site engineer who isn't on a project can't see its requests or site stock. Labour can't see store stock. Another firm sees nothing, including request photos in Storage. Test: Task 1.

---

## File Structure

```
supabase/migrations/
  20261203000001_materials_schema.sql   # enums, tables, helpers, RLS, permission keys, storage policy
  20261203000002_catalog_vendors_stores.sql
  20261203000003_material_requests.sql  # lifecycle, numbering, recent orders, files
  20261203000004_stock.sql              # levels, timeline, adjust, transfers, thresholds, watch, most-ordered
  20261203000005_ffe.sql                # FF&E items, import, status, order, summary
supabase/tests/database/
  016_materials_rls  017_catalog  018_material_requests  019_stock  020_ffe   (.test.sql)
app/lib/core/money/quantity.dart                    # formatQty
app/lib/core/import/xlsx_import.dart                # read sheets/rows, header guessing, saved mappings
app/lib/core/import/column_mapping_page.dart        # reusable mapping UI (FF&E now, BOQ in Stage 7)
app/lib/features/materials/
  models/ catalog.dart request.dart stock.dart
  data/   materials_repository.dart
  state/  materials_providers.dart
  ui/     materials_hub_page.dart request_list.dart request_edit_page.dart request_detail_page.dart
          stock_tab.dart catalogue_tab.dart stores_vendors_tab.dart
app/lib/features/ffe/
  models/ ffe_item.dart   data/ ffe_repository.dart   logic/ ffe_export.dart (xlsx + pdf)
  ui/     ffe_tab.dart ffe_item_sheet.dart
app/lib/features/projects/ui/tabs/project_materials_tab.dart
app/test/... mirrors, app/test/helpers/fake_materials_repository.dart, fake_ffe_repository.dart
```

---

### Task 0: Branch and ledger

- [ ] **Step 1: Create the branch.** Run `git checkout -b stage-3-materials main`.
- [ ] **Step 2: Start the ledger.** Run `sdd-workspace` on this plan to create its progress ledger.
- [ ] **Step 3: Check the starting point.** Run `npx supabase db reset && npx supabase test db` and `cd app; flutter test`. Expected: PASS (250 / 101).

---

### Task 1: Materials schema, visibility, RLS, storage

**Files:**
- Create: `20261203000001_materials_schema.sql`
- Test: `016_materials_rls.test.sql`

**Interfaces.**

Enums:

| Enum | Values |
|---|---|
| `material_request_status` | the 10 values above |
| `request_urgency` | `jet, turbo, normal` |
| `request_kind` | `standard, photo` |
| `line_rate_status` | `pending, approved, wrong` |
| `bill_type` | `gst, non_gst, none` |
| `payment_mode` | `advance, credit` |
| `stock_move_kind` | `delivery, transfer_out, transfer_in, adjustment, disposal, return_in` |
| `transfer_status` | `requested, picked_up, received, cancelled` |
| `ffe_category` | `furniture, fixture, finish, appliance, soft_furnishing, lighting, sanitaryware` |
| `ffe_supply_mode` | `in_house, bought, client_supplied` |
| `ffe_status` | `specified, awaiting_approval, approved, ordered, delivered, installed` |
| `request_file_kind` | `photo, delivery_photo, bill` |

Tables. All have an `id uuid pk` and `firm_id`. *Location* means `project_id uuid null → projects` plus `store_id uuid null → stores`, with `check (num_nonnulls(project_id, store_id) = 1)`.

| Table | Columns |
|---|---|
| `stores` | `name 2..120`, `address`, `lat`, `lng`, `geofence_m int default 70`, `active bool default true`, `created_at` |
| `vendors` | `name 2..120`, `phone`, `gstin` (checked with `is_valid_gstin` when set), `created_at`; unique `(firm_id, lower(name))` |
| `catalog_items` | `code text`, `name 1..200`, `brand`, `size`, `colour`, `unit text not null`, `category`, `default_rate_paise bigint`, `active bool default true`, `merged_into uuid null → catalog_items`, `created_at`; unique index on `(firm_id, lower(name), lower(coalesce(brand,'')), lower(coalesce(size,'')), lower(unit)) where active` |
| `material_requests` | `number int`, *location*, `kind`, `status default 'draft'`, `urgency default 'normal'`, `activity_id null → activities`, `remarks`, `delivery_location text`, `requested_by`, `submitted_at`, `approved_by`, `approved_at`, `rejection_reason`, `rider_id`, `picked_up_at`, `delivered_at`, `bill_type`, `payment_mode`, `verified_by`, `verified_at`, `parent_request_id null → material_requests`, `created_at`, `updated_at`; unique `(firm_id, number)` |
| `material_request_lines` | `request_id → cascade`, `position int`, `item_id → catalog_items`, `qty numeric(12,3) check > 0`, `rate_paise bigint check >= 0`, `rate_status default 'pending'`, `vendor_id null`, `issued_to null`, `delivered_qty numeric(12,3) null check >= 0`, `unavailable bool default false`, `ffe_item_id null → ffe_items on delete set null` |
| `material_request_files` | `request_id`, `kind request_file_kind`, `path unique`, `name`, `mime`, `size_bytes`, `uploaded_by`, `created_at` |
| `stock_movements` | `item_id`, *location*, `qty numeric(12,3) check <> 0` (signed), `kind`, `request_id null`, `transfer_id null`, `reason text`, `created_by`, `created_at`; index `(firm_id, item_id, project_id, store_id)` |
| `stock_transfers` | `number int`, `from_project_id`, `from_store_id`, `to_project_id`, `to_store_id` (one of each pair is set, and from ≠ to), `status default 'requested'`, `rider_id`, `notes`, `created_by`, `created_at`, `picked_up_at`, `received_at` |
| `stock_transfer_lines` | `transfer_id → cascade`, `item_id`, `qty numeric(12,3) > 0` |
| `stock_thresholds` | *location*, `item_id`, `min_qty numeric(12,3) >= 0`; unique `(item_id, project_id, store_id)` with nulls not distinct |
| `stock_watch` | `user_id`, `item_id`; primary key `(user_id, item_id)` |
| `ffe_items` | `project_id`, `room text`, `name 1..200`, `category`, `size`, `material`, `finish`, `colour_code`, `brand`, `model`, `qty numeric(12,3) > 0 default 1`, `unit default 'nos'`, `image_path`, `supply_mode default 'bought'`, `vendor_id null`, `budget_rate_paise`, `actual_rate_paise`, `status default 'specified'`, `notes`, `position int`, `created_at`, `updated_at` |
| `ffe_item_activities` | `ffe_item_id`, `activity_id`, `project_id`; primary key `(ffe_item_id, activity_id)` |

Helpers (`stable security definer`):
- `can_view_location(p_project_id uuid, p_store_id uuid) returns boolean`. Granted.
  - A project location: `can_view_project(p_project_id)`.
  - A store location: `has_role(store firm, core_roles())` or platform admin.
- `can_view_request(p_request_id uuid) returns boolean`. Granted.
  - `can_view_location(...)`, or `requested_by = auth.uid()`, or `rider_id = auth.uid()`, and in every case an active firm member.
- `location_firm(p_project_id uuid, p_store_id uuid) returns uuid`. Internal.

Read policies:

| Table | Policy |
|---|---|
| `stores`, `vendors`, `catalog_items` | `is_firm_member(firm_id)` |
| `material_requests` | `can_view_request(id)` |
| Lines and files | `can_view_request(request_id)` |
| `stock_movements`, `stock_thresholds` | `can_view_location(project_id, store_id)` |
| `stock_transfers` and its lines | can view either end |
| `stock_watch` | `user_id = auth.uid()` |
| `ffe_items`, `ffe_item_activities` | `can_view_project(project_id)` |

Audit triggers go on `material_requests`, `material_request_lines`, `stock_movements`, `stock_transfers` and `ffe_items`.

Storage: extend `can_access_project_file(name, access)` so a path `{firm}/materials/{request}/…` checks:
- `read`: `can_view_request`
- `write`: `can_view_request` plus a writable firm
- `manage`: `has_permission(firm, 'materials.buy')`

Permission keys are inserted as listed in Global Constraints.

- [ ] **Step 1: Write the failing test** `016_materials_rls.test.sql`. Setup: firm F with admin A, purchase manager PU, site engineer SE1 (on P1), site engineer SE2 (no project) and labour L; firm G with admin B. Rows go in as postgres: store S, item I, a request and stock movement at P1, a request and movement at S, an FF&E item at P1, and a request file object in `storage.objects` at `F/materials/<req>/x.jpg`. Assertions:
  - A and PU see both requests and both movements.
  - SE1 sees the P1 request, P1 stock and the P1 FF&E item. SE1 also sees the S request, because site engineers hold a core role and store locations are visible to core roles.
  - **Review Focus #5:**
    - SE2 sees no P1 rows: requests, movements, FF&E, files.
    - L sees no store movements and no store request.
    - B sees nothing of F.
    - SE2 reading the P1 request's storage object gets 0 rows.
  - L sees their own photo request (`requested_by = L`) at P1 even without being a project member.
  - Every new table has RLS (guard 001 stays green). `location_firm` is not executable by authenticated.
- [ ] **Step 2: Run** `npx supabase test db supabase/tests/database/016_materials_rls.test.sql`. Expected: FAIL.
- [ ] **Step 3: Write the migration.**
- [ ] **Step 4: Run** `npx supabase db reset && npx supabase test db`. Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): materials, stock and FF&E schema with location visibility`.

---

### Task 2: Catalogue, vendors, stores

**Files:**
- Create: `20261203000002_catalog_vendors_stores.sql`
- Test: `017_catalog.test.sql`

**Interfaces.** All granted. Callers need `catalog.manage` unless noted.
- `upsert_catalog_item(p_firm_id uuid, p_item jsonb) returns uuid`
  - Keys: `id?, code, name, brand, size, colour, unit, category, default_rate_paise`.
  - Name and unit are required (otherwise `invalid_input`). A duplicate active item (same name, brand, size and unit) raises `invalid_input`.
- `import_catalog_items(p_firm_id uuid, p_rows jsonb) returns int`
  - Takes an array of item objects. Existing duplicates are skipped, not errors. Returns the number inserted.
- `merge_catalog_items(p_keep_id uuid, p_merge_ids uuid[]) returns void`
  - Requires the same firm, and a `p_keep_id` that is not in the list.
  - Repoints `item_id` in `material_request_lines`, `stock_movements` and `stock_transfer_lines` to the kept item.
  - Merges `stock_thresholds`, keeping the larger `min_qty` on conflict, and `stock_watch`, skipping duplicates.
  - Sets the merged items to `active = false, merged_into = p_keep_id`.
- `upsert_vendor(p_firm_id uuid, p_vendor jsonb) returns uuid`. Keys: `id?, name, phone, gstin`. Phone and GSTIN are normalised. Requires `materials.buy` or `catalog.manage`.
- `upsert_store(p_firm_id uuid, p_store jsonb) returns uuid`. Keys: `id?, name, address, lat, lng, geofence_m, active`. Admin only.

- [ ] **Step 1: Write the failing tests:**
  - Duplicate rules:
    - `upsert_catalog_item` "Cement OPC 53, UltraTech, 50kg, bag" returns an id.
    - The same item again throws `invalid_input`.
    - The same name with brand "ACC" is allowed.
  - Import: `import_catalog_items` of 3 rows, one a duplicate, returns 2.
  - Rights: a site engineer calling `upsert_catalog_item` throws `not_authorized`.
  - **Review Focus #4** (merge keeps stock):
    - Item X has +50 at P1 and item Y has +30 at P1. Y has a threshold of 20 and is on someone's watchlist.
    - After `merge_catalog_items(X, {Y})`:
      - the sum of movements for X at P1 is 80
      - Y has `active = false` and `merged_into = X`
      - the threshold now belongs to X
      - the watch entry now points to X
      - no line still references Y
  - Vendors: `upsert_vendor` with GSTIN `'27aapfu0939f1zv'` stores it upper-case. A bad GSTIN throws `invalid_gstin`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration.**
- [ ] **Step 4: Run the full DB suite.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): catalogue with import and merge, vendors, stores`.

---

### Task 3: Material request lifecycle

**Files:**
- Create: `20261203000003_material_requests.sql`
- Test: `018_material_requests.test.sql`

**Interfaces.** All granted. Every transition locks the request row (`for update`), checks the allowed "from" statuses (otherwise `invalid_state`), calls `assert_firm_writable`, and sets `updated_at`.

| RPC | From | To | Who |
|---|---|---|---|
| `create_material_request(p_firm_id uuid, p_location jsonb, p_kind request_kind, p_urgency request_urgency, p_lines jsonb, p_remarks text, p_activity_id uuid default null) returns uuid` | – | `draft` | `materials.request` (standard) or `materials.photo_request` (photo), and able to view the location (or a project member, for photo requests) |
| `update_request_draft(p_request_id uuid, p_urgency, p_lines jsonb, p_remarks text) returns void` | `draft` (requester or `materials.request`); `pending_approval` (holder of `approvals.approve`) | same | as noted |
| `submit_request(p_request_id uuid)` | `draft` | `pending_approval` | requester; standard requests need at least 1 line |
| `approve_request(p_request_id uuid, p_rate_marks jsonb default '{}')` | `pending_approval` | `approved` | `approvals.approve`; needs at least 1 line (photo requests get lines through `update_request_draft` first) |
| `reject_request(p_request_id uuid, p_reason text)` | `pending_approval` | `rejected` | `approvals.approve`; reason required |
| `assign_purchase(p_request_id uuid, p_rider_id uuid, p_line_vendors jsonb default '{}')` | `approved` | `waiting_delivery` | `materials.buy`; the rider must be an active firm member |
| `mark_picked_up(p_request_id uuid)` | `waiting_delivery` | `picked_up` | the rider or `materials.buy` |
| `record_delivery(p_request_id uuid, p_lines jsonb) returns uuid` | `approved` (bought and received), `waiting_delivery`, `picked_up` | `delivered_bill_pending` | the rider or `materials.buy` |
| `record_bill(p_request_id uuid, p_bill_type bill_type, p_payment_mode payment_mode)` | `delivered_bill_pending` | `delivered_bill_uploaded` | the rider or `materials.buy` |
| `verify_request(p_request_id uuid)` | `delivered_bill_pending`, `delivered_bill_uploaded` | `verified` | the requester, a project manager of the location, or `approvals.approve` |
| `cancel_request(p_request_id uuid)` | `draft`, `pending_approval` (requester or approver); `approved`, `waiting_delivery` (`materials.buy`) | `cancelled` | as noted |

Field formats:
- `p_location` is `{"project_id": …}` or `{"store_id": …}`.
- `p_lines` (create and update) is `[{item_id, qty, rate_paise, issued_to?}]`. An item must be active and in the firm.
- `p_rate_marks` maps line id to `approved` or `wrong`. Unmarked lines become `approved`.
- `p_line_vendors` maps line id to vendor id.
- `record_delivery`'s `p_lines` maps line id to `{delivered_qty, unavailable}`.

Request numbers come from `max(number)+1` per firm, taken under `for update` of the firm row.

`record_delivery` does the following and returns the balance request's id, or null:
1. Sets `delivered_qty` and `unavailable` on each line, and `delivered_at`.
2. Inserts one `stock_movements` row per line with `delivered_qty > 0` (kind `delivery`, at the request's location).
3. Collects lines where `unavailable`, or where `delivered_qty < qty`, into **one** new `draft` request with `parent_request_id` set and the balance quantities. Same location, urgency and requester; rate is kept and `ffe_item_id` is kept.
4. For every line with an `ffe_item_id` whose `delivered_qty >= qty`, sets the FF&E item's status to `delivered`.

`verified` is final for everyone, admins included:
- `update_request_draft`, `record_delivery`, `record_bill` and `cancel_request` all refuse from `verified` with `invalid_state`.
- Admins correct only through a stock adjustment (Task 4), which leaves an audited trail.

Other functions:
- `register_request_file(p_request_id uuid, p_path text, p_name text, p_mime text, p_size_bytes bigint, p_kind request_file_kind) returns uuid`. The path must start with `{firm}/materials/{request}/`. Allowed for anyone who can view the request and whose firm allows writes. A free-role writer can only register files on their own photo request.
- `recent_item_orders(p_location jsonb, p_item_ids uuid[]) returns table(item_id uuid, recent_count int, last_rate_paise bigint, last_vendor text, last_ordered_at timestamptz)`.
  - `recent_count` counts lines on non-cancelled, non-rejected requests at the **same location** in the last 14 days.
  - `last_rate_paise` and `last_vendor` come from the most recent line for the item at **any** location in the firm.
- `list_material_requests(p_firm_id uuid, p_filter text) returns table(id, number, status, kind, urgency, project_id, project_name, store_id, store_name, requested_by_name, line_count int, total_paise bigint, created_at, updated_at, waiting_days int)`.
  - `p_filter` values: `mine`, `to_approve` (pending, where the caller can approve), `to_buy` (approved or waiting delivery, with `materials.buy`), `deliveries` (the caller is the rider, in waiting delivery or picked up), `all`.
  - Returns only visible rows.
- `get_material_request(p_request_id uuid) returns jsonb`. The row, plus lines (with item name, unit, vendor name), files, and `can` flags: `edit, submit, approve, buy, pickup, deliver, bill, verify, cancel`, computed for the caller.

- [ ] **Step 1: Write the failing tests** (`018_material_requests.test.sql`). Firm F has an admin, PM, purchase manager PU, site engineer SE (on P1) and rider R; there are items Cement (bag) and TMT (kg).
  - SE creates a draft with Cement 50 @ ₹420 and TMT 200 @ ₹68:
    - number 1
    - status `draft`
    - `get_material_request` reports `can.submit` true for SE
  - Submit → `pending_approval`. PM approves, marking the TMT line `wrong` → `approved`; the TMT line's `rate_status` is `wrong`.
  - `submit_request` called again throws `invalid_state`.
  - `reject_request` without a reason (on another pending request) throws `invalid_input`.
  - PU calls `assign_purchase` with rider R → `waiting_delivery`. R calls `mark_picked_up` → `picked_up`.
  - **Review Focus #1:**
    - R records a delivery of Cement 30 and TMT `unavailable`:
      - status becomes `delivered_bill_pending`
      - stock of Cement at P1 is 30
      - stock of TMT at P1 is 0
      - exactly one new draft exists, with `parent_request_id` set, holding Cement 20 and TMT 200
    - A second `record_delivery` throws `invalid_state`. Stock of Cement is still 30, and the count of child drafts is still 1.
  - `record_bill('gst','credit')` → `delivered_bill_uploaded`. SE verifies → `verified`.
  - **Review Focus #3:** after verification, PU calling `record_delivery`, `update_request_draft` or `cancel_request` throws `invalid_state`; SE and the admin calling `update_request_draft` also throw `invalid_state`.
  - `recent_item_orders(P1, {Cement})` returns `recent_count` 2 (the original plus the balance draft) and `last_rate_paise` 42000.
  - Photo requests:
    - A labour member of P1 creates a photo request with no lines and submits it; that works.
    - PM approving it while it has no lines throws `invalid_input`.
    - PM runs `update_request_draft` with lines, then approves; that works.
  - `list_material_requests(F,'to_approve')` as PM returns only pending requests. As SE it returns 0.
  - `register_request_file` with a path under a different request throws `invalid_input`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration.**
- [ ] **Step 4: Run the full DB suite.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): material request lifecycle, part deliveries, recent orders`.

---

### Task 4: Stock, transfers, thresholds, watchlist

**Files:**
- Create: `20261203000004_stock.sql`
- Test: `019_stock.test.sql`

**Interfaces.** All granted.
- `stock_levels(p_location jsonb) returns table(item_id uuid, name text, unit text, qty numeric, min_qty numeric, low boolean)`.
  - Only items with movements or a threshold at the location. `low` means `min_qty is not null and qty < min_qty`.
  - Requires `can_view_location`.
- `item_timeline(p_item_id uuid, p_location jsonb) returns table(at timestamptz, kind stock_move_kind, qty numeric, balance numeric, reason text, ref text, by_name text)`.
  - Newest first. `balance` is the running total after each movement. `ref` is `MR-0042` or `TR-0007`.
- `adjust_stock(p_location jsonb, p_item_id uuid, p_kind stock_move_kind, p_qty numeric, p_reason text) returns uuid`.
  - Requires `stock.adjust`.
  - `p_kind` must be one of `adjustment` (signed `p_qty`), `disposal` (positive input, stored negative) or `return_in` (positive).
  - The reason is required (`invalid_input`).
  - A disposal or negative adjustment larger than current stock raises `insufficient_stock`.
- `create_transfer(p_firm_id uuid, p_from jsonb, p_to jsonb, p_lines jsonb, p_notes text) returns uuid`.
  - Requires `materials.request` or `stock.adjust`, and the caller must be able to view both ends. From and to must differ.
- `pickup_transfer(p_transfer_id uuid, p_rider_id uuid default null) returns void`.
  - `requested` → `picked_up`. Checks stock at the from-location for every line (`insufficient_stock`), then inserts `transfer_out` movements.
- `receive_transfer(p_transfer_id uuid) returns void`.
  - `picked_up` → `received`. Inserts `transfer_in` movements. Allowed for anyone who can view the to-location.
- `cancel_transfer(p_transfer_id uuid) returns void`. Only from `requested`.
- `set_stock_threshold(p_location jsonb, p_item_id uuid, p_min_qty numeric) returns void`. Requires `stock.adjust`. A null `p_min_qty` removes the threshold.
- `set_stock_watch(p_item_id uuid, p_watch boolean) returns void`. Any firm member.
- `my_stock_watch(p_firm_id uuid) returns table(item_id, name, unit, location_name text, project_id, store_id, qty numeric, low boolean)`. Only visible locations.
- `low_stock(p_firm_id uuid) returns table(item_id, name, unit, location_name, project_id, store_id, qty, min_qty)`. Only visible locations.
- `most_ordered_items(p_firm_id uuid, p_days int default 90) returns table(item_id, name, unit, order_count int)`. Top 10.
- `list_transfers(p_firm_id uuid) returns table(id, number, status, from_name, to_name, line_count, created_at)`. Visible rows only.

- [ ] **Step 1: Write the failing tests:**
  - Seed: deliver Cement 25 at P1, via a direct `stock_movements` insert as postgres.
  - `stock_levels(P1)` shows Cement 25. After `set_stock_threshold(P1, Cement, 30)` it shows `low` = true. After `adjust_stock(P1, Cement, 'adjustment', 10, 'Recount')` it shows 35 and `low` false.
  - `adjust_stock` with an empty reason throws `invalid_input`.
  - A site engineer calling `adjust_stock` throws `not_authorized`.
  - **Review Focus #2:**
    - Transfer P1 → store S of 40 bags while P1 holds 35: `pickup_transfer` throws `insufficient_stock`, and stock at P1 is still 35.
    - Transfer 20: pickup leaves P1 at 15 and S at 0 (in transit). Receive leaves S at 20.
    - A disposal of 50 at P1 throws `insufficient_stock`.
  - `item_timeline(Cement, P1)`, newest first: kinds `transfer_out`, `adjustment`, `delivery`, with balances 15, 35, 25.
  - Watchlist and low stock:
    - Watch Cement as the admin. `my_stock_watch` returns P1 15 and S 20.
    - `low_stock` lists Cement at P1 (15 < 30).
  - Seed (as postgres) 3 requests with a Cement line and 1 with a TMT line, all today. `most_ordered_items(F)` returns Cement first with `order_count` 3, then TMT with 1.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration.**
- [ ] **Step 4: Run the full DB suite.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): computed stock, transfers, thresholds, watchlist`.

---

### Task 5: FF&E schedule

**Files:**
- Create: `20261203000005_ffe.sql`
- Test: `020_ffe.test.sql`

**Interfaces.** All granted. Editing requires `ffe.manage` (or `can_manage_project`) and that the caller can view the project.
- `upsert_ffe_item(p_project_id uuid, p_item jsonb) returns uuid`
  - Keys: `id?, room, name, category, size, material, finish, colour_code, brand, model, qty, unit, image_path, supply_mode, vendor_id, budget_rate_paise, actual_rate_paise, notes, activity_ids`.
  - Activity ids must belong to the project.
- `delete_ffe_item(p_item_id uuid) returns void`. Refused once the status is `ordered` or later (`invalid_state`).
- `set_ffe_status(p_item_id uuid, p_status ffe_status) returns void`.
  - Manual moves are allowed between `specified`, `awaiting_approval` and `approved`, and from `delivered` to `installed`.
  - `ordered` and `delivered` are set only by the system: ordering and deliveries.
- `import_ffe_items(p_project_id uuid, p_rows jsonb) returns int`. Inserts rows with status `specified`. An unknown category becomes `furniture`.
- `order_ffe_items(p_item_ids uuid[], p_urgency request_urgency default 'normal') returns uuid`.
  - Every item must be in one project, with `supply_mode = 'bought'` and `status = 'approved'` (otherwise `invalid_state`).
  - For each item it finds or creates a catalogue item: matched on name, brand, size and unit; created with a code like `FFE-` plus 4 characters of the id.
  - Creates one **draft** material request at the project, with lines `qty`, `rate = coalesce(budget_rate_paise, 0)` and `ffe_item_id` set.
  - Sets the items to `ordered` and returns the request id.
  - Requires `materials.request` and `ffe.manage`.
- `ffe_summary(p_project_id uuid) returns table(room text, category ffe_category, items int, budget_paise bigint, actual_paise bigint)`.
  - `budget = sum(qty × budget_rate)`. `actual = sum(qty × actual_rate)`, falling back to the delivered request line's rate when `actual_rate_paise` is null.

- [ ] **Step 1: Write the failing tests:**
  - A designer on P1 adds "Sofa 3-seater" (Living, furniture, bought, budget ₹45,000) and "Wardrobe shutters" (Master Bedroom, furniture, **in_house**).
  - `order_ffe_items({sofa})` while the sofa is still `specified` throws `invalid_state`.
  - Set the sofa to `approved`, then order it:
    - a draft request exists with 1 line, rate 4500000 and `ffe_item_id` = sofa
    - the sofa is `ordered`
    - a catalogue item "Sofa 3-seater" exists
  - `order_ffe_items({wardrobe})` throws `invalid_state`, because it is in-house.
  - Run the request through the lifecycle with a full delivery: the sofa becomes `delivered`. `set_ffe_status(sofa, 'installed')` then succeeds.
  - `delete_ffe_item(sofa)` throws `invalid_state`.
  - `ffe_summary(P1)` for the Living room shows 1 item with budget 4500000.
  - `import_ffe_items` of 2 rows returns 2, with status `specified`.
  - A site engineer (who lacks `ffe.manage`) calling `upsert_ffe_item` throws `not_authorized`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the migration.**
- [ ] **Step 4: Run the full DB suite.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(db): FF&E schedule with one-step ordering and delivery updates`.

---

### Task 6: App models, quantity format, repositories

**Files:**
- Create: `core/money/quantity.dart`, `features/materials/models/*.dart`, `features/materials/data/materials_repository.dart`, `features/materials/state/materials_providers.dart`, `features/ffe/models/ffe_item.dart`, `features/ffe/data/ffe_repository.dart`, `test/helpers/fake_materials_repository.dart`, `test/helpers/fake_ffe_repository.dart`
- Modify: `app_error.dart` and arb (the 2 new codes), `project_detail_page.dart` (`ProjectTab` gets `materials` and `ffe` after `plan`)
- Test: `test/core/money/quantity_test.dart`, `test/features/materials/models_test.dart`, `test/features/ffe/models_test.dart`

**Interfaces:**
- `String formatQty(num qty, String unit)`. Up to 3 decimals with trailing zeros trimmed, Indian grouping, then the unit: `formatQty(8.2,'T') == '8.2 T'`, `formatQty(1250,'bag') == '1,250 bag'`.
- Enums mirroring the DB enums, each with `.db` and `fromDb`: `RequestStatus`, `RequestUrgency`, `RequestKind`, `LineRateStatus`, `BillType`, `PaymentMode`, `StockMoveKind`, `TransferStatus`, `FfeCategory`, `FfeSupplyMode`, `FfeStatus`.
- `class StockLocation { String? projectId; String? storeId; Map<String,String> toJson(); String key; }`. Exactly one of the two is set.
- Models, each with a `fromJson` that matches the RPC shapes in Tasks 2–5:
  - `CatalogItem`, `Vendor`, `Store`
  - `MaterialRequestSummary`
  - `MaterialRequest { …, lines: List<RequestLine>, files: List<RequestFile>, can: RequestRights }`
  - `RequestLine`, `RecentOrder`, `StockLevel`, `TimelineEntry`, `TransferSummary`, `WatchItem`, `LowStockItem`
  - `FfeItem`, `FfeSummaryRow`
- `RequestRights` has bools: `edit, submit, approve, buy, pickup, deliver, bill, verify, cancel`.
- `abstract interface class MaterialsRepository`, with one method per granted RPC in Tasks 2–4, named as the RPC in lower camel case (`list_material_requests` → `listMaterialRequests`, `recent_item_orders` → `recentItemOrders`, `get_material_request` → `getMaterialRequest`). The same rule names `FfeRepository`'s methods. Plus:
  - `listCatalog(firmId)`, `listVendors(firmId)`, `listStores(firmId)` (table selects)
  - `uploadRequestFile(firmId, requestId, bytes, name, mime, kind)`, which uploads to the materials path, registers the file, and removes the object on failure (the Stage 2 pattern)
- `abstract interface class FfeRepository` covering Task 5's RPCs plus `listFfe(projectId)`.
- Providers are families keyed by firm, project or request, following Stage 2's `projects_providers.dart`.

- [ ] **Step 1: Write the failing tests:**
  - `formatQty(8.2,'T') == '8.2 T'`, `formatQty(1250,'bag') == '1,250 bag'`, `formatQty(0.125,'kg') == '0.125 kg'`.
  - `MaterialRequest.fromJson` (a sample with 2 lines and `can.approve: true`) gives `number` 42, `displayNumber == 'MR-0042'`, the TMT line with `rateStatus == LineRateStatus.wrong` and `can.approve == true`.
  - `RequestStatus.deliveredBillPending.db == 'delivered_bill_pending'`.
  - `FfeItem.fromJson` reads the category, supply mode and budget.
  - `appErrorFrom(PostgrestException(message:'insufficient_stock'))` returns `insufficientStock`, and likewise for `invalid_state`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test` and `flutter analyze`. Expected: PASS and clean.
- [ ] **Step 5: Commit.** Message: `feat(app): materials and FF&E models and repositories`.

---

### Task 7: Excel import (reusable) and the catalogue

**Files:**
- Create: `core/import/xlsx_import.dart`, `core/import/column_mapping_page.dart`, `features/materials/ui/catalogue_tab.dart`
- Test: `test/core/import/xlsx_import_test.dart`, `test/features/materials/catalogue_tab_test.dart`

**Interfaces:**
- `class SheetData { String name; List<List<String>> rows; }`
- `List<SheetData> readXlsx(Uint8List bytes)`. Cells are trimmed strings; numbers are rendered without a trailing `.0`.
- `class TargetField { String key; String label; bool required; List<String> synonyms; }`
- `Map<String, int> guessMapping(List<String> header, List<TargetField> fields)`:
  - Case-insensitive match on the label or any synonym, also matching when the header contains the synonym.
  - Each column is used at most once. Unmatched fields are absent.
- `String headerSignature(List<String> header)`: lower-cased, trimmed headers joined with `|`.
- Saved mappings live in `SharedPreferencesAsync` under `import_mapping.<purpose>.<signature hash>`.
- `List<Map<String,String>> applyMapping(SheetData s, int headerRow, Map<String,int> mapping)`. Drops rows with every mapped cell empty.
- `ColumnMappingPage({required String purpose, required List<TargetField> fields, required Uint8List bytes, required void Function(List<Map<String,String>> rows) onDone})`:
  - Pick the sheet and header row (first 10 rows shown), choose a dropdown per field, see a preview of the first 5 mapped rows.
  - "Import n rows" stays disabled until every required field is mapped.
- **Catalogue tab:**
  - Search (name, code, brand, size, colour, unit, category), a list, and an add/edit sheet.
  - "Import from Excel" uses `ColumnMappingPage` with fields name\*, unit\*, code, brand, size, colour, category, rate (₹ → paise).
  - "Merge duplicates": pick the item to keep, tick the others, confirm.
  - Gated by `catalog.manage`.

- [ ] **Step 1: Write the failing tests:**
  - Build an `.xlsx` in the test with the `excel` package: header `Item Name | UOM | Brand | Rate`, rows `Cement OPC | bag | UltraTech | 420` and `TMT 12mm | kg |  | 68.5`.
  - `readXlsx` returns those rows.
  - `guessMapping` maps name→0, unit→1 (synonym `UOM`), brand→2, rate→3.
  - `applyMapping` gives 2 maps, the second with brand `''`.
  - `headerSignature(['Item Name','UOM']) == 'item name|uom'`.
  - Widget test of `ColumnMappingPage`: with `unit` unmapped, the import button is disabled; choosing column 1 enables it.
  - Widget test of the catalogue tab: merge with keep A and merge B calls `mergeCatalogItems('A', ['B'])`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Run `flutter pub add excel pdf`.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): Excel column-mapping import and catalogue`.

---

### Task 8: Create and edit a material request

**Files:**
- Create: `features/materials/ui/request_edit_page.dart`
- Modify: the Stage 2 activity editor and progress sheet (an "Order material" action that opens `/materials/requests/new?project=<id>&activity=<id>`), `app_router.dart`
- Test: `test/features/materials/request_edit_page_test.dart`

**Behaviour:**
- **Location:** a project (only visible projects) or a store, pre-filled from the query parameters.
- **Urgency:** a segmented choice of Jet, Turbo and Normal.
- **Delivery location** text and **remarks**.
- **Lines:** search the catalogue as you type. Each line has quantity (decimal), rate in ₹, and an optional "issued to" member.
- **Recent-order warning:** for every item with `recent_count > 0`, the line shows a warning: "Ordered {n} times here in the last 14 days · last {₹rate}/{unit} from {vendor}".
- **Photos:** up to 10, uploaded as `photo` files after the draft is saved.
- **Buttons:** "Save draft" and "Submit for approval" (save, then submit).
- **Photo requests:** users whose only permission is `materials.photo_request` see a simplified form: photo (required), quantity in words, and urgency.

- [ ] **Step 1: Write the failing tests:**
  - Choosing project P1, adding Cement with quantity "50" and rate "420", then "Submit" calls `createMaterialRequest(F, {project_id: P1}, standard, normal, [{item_id: cement, qty: 50, rate_paise: 42000}], …)` and then `submitRequest(newId)`.
  - With the fake's `recentItemOrders` returning Cement `recent_count` 2, last ₹420/bag from "Shree Traders", the line shows "Ordered 2 times here in the last 14 days · last ₹420/bag from Shree Traders".
  - Submit is disabled with no lines, and with a quantity of `0`.
  - A labour user (only `materials.photo_request`) sees the photo form. Submit is disabled until a photo is chosen (the picker is faked).
  - Opening the page with `?project=p1&activity=a14` sends `p_activity_id` `a14`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): material request form with recent-order warnings`.

---

### Task 9: Request detail, actions and lists

**Files:**
- Create: `features/materials/ui/request_detail_page.dart`, `features/materials/ui/request_list.dart`, `features/materials/ui/materials_hub_page.dart`
- Modify: `app_router.dart`, `app_shell.dart` (the Materials destination)
- Test: `test/features/materials/request_detail_page_test.dart`, `request_list_test.dart`

**Behaviour:**
- **Header:** the number, a status chip (exact words from Global Constraints), urgency, location, requester and dates. A status stepper shows Draft → … → Verified.
- **Lines:** item, quantity and unit, rate, total, a rate flag ("Rate marked wrong" in red), vendor, and delivered quantity once delivered.
- **Files:** photos and the bill.
- **Actions** appear only when `can.<x>` is true:
  - Submit
  - Approve: a sheet with a per-line Approved / Wrong toggle
  - Reject: a reason dialog with the reason required
  - Assign rider and vendors: a rider dropdown of firm members, plus a vendor per line with "+ New vendor"
  - Picked up: optional photo
  - Record delivery: a dialog with a delivered-quantity field per line (default the full quantity), an "Unavailable" switch and a delivery photo (required)
  - Record bill: bill type (GST / Non-GST / No bill) and payment (Advance / Credit). A bill photo is required unless "No bill".
  - Verify
  - Cancel: with confirmation
- After a delivery with a balance (`recordDelivery` returned an id), the page calls `getMaterialRequest` on that id for its number, and a snackbar reads "Balance of {n} lines saved as a new draft MR-{number}", with an action to open it.
- **`invalid_state`** shows its message and refreshes the page.
- **Materials hub:** tabs Requests, Approvals (only with `approvals.approve`), Stock, Catalogue, Stores & Vendors.
- **Request list:** filter chips Mine, To approve, To buy, My deliveries, All. Each row shows number, status, location, line count and total. A "Waiting 3 days" badge appears when `waiting_days >= 2` and the status is pending approval.

- [ ] **Step 1: Write the failing tests:**
  - A request in `pending_approval` with `can.approve`: approving with the TMT line toggled Wrong calls `approveRequest(id, {'l2':'wrong'})`.
  - `can.approve` false: no Approve button.
  - Record delivery: setting Cement to 30 of 50, marking TMT unavailable, adding a delivery photo (faked) and confirming calls `recordDelivery(id, {'l1': {'delivered_qty': 30, 'unavailable': false}, 'l2': {'delivered_qty': 0, 'unavailable': true}})`. With the fake returning balance id `r2`, and `getMaterialRequest('r2')` returning number 43, the snackbar reads "Balance of 2 lines saved as a new draft MR-0043".
  - Record bill with "No bill" enabled needs no photo and calls `recordBill(id, BillType.none, PaymentMode.credit)`.
  - A fake `invalidState` on verify shows "This request has moved on. Refresh and try again."
  - The list's "To approve" chip calls `listMaterialRequests(F, 'to_approve')`. A row with `waiting_days` 3 shows "Waiting 3 days".
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): request detail actions, approvals and request lists`.

---

### Task 10: Stock tab

**Files:**
- Create: `features/materials/ui/stock_tab.dart`
- Test: `test/features/materials/stock_tab_test.dart`

**Behaviour:**
- A location selector (visible projects and stores).
- A table or list of item, quantity (`formatQty`) and minimum, with a red "Low" flag and a watch star toggle.
- Tapping an item opens its timeline sheet (date, kind label, ± quantity, balance, reason, reference).
- Actions with `stock.adjust`:
  - "Adjust": kind (Correction / Disposal / Returned from job work), quantity, reason required. Disposal has reason presets "Dump", "Scrap dealer" and "Landfill" plus free text.
  - "Set minimum".
- "Transfer" (`materials.request` or `stock.adjust`): to-location and lines.
- Transfers list: a "Picked up" button (for the rider or `stock.adjust`) and a "Received" button (for viewers of the to-location).
- "Suggested": the 10 most-ordered items.

- [ ] **Step 1: Write the failing tests:**
  - With fake levels Cement 15 (minimum 30) and Sand 18: Cement shows "Low"; Sand doesn't.
  - Adjust with an empty reason keeps Save disabled. Correction +10 with "Recount" calls `adjustStock(loc, cement, StockMoveKind.adjustment, 10, 'Recount')`.
  - Pickup with a fake `insufficientStock` shows "Not enough stock at Sharma Residence for that."
  - Tapping the star calls `setStockWatch(cement, true)`.
  - The timeline sheet shows balances 15, 35 and 25 in order.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): stock levels, timeline, adjustments and transfers`.

---

### Task 11: FF&E tab, export and PDF

**Files:**
- Create: `features/ffe/ui/ffe_tab.dart`, `features/ffe/ui/ffe_item_sheet.dart`, `features/ffe/logic/ffe_export.dart`
- Test: `test/features/ffe/ffe_tab_test.dart`, `test/features/ffe/ffe_export_test.dart`

**Interfaces:**
- `Uint8List ffeToXlsx(List<FfeItem> items)`. One sheet "FF&E" with columns: Room, Item, Category, Size, Material, Finish, Colour/Shade, Brand, Model, Qty, Unit, Supply, Vendor, Budget rate, Actual rate, Status.
- `Future<Uint8List> ffeToPdf(String projectName, List<FfeItem> items, {String? room})`. A4 landscape, grouped by room, with budget totals per room and overall.

**Behaviour:**
- Items grouped by room, with room headers showing "{n} items · Budget ₹… · Actual ₹…".
- Filter chips by category and by status.
- Each card shows the image thumbnail, name, specification line, quantity, supply mode and a status chip.
- **Add/edit sheet:** all fields, including an image upload to `{firm}/projects/{project}/…` reusing the Stage 2 upload, and linked activities (multi-select).
- **Status actions:** Specified → Awaiting approval → Approved; Installed (from Delivered).
- **Select mode:** tick approved Bought items, then "Order selected", which calls `orderFfeItems` and then `MaterialsRepository.getMaterialRequest` on the returned id for its number. A snackbar reads "Draft MR-{n} created" with an open action.
- "Import from Excel" uses `ColumnMappingPage` with fields room\*, name\*, category, size, material, finish, colour/shade, brand, model, qty, unit, supply, budget rate.
- "Export Excel" and "PDF" (room or whole project) save with `FilePicker.saveFile`.
- **Summary card:** budget vs actual per room and per category, from `ffe_summary`.

- [ ] **Step 1: Write the failing tests:**
  - `ffeToXlsx` of 2 items read back with `readXlsx` gives the header row above and the sofa row with Qty `1` and Budget rate `45000`.
  - `ffeToPdf` returns bytes starting with `%PDF`.
  - In the tab, the "Living" header shows "1 item · Budget ₹45,000".
  - Select mode only offers checkboxes on approved Bought items. Ordering 1 calls `orderFfeItems(['f1'])`; with the fake returning `r3` and `getMaterialRequest('r3')` returning number 44, it shows "Draft MR-0044 created".
  - A user without `ffe.manage` has no "Add item" or "Import".
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): FF&E schedule tab with ordering, Excel and PDF`.

---

### Task 12: Stores, vendors, project materials tab, home cards

**Files:**
- Create: `features/materials/ui/stores_vendors_tab.dart`, `features/projects/ui/tabs/project_materials_tab.dart`
- Modify: `home_page.dart`, `project_tabs.dart`
- Test: `test/features/materials/stores_vendors_tab_test.dart`, `test/features/home/home_cards_test.dart`

**Behaviour:**
- **Stores** (admin edits): name, address, "Use my location" (the Stage 2 helper) and radius.
- **Vendors** (`materials.buy` or `catalog.manage` edits): name, phone and GSTIN, validated.
- **Project Materials tab:** this project's requests, using `list_material_requests` filtered client-side by project, plus site stock (the stock tab locked to this project) and a "New request" button.
- **Home:**
  - A "Stock watch" card from `my_stock_watch`, with low items first in red.
  - For approvers, a "{n} requests waiting for approval" card. If any request has waited 2 days or more, it adds "· oldest {d} days".
  - Both are hidden when empty.

- [ ] **Step 1: Write the failing tests:**
  - A vendor GSTIN `07AAACH7409R1ZZ` blocks Save with the GSTIN message.
  - Home with the fake watch Cement at P1 at 15 (low) shows a red "Cement · Sharma Residence · 15 bag".
  - The approvals card with 3 pending, the oldest waiting 4 days, reads "3 requests waiting for approval · oldest 4 days".
  - The project Materials tab lists only that project's requests.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** Message: `feat(app): stores, vendors, project materials tab, home stock and approval cards`.

---

### Task 13: Stage 3 acceptance (local)

**Files:**
- Create: `docs/acceptance/stage-3.md`

- [ ] **Step 1: Run the automated suites.** Run `npx supabase db reset && npx supabase test db` and `cd app; flutter analyze; flutter test`. Record the counts.
- [ ] **Step 2: Web run** with local seed users (admin, PM, purchase manager, site engineer, rider):
  1. Import a 10-row catalogue `.xlsx` through column mapping.
  2. The site engineer raises MR-0001 (Cement 50, TMT 200) for Sharma Residence. The recent-order warning appears on a second request.
  3. The PM approves with TMT marked Wrong. The purchase manager assigns a rider and vendor. The rider marks Picked up.
  4. The rider delivers Cement 30 with TMT unavailable. Site stock reads Cement 30, and the balance draft MR-0002 holds 20 + 200.
  5. Bill (GST, credit), then the site engineer verifies. The purchase manager can no longer change it.
  6. Transfer 10 bags to the store: pickup, then receive. Stock reads site 20, store 10. A transfer of 50 is refused.
  7. Set the Cement minimum to 25 at the site. The Low flag shows, and the Home stock watch card is red.
  8. FF&E: import 5 rows, approve the sofa, order it (draft MR created), deliver it, and its status becomes Delivered. Export Excel and the room PDF.
  9. Merge a duplicate catalogue item: site stock totals are unchanged.
- [ ] **Step 3: Windows.** Build and reinstall the signed MSIX, then check the hub and Stock tab render.
- [ ] **Step 4: Commit.** Message: `docs: stage 3 acceptance`.
