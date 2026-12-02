# Stage 9 (Free for all, release prep): acceptance, local

Run on 2 Dec 2026 against the local Supabase stack, on branch `stage-9-free`.

**Owner decision (2 Dec 2026):** there is no payment module, and IPMAPP is free for every firm. This replaces the Razorpay stage in the spec (§6.3, §10.5 billing and §10.6). The billing plan is kept in git history (commit `dc8aaa4`) in case payments come back.

## Automated suites

| Suite | Result |
|---|---|
| `npx supabase test db` | **PASS**: 63 files, 968 checks |
| `flutter analyze` | No issues |
| `flutter test` | **PASS**: 320 tests |

## What changed

- **New firms are free.** A firm created by sign-up or "Create firm" starts as `free_forever`: full write access, no trial expiry, and no limit on core users or active projects.
- **Existing firms are freed.** Firms that were on a trial or past due were moved to `free_forever`, including ones already read-only from a lapsed trial. They can write again, and none of their data was touched.
- **Suspended firms stay suspended.** Suspension is the owner's action, not billing, so a suspended firm is still read-only.
- **The AI limit stays.** The monthly AI request limit (Stage 8) still applies per plan, because AI calls cost the owner money. Every firm is on the starter plan's limit unless the owner moves it.
- **No more trial wording.** Sign-up says "Free for every firm. No card needed." Creating a firm no longer promises a 14-day trial.
- **Release checklist.** `docs/operations.md` has a store release checklist covering the version, production database, function secrets, AI limits, web, Play internal testing (store listing, data safety form, privacy policy URL), Windows signing, TestFlight later, and backups. Android release signing and the version number already existed from Stage 1.

## Checks (`062_free_for_all` and the updated tests)

| Check | Result |
|---|---|
| A new firm is free, writes fully, and has no user or project limit | Pass |
| 6 active projects (the old starter limit was 5) and 4 more core users (the old limit was 3) | Pass |
| A firm read-only from a 60-day-lapsed trial is writable again after the switch, with all 6 projects | Pass |
| The owner's "Extend trial" refuses a free firm | Pass |
| A suspended firm stays read-only | Pass (existing lifecycle tests) |

## Not done, on purpose

- **No in-app privacy or terms pages.** Play needs a privacy policy URL, and placeholder text helps nobody. Add the pages once the policy is written.
- **No new web check or MSIX build.** Only three sign-up strings changed in the app, and a widget test covers them. The Stage 8 MSIX build process is unchanged.

## Notes

1. The Owner console still shows trial columns and the "Extend trial" action. They are harmless, because no firm is on a trial unless the owner puts it there.
2. Creating many projects inside one database transaction is slow, because the activity scheduler leaves dead row versions behind. Each project the app creates goes in its own transaction and takes a steady ~20 ms, as measured.
