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

### Android signing

Create the upload key once:

```powershell
keytool -genkey -v -keystore <safe folder>\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `app/android/key.properties` with `storeFile`, `storePassword`, `keyAlias=upload` and `keyPassword`. This file is gitignored.

**Back up the keystore and its passwords outside this PC.** If they are lost, updates to the Play listing cannot be published.

- Keystore backup location: _(fill in)_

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
