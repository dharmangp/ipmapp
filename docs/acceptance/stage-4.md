# Stage 4 (Labour): acceptance, local

Run on 1 Dec 2026 against the local Supabase stack, on branch `stage-4-labour`.

## Automated suites

| Suite | Result |
|---|---|
| `npx supabase test db` | **PASS**: 30 files, 511 checks |
| `flutter analyze` | No issues |
| `flutter test` | **PASS**: 189 tests |

## Scripted run (database, as each person)

Local test team in "Mehta Interiors" (free forever): Asha (admin), the accountant, Sunil (site engineer), Ramesh (labour, linked to the worker Ramesh) and Ganesh (contractor, linked to "Ganesh POP Works"). The phone-less worker "Mohan Mason" has no login. Projects: Sharma Residence (site at 19.1, 72.85) and Kapoor Villa.

Each step called the same database functions the app calls, signed in as the person named (note 1). The script is kept locally, not committed, at `.superpowers/ledgers/stage-4/accept4.sql`.

| # | Check | Result |
|---|---|---|
| 1 | Ramesh punches in 10 m from the site, then out. The punch-in is sent a second time, as an offline retry would. | Pass: day is **present**, not off-site, 2 punches stored (the repeat is stored once) |
| 2 | Ganesh punches in 500 m from the site with a crew of 8. | Pass: **off-site, 500 m** |
| 3 | Sunil confirms the crew at 7. | Pass: **confirmed 7** |
| 4 | Sunil marks crew attendance for Mohan Mason, who has no phone. | Pass: Sunil sees 3 people, 1 marked |
| 5 | A shift open for more than 12 hours is closed by the nightly job. | Pass: 1 closed, day is **missed_punch_out** |
| 6 | Sunil corrects an Absent day to Present ("Forgot to mark"). | Pass: the day is **flagged** for review |
| 7 | Ramesh is planned at both sites for tomorrow. | Pass: conflict "Ramesh at Kapoor Villa and Sharma Residence" |
| 8 | Ganesh requests ₹50,000 (running bill). Asha approves, the accountant marks it paid by UPI, then tries to confirm it. | Pass: the accountant's confirm is **refused** (not authorised); Asha's confirm sets it **confirmed** |
| 9 | Chowk labour: 3 masons × ₹900 × 2 days. | Pass: **₹5,400**, pending |
| 10 | November salary sheet for Ramesh: 2 present days, ₹500 advance outstanding. | Pass: gross ₹1,400, recovered ₹500, net ₹900 |
| 11 | Mohan Mason is settled up to the corrected day, then that day is corrected again. | Pass: refused with **period_settled** |

## Web run (localhost:3000)

| # | Check | Result |
|---|---|---|
| 12 | Sunil opens Labour → Today, Sharma Residence. | Pass: Mohan Mason "Present · Punch in · crew"; Ramesh "Present · Punch in · Punch out"; Ganesh POP Works shows the red chip **Off-site 500 m** and "8 people · confirmed 7" |
| 13 | Sunil opens Labour → Plan for tomorrow. | Pass: red banner "Ramesh is booked at Kapoor Villa and Sharma Residence" |
| 14 | Ramesh signs in and opens My attendance. | Pass: Punch in button, Earned ₹2,100 · Paid ₹500 · In process ₹0, and "1 Dec · Present" under December 2026. The nav shows Attendance, not Labour |

## Windows

- `scripts/build-all.ps1 -Env local -Skip web,android` produced `ipmapp.msix` (55 MB), signed with `CN=IPMAPP Local Dev`. The signature is **Valid**.
- The package was **not reinstalled or opened by hand** (note 3).

## Found and fixed before acceptance

The whole-branch review found 4 critical and 10 important issues. All were fixed with a test that failed first; see `supabase/migrations/20261204000008_stage4_review_fixes.sql` and `supabase/tests/database/029_stage4_review_fixes.test.sql`. The main ones:

- A punch photo path is now checked: the file must exist under that punch's own folder.
- Settled and approved salary months can no longer be changed by a late punch, crew marking or the nightly job.
- A monthly worker's pay starts on the joining date, not on the first of the month.
- Allowances and deductions on approved salary sheets now count in the balance.
- Office staff can void a payment entered by mistake.
- Punching works offline, and a punch queued while a sync is running is never lost.
- The person sheet has Ledger PDF and attendance PDF buttons.

## Notes

1. **Photo steps.** Every punch and crew marking requires a photo, and the test browser can't choose a file or use a camera. So steps 1 to 11 ran through the database functions directly. The punch sheet, the offline queue and its retry are covered by `my_attendance_page_test` and `labour_core_test`. To check by hand, punch in once from a phone with the network off, then turn it on.
2. **Times on the web.** The Today board shows punch times in the browser's own time zone. Days are always counted in IST on the server.
3. **Windows hands-on.** Install the new `ipmapp.msix` and open Labour → Today once to confirm it renders.
4. **Deferred minors.** The review's minor findings are listed in the Stage 4 hand-off and are not fixed in this stage. Among them: salary "Mark paid" has no confirmation step and always uses bank and today's date; chowk and payment dates are always today; repeated crew marking stores a second punch.
