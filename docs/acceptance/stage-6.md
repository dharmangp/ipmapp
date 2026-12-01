# Stage 6 (Site reporting): acceptance, local

Run on 1 Dec 2026 against the local Supabase stack, on branch `stage-6-site-reporting`, after the review fixes.

## Automated suites

| Suite | Result |
|---|---|
| `npx supabase test db` | **PASS**: 48 files, 769 checks |
| `node scripts/test-functions.mjs` (Edge Functions against a Resend stub) | **PASS**: 13 checks |
| `flutter analyze` | No issues |
| `flutter test` | **PASS**: 253 tests |

## Scripted run (database, as each person)

The test team is the same as in Stage 5, in "Mehta Interiors" (free forever):
- Asha (admin)
- Anil (accountant)
- Ravi (project manager)
- Priya (purchase manager)
- Sunil (site engineer on Sharma Residence)
- Raju (rider)

The vendor is Steel House. Each step called the database functions the app calls, signed in as the person named. The script is kept locally, not committed, at `.superpowers/ledgers/stage-6/accept6.sql`.

| # | Check | Result |
|---|---|---|
| 1 | Sunil raises a concrete-mixer request (machine, 2 days, needed tomorrow) and submits it. Ravi approves it. Priya assigns Steel House and rider Raju at ₹3,000. Raju picks up and drops, with a photo each time. | Pass: **TM-0001**, completed, 1 pickup photo and 1 drop photo, rider Raju |
| 1.1 | Anil records Steel House bill SH-9 linked to the request. | Pass: the bill links to **TM-0001** |
| 2 | Today's DPR for Sharma. The plan has Ramesh and Mohan; Ramesh is present and Mohan is absent. | Pass: manpower **planned 2, present 1** |
| 2.1 | Sunil logs 40 % progress with one photo. | Pass: work done shows **40 %, 1 photo** |
| 2.2 | 30 bags of cement are delivered; Sunil records 10 bags used. | Pass: received 30, used 10, **site stock 20** |
| 2.3 | An issue ("Water leak at the shaft") and tomorrow's plan. | Pass: the issue is listed; tomorrow shows 1 person |
| 2.4 | Sunil saves the safety, hindrance and weather notes and submits. A later progress update the same day. | Pass: still **submitted** with **1** work row (the snapshot holds) |
| 2.5 | Sunil records more material use on the submitted day. | Pass: refused with **already_submitted** |
| 2.6 | Ravi reopens the DPR. | Pass: **draft**, now with 2 work rows |
| 2.7 | Sunil submits again; Ravi shares it with the client. | Pass: submitted, **shared** |
| 3 | An off-site punch for Ramesh at Sharma. | Pass: one notification each for **Asha, Ravi and Sunil**, the project's attendance markers and the admin |
| 3.1 | Site expenses ₹1,500 against a ₹1,000 budget; `raise_alerts()` runs twice. | Pass: Asha gets **1** budget alert |
| 4 | Asha turns email on for Low stock. With a threshold of 15, two uses take stock from 20 to 14 and then 13. | Pass: **1** low-stock alert. An email "Low stock · Cement OPC 53" is queued to Asha |
| 4.1 | The `send-emails` function runs against the Resend stub. | Pass: Asha's email is **sent** (provider id `stub-1`) |
| 5 | Anil schedules a weekly payments report to two addresses at 07:00 IST. The 08:00 sweep claims it; a 09:00 sweep runs again. | Pass: claimed **once**; the second sweep claims 0 |
| 5.1 | The run completes. | Pass: 2 emails queued with `payments-2026-11-23.pdf`. The PDF build and delivery through the stub to 2 recipients are covered by the function suite (note 1) |
| 6 | Dashboards. | Pass: Asha has **owner, pm, site, accounts**; Sunil has **site** only |

## Web run (localhost:3000)

Run on the database left by the scripted run (signed in with the local test password).

| # | Check | Result |
|---|---|---|
| 7 | Asha's Home. | Pass: the bell shows **3**. The sections read, in order: **Firm overview** (Sharma with a health dot and ₹5,200 spent, expenses this month ₹1,500, 1 item low on stock), **Your projects** (slipping activities with days late), **Site today** (Planned 2 · Present 1, today's plan, the open issue "Water leak at the shaft") and **Accounts** (owed to vendors ₹3,000). The Stage 4 off-site card stays below them. |
| 8 | Asha opens the inbox. | Pass: three unread items (budget crossed, low stock, off-site punch). Tapping the off-site punch marks it read, opens **Labour → Today** with Ramesh's punch flagged off-site 420 m, and the badge drops to **2** |
| 9 | The account menu. | Pass: it has **Notification settings** |
| 10 | Reports → Spend by head. | Pass: a preview table (Labour ₹700, Material ₹3,000, Site expenses ₹1,000 / ₹1,500 marked **Over**) with PDF and Excel buttons. The emailed-reports list shows the weekly payments schedule to 2 addresses at 07:00 IST. The Excel download itself was not clicked in the browser (note 4) |
| 11 | Sunil's Home. | Pass: only **Site today**, no owner, PM or accounts sections |
| 12 | Sunil opens today's DPR for Sharma. | Pass: **Submitted · Shared with client**, "Submitted by Sunil Site on 1 Dec 2026", weather Clear. The six sections are read-only, and next-day is disabled on today |
| 13 | Sunil steps back to yesterday's DPR. | Pass: a **Draft** with editable weather and manpower note, "Log progress", the two cement uses (6 and 1 bag) each with a delete button, and the "Record material used" form |
| 14 | Sunil opens TM-0001. | Pass: completed machine request with the status steps, vendor, rider and times. **No agreed amount is shown** to him (review fix 4) |
| 15 | Sunil raises a tool request ("Tile cutter", 3 days) and submits it. | Pass: **TM-0002**, Pending approval; Days showed for Tool and From/To were hidden. He gets Cancel only, with no Approve |

## Windows

- `scripts/build-all.ps1 -Env local -Skip android` produced the web build and `ipmapp.msix` (54 MB), signed with `CN=IPMAPP Local Dev`. The signature is **Valid**.
- The package was not reinstalled or opened by hand.

## Found and fixed before acceptance

A fresh whole-branch review on the most capable model found no critical issues, 7 important ones and 11 minor ones. Every important finding was fixed, each with a test that failed first. The new tests are in:
- `supabase/tests/database/047_stage6_review_fixes.test.sql`
- `app/test/features/site/transport_dpr_test.dart` (the last two tests)
- `scripts/test-functions.mjs` (the idempotency-key check)

The fixes:
1. A stock item's timeline no longer breaks once a DPR has recorded material use; it shows "Used on site".
2. The email outbox stops after 5 tries even when a sender crashes mid-send. Each email carries its outbox id as Resend's idempotency key, so a retry is never delivered twice.
3. A scheduled report left half-done by a crashed function is picked up again after 15 minutes instead of being lost.
4. The agreed transport amount is hidden from people without rate, purchase or accounts rights, both in the list and at the table.
5. DPR material use and DPR submit take the same firm lock as the other stock writes. A concurrent transfer can no longer take stock below zero, and a use can no longer slip past a submit.
6. A DPR saved offline is sent as soon as that DPR is opened again with a connection.
7. Tests now cover that signed-in users can't call the service functions, and that a schedule whose creator has lost access fails its run instead of sending.

The minor findings are kept in the stage ledger for a later pass. The main ones:
- a schedule can be saved for a report its creator can't read
- Devanagari names print as `?` in PDFs
- Excel money cells are text, not numbers

## Notes

1. The two report emails in step 5.1 point at a PDF path the script made up. `send-emails` therefore failed them 5 times and then stopped, which is the retry cap working as intended. The real path (building the PDF, uploading it and sending it to 2 recipients) passes in `scripts/test-functions.mjs`.
2. Push notifications (FCM) are not in this stage, by the owner's decision. Email goes through Resend. Locally there is no key, so emails are only ever sent to the stub.
3. In staging and production, the vault entries `functions_url` and `service_role_key` and the function secrets must be set before alerts and scheduled reports go out. See `docs/operations.md`.
4. Exports were not downloaded in the browser pane. The widget tests check that the Excel and PDF buttons save `.xlsx` and `.pdf` files, and `site_core_test` reads the Excel workbook back.
5. Transport thumbnails in steps 14 and 15 show placeholders, because the scripted run registered the photo paths without uploading any image bytes.
