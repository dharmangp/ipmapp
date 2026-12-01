# Stage 7A (Clients: CRM, client portal, design approvals): acceptance, local

Run on 2 Dec 2026 against the local Supabase stack, on branch `stage-7a-clients`, after the review fixes.

## Automated suites

| Suite | Result |
|---|---|
| `npx supabase test db` | **PASS**: 54 files, 863 checks |
| `flutter analyze` | No issues |
| `flutter test` | **PASS**: 283 tests |

## Scripted run (database, as each person)

The firm is "Mehta Interiors" (free forever). The team:
- Asha (admin)
- Ravi (project manager)
- Devika (designer)
- Sunil (site engineer)

The lead is Mrs Kapoor. Each step called the database functions the app calls, signed in as the person named. The script is kept locally at `.superpowers/ledgers/stage-7a/accept7a.sql`.

| # | Check | Result |
|---|---|---|
| 1 | Ravi adds the lead Mrs Kapoor (`09820012345`) with a follow-up today, then the reminder sweep runs twice. | Pass: Ravi gets **1** follow-up notification |
| 1.1 | Ravi logs a connected call with the next follow-up in 2 days. | Pass: **Contacted**, phone stored as `+919820012345` |
| 1.2 | A second lead with `+91 98200 12345` is added. | Pass: refused with **duplicate_lead** |
| 1.3 | A 3-row CSV (new, the Kapoor number, no phone) is imported. | Pass: 1 added, duplicate at row 1, row 2 invalid |
| 2 | Ravi converts the lead into "Kapoor Residence". | Pass: lead **Won**, linked to the project |
| 2.1 | The client's invitation. | Pass: `{client}`, carrying the project |
| 2.2 | Mrs Kapoor signs in with that phone and accepts. | Pass: her portal lists **Kapoor Residence** only |
| 3 | She reads the firm's tables directly (projects, activities, issues, variations). | Pass: **0 rows** |
| 3.1 | Her portal view. | Pass: 5 phases; the living-room photo but **not** the issue photo; 1 shared DPR; balance due ₹1,18,000 |
| 3.2 | She opens Bose Villa, a project she isn't on. | Pass: **not_authorized** |
| 4 | Devika sends "Kitchen laminate" (Oak and Walnut, with files), which blocks activity 16. Starting activity 16 is tried. | Pass: refused with **approvals_pending** |
| 4.1 | Mrs Kapoor asks for "something darker". Devika sends R2 (Wenge), and Mrs Kapoor approves it. | Pass: **approved R2**, with all 3 options and both responses kept |
| 4.2 | Activity 16 is started again. | Pass: **in progress** |
| 4.3 | Devika raises a change after approval (matt finish, ₹2,500), and Mrs Kapoor approves it. | Pass: variation **approved by the client** |
| 5 | Mrs Kapoor signs off the snag list, then tries the handover sign-off with a snag still open. | Pass: refused with **open_snags** |
| 5.1 | The handover activity is marked done before her sign-off. | Pass: refused with **signoff_pending** |
| 5.2 | The snag is closed, she signs off the handover, and the handover activity is marked done. | Pass: **done** |
| 6 | The firm's trial ends (read-only grace), then the client comments. | Pass: the comment is saved |
| 6.1 | Devika sends an approval in the same grace. | Pass: refused with **firm_read_only** |

## Web run (localhost:3000)

| # | Check | Result |
|---|---|---|
| 7 | Ravi opens Leads → All. | Pass: Leads appears in the nav. The view chips (Today, Tomorrow, Overdue, Open, All) and the stage chips show. Rows: "Mrs Kapoor · Won · Last call: Connected · 4 Dec" and "Mr Shah · New" |
| 8 | Ravi opens Mrs Kapoor. | Pass: contact, source, area, the 3BHK tag and the owner. The stage chips are locked at Won. The follow-up on 4 Dec shows with its note. Call, WhatsApp, Log call, Edit lead and Open project are offered, and the call history is listed |
| 9 | Devika opens the Kitchen laminate approval. | Pass: Changes asked, R3, with the details and the linked activity 16. R3 has no options yet, so Send is disabled. R2 (Wenge, approved by Mrs Kapoor) and R1 (Oak and Walnut, "Something darker, please") show below |
| 10 | Mrs Kapoor signs in. | Pass: the portal home shows one card, "Kapoor Residence · 1 % · Mehta Interiors · Next: Site Cleaning & Preparation", and there is **no firm navigation**. The bell shows 2 |
| 11 | Payments tab. | Pass: "Balance due ₹1,18,000", with INV/2026-27/0001 and its balance |
| 12 | Handover tab. | Pass: the snag list (closed) and both sign-offs with their dates and comment |
| 13 | Comments tab. | Pass: her comment and the composer |

The approval answer itself (pick an option, then Approve) is covered by step 4.1 and by `portal_test.dart`. The browser run caught the item at R3, where nothing was waiting for the client.

## Windows

- `scripts/build-all.ps1 -Env local -Skip android` produced the web build and `ipmapp.msix` (54 MB), signed with `CN=IPMAPP Local Dev`. The signature is **Valid**.
- The package was not reinstalled or opened by hand.

## Found and fixed before acceptance

A fresh whole-branch review on the most capable model found 1 critical issue, 4 important ones and 11 minor ones. Each critical and important one was fixed with a test that failed first. The tests are in `supabase/tests/database/053_stage7a_review_fixes.test.sql` and `app/test/features/growth/review_fixes_7a_test.dart`.

- **Critical:** a client could list the firm's members and read every profile, including other clients' phone numbers. Now a client sees only themselves, and Team is gone from the client's navigation.
- **Important:**
  1. The portal's firm preview showed invoices to staff without money rights. It now carries money only for accounts or money rights.
  2. Older project paths let a client upload files, raise issues, or be made the owner of work. They are now for staff only.
  3. The firm's comment thread was shown in the portal. Comments are now internal unless marked "Visible to the client". A client's own comments are always visible.
  4. Converting a lead could change another person's pending invitation, and could link a contact that wasn't confirmed. It now creates its own client invitation and links only confirmed contacts.

The minor findings are kept in the stage ledger. The main ones:
- a client can fetch options the designer hasn't sent yet through the API
- the CSV export has no BOM and no formula guard
- a client can deep-link to firm pages (the server refuses them, so an error page shows)
- after a handover sign-off, the portal still offers Accept and Not yet (seen in the web run)

## Notes

1. Push notifications (FCM) are still deferred. Reminders go to the in-app inbox, and by email for people who turn email on.
2. Earlier in the stage, `024_punches` failed when run just after midnight IST, because its fixture's punch times cross midnight. That flake was there before Stage 7A. The file passes at other times, including in the final run above.
