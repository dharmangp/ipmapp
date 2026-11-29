# Stage 2 (Projects): acceptance, local

Run on 29 Nov 2026 against the local Supabase stack, on branch `stage-2-projects`.

## Automated suites

| Suite | Result |
|---|---|
| `npx supabase test db` | **PASS**: 15 files, 239 checks |
| `flutter analyze` | No issues |
| `flutter test` | **PASS**: 100 tests |

## Web run (localhost:3000, test owner `asha@mehta.test`)

| # | Check | Result |
|---|---|---|
| 1 | Created "Sharma Residence" (start 1 Dec 2026, budget ₹18,20,000). It has 29 activities in 5 phases, ending 29 Jan 2027, and stores a budget of 182000000 paise. The plan opened on the Timeline with dependency arrows. | Pass |
| 2 | Logged activity 1 as Done with a note: the phase reads 1/5 and the project 1%. A photo and a PDF were uploaded the way the app does it (Storage upload, then `register_project_file`, as the owner's session). The photo appears in the Gallery (signed link) and the PDF in Files. A request with no session got no file. | Pass (see note 1) |
| 3 | Dragged activity 6 three days later on the Timeline. It moved 7 Dec → 10 Dec; 7 and 9 followed (7: 14–18 Dec, 9: 19–21 Dec), and the plan end moved to 1 Feb 2027. | Pass |
| 4 | Added 2 snags. Finishing 28 was refused (`open_snags`), and the banner read "2 open snags…". Closed both in the app, after which 28 could be finished. Reopened one: 28 went back to In progress at 90%. | Pass |
| 5 | Raised the issue "Leak near sink". Added the variation "Extra wardrobe loft", ₹45,000, and approved it: the approved total reads ₹45,000. | Pass |
| 6 | PDF in Files (item 2). Posted the comment "Tiles arrive Monday", which shows with the author name and time. | Pass |
| 7 | Added Sunil (site engineer) to the project from the Team tab. Sunil: 1 project, 2 files, and the photo downloads. Vikram (site engineer, not on the project): 0 projects, 0 files, and the download is refused. | Pass |
| 8 | Trial firm with 5 active projects: the 6th was refused with `project_limit_reached`. | Pass |
| 9 | Saved "Sharma Residence" as the template "2BHK full", archived a project to free a slot, and created "Gupta Flat" from the template: 29 activities, with activity 6 still 4 days. | Pass |

## Windows

- `scripts/build-all.ps1 -Env local -Skip web,android` produced `ipmapp.msix`, signed with `CN=IPMAPP Local Dev`. The signature is **Valid**.
- Reinstalled with `Add-AppxPackage` and launched from Start: the window is titled IPMAPP and the sign-in screen renders the current build.
- Items 1–3 were **not repeated by hand on Windows** (note 2).

## Found and fixed during acceptance

- **Wrong tab highlighted.** Opening a project tab by URL (deep link or back button) highlighted the previous tab. Fixed by keying the tab controller to the selected tab. The test `project_detail_page_test` went RED, then GREEN.
- **Build script parse error.** `scripts/build-all.ps1` failed to parse: `"$Env:"` reads as a PowerShell drive reference. This came from the Stage 1 signing change, which had never been run. Fixed with `${Env}`.
- **Local test users couldn't sign in.** Users created by the local seed helper got "Database error querying schema", because their token columns were NULL and they had no identity row. Fixed in `supabase/seed.sql` (local only).

## Notes

1. The browser pane can't drive a native file picker, so uploads were tested through the same API calls the app makes (`uploadBinary`, then `register_project_file`). Picker-driven uploads still need checking on a phone or desktop with a real picker.
2. Desktop typing automation wasn't available. The Windows build shares every code path with the web run, but signing in, creating a project and dragging on the timeline still need a person to check on Windows.
