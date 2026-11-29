# Stage 3 (Materials and FF&E): acceptance, local

Run on 29 Nov 2026 against the local Supabase stack, on branch `stage-3-materials`.

## Automated suites

| Suite | Result |
|---|---|
| `npx supabase test db` | **PASS**: 21 files, 376 checks |
| `flutter analyze` | No issues |
| `flutter test` | **PASS**: 156 tests |

## Web run (localhost:3000)

Local test team in "Mehta Interiors" (free forever): Asha (admin), Ravi (project manager), Priya (purchase manager), Sunil (site engineer on Sharma Residence) and Raju (rider). Priya imported a 10-item catalogue and added the vendor Shree Traders. Asha added the store "Main Store".

| # | Check | Result |
|---|---|---|
| 1 | The catalogue was loaded with `import_catalog_items` (10 rows, as the import screen sends them). The column-mapping screen itself was not driven by hand (note 1). | Pass (note 1) |
| 2 | Sunil raised MR-0001 for Sharma Residence in the app: Cement OPC 53 × 50 at ₹420 (rate filled from the catalogue) and TMT 12mm × 200 at ₹68, then submitted it. It shows as Pending Approval. | Pass |
| 3 | Asha saw "1 request waiting for approval" on Home and opened it from there. She approved it with the TMT rate marked Wrong ("Rate marked wrong" shows on the line). She then assigned Raju as rider and Shree Traders for cement, and marked it Picked up. | Pass |
| 4 | Raju recorded cement 30 and TMT unavailable (through `record_delivery`; see note 2). Site stock reads 30 bags. Exactly one balance draft, MR-0002, holds cement 20 and TMT 200. A second delivery was refused with `invalid_state`. | Pass |
| 5 | Raju recorded a GST bill on credit (note 2). Asha verified MR-0001 in the app. Afterwards the page offers no actions, even to the admin. | Pass |
| 6 | Transferred 10 bags from the site to Main Store in the app (TR-0001: Picked up, then Received). Site reads 20, store 10. A 50-bag transfer (TR-0002) was refused at pickup with "Not enough stock at Sharma Residence for that." and then cancelled. | Pass |
| 7 | Set the cement minimum at the site to 25 and starred the item. Stock shows "20 bag · min 25 bag · Low". Home's Stock watch card lists "Cement OPC 53 · Sharma Residence · 20 bag" in red and Main Store 10 bag. | Pass |
| 8 | On the project's FF&E tab, Asha added "Sofa 3-seater" (Living, Urban Ladder, budget ₹45,000, linked to activity 19). She marked it Approved, ticked it in Select to order and ordered it: "Draft MR-0003 created", and the sofa shows Ordered · MR-0003. MR-0003 was run to delivery (note 2), after which the sofa shows Delivered and the summary reads "Budget ₹45,000 · Actual ₹45,000". Excel and PDF export were not clicked (note 3). | Pass (note 3) |
| 9 | Merged "Gypsum Board 12.5mm" into "Gypsum board (Saint-Gobain)" from the Catalogue tab. One item remains, and cement stock at the site and the store is unchanged (20 and 10). | Pass |

## Windows

- `scripts/build-all.ps1 -Env local -Skip web,android` produced `ipmapp.msix` (55 MB), signed with `CN=IPMAPP Local Dev`. The signature is **Valid**.
- The package was **not reinstalled or opened by hand** this time (note 4).

## Found and fixed during acceptance

- **Previous user's data after switching users.** After Sunil signed out and Asha signed in on the same tab, MR-0001 still showed Sunil's view, with no Approve button. Cached lists and details survived the sign-in, and this affected project lists from Stage 2 as well. Fixed: the projects, materials and FF&E repositories now reset on every sign-in and sign-out. The test `session_scope_test` went RED, then GREEN.
- **Catalogue sorted Z to A.** The catalogue, vendor and store lists came back in reverse order, because the database client sorts descending unless told otherwise. Fixed; the test `materials_repository_test` went RED, then GREEN.
- **Minimum dialog not focused.** The quantity box in "Set minimum" now takes focus when the dialog opens.

## Notes

1. **Excel import by hand.** The test browser can't choose a file in a file dialog. The reader, column guessing, the mapping screen and the catalogue import call are covered by `xlsx_import_test` and `catalogue_tab_test`. To check by hand, import a real `.xlsx` once on a desktop.
2. **Photo steps.** The delivery and bill dialogs require a photo, which needs the same file dialog. Those steps went through the same database calls as each person (`record_delivery` as Raju, `record_bill` as Raju, and MR-0003's submit, approve, assign and deliver as Asha). The dialogs themselves are covered by `request_detail_page_test`.
3. **Exports.** Excel and PDF export download a file. `ffe_export_test` checks that the Excel file reads back with the right columns and that the PDF is valid. Amounts in the PDF read "Rs." because the built-in PDF fonts have no ₹ sign.
4. **Windows hands-on.** Install the new `ipmapp.msix` and open Materials → Stock once to confirm it renders.
5. **Older lists, same sort default.** Some Stage 1–2 lists use the same default, newest first: snags, variations, comments, the activity log, invitations, plans and the permission list. Most of these read fine newest first, but each is worth a look in a later stage.
