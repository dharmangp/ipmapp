# Single-machine setup: acceptance

Run on 2–3 Dec 2026 on the studio's PC. Merged into `main` at the owner's request on 3 Dec 2026.

## What runs

- **The site stack** holds the studio's real data. It is a local Supabase (`ipmapp-site`, API `http://127.0.0.1:55321`) beside the dev stack, with its own containers and volumes. It is run by `scripts/site.ps1`.
- **Backups** go nightly to `D:\IPMAPP-backups`, through `scripts/site-backup.ps1`. Each dump is read back by `scripts/site-restore-check.ps1` before it is kept, and the newest 7 backups are always kept.
- **Disaster restore** uses `scripts/site-restore.ps1`. It loads the backup data only, into an empty site, as one transaction.
- **The Windows app** is MSIX 1.0.1.0, built with `-Env site` and installed on the PC.

## Automated checks (all pass)

| Check | Result |
|---|---|
| `scripts/site-check.ps1` (full) | 7/7: site up, every migration applied, scheduled jobs and secrets set, data survives a stop/start **and a dev-stack `db reset`** |
| `scripts/site-backup-check.ps1` | 17/17: failures delete nothing and leave no backup-named file, a missing drive is logged locally, too little free space is refused, the newest 7 backups are kept, dumps cut at 50% or 95% fail the check |
| `scripts/site-restore-test.ps1` (dev stack) | 14/14: a full backup → wipe → restore brings back the firm, project, 29 activities, login and a stored file; new writes and sign-in work after the restore; the guards refuse a non-empty site, an empty files archive, a migration mismatch, and a site that lost its firms |
| `scripts/site-tasks-check.ps1` (dry run) | 10/10: start at logon; daily backup that wakes the PC, retries and runs on battery; a drive-root folder is passed safely; the firewall block rule is planned |
| `scripts/site-guards-check.ps1` | 3/3: `update` runs only from a clean `main`; `start` won't create an empty database; `status` reports a missing backup folder |

A first backup to `D:\IPMAPP-backups` passed its check (empty site).

## At the machine

| Step | Status |
|---|---|
| New app 1.0.1.0 installed, pointing at the site | Done. The first install was an old 29 Nov build pointing at the dev stack; fixed by raising `msix_version`. |
| Owner sign-up | Done (3 Dec): one login and the studio firm "New Dimensions Engineering Solution". |
| `bootstrap_owner.sql` on the site | Done: the owner is the platform admin, and the studio is free. |
| Scheduled tasks and backup folder | Done: start at logon, plus a nightly backup to `D:\IPMAPP-backups`. `site-tasks-check.ps1 -Installed` passes 6/6. The backup task ran from Task Scheduler (result 0) with the real data: 1 firm, 1 project, 1 stored file. |
| Firewall rule | Done: inbound TCP 55320–55329 is blocked. The app on this PC still connects (`site-check -Quick` passes 7/7). |
| Sign-in task | Fixed at the machine. It hung because a scheduled task starts in System32, where `npx` waits on a hidden install prompt. The CLI now runs from the repo. The guard check went RED to GREEN, and the real task finishes with result 0. |
| Docker Desktop "Start when you sign in" | **Owner to turn on** in Docker Desktop > Settings > General. Without it, the site starts only once Docker Desktop is opened by hand. |
| Restart test | **Owner to run:** restart Windows, sign in, open IPMAPP, and check the project is there. Then run `./scripts/site.ps1 status`. |

## Found and fixed before acceptance

A fresh whole-branch review found 2 critical issues, 8 important ones and 7 minor ones, all about data safety. Each critical and important one was fixed with a test that failed first. The stopped-site update was the exception: it was checked by hand, running the old and new scripts.

- **Critical:**
  1. A restored site kept old ID counters, so writes failed after a restore.
  2. A drive-root backup folder broke every scheduled backup.
- **Important:**
  1. Updating a stopped site skipped new migrations.
  2. `update` deployed from any branch.
  3. Backups could stop without a trace.
  4. Failed backups kept normal names.
  5. Rotation could delete every real backup of a wiped site.
  6. The restore check was shallow.
  7. A failed restore left a half-restored site.
  8. The site's ports were open to the network.

The minor findings are kept in `.superpowers/ledgers/single-machine/`.
