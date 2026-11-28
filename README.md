# IPMAPP

**IPMAPP** (Interior Project Management Application) is a site-operations and project-management product for interior design and fit-out firms. It is sold as a subscription to firms, and the owner's studio uses it free, permanently.

- Design: [docs/superpowers/specs/2026-11-29-ipmapp-design.md](docs/superpowers/specs/2026-11-29-ipmapp-design.md)
- Stage 1 plan: [docs/superpowers/plans/2026-11-29-ipmapp-stage1-foundation.md](docs/superpowers/plans/2026-11-29-ipmapp-stage1-foundation.md)
- Reference study: [IPMAPP-study.md](IPMAPP-study.md)

## Repository layout

| Path | What |
|---|---|
| `app/` | Flutter app (Android, iOS, web, Windows, macOS) |
| `supabase/` | Database migrations, pgTAP tests, local config |
| `brand/` | Logo and generated icons |
| `scripts/` | Asset, build and deploy scripts |
| `docs/` | Design, plans, operations runbook, acceptance checklists |

## Toolchain (Windows)

| Tool | How it is installed |
|---|---|
| Git | already installed |
| Node.js 20+ | already installed. The Supabase CLI and `sharp` are dev dependencies in `package.json`; run them with `npx supabase …`. |
| Flutter SDK (stable) | `git clone -b stable https://github.com/flutter/flutter.git C:\dev\flutter`, then add `C:\dev\flutter\bin` to your user PATH |
| Android Studio + Android SDK | `winget install Google.AndroidStudio` |
| Visual Studio 2022 Build Tools, C++ workload (Windows desktop builds) | `winget install Microsoft.VisualStudio.2022.BuildTools` with `--add Microsoft.VisualStudio.Workload.VCTools` |
| Docker Desktop (WSL2), which runs the local Supabase stack | `winget install Docker.DockerDesktop` |
| `PUB_CACHE` user environment variable | Set to a path without spaces, e.g. `C:\dev\pub-cache`. The Windows installer build fails if the package cache path contains a space. |

iOS and macOS builds need a Mac with Xcode, or a cloud CI service such as Codemagic.

## Common commands

First, install the Node dev dependencies:

```powershell
npm install
```

Regenerate the PNG icons and logo from `brand/ipmapp-logo.webp`:

```powershell
node scripts/make-brand-assets.mjs
```

Start the local Supabase stack (needs Docker running):

```powershell
npx supabase start
```

Run the database tests:

```powershell
npx supabase test db
```

Run the Flutter tests:

```powershell
cd app; flutter test
```

Run the app on Windows against the local stack. `<publishable key>` is the `PUBLISHABLE_KEY` value shown by `npx supabase status`:

```powershell
cd app; flutter run -d windows --dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>
```

The local stack's sign-in needs a dummy SMS token in the environment before it starts:

```powershell
$env:SUPABASE_AUTH_SMS_TWILIO_AUTH_TOKEN = "local-dummy"; npx supabase start
```

Release builds, deployment, backups and restores are covered in [docs/operations.md](docs/operations.md).

## Accounts the owner must create

| # | Account | Needed for |
|---|---|---|
| O2 | Supabase projects `ipmapp-staging` (Free) and `ipmapp-prod` (Pro, for daily backups and PITR), both in the Mumbai region | Hosting the database |
| O3 | Google Cloud OAuth client (web, Android, iOS) | Google sign-in |
| O4 | Firebase project | Web hosting now, push notifications later |
| O5 | Sentry account | Error reporting |
| O6 | Google Play Console | Android release |
| O7 | A domain | The web app |
| O8 | SMS provider (MSG91 or Twilio) with DLT registration | Mobile OTP sign-in. Start early: DLT approval takes weeks. |
