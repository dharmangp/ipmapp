# IPMAPP study: reference spec for a similar construction-management app

Source: the reference app's public marketing site and its web console. Studied 2026-11-29.
Purpose: a working reference for building our own app with comparable features. It must not copy the reference app's name, logo, copy or visual identity.

---

## 1. What the product is

The reference app is a mobile-first construction site-operations platform (a light "construction ERP") for Indian builders, contractors and interior firms. Its pitch: replace WhatsApp groups and paper registers ("400 WhatsApp messages a day") with one app in which every entry has a name, a time and proof (photo + GPS).

- Platforms: Android, iPhone and web, with one login. Site staff use the phone app. The owner and office use the web app.
- Core promise: materials, labour attendance, vendor bills and payments are all tagged to the project they belong to, so the cost of each project is live.
- The four problems it targets:
  - labour disputes and proxy attendance
  - material shrinkage of 3–5%
  - operations run over WhatsApp
  - costs found out late
- Maker: Greater Noida, India. The founder runs construction and interior projects. A reference customer is a sister company (Aarna Constructions).

## 2. Roles and permissions

| Role | Paid? | Main use |
|---|---|---|
| Admin / Owner | Core (paid) | Everything, settings, overrides, stock adjustments, clearing flags |
| Project Manager | Core | Plans, approvals, verification |
| Purchase Manager | Core | Vendor, rate, buying, stock |
| Site Engineer | Core | Indents, DPR, daily plan, attendance corrections |
| Accountant | Core | Payments, bills, ledgers |
| Rider | Core | Picks up and delivers material, with photo proof |
| Labour (worker) | Free, unlimited | Selfie/GPS punch, own attendance calendar and earnings, photo material requests |
| Contractor (thekedar) | Free, unlimited | Punch-in with headcount, assigned work, payment requests, own ledger |
| Staff | Free, unlimited | Tracked staff |
| Client | Free | Client portal: their projects, work done, payments, comments, voice notes |

- Permissions are set per role by the admin: who can create, approve and edit.
- Granular view flags exist, for example `viewClientPayments`, `viewSiteExpenses`, `viewTaskRates`, `viewAllPayments` and `viewAllExpenses`.
- A worker without a smartphone can exist as a record without a login. The site engineer sets that worker's days.

## 3. Modules and their workflows

### 3.1 Material management (the flagship)

**Status chain:** Draft → Pending Approval → Approved → Waiting Delivery → Picked Up → Delivered (Bill Pending) → Delivered (Bill Uploaded) → Verified. A request can also be Rejected or Cancelled.

1. **Indent (request).**
   - The requester picks a site or store, a delivery location, and items from the company catalogue (name, unit, quantity, rate).
   - The requester can attach photos, voice notes and remarks.
   - Delivery speed is Jet (1 h), Turbo (4 h) or Normal (about 1 day).
   - Each line can be marked "issued to" a named person.
   - A request can be saved as a draft.
   - Material added to a daily plan or a subtask ("Order Material") turns into a draft request on its own.
2. **Duplicate and rate warnings.** "Recently ordered at this site" and the last rate and vendor history are shown while the request is made and again at approval.
3. **Approve or reject.**
   - The approver approves or rejects with a reason.
   - The approver marks the rate on each line as approved or wrong.
4. **Buy.**
   - The request is assigned to a rider, or the buyer marks it "Bought & Received".
   - A request can be split across vendors.
5. **Deliver.**
   - The rider marks Picked Up and then Delivered, with a delivery photo.
   - On a part delivery the rider enters the quantity that came, or marks an item unavailable. The balance goes back as a new draft.
   - The bill is uploaded as a GST bill, a non-GST bill or no bill.
   - Payment is marked as advance or credit.
6. **Verify.** The requester or the PM verifies the delivery. After that, only an admin can edit it.
7. **Stock.**
   - Stock is computed from deliveries, shifts and adjustments. It is never typed in.
   - Each item has a timeline per site or store.
   - Shifting (a transfer between sites and stores) runs as pickup then receipt, with proof photos.
   - Disposal can go to a dump, a scrap dealer or a landfill. Material can also be received back from a job-work vendor.
   - Admin, owner or purchase manager can adjust stock. A reason is required.
   - Low-stock thresholds per item per store send a push alert to the admin and purchase manager.
   - The owner's home screen has a "Stock watch" card.
   - "Smart Inventory" shows suggested items, most-ordered items and a watchlist.

Other features:
- Labour and contractors can send a simple photo or voice request. The office converts it into a proper indent.
- The catalogue can be imported from Excel. It is searchable by name, code, brand, size, colour, unit and category. Duplicate items can be merged.
- The owner's dashboard lists requests that have waited more than 2 days.
- The code also has an "AI material request" screen, a material shortfall screen and live routes (rider tracking).

### 3.2 Attendance and salary

**Punch in**
- The worker takes a selfie with the front camera, and a fresh GPS reading is taken at the same time.
- A geofence of **70 m** around the site applies. If the worker is outside it, they see the distance. They can still punch in after a countdown, and the punch is flagged.
- If the phone has no GPS fix, the punch goes through without the check.
- If the worker was planned for a different site, they are told and their manager is notified.

**Punch out**
- The worker must add at least one photo or video of the work, from the camera only.
- Planned work can be ticked off before punching out.

**Missed punch-out**
- A shift left open for more than 12 hours is auto-closed as "Missed Punch-Out".
- It counts as 0.5 day until a manager confirms what happened.

**Day types**

| Day type | Counts as |
|---|---|
| Present | 1 |
| Half Day | 0.5 |
| Missed Punch-Out | 0.5 until confirmed |
| 1.5 Present / 2× Present | 1 worked day, paid at 1.5× or 2× the day's wage (no separate overtime on these days) |
| Present + OT | 1 day, plus OT once approved |
| Paid Leave | 1 day, for monthly-salary staff |
| Week Off / Company Holiday | Paid for monthly staff only |
| Absent | 0 |

- A worked Sunday or holiday is paid once, as a normal day.
- An explicit Absent or Half Day set by the office is not overridden by a stray punch.

**Corrections**
- Only office roles can correct a day, and they must give a reason.
- A worker cannot edit their own attendance.
- "Absent → Present" edits are flagged as suspicious. Only an admin can clear the flag.

**Pay profile**
- Daily wage or monthly salary
- Salary date and weekly offs
- Allowances and deductions
- Maximum advance allowed

**Pay rules**
- Wages are computed from attendance.
- Overtime is shown as "not added" until a manager approves it. Workers cannot see overtime.
- When a worker is paid more than they have earned, the extra becomes an **advance**. It is recovered in the salary sheet.

**Outputs**
- Monthly salary sheet: draft → approved → paid
- Payslip PDF
- Monthly labour report PDF, with a calendar and a punch table
- Per-worker ledger PDF

**Settlement lock:** once attendance is settled up to a date, those days cannot be edited, and no new payment can be added inside the settled period.

**Worker view:** a calendar, a count of late days, earned / paid / advance / amounts in process.

**Alerts:** off-site punch, wrong-site punch, punch-out with no photo, and a daily count of missed punch-outs. Normal punches send no alert.

**Leave:** leave requests go through an approval flow.

**Offline:** the code has punch queues (`attendance_punch_queue_`, `labour_punch_queue_`).

### 3.3 Labour and contractor management

There are three kinds of labour:
1. **Own workers:** a profile with a wage, paid from attendance minus advances.
2. **Contractor (thekedar) and gang:**
   - At punch-in the contractor enters how many workers they brought. The site engineer confirms the number.
   - Tasks can be assigned to the contractor. The contractor sees them in "My Work".
   - The contractor raises payment requests, tagged as material, small work or contract, and as running or final.
3. **Chowk (daily-hire) labour:** an entry with skill, headcount, rate per day and days. The amount is count × rate × days. A pending payment is created automatically.

**Daily plan (the evening before)**
- The planner books which workers and contractors go to which site, and how many chowk labour of each trade.
- If the same worker is booked on two sites, the planners get an alert.
- Workers see their plan in "My Plans".
- The plan feeds the manpower section of the DPR.

**From attendance to payment**
- Each attendance day automatically becomes a labour expense for the site, which creates a pending payment.
- Payment states: Pending → Pending Verification → Confirmed (by admin or finance).
- The app records payments only. Money moves outside the app (bank, UPI, cash).

**Settlement**
- A contractor is settled up to a date. The balance is carried forward, or an admin writes it off to zero with a written reason.
- Each contractor has a ledger PDF.

**Labour account exceptions**
- Duplicate punch
- No punch-out
- Unpaid worked day
- Payment with no basis (no attendance or work behind it)

### 3.4 Finance and accounts

- Every vendor bill, petty-cash slip and labour payment is tagged to a project and a budget head.
- Petty cash: a photo of each slip, tagged at the moment of spending.
- **Site caps and budgets:** payments above a budget or cap are flagged "Over Budget" or "Cap Exceeded", and admins are alerted.
- PO → GRN → bill → payment is linked end to end. A bill rate that differs from the order rate is flagged.
- A daily check flags GST purchases that have no bill.

**Sales side**
- Sales invoices and proforma invoices with GSTIN, HSN/SAC codes and GST rates.
- A public proforma view link (a Cloud Function, `proformaPublicView`).
- Billing milestones and progress bills.
- Client payments received, balance due, and invoice allocations.

**Exports:** vendor ledgers and client payment records as PDF, for the CA.

**Out of scope:** The reference app does not calculate TDS and has no Tally integration. A similar app could do better here.

### 3.5 Vendor management

- Vendor master: GSTIN, bank details, credit terms (payment-term days), contract documents, past POs, outstanding balance, ageing and a performance rating.
- PO approval routing with an audit trail.
- The GRN is matched to the PO, and variances are flagged before the bill is processed.
- Payment queue ordered by credit days and due date.
- Vendor settlements, and a ledger PDF per vendor.
- Vendor approvals, and vendors mapped to sites.

### 3.6 Project and site management

**Structure:** projects contain sites, areas, tasks and subtasks.
- Subtask templates and SOPs can be copied or imported.
- A Gantt view is available.
- Project dates can be extended through an extension request.

**Progress**
- Percent complete per activity, updated daily from site.
- Phased milestones, dependencies and owners.

**Issues**
- Raised with photo proof and an owner.
- Open → updated → closed, and can be reopened.
- Issues can be linked to tasks and subtasks.

**Client changes and variations:** tracked so extra work can be billed.

**Per-project screens**
- Gallery and attachments
- Comments and site chat
- Project materials and project labour
- Extras
- Deactivated projects
- Delay timeline
- Leaderboard and labour performance
- Site cameras

**Dashboards**
- Multi-project view with red / yellow / green health.
- Alerts when milestones slip.

**AI features (seen in code):** AI plan, AI project setup and AI material request.

### 3.7 DPR (daily progress report)

The DPR is stored as structured data, not as a file. It has nine sections:
1. Project and date (day count against planned duration)
2. Manpower: planned vs present, by trade and contractor (from attendance)
3. Materials received and consumed
4. Work done (tasks and percent complete)
5. Hindrances and issues
6. Safety
7. Photos
8. Measurements
9. Tomorrow's plan

Each fact is entered once and reused from attendance, material and planning records.

A free Excel version of the DPR is offered as a lead magnet.

### 3.8 BOQ

- Import a BOQ from `.xlsx` on the phone or the web:
  1. Choose the header row.
  2. Map the columns: work item, category, details, unit, quantity, rate, progress.
  3. The app auto-suggests a mapping.
  4. The mapping is remembered per format.
- Each BOQ line becomes a task with its unit, quantity and rate.
- Measurement Book (MB) entries are recorded against each task, with sub-line detail.
- Variations are logged as change orders against a BOQ line.
- Material, labour, bills and petty cash roll up into a project cost.
- Out of scope: estimating, take-off from drawings and rate libraries.

### 3.9 Transport and machines

- Transport and machine requests are raised from site against a project and an activity.
- They go through the same PM approval flow as material indents.
- An approved request is assigned to a transport vendor.
- Status: open → in progress → completed.
- The vendor bill links back to the request. The request history stays on the vendor profile.
- Asset requests are also supported.
- This is not a fleet GPS system.

### 3.10 Reports and dashboards

**Role dashboards:** owner, PM, site engineer, accountant and CA.
- Owner: payments, expenses and pending approvals across all projects.
- Per project: money received from the client, balance due, expenses and open issues.

**Exception view:** red / yellow / green per project, per cost head and per day.

**Scheduled PDF reports** to WhatsApp or email: daily, weekly or monthly.

**Branded client progress reports** with photos and milestones.

**Custom KPI dashboards** (claimed on the marketing site).

### 3.11 CRM / leads (web only)

- Lead stages: New → Interested → Follow-up → Meeting Scheduled → Demo Done → Converted / Not Interested.
- Follow-up dates, with Today / Tomorrow / Overdue filters. There are no automatic reminders.
- Call log with an outcome: picked up, call later, not reachable, and others.
- Bulk WhatsApp: each `wa.me` chat opens with a saved message, and the user presses send.
- CSV import with column matching and a duplicate check. Tags. CSV export.

### 3.12 Client portal

- A client gets their own login to see their projects, work done, payments and photos.
- Clients can comment, record voice notes and approve or close items (`client_approved`, `client_close_confirmed`).

## 4. Cross-cutting patterns worth copying

- **Proof on every entry:** who, when, a photo and GPS. Records are immutable after verification; only an admin can change them, and the change is audited.
- **One status word per request**, visible to everyone.
- **Auto-creation chains:**
  - attendance → labour expense → pending payment
  - plan or subtask material → draft indent
  - part delivery → new draft for the balance
- **Exception-only alerts.** Routine events stay silent.
- **Settlement locks** that close past periods.
- **Free logins for the people being tracked.** Only "core" operating seats are paid.
- **Excel in and out:** import catalogue, BOQ, workers and vendors. Export PDF ledgers and reports.
- **India specifics:**
  - ₹ and the lakh/crore format (₹1.82 Cr, ₹2.1L)
  - GST, GSTIN, HSN/SAC
  - Hindi-English terms: hajiri, thekedar, mistri, chowk labour, kharchi, muster, challan, indent, GRN
- **Offline-tolerant punches** through a local queue.

## 5. Observed tech stack

**App (web console):**
- Flutter, one codebase for Android, iOS and web (CanvasKit, Inter font).
- Firebase:
  - Firestore (collections seen: `users`, `projects`, `sites`, `stores`, `materials`, `requests`, `payments`, `dailyPayments`, `expenses`, `vendors`, `contractors`, `labours`, `chowkLabours`, `tasks`, `subtasks`, `workPlans`, `issues`, `machines`, `machineRequests`, `leaveRequests`, `settlements`, `vendorSettlements`, `contractorSettlements`, `labourSettlements`, `salesInvoices`, `proformaInvoices`, `billingMilestones`, `clientPayments`, `notifications`, `approvals`, `roles`)
  - Auth with phone + reCAPTCHA and Google sign-in
  - Cloud Functions in region `asia-south2` (Delhi)
  - Push notifications, presumably FCM
- Google Maps JS API (geofence, routes).
- Razorpay checkout for subscriptions.
- pdf.js for viewing PDFs. Excel (OOXML) import and export.
- Wakelock and toasts.

**Signup form:** name, company name, email, mobile, optional GSTIN, password, confirm password. It starts a 14-day trial with no card, and it creates a company workspace (tenant: `companyID`).

**Marketing site:** a static, SEO-heavy site with a large set of pages:
- module pages and pages per role
- city pages (Delhi, Mumbai, Bangalore, Hyderabad, Pune) and country pages (US, AE, AU)
- competitor comparison pages ("vs" Powerplay, Onsite, RDash)
- a glossary and blog
- free calculators: brick, concrete, steel, plaster, tile, paint, labour cost, house cost, UAE VAT
- free Excel templates: DPR, BOQ, muster roll, stock register, indent, RA bill, work order, measurement book, petty cash, site diary, cement register

## 6. Pricing model

Pricing is limit-based, not feature-gated. Every module is in every plan.

| Plan | List price/mo | Launch price/mo (70% off, till 31 Mar 2027) | Yearly | Core users | Active projects |
|---|---|---|---|---|---|
| Starter | ₹5,998 | ₹1,799 | ₹19,799 | 3 | 5 |
| Growth | ₹9,998 | ₹2,999 | ₹32,999 | 6 | 12 |
| Scale | ₹17,998 | ₹5,399 | ₹59,399 | 12 | 30 |

- Add-ons: +1 core user ₹419/mo; +1 active project ₹239/mo.
- 18% GST is added on top.
- Billing cycles: monthly, quarterly, half-yearly or yearly. Yearly is about 1 month free.
- The launch price is kept for as long as the customer stays subscribed.

## 7. Build plan for our own version (when asked)

**MVP order:**
1. Multi-tenant auth: company → users with roles → free roles.
2. Projects, sites and stores.
3. Material indent flow and computed stock.
4. Selfie and GPS attendance, with a geofence and day types.
5. Attendance-to-payment chain, with advances and settlements.
6. Vendors, bills and ledgers (PDF).
7. DPR.
8. Owner dashboard with exception alerts.
9. Then: BOQ import, invoices and GST, CRM, client portal, transport, and subscription billing.

**Stack options:**
- **A:** Flutter + Firebase. This matches the reference app and gives the fastest path to Android, iOS and web from one codebase.
- **B:** Next.js web app with an Expo/React Native mobile app, on Supabase (Postgres + RLS + storage). This is the better choice for relational accounting data and reporting.

**Differentiators to consider:**
- Tally export
- TDS calculation
- Automatic follow-up reminders in the CRM
- A real offline mode
- A Hindi and regional-language UI
