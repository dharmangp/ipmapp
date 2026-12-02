# IPMAPP operations runbook

This runbook covers how IPMAPP moves from local development to staging to production: databases, builds, releases, backups and restores.

## Environments

| Environment | Database | Web app | Who uses it |
|---|---|---|---|
| local | Docker (`npx supabase start`) | `node scripts/serve-web.mjs` on http://localhost:3000 | Development and tests |
| staging | Supabase project `ipmapp-staging` (Free plan, Mumbai) | Firebase Hosting site `staging` | Testing each stage before release |
| production | Supabase project `ipmapp-prod` (Pro plan, Mumbai) | Firebase Hosting site `production` on `app.<domain>` | Real firms, including the owner's studio |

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
3. **Edge Function secrets.** Set them with `npx supabase secrets set --env-file <file> --project-ref <ref>`:
   - `ANTHROPIC_API_KEY` (AI features)
   - `RESEND_API_KEY` and `EMAIL_FROM` (emails and scheduled reports)
4. **AI limits.** Check them in Owner console → AI limits. Every firm uses the starter plan's limit unless you move it to another plan.
5. **Web:** build with `./scripts/build-all.ps1 -Env production`, then `firebase deploy --only hosting:production`.
6. **Android (Play Console → Internal testing):**
   - Upload `app-release.aab`, signed as described below.
   - Fill in the store listing: name, short and full description, icon, screenshots.
   - Fill in the Data safety form: account details, location for attendance, photos, and the firm's business data.
   - Add a **privacy policy URL**. Host the policy on the web domain; Play needs the URL, not a screen in the app.
7. **Windows:** sign the MSIX with a real code-signing certificate, as described below.
8. **iOS and macOS:** wait for a Mac or Codemagic, then use TestFlight.
9. **Backups:** turn on daily backups (and PITR if the plan allows it), and do the restore drill once, as described below.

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
