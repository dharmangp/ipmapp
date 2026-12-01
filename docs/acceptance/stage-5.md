# Stage 5 (Money): acceptance, local

Run on 1 Dec 2026 against the local Supabase stack, on branch `stage-5-money`, after the review fixes.

## Automated suites

| Suite | Result |
|---|---|
| `npx supabase test db` | **PASS**: 40 files, 670 checks |
| `flutter analyze` | No issues |
| `flutter test` | **PASS**: 222 tests |

## Scripted run (database, as each person)

Local test team in "Mehta Interiors" (free forever):
- Asha (admin)
- Anil (accountant)
- Ravi (project manager)
- Priya (purchase manager)
- Sunil (site engineer on Sharma Residence)
- Raju (rider)

Vendors are Shree Traders (30 credit days) and Steel House.

Each step called the same database functions the app calls, signed in as the person named. The script is kept locally, not committed, at `.superpowers/ledgers/stage-5/accept5.sql`.

| # | Check | Result |
|---|---|---|
| 1 | Asha saves the firm profile (GSTIN `27AAPFU0939F1ZV`, state 27, address, bank, terms). Ravi sets Sharma's budgets: Site expenses ₹5,000, Material ₹10,000. | Pass |
| 2 | Sunil records a ₹6,000 petty-cash slip (scaffolding hire) with a photo; Ravi approves it. | Pass: approved, **over budget**, and Asha's Home card counts it |
| 3 | Sunil's request (cement 50, TMT 200) is approved; Priya buys cement from Shree Traders and TMT from Steel House; Raju delivers 30 of 50 cement and all the TMT. | Pass: **PO-0001** Shree Traders with **GRN-0001 (variance)**; **PO-0002** Steel House with **GRN-0002** |
| 4 | Anil records bill A-17 for 30 bags at ₹430, where the PO rate is ₹420, with GST 18 %. | Pass: total ₹15,222, **rate mismatch** flagged, due in 30 days, in the payment queue |
| 5 | Anil pays ₹10,000 against A-17 by UPI and tries to confirm his own payment; Asha confirms it. | Pass: Anil is **refused** (not authorised); Asha's confirm sets it **confirmed**; outstanding and ageing both ₹5,222 |
| 6 | Tax invoice for ₹1,00,000 at 18 %, Maharashtra client. A second draft for a Karnataka client. | Pass: **INV/2026-27/0001**, CGST ₹9,000 + SGST ₹9,000, total ₹1,18,000. The Karnataka draft has **IGST ₹18,000** and no CGST |
| 7 | The public link is opened by an anonymous caller; then the link is reset and the old link is opened again. | Pass: the number is returned; after the reset the old link returns **nothing** |
| 8 | A ₹50,000 receipt is allocated to the invoice; then a ₹11,800 credit note is issued against it. | Pass: balance due **₹68,000**, then **₹56,200** (CN/2026-27/0001) |
| 9 | Ledgers for Shree Traders and for the Sharma client. | Pass: vendor owes ₹5,222; client owes ₹56,200 |
| 10 | The TMT request is a GST purchase delivered 2 days ago, with no bill. | Pass: listed under **GST bills missing** (PO-0002 Steel House) |

## Web run (localhost:3000)

| # | Check | Result |
|---|---|---|
| 11 | Asha's Home. | Pass: Money card reads "2 heads over budget" and "1 GST bills missing" |
| 12 | Sharma Residence → Money. | Pass: Material ₹15,222 of ₹10,000 and Site expenses ₹6,000 of ₹5,000, both marked over; "₹13,600 ordered, not billed"; Invoiced ₹1,06,200, Received ₹50,000, **Balance due ₹56,200** |
| 13 | Money → Expenses (All). | Pass: "Scaffolding hire, 3 days · ₹6,000 · Approved" with the **Over budget** chip |
| 14 | Money → Purchases. | Pass: queue "Shree Traders · A-17 · ₹5,222 · Due 31 Dec 2026"; GST bills missing PO-0002; unbilled order PO-0002 ₹13,600 · GRN-0002; payment ₹10,000 Confirmed · UPI |
| 15 | Money → Invoices → INV/2026-27/0001. | Pass: CGST ₹9,000, SGST ₹9,000, total ₹1,18,000, "Rupees One Lakh Eighteen Thousand Only", bank details and terms; buttons PDF, Copy public link, Reset link, Record receipt, Credit note, Cancel |
| 16 | The public link, opened with no session. | Pass: read-only invoice with Download PDF. A made-up token shows "This invoice link is no longer valid." |

## Windows

- `scripts/build-all.ps1 -Env local -Skip android` produced the web build and `ipmapp.msix` (56 MB), signed with `CN=IPMAPP Local Dev`. The signature is **Valid**.
- The package was **not reinstalled or opened by hand** (note 3).

## Found and fixed before acceptance

A fresh whole-branch review found no critical issues, 9 important ones and 12 minor ones. Two of the minor ones were raised to important. Every fix has a test that failed first:
- `supabase/tests/database/039_stage5_review_fixes.test.sql`
- `app/test/features/accounts/review_fixes_test.dart`

The fixes:
- **Invoices and milestones:**
  - A milestone can be billed by only one tax invoice, and issue checks it again.
  - A proforma no longer marks its milestone invoiced.
  - A fully credited invoice frees its milestone.
- **Credit notes** lock the original invoice, so two credit notes or a credit note and a receipt can't both use the same balance.
- **Firm details on invoices:** issued invoices keep the firm's details as they were on the day of issue, so a later bank change doesn't alter invoices already sent.
- **Bills:** a cancelled bill's number can be entered again.
- **Vendors:** a vendor edit from the older Materials screen no longer wipes credit days, rating, notes or the active flag.
- **Settling a vendor:** now asks for confirmation and an up-to date (default yesterday).
- **Purchase orders:**
  - A bill from a PO skips lines where nothing arrived.
  - Such POs are no longer listed as missing a GST bill.
- **Advances and receipts:** vendor advances and unallocated receipts can now be applied to bills and invoices later, from the Purchases tab and the project Money tab.
- **Isolation:** balance helpers are no longer callable from the app, so one firm can't read another firm's balances.
- **Deliveries:** two deliveries in the same firm at once can no longer deadlock.
- **Vendor sheet:** opening an existing vendor crashed. The new Settle test caught this.

## Notes

1. **Photo steps.** The slip and bill photos need the file dialog, so steps 1 to 10 went through the database functions directly. The expense and bill sheets are covered by `money_hub_test`.
2. **Reload loses the page.** Reloading the web app on a deep link (for example an invoice) lands on Home, because the splash screen sends a signed-in person Home. This is Stage 1 behaviour. Shared invoice links (`/#/i/…`) are not affected.
3. **Windows hands-on.** Install the new `ipmapp.msix` and open Money once to confirm it renders.
4. **Invoice links from phone builds** use `PUBLIC_WEB_URL`. Set it for staging and production builds; the web app uses its own address.
5. **Minor wording.** Counts of 1 read as plurals ("1 GST bills missing").
6. **Deferred minors.** The review's remaining minor findings are listed in the Stage 5 hand-off.
