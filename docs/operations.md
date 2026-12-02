# IPMAPP operations runbook

This runbook covers how IPMAPP runs, gets updated and is backed up.

**IPMAPP runs on a single machine** (owner decision, 2 Dec 2026). There is no store release, no payment module and no AI. The staging and production cloud environments described further down are not used for now.

## Single-machine setup

The studio's real data lives in the **site stack**: a second local Supabase that runs beside the development one. It has its own name (`ipmapp-site`), ports (API on `http://127.0.0.1:55321`, database on 55322, Studio on 55323) and Docker volumes. Development commands such as `npx supabase db reset` and the test suites only touch the dev stack, so they can't wipe the studio's data.

> **Never run `npx supabase db reset --workdir deploy/site`.** It would erase the studio's data. The scripts below never do.
>
> `./scripts/site.ps1 update` copies migrations into the real data, so it only runs from a clean `main` branch.

### First-time setup

1. **Docker Desktop.** Install it, then turn on **Settings > General > "Start Docker Desktop when you sign in"**.
2. **Create the site:**

   ```powershell
   ./scripts/site.ps1 update
   ```

   This applies every migration and sets up the scheduled jobs.
3. **Point the app at the site:**

   ```powershell
   ./scripts/site.ps1 env
   ```

   This writes `.env.site` with the site's address and key. It keeps the MSIX signing settings from `.env.local`.
4. **Build the Windows app:**

   ```powershell
   ./scripts/build-all.ps1 -Env site -Skip android,web
   ```

   Install `app/build/windows/x64/runner/Release/ipmapp.msix` (double-click it). The first time, trust the signing certificate as described under "Windows installer (MSIX)".
5. **Sign up as the owner** in the app. Email confirmation is off on the site, so you can sign in straight away.
6. **Make yourself the platform owner.** Open Studio at http://127.0.0.1:55323, go to SQL editor, and run `scripts/bootstrap_owner.sql` with your email and studio name filled in.
7. **Backups and start-at-logon.** Create a backup folder on another drive or a USB disk, then run:

   ```powershell
   ./scripts/site-install-tasks.ps1 -BackupDir D:\IPMAPP-backups
   ```

   Type `Y` to confirm. Check it with:

   ```powershell
   ./scripts/site-tasks-check.ps1 -Installed
   ```

8. **Run one backup now** to check it works:

   ```powershell
   ./scripts/site-backup.ps1
   ```

### After each new version of IPMAPP

1. On `main`, with the new version merged, update the site. This applies only the new migrations; data is kept.

   ```powershell
   ./scripts/site.ps1 update
   ```

2. Raise `msix_version` in `app/pubspec.yaml` (for example 1.0.1.0 to 1.0.2.0). If the version doesn't change, Windows keeps the old app.
3. Rebuild the Windows app with `./scripts/build-all.ps1 -Env site -Skip android,web`, then double-click the MSIX to upgrade.

### Day to day

- **The site starts by itself** at sign-in, once Docker Desktop is running. Check it any time:

  ```powershell
  ./scripts/site.ps1 status
  ```

  This shows whether the site is running, any pending migrations, and the age of the newest backup.
- **Stop or start it by hand** with `./scripts/site.ps1 stop` and `./scripts/site.ps1 start`. Stopping keeps the data.
- **Check the whole setup** with `./scripts/site-check.ps1 -Quick`.

### Backups

- **What and when.** Every night at 22:00 by default, `site-backup.ps1` writes two files to the backup folder:
  - a database dump: `ipmapp-<date>.dump`
  - the stored photos and documents: `ipmapp-<date>-storage.tar`
- **Every backup is checked.** Each dump is read back by `site-restore-check.ps1` before anything is deleted.
- **Old backups.** Only after a checked backup are backups older than 30 days removed.
- **The log.** Each run adds a line to `backup.log` in the backup folder. `FAILED` means no backup was made that night; old ones are kept.
- **Same drive is refused.** A folder on the same drive as Docker's data (normally C:) is refused, because a backup there dies with the drive.
- **If the PC was off** at backup time, the backup runs at the next sign-in. It waits for Docker to start, and retries up to 3 times.
- **The newest 7 backups are always kept**, however old they are. Only older ones beyond that are removed after 30 days.
- **Failures are always logged.** Every run is also written to `%LOCALAPPDATA%\IPMAPP\backup.log`, which exists even when the backup drive is missing.
- **Stale backups show up.** `./scripts/site.ps1 start` (which runs at every sign-in) and `status` warn when the newest backup is more than 2 days old.
- **A site that has lost its firms is not rotated.** If the site suddenly has no firms but the last backup had some, the run fails, keeps every old backup, and saves itself as `.suspect`. Check the site before doing anything else.
- **The site's ports are kept off the network.** The installer adds a Windows Firewall rule blocking ports 55320–55329 from other devices. It needs administrator rights; the installer prints the command when run without them.

### Restore after a disk failure or on a new PC

1. Do steps 1–3 of the first-time setup, giving you a fresh, empty site.
2. Restore the newest backup:

   ```powershell
   ./scripts/site-restore.ps1 -Dump D:\IPMAPP-backups\ipmapp-<date>.dump
   ```

   Type `RESTORE` to confirm. It loads the database and the stored files.

   It refuses to run on a site that already has firms or logins, so it can never overwrite real data.

   **The backup must match the site's migrations.** If you set up the site from a newer version than the backup, the restore refuses and lists the difference. In that case:
   1. Check out the version the backup was made with (`git checkout <commit>`).
   2. Run `./scripts/site.ps1 update -AllowBranch`.
   3. Restore.
   4. Switch back to `main` and run `./scripts/site.ps1 update`.

   **A failed restore changes nothing**, because the whole restore runs as one transaction. You can fix the cause and run it again.
3. Rebuild and install the app (step 4), then sign in as before.

The full backup → wipe → restore cycle is tested on the dev stack by `./scripts/site-restore-test.ps1`.


## Environments

| Environment | Database | Web app | Who uses it |
|---|---|---|---|
| local | Docker (`npx supabase start`) | `node scripts/serve-web.mjs` on http://localhost:3000 | Development and tests |
| site | Docker (`./scripts/site.ps1`, `deploy/site`) | the Windows app (MSIX) built with `-Env site` | The studio's real data, on this one machine |
| staging | Supabase project `ipmapp-staging` (Free plan, Mumbai) | Firebase Hosting site `staging` | Not used for now (single machine) |
| production | Supabase project `ipmapp-prod` (Pro plan, Mumbai) | Firebase Hosting site `production` on `app.<domain>` | Not used for now (single machine) |

Each environment has its own `.env.<name>` file at the repo root. Copy `.env.example` to create one. These files are gitignored and must never be committed.

## Database changes

Migrations live in `supabase/migrations/` and only ever move forward. Never edit a migration that has been deployed; add a new one instead.

1. Write the migration and its pgTAP test in `supabase/tests/database/`.
2. Test locally:

   ```powershell
   npx supabase db reset
   ```

   ```powershell
   npx supabase test db
   ```

3. Deploy to staging:

   ```powershell
   ./scripts/deploy-db.ps1 -Env staging
   ```

4. Check the change on staging in the app.
5. Deploy to production:

   ```powershell
   ./scripts/deploy-db.ps1 -Env production
   ```

   The script refuses if staging is missing any migration. It also asks you to type `PRODUCTION` before it continues.

## Builds and releases

Run a release build for one environment:

```powershell
./scripts/build-all.ps1 -Env staging
```

To leave out a target (for example Android, until the Android SDK is installed), add `-Skip`:

```powershell
./scripts/build-all.ps1 -Env staging -Skip android
```

| Target | Output | Where it goes |
|---|---|---|
| Web | `app/build/web/` | Run `firebase deploy --only hosting:staging` (or `hosting:production`) from `app/` |
| Android | `app/build/app/outputs/bundle/release/app-release.aab` | Play Console → Internal testing |
| Windows | `app/build/windows/x64/runner/Release/ipmapp.msix` | Install locally; Microsoft Store later |
| iOS / macOS | built on a Mac or in Codemagic | TestFlight |

### Store release checklist

IPMAPP is free for every firm (owner decision, Stage 9), so a release has no payment setup. Before the first production release:

1. **Version.**
   - Raise `version:` in `app/pubspec.yaml`. The number after `+` must go up for every Play upload.
   - Raise `msix_version` too.
2. **Production database:** follow "First-time setup for each environment" with `-Env production`.
3. **Edge Function secrets.** Set `RESEND_API_KEY` and `EMAIL_FROM` (emails and scheduled reports), as described under "Email, alerts and scheduled reports" below.
4. **Web:** build with `./scripts/build-all.ps1 -Env production`, then `firebase deploy --only hosting:production`.
5. **Android (Play Console → Internal testing):**
   - Upload `app-release.aab`, signed as described below.
   - Fill in the store listing: name, short and full description, icon, screenshots.
   - Fill in the Data safety form: account details, location for attendance, photos, and the firm's business data.
   - Add a **privacy policy URL**. Host the policy on the web domain; Play needs the URL, not a screen in the app.
6. **Windows:** sign the MSIX with a real code-signing certificate, as described below.
7. **iOS and macOS:** wait for a Mac or Codemagic, then use TestFlight.
8. **Backups:** turn on daily backups (and PITR if the plan allows it), and do the restore drill once, as described below.

### Android signing

Create the upload key once:

```powershell
keytool -genkey -v -keystore <safe folder>\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `app/android/key.properties` with `storeFile`, `storePassword`, `keyAlias=upload` and `keyPassword`. This file is gitignored.

**Back up the keystore and its passwords outside this PC.** If they are lost, updates to the Play listing cannot be published.

- Keystore backup location: _(fill in)_

### Windows installer (MSIX)

Two things to know about the Windows installer:

- **`PUB_CACHE` must point to a folder with no spaces in its path.** This machine uses `C:\dev\pub-cache`, set as a user environment variable. When the package cache sat under `C:\Users\O 21 Design Studio\...`, the bundled `makeappx.exe` failed with "side-by-side configuration is incorrect", because Windows couldn't load the tool's own `AppxPackaging.dll` from a path with spaces.
- **Signing.** Without a certificate, `msix` signs the package with its public "Msix Testing" certificate. Never trust that certificate on any PC, because its private key is public. Install the package only after signing it with one of these:
  - **Local testing:** a self-signed certificate created on this PC, whose private key never leaves it. Trust it in `LocalMachine\TrustedPeople` (needs admin).
    - On this PC the certificate is `CN=IPMAPP Local Dev` (thumbprint `BBBC634A…ADF34`, expires 29 Nov 2029). It is stored as `C:\dev\certs\ipmapp-local.pfx` and `.cer`, and its password is in `.env.local`.
    - It is already trusted. `scripts/build-all.ps1` signs with it whenever `MSIX_CERT_PATH` is set.
    - Install the package with `Add-AppxPackage app\build\windows\x64\runner\Release\ipmapp.msix`.
  - **Distribution:** the Microsoft Store, which signs packages for free, or a purchased code-signing certificate. Set `certificate_path`, `certificate_password` and a `publisher` that matches the certificate subject in `msix_config`, and keep the `.pfx` file out of git.

### Windows sign-in links

Sign-in returns to the app through `app.ipmapp://login-callback`. The MSIX installer registers this protocol (`protocol_activation` in `pubspec.yaml`). When the link arrives, Windows opens a second instance of the app, which passes the link to the window already running and then exits. This is in `windows/runner/main.cpp`.

Google sign-in on Windows only works from the installed MSIX. A plain `flutter run` build does not register the protocol.

## Backups and restore

- Production uses Supabase Pro, which takes daily backups. Turn on point-in-time recovery (PITR) if the plan allows it.
- Check both in Dashboard → Database → Backups after every plan change.
- Staging (Free plan) has no backups. Keep nothing there that matters.

### Restore drill

Run this once before the studio relies on production, then again every 6 months:

1. Create a test firm in production called "Restore drill <date>".
2. Wait for the next daily backup, or note the time if PITR is on.
3. Restore that backup or point in time into a **new** project. Dashboard → Database → Backups offers "Restore to new project".
4. Confirm the test firm exists in the restored project.
5. Delete the restored project and the test firm.
6. Record the result here:

| Date | Who | Backup / PITR time | Result |
|---|---|---|---|
| | | | |

## First-time setup for each environment

1. Create the Supabase project in the Mumbai region (owner action O2).
2. Fill in `.env.<env>` from `.env.example`.
3. Apply the database:

   ```powershell
   ./scripts/deploy-db.ps1 -Env <env>
   ```

4. In Dashboard → Authentication:
   - URL configuration: set the site URL to the web app URL.
   - Redirect URLs: add the web app URL and `app.ipmapp://login-callback`.
   - Providers:
     - Email: confirmations on.
     - Phone: the SMS provider (O8). Until DLT is approved, use test numbers.
     - **Phone confirmations must be ON.** If they are off, anyone can sign up with a phone number and a password, and the number counts as confirmed without an OTP. They would then join any firm that invited that number.
     - Google: the client ID and secret (O3).
5. Sign up in the app with the owner's email.
6. Run `scripts/bootstrap_owner.sql` in the SQL editor, with the owner's email and studio name filled in. This makes the owner a platform admin and the studio free-forever.
7. Fill in the seller details in Owner console → Seller details.

## Error reporting

Builds report errors to Sentry when `SENTRY_DSN` is set in the `.env` file. Each event is tagged with `APP_ENV` (`staging` or `production`).

## Local tips

- The local SMS provider is a dummy Twilio entry. It exists only so that the test numbers `9999900001` and `9999900002` (code `123456`) work. Nothing is ever sent.
- Local confirmation emails go to Mailpit at http://127.0.0.1:54324.

## Email, alerts and scheduled reports (Stage 6)

Two Edge Functions run the email side:
- `send-emails` sends the queued emails (alert emails and report emails) through Resend.
- `scheduled-reports` builds the PDFs of report schedules that are due, stores them in the private `reports` bucket, queues one email per recipient and sends them.

`pg_cron` calls them, every 5 minutes and at minute 2 of every hour, through `pg_net`. It only calls them when the database vault holds both URLs and keys. Set these once per environment (staging, then production):

1. In Resend, verify the sending domain and create an API key.
2. Set the function secrets:
   ```
   npx supabase secrets set RESEND_API_KEY=re_... "EMAIL_FROM=IPMAPP <reports@yourdomain.in>" --project-ref <ref>
   ```
3. Deploy the functions:
   ```
   npx supabase functions deploy send-emails scheduled-reports --project-ref <ref>
   ```
4. In the SQL editor, store the vault secrets that the cron jobs read:
   ```sql
   select vault.create_secret('https://<ref>.supabase.co/functions/v1', 'functions_url');
   select vault.create_secret('<service role key>', 'service_role_key');
   ```
5. Set the app address used in alert-email links:
   ```sql
   update public.platform_settings set value = '"https://app.yourdomain.in"' where key = 'app_url';
   ```

Without `RESEND_API_KEY`, emails are marked `skipped` and never sent. A failed send is retried up to 5 times.

**Local check:** `node scripts/test-functions.mjs`. It needs the local stack running. It serves the functions with fake keys against a Resend stub and prints `ALL FUNCTION CHECKS PASSED`. Afterwards, run `npx supabase stop && npx supabase start` to get the normal functions runtime back.
