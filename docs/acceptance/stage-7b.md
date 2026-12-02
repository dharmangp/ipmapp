# Stage 7B (BOQ, Measurement Book, running bills, Tally export): acceptance, local

Run on 2 Dec 2026 against the local Supabase stack, on branch `stage-7b-boq-tally`, after the review fixes.

## Automated suites

| Suite | Result |
|---|---|
| `npx supabase test db` | **PASS**: 59 files, 929 checks |
| `flutter analyze` | No issues |
| `flutter test` | **PASS**: 302 tests |

## Scripted run (database, as each person)

The firm is "Mehta Interiors LLP" (Maharashtra, state 27). The team:
- Asha (admin)
- Ravi (project manager)
- Devika (designer)
- Sunil (site engineer)
- Anil (accountant)
- Mr Sharma (the client, on Sharma Residence)

The script is kept locally at `.superpowers/ledgers/stage-7b/accept7b.sql`.

| # | Check | Result |
|---|---|---|
| 1 | Devika imports a 5-line BOQ into a new phase. One line has qty 0. The TV unit has rate ₹45,000 against an amount of ₹50,000. The wardrobe is given by amount only. | Pass: **4 added**, row 3 invalid, row 4 reported as rate ≠ amount. The wardrobe rate is worked out as ₹1,500/sqft |
| 1.1 | The BOQ items phase. | Pass: **4 activities**, one per line |
| 2 | Sunil measures all 12 sqm of the kitchen base shutters and 48 of the 96 sqft of the wardrobe. | Pass: the shutters are **100 % done** and the wardrobe is **50 % in progress** |
| 3 | Devika raises a change order of +3 shutters, and Mr Sharma approves it in the portal. | Pass: the shutters' contract becomes **15 sqm / ₹63,000** |
| 3.1 | BOQ totals. | Pass: contract **₹2,91,000**, done **₹1,22,400** |
| 4 | Ravi raises a running bill for 8 sqm, then tries 5 more when only 4 are left. | Pass: the second bill is refused with **over_billed** |
| 4.1 | Anil issues the running bill. | Pass: **INV/2026-27/0001**, ₹39,648 (₹33,600 + 18 % GST) for 8 sqm |
| 5 | Anil previews all five Tally voucher types for the period (a purchase bill, the issued bill, a receipt, a vendor payment and a salary line). | Pass: one voucher of each type, and **all balance** |
| 5.1 | He maps Shree Traders to "Shree Traders (Creditor)". | Pass: the purchase voucher uses the mapped name |
| 5.2–5.4 | He exports Purchase, then exports again. | Pass: the first export logs 1; the second logs **0** and skips 1; nothing is left to export |

## Web run (localhost:3000)

Signed in as Asha in the browser:
- The BOQ tab on Sharma Residence shows "Import BOQ" and "Running bill" and the totals contract ₹2,91,000, done ₹1,22,400, billed ₹33,600.
- Under Kitchen, 1.1 shows 12 / 15 sqm, "changes +3 sqm · billed 8 sqm" and contract ₹63,000; 1.2 shows 0 / 6 rmt. Under Bedroom, the wardrobe shows 48 / 96 sqft at ₹1,500 each.
- Money → Tally export shows the five voucher-type chips, the period (last month by default), "Include already exported", Export Tally XML, Day book (Excel) and "Ledger names". The export log lists both Purchase exports by Anil (1 item, then 0 items).

## Windows

The release MSIX was built (54 MB) and signed with the local `CN=IPMAPP Local Dev` certificate. Its signature checks as Valid.

## Found and fixed before acceptance

A fresh whole-branch review on the most capable model found 1 critical issue, 5 important ones and 14 minor ones. Each critical and important one was fixed with a test that failed first. The tests are in:
- `supabase/tests/database/058_stage7b_review_fixes.test.sql`
- `app/test/features/contracts/review_fixes_7b_test.dart`
- `app/test/features/contracts/boq_test.dart`
- `app/test/features/accounts/invoices_test.dart`

- **Critical:** saving a running bill in the invoice editor dropped its BOQ links, so the same work could be billed again. The editor now keeps the links, and the server refuses a re-save that would drop them.
- **Important:**
  1. A project manager could raise a running bill but not open the invoice, and the accountant got no button. The button now shows for either role. Someone without money rights gets "sent to accounts" instead of the invoice page.
  2. The wages journal sent advance recovery to "Staff advances" instead of settling the worker's own ledger, where the advance was paid. Fixed.
  3. Credit notes went to Tally as Sales vouchers. They now export as Credit Note vouchers.
  4. BOQ amounts from spreadsheet formulas, which carry many decimals, made rows invalid. Numbers are now parsed and rounded to the paisa.
  5. Two parties with the same name, such as two workers called Ramesh, merged into one Tally ledger. Default names that collide now get a short suffix.

The minor findings are kept in the stage ledger. The main ones:
- re-exporting with "include exported" duplicates vouchers in Tally (no REMOTEID yet)
- the GST ledger masters carry no GST tax types
- petty-cash top-ups aren't exported
- a long BOQ is scheduled as a run of one-day activities, which stretches the phase

## Notes

1. Running bills are created as drafts. Accounts (`accounts.manage`) checks and issues them; a project manager can create drafts only from measured BOQ quantities.
2. The Tally XML follows TallyPrime's import format:
   - ledger masters come first, then the vouchers
   - a debit is `ISDEEMEDPOSITIVE` Yes with a negative amount
   - the company name is the firm's legal name

   Importing into a real TallyPrime company was not tried here.
