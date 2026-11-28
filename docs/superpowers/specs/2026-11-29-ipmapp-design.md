# IPMAPP: Design

**IPMAPP** stands for Interior Project Management Application.
Date: 2026-11-29 · Status: draft, review done; awaiting the owner's final approval
Reference study: `E:\IPMA\IPMAPP-study.md` (a feature-level study of a reference app, which IPMAPP is modelled on)
Logo: `E:\IPMA\brand\ipmapp-logo.webp`

---

## 1. Intent and why

IPMAPP is a site-operations and project-management product for **interior design and fit-out firms**. It replaces WhatsApp groups, paper registers and scattered Excel files with one app, in which every entry has a name, a time and proof (photo, and location where it matters).

The owner runs an interior design studio and will **sell IPMAPP as a subscription product to other interior firms**. The owner's own studio uses it **free, permanently**, with no limits.

The product is modelled on the reference app, an Indian construction site-operations app. IPMAPP is tuned for interior work and goes further than the reference app in several places:
- Tally export
- automatic CRM follow-up reminders
- AI features
- an interior-specific project tracker

It must be an **original product**. It does not copy the reference app's name, wording, screens or visual identity.

## 2. Goals

1. One codebase that runs on **Android, iPhone, web, Windows desktop and macOS desktop**.
2. **Multi-firm product.** Each firm signs up and gets an isolated workspace. The platform owner manages all firms from an owner console.
3. **Free-forever workspace** for the owner's studio, with every feature and no limits. Only the platform owner can grant this status.
4. Ship **all modules in section 6** in the first release, delivered in stages (section 9).
5. Site staff on ordinary Android phones can use it without training.
6. India first: ₹, GST, Indian number format (lakh/crore), Razorpay, Tally.

## 3. Non-goals for the first release

- Estimating, quantity take-off from drawings, and rate libraries. The BOQ module imports a BOQ; it does not create one.
- GST e-invoicing (IRN/QR from the government portal) and e-way bills. Invoices are GST-compliant documents only.
- Live two-way Tally sync. The first release exports a file that Tally imports.
- TDS calculation.
- Automated WhatsApp sending through the WhatsApp Business API. WhatsApp actions open a chat with prefilled text, and the user presses send.
- Fleet GPS tracking for transport.
- Moving money. The app records payments; money moves through the bank, UPI or cash.
- Languages other than English. All UI strings are kept in translation files, so Hindi can be added later.
- A public marketing website. Only a minimal landing page and the sign-up flow are in scope.

## 4. Anti-goals: failure even if it "works"

- **One firm sees another firm's data**, by any route.
- A verified record (delivery, attendance, payment) is **changed silently**. Every change after verification is admin-only and audited.
- Site staff find it **too complex**, so they go back to WhatsApp.
- The app is **slow or heavy on a low-end Android phone**, or useless on a weak signal at site.
- The owner's free studio workspace hits a limit, a trial expiry or a billing wall.

## 5. Constraints

**Platform owner setup.** The owner must create and hold these accounts:

| Account | Needed for |
|---|---|
| Supabase project (region: Mumbai, `ap-south-1`) | Backend |
| Google Play developer account | Android release |
| Apple Developer Program (US$99/yr) | iPhone and macOS release |
| Razorpay account | Subscription payments |
| Google Maps / Places API key | Maps and location |
| Anthropic API key | AI features |
| Firebase project, Cloud Messaging only | Push notifications |
| A domain | Web app and email |
| SMS provider (MSG91 or Twilio) with India DLT sender and template registration | Mobile OTP sign-in. DLT approval takes days to weeks, so start it early. |

- **iPhone and macOS builds need a Mac** with Xcode. The owner's machine is Windows. Android, web and Windows desktop can be built on it. iOS and macOS builds go through a Mac or a cloud CI service (for example Codemagic).
- **Not yet a git repository.** Initialise git at the start of building.
- **Indian data law (DPDP Act).** Keep personal data in India where possible; Supabase Mumbai satisfies this. Provide data export and account deletion for firms.

## 6. What gets built: product scope

### 6.1 Tenancy, accounts and the owner console

- **Firm sign-up:** owner name, firm name, email, mobile, optional GSTIN, password. Sign-up creates a firm workspace on a **14-day trial with no card**.
- **Sign-in:** email + password, Google sign-in, and mobile OTP. Labour and contractors usually use mobile OTP.
- **Owner console** (platform owner only):
  - list of firms, with plan, status (trial / active / past-due / suspended / free-forever), usage (core users, active projects, storage) and sign-up date
  - actions: extend a trial, comp a firm (free-forever), change a plan, suspend or reactivate, export a firm's data
- **The owner's studio** is created as a firm with status **free-forever**. Limits and billing never apply to it.

### 6.2 Roles and permissions

| Role | Seat | Notes |
|---|---|---|
| Admin (firm owner) | Core (paid) | All rights, settings, overrides, stock adjustment, clearing flags |
| Project Manager | Core | Plans, approvals, verification |
| Designer | Core | Interior-specific role: project tracker, client portal content, BOQ |
| Purchase Manager | Core | Vendors, rates, buying, stock |
| Site Engineer / Supervisor | Core | Material requests, daily progress report, daily plan, attendance corrections |
| Accountant | Core | Payments, bills, invoices, Tally export |
| Rider | Core | Pickup and delivery with photo proof |
| Labour | Free, unlimited | Punch in/out, own calendar and earnings, photo material requests |
| Contractor | Free, unlimited | Punch with headcount, assigned work, payment requests, own ledger |
| Client | Free, unlimited | Client portal |

- The admin can switch individual permissions on or off per role: create, approve, edit, and view money, rates and expenses.

### 6.3 Pricing and subscriptions

- **Limit-based, not feature-gated.** Every plan includes every module. Plans differ only by core users and active projects.
- Default plan structure, to be confirmed by the owner:
  - **Starter:** 3 core users, 5 projects
  - **Growth:** 6 core users, 12 projects
  - **Scale:** 12 core users, 30 projects
- Add-ons: +1 core user, +1 active project.
- Prices, limits and add-on prices are **data the owner edits in the owner console**, not code.
- Billing cycles: monthly, quarterly, half-yearly and yearly.
- 18% GST is added on top, and the firm receives a GST invoice for its subscription.
- **Payment:** Razorpay Subscriptions.
- **When a limit is reached:** the app blocks adding a core user or activating a project, and offers the add-on.
- **When a trial expires or payment fails:** the workspace becomes **read-only**. Data is never deleted.

### 6.4 Projects and the project tracker (the core)

**Project fields**
- client, site address with a map pin and a geofence radius
- type (residential, commercial, office, retail, hospitality)
- area in sq ft, budget, start date and target date
- team: PM, designer, site engineers, contractors

**Default interior template.** Every new project gets the owner's 29 activities in 5 phases. The numbers are kept as activity codes. Activity 19 sits in Phase 4, after 22, as the owner placed it.

| Phase | Activities |
|---|---|
| **1. Site prep & MEP rough-ins** | 1 Site Cleaning & Preparation · 2 Site Marking & Layout · 3 Electrical Conduit Laying · 4 Plumbing Line Laying · 5 HVAC Line Laying |
| **2. Ceiling, walls & flooring** | 6 False Ceiling Framing · 7 False Ceiling Board Installation & Finishing · 8 Wall Surface Preparation · 9 Primer & Base Coat Painting · 10 Electrical Switch & Light Point Box Fixing · 11 Tile / Stone Flooring Laying (if applicable) · 12 Bathroom Fixtures Installation |
| **3. Carpentry & woodwork** | 13 Furniture Framework Marking & Measurement · 14 Material Procurement for Carpentry · 15 Plywood Structure Framing & Base Work · 16 Laminate / Veneer Finishing · 17 Shutter & Drawer Fixing · 18 Hardware Installation · 20 Furniture Polishing (if applicable) |
| **4. Finishing & installations** | 21 Final Cleaning & Inspection (pre-paint) · 22 Painting Final Coat · 19 Soft Furnishings (Curtains, Upholstery) · 23 Light Fixture Installation · 24 AC Installation · 25 Appliance Installation |
| **5. Handover** | 26 Deep Cleaning · 27 Client Walkthrough & Snag List · 28 Snag Rectification · 29 Final Handover |

**Template rules**
- Activities marked "(if applicable)" can be skipped per project.
- Activities can be renamed, added, removed and reordered per project.
- Firms can save their own templates, for example "2BHK full interior" or "Kitchen only".
- The default template is seeded for every new firm, and the firm can edit it.

**Each activity has**
- a status: Not started / In progress / On hold / Done / Skipped
- % complete
- an owner (user or contractor)
- planned start and end dates, and actual start and end dates
- dependencies (finish-to-start)
- notes and a photo log
- linked material requests, labour and cost
- optional room or area tags (Kitchen, Master Bedroom…)
- optional sub-tasks

**Snag list**
- Activity 27 opens a snag checklist. Each snag has a photo, a room, a description, an owner and a due date.
- Activity 28 cannot be marked Done while any snag is open.
- Activity 29 (Final Handover) records the client's digital sign-off in the client portal.

**Views**
- Phone: a phase-grouped checklist.
- Web and desktop: a Gantt timeline, with drag to reschedule.
- Project % complete is a duration-weighted roll-up of the activities.
- Health is shown red / amber / green, from schedule slippage and budget use.

**Issues:** raised with a photo, an owner and a link to an activity. Open → In progress → Closed, and can be reopened.

**Variations and client changes:** each one is logged against an activity or a BOQ line, with an amount, and can be billed.

**Per project:** gallery, attachments (drawings, PDFs) and comments.

### 6.5 Materials and stock

The full flow follows study §3.1:
1. **Indent from the catalogue**, with photos, a voice note and an urgency level. The request shows "recently ordered at this site" and the last rate.
2. **Approve or reject** with a reason. The rate on each line can be marked approved or wrong.
3. **Buy**, split across vendors if needed.
4. **Rider pickup and delivery**, with a photo.
   - On a part delivery, the balance becomes a new draft.
   - The bill is recorded as GST / non-GST / no bill.
   - Payment is marked advance or credit.
5. **Verify.** After verification, the record is admin-only.
6. **Stock is computed** from these events, never typed in.
   - Site and store stock, with a timeline per item.
   - Transfers between sites and stores.
   - Adjustments with a required reason.
   - Low-stock thresholds and push alerts.

Other features:
- **Status words:** Draft, Pending Approval, Approved, Waiting Delivery, Picked Up, Delivered – Bill Pending, Delivered – Bill Uploaded, Verified, Rejected, Cancelled.
- The material catalogue is imported from Excel, and duplicate items can be merged.
- Material added to a project activity becomes a draft request.

### 6.6 Attendance, labour and contractors

This follows study §3.2 and §3.3.

**Punch in**
- A selfie with the front camera, and a fresh location fix.
- The geofence radius is per project, default **70 m**.
- An off-site punch is allowed after a countdown, and it is flagged.
- With no location fix, the punch is allowed without the check.

**Punch out**
- At least one work photo or video, from the camera only.
- A shift open more than 12 h is closed as Missed Punch-Out, counted as 0.5 day until confirmed.

**Day types and pay**
- Day types: Present 1, Half 0.5, 1.5×, 2×, Present + OT (OT counts only once approved), Paid Leave, Week Off / Holiday (paid only for monthly staff), Absent 0.
- **Pay profile:** daily or monthly; allowances, deductions and a maximum advance.
- Any overpayment becomes an advance, which is recovered in the salary sheet.
- Salary sheet: draft → approved → paid.
- PDFs: payslip, monthly labour report and per-person ledger.

**Contractors and chowk labour**
- A contractor enters the headcount they brought at punch-in, and the site engineer confirms it.
- Work can be assigned to a contractor.
- Contractor payment requests are tagged running or final.
- Settlement up to a date: the balance carries forward, or an admin writes it off with a reason.
- **Chowk labour** (daily-hire labour): count × rate × days becomes a pending payment.

**Daily plan:** who works at which site. If a person is booked on two sites the same day, the planners get an alert.

**Corrections**
- Office roles only, and a reason is required.
- "Absent → Present" is flagged, and only an admin can clear the flag.
- Settled periods are locked.

**Offline:** punches queue on the device and sync when the signal returns.

### 6.7 Finance and accounts

- Every expense, bill, petty-cash slip and payment is tagged to a **project** and a **cost head**.
- **Budget per project per cost head.** Payments over budget or a cap are flagged, and the admin is alerted.
- Petty cash: the slip is photographed and tagged when the money is spent.
- **Purchase bills:** GST / non-GST, with GSTIN, attached to orders. A bill rate that differs from the order rate is flagged. A daily check flags GST purchases that have no bill.
- **Payments:** Pending → Pending Verification → Confirmed. Each payment records the mode (bank, UPI, cash, cheque) and a reference.
- **Client side:** billing milestones, client payments received, balance due, and receipts.
- **Ledgers** (PDF and Excel): per vendor, contractor, worker, client and project.

### 6.8 GST sales invoices

- Tax invoice, proforma invoice, credit note and receipt.
- Firm GSTIN, client GSTIN, place of supply, HSN/SAC per line and GST rate per line.
- **CGST + SGST** when the supply is in the firm's state; **IGST** when it is in another state. Round-off.
- Invoice numbering series per financial year, and amount in words.
- The firm's logo appears on the PDF.
- A shareable public link for each invoice, which shows a read-only view.
- Payments are allocated against invoices.

### 6.9 Vendors

- **Vendor master:** GSTIN, bank details, credit days, contact, documents and a rating.
- PO → GRN (goods received note) → bill → payment, linked end to end.
- The GRN is matched to the PO, and variances are flagged.
- Payment queue ordered by due date and credit days.
- Outstanding balance and ageing per vendor.
- Vendor settlement and a ledger PDF.

### 6.10 BOQ import

- Upload an `.xlsx` file on the phone, web or desktop:
  1. Pick the sheet and the header row.
  2. Map the columns: item, category, description, unit, quantity, rate, amount, room.
  3. The app auto-suggests the mapping, and the mapping is remembered per format.
- BOQ lines become **project activities or sub-tasks**, holding unit, quantity and rate. They can attach under the matching template phase, or into a separate "BOQ items" phase.
- **Measurement Book entries** are recorded against each line. Variations are recorded as change orders.
- Contract value is compared with the value of work done, per line and in total.
- A BOQ line can create a sales invoice for work done (running bill).

### 6.11 CRM / leads

- **Lead fields:** name, phone, email, source, project type, area, budget, location, tags.
- **Stages:** New → Contacted → Site Visit → Design Presented → Quotation Sent → Negotiation → Won / Lost.
- Follow-up dates with **automatic reminders** (push and in-app). Today / Tomorrow / Overdue views.
- Call log with an outcome. WhatsApp click-to-chat with saved message templates.
- CSV import with column matching and a duplicate check (by phone). CSV export.
- **Won → convert to a project** in one step. The client record and the client portal invitation carry over.
- Available on web, desktop and phone. The reference app's is web-only.

### 6.12 Transport and machines

- Transport, machine and tool requests are raised from site against a project and an activity.
- They go through the same PM approval as material requests.
- An approved request is assigned to a transport vendor.
- Status: Open → In Progress → Completed.
- Proof photos are taken at pickup and drop.
- The vendor bill links back to the request.

### 6.13 Daily progress report (DPR)

A structured record, one per project per day:
1. Manpower (planned vs present), filled from attendance
2. Work done per activity, with % and photos
3. Material received and used
4. Issues and hindrances
5. Safety notes
6. Tomorrow's plan

Each fact is entered once and reused from the other modules.

- PDF export.
- Shareable to the client portal.
- Scheduled reports (daily, weekly or monthly PDF) by email.

### 6.14 Client portal

- The client logs in with mobile OTP or email.
- The client sees:
  - their project(s): phases, % complete, upcoming activities
  - a photo gallery and shared progress reports
  - invoices, payments and balance due
- The client can comment, approve or reject variations and the snag list, and sign off the final handover.

### 6.15 AI features (Claude API, called from server functions only)

1. **AI project setup:**
   - Input: a short brief (rooms, scope, area, budget, dates).
   - Output: a proposed project plan, built from the template, with activities skipped or added, dates estimated and a draft budget split.
   - The user reviews and edits the proposal before it is saved.
2. **AI progress report draft:** from the day's photos, notes and attendance, it drafts the work-done and issues text. The site engineer edits it before submitting.
3. **Bill reading:** a photo or PDF of a purchase bill is read to prefill vendor, GSTIN, invoice number, date, lines, tax and total. The user confirms before saving.
4. **AI material request:** a photo or voice note from site becomes a draft indent, with items matched to the catalogue.
5. **Ask IPMAPP:** questions in plain English about the firm's own data ("What is pending payment for Sharma Residence?"). It runs read-only, inside the firm's permissions.

**Limits**
- AI never saves anything without a person confirming it.
- Each firm has a monthly AI usage limit per plan; the owner sets it.
- Usage is logged per firm.

### 6.16 Tally export

- The accountant picks a date range and a voucher type: Purchase, Payment, Receipt, Sales, Journal (labour wages).
- The app produces a **Tally XML import file** (TallyPrime-compatible) with ledger masters and vouchers.
- Ledger names are mapped once per firm, from IPMAPP parties and cost heads to Tally ledger names.
- An export log records what was exported, so the same item is not exported twice.
- An Excel day-book export is also provided.

### 6.17 Reports and dashboards

- **Role dashboards:**
  - Owner: all projects' health, payments, expenses, pending approvals, stock watch, requests waiting more than 2 days
  - PM: their projects, slipping activities, approvals
  - Site engineer: today's plan, attendance, open issues
  - Accountant: dues, unverified payments, bills missing
- **Exception alerts only:** budget crossed, off-site punch, missed punch-outs, low stock, overdue snags, overdue follow-ups.
- Reports export to PDF and Excel.

### 6.18 Client design approvals (interior-specific, owner-requested)

**Approval items.** A designer creates an approval item on a project. Each item has:
- a title, a room and a category (layout / 3D render / laminate / veneer / tile / stone / paint shade / hardware / fabric / light fixture / other)
- one or more options, each with images or PDFs, a code or shade number, a brand and an optional price difference
- a due date

**Client response**
- The client sees the item in the client portal.
- The client approves one option, rejects with a comment, or asks for changes.
- Every response is stored with a timestamp. This is the record if a dispute comes up later.

**Revisions**
- Asking for changes starts a new revision (R1, R2…). All revisions stay visible.

**Locking and change control**
- An approved item is locked.
- Changing it after approval creates a variation (§6.4), which may carry a cost.

**Links to the tracker**
- An item can be linked to project activities. The PM can block an activity from starting until its approvals are done. Example: activity 16, Laminate / Veneer Finishing, waits for the laminate approval.

**Reminders and visibility**
- The client gets a reminder for pending approvals.
- Overdue approvals show on the PM and owner dashboards.

### 6.19 Furniture, fixtures and finishes (FF&E) schedule (interior-specific, owner-requested)

**What a line holds.** The schedule is a room-by-room list per project. Each line has:
- room, item and category (furniture / fixture / finish / appliance / soft furnishing / lighting / sanitaryware)
- specification: size, material, finish, colour or shade code, brand and model
- quantity and unit, and a reference image
- a supply mode: made in-house (carpentry), bought, or supplied by the client
- a vendor
- budget rate vs actual rate
- a linked approval item (§6.18)
- linked activity(s)

**Line status**
1. Specified
2. Awaiting Approval
3. Approved
4. Ordered (linked to a material request or PO)
5. Delivered
6. Installed

**Import, export and sharing**
- Excel import, using the same column-mapping tool as the BOQ, and Excel export.
- A PDF schedule per room or for the whole project.
- It can be shared to the client portal.

**Links to other modules**
- Procurement: an Approved line can create a material request or PO in one step, and the delivery updates the line.
- Cost: budget vs actual per room and per category rolls up into project cost.

### 6.20 Cross-cutting

- **Audit trail:** who, when and what changed (old → new) on every money, stock, attendance and status change.
- **Notifications:** push (FCM), in-app inbox and email. Users choose which ones they receive.
- **Files:** photos compressed on the device before upload. Storage is per firm.
- **Offline (mobile):** punches, material request drafts, DPR drafts and photo uploads queue and sync later. Everything else needs a connection.
- **Search** across projects, vendors, items, leads and invoices.
- **Light and dark theme.**

## 7. Approaches considered

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | **Flutter app + Supabase backend** | One codebase for all five platforms. Postgres suits ledgers, GST, Tally and reports. Row-level security walls off each firm in the database. Offline needs a custom queue. |
| B | Flutter + Firebase (the reference app's choice) | Same reach and built-in offline. The document database makes ledgers, roll-ups and Tally export awkward, and read-based pricing grows with dashboards. |
| C | React web + React Native + desktop wrapper | Strongest web app, but two or three UI codebases to keep in step. Slower to build and more bugs at this size. |

**Chosen by the owner: A.**

## 8. How it is built: decided parts

**Client app**
- Flutter (stable channel), one project, targets: Android, iOS, web, Windows and macOS.
- Layout adapts:
  - phone: bottom navigation, task-first screens
  - tablet, desktop and web: side navigation, tables, Gantt

**Backend: Supabase**
- Postgres
- Auth (email/password, Google, phone OTP)
- Storage (per-firm folders)
- Edge Functions for AI, Razorpay webhooks, Tally XML, PDF generation and scheduled reports
- Realtime for approvals and the notification inbox
- `pg_cron` for scheduled jobs: missed punch-outs, reminders, daily checks

**Tenancy**
- Every business table carries `firm_id`.
- Row-level security policies restrict every read and write to the user's firm, plus role checks.
- Platform-owner access goes through a separate admin role and service functions. It never relies on a client-side flag.
- **Automated tests must prove cross-firm isolation.**

**Money:** amounts are stored as integer paise (or numeric), never as floating-point numbers.

**Integrations**
- Payments: Razorpay Subscriptions plus webhooks.
- Push: Firebase Cloud Messaging, used only for push.
- Maps: Google Maps / Places.
- AI: Anthropic Claude API, called only from Edge Functions. The API key is never sent to the client.

**Brand**
- The logo is `brand/ipmapp-logo.webp`. App icons, splash screens and favicon are generated from it.
- Colours are taken from the logo: cyan `#00C8FF` → blue `#0A3BFF` → violet `#7B00FF` → magenta `#FF2BD6`, with deep navy `#0B1530` for text.
- Font: Inter.

## 9. Delivery stages

Each stage ends in a working build on Android, web and Windows. iOS and macOS builds are made through a Mac or cloud CI.

**The owner's studio uses each stage on real projects as soon as it ships** (owner decision). So the following are set up from Stage 1:
- Two Supabase projects: **staging** for development and testing, and **production** for real data.
- Daily backups of production, with point-in-time recovery where the plan allows it. A restore is tested once.
- Only forward, data-preserving database migrations. Every migration is tested on staging before it runs on production.
- Distribution:
  - production web app on the domain
  - Android through a Play Console internal-testing track
  - a Windows installer (MSIX)
  - iOS and macOS through TestFlight once a Mac or cloud CI is available
- Error reporting on every platform.

| Stage | Contents |
|---|---|
| 1. Foundation | Repo, Flutter app shell, Supabase schema + RLS, sign-up / sign-in, firms, roles, owner console, free-forever studio |
| 2. Projects | Projects, the 29-activity template, the tracker (checklist + Gantt), issues, snag list, gallery |
| 3. Materials | Catalogue, indent → delivery → verify, stock, transfers, alerts, FF&E schedule |
| 4. Labour | Attendance (selfie + geofence + offline queue), day types, wages, contractors, chowk labour, daily plan, settlements |
| 5. Money | Expenses, budgets, vendors, PO/GRN/bills, payments, ledgers, GST sales invoices |
| 6. Site reporting | DPR, transport and machines, dashboards, alerts, scheduled reports |
| 7. Growth | CRM/leads, client portal, client design approvals, BOQ import, Tally export |
| 8. AI | The five AI features |
| 9. Commercial | Plans, Razorpay subscriptions, limits, trial / read-only, subscription GST invoices, store release prep |

## 10. Calls made during review (the owner can override any of them)

1. **One login, many firms.** Contractors, riders, labour and clients often work with several interior firms, using the same mobile number.
   - A person has one login.
   - A `firm_memberships` table links the person to firms, with a role per firm.
   - The app has a firm switcher, and the active firm is carried in the session.
   - Row-level security checks membership of the row's `firm_id`.
   - A client with projects at two firms sees both.
2. **Visibility inside a firm.**
   - Admin, Accountant and Purchase Manager see all projects.
   - PM, Designer, Site Engineer, Rider, Contractor, Labour and Client see only the projects they are assigned to.
   - One user can hold several roles in a firm. Their rights are the union of those roles.
   - Roles are the fixed list in §6.2, with permission toggles per role. Firms cannot create custom roles in the first release.
3. **Workers without a phone or a login.**
   - A worker can exist as a record with no login.
   - A supervisor or site engineer marks attendance for them, singly or for a whole crew. The marking carries a group photo and the supervisor's location, and the marker is recorded.
4. **Sites and stores.**
   - A project has exactly one site, with one address and one geofence.
   - A store is a firm-level warehouse with its own location and geofence.
   - Stock is held per location, project site or store. Transfers move stock between any two locations.
5. **Read-only on a lapsed trial or failed payment.**
   - Core-user writes are blocked.
   - Free roles keep working for a 30-day grace period: punches, contractor payment requests and client comments. Attendance that really happened is never lost.
   - The check is enforced in the database (a policy plus a firm-status function), not only in the app.
6. **Billing changes.**
   - Add-ons and upgrades are charged pro-rata straight away.
   - Downgrades take effect at the next renewal, and must fit the lower limits by then.
   - A price change applies only to new subscriptions. Existing subscribers keep their price.
   - The seller's legal name, GSTIN and state are owner-console settings. They decide CGST/SGST versus IGST on each subscription invoice.

## 11. Left to the builder

- Flutter state management, routing and package choices.
- Exact database schema, indexes and migration layout.
- Screen layouts, within the brand and the adaptive-layout rules above.
- PDF generation approach (client-side vs Edge Function) per document.
- Test strategy beyond the required cross-firm isolation tests.
- Exact Tally XML structure, matching TallyPrime's import format.
- Choice of Claude model per AI feature, using current Claude models.
