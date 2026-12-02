# Stage 8 (AI): acceptance, local

> **Removed on 2 Dec 2026 (owner decision).** The AI features below were taken out of IPMAPP: migration `20261211000001_remove_ai.sql` dropped their tables and functions, and the `ai` function and the app's AI screens and buttons were deleted. Two things stayed: the DPR's work-done text (people type it by hand) and the review fix that hides project budgets from the API. This record is kept as history.

Run on 2 Dec 2026 against the local Supabase stack, on branch `stage-8-ai`.

## Automated suites

| Suite | Result |
|---|---|
| `npx supabase test db` | **PASS**: 62 files, 959 checks |
| `node scripts/test-functions.mjs` | **PASS**: 43 checks (13 earlier + 30 for `ai`), with a local stand-in for the Claude API |
| `flutter analyze` | No issues |
| `flutter test` | **PASS**: 318 tests |

## How it works

- **One server function.** The five features are served by one Edge Function, `ai`. It runs with the signed-in person's own token, so it reads only what they can see.
- **Order of a request.** The function first reserves one request against the firm's monthly limit. It then asks Claude (`claude-opus-5-5`, with Anthropic's server-side fallback if Claude declines) and records the tokens used. Last, it returns a draft.
- **AI never saves.** Each draft fills a form the person checks and saves:
  - the DPR (work done and hindrances)
  - the bill sheet (vendor, number, date and lines)
  - the material request (catalogue lines)
  - the new project (skipped activities, changed days, added activities and the budget split)

  Ask IPMAPP only reads.
- **The API key.** `ANTHROPIC_API_KEY` lives only in the function's environment.

## Scripted run (database, as each person)

The script is kept locally at `.superpowers/ledgers/stage-8/accept8.sql`. The firm is "Mehta Interiors", with:
- Asha (admin)
- Ravi (project manager)
- Sunil (site engineer)
- Anil (accountant)

| # | Check | Result |
|---|---|---|
| 1 | Sunil tries AI project setup, then the AI DPR draft | Pass: project setup is **refused** (he can't create projects); the DPR draft is allowed |
| 1.2 | Anil uses bill reading | Pass: allowed |
| 2 | Ravi saves an AI proposal: one optional activity skipped, "Wallpaper" added, ₹18 lakh budget | Pass: **30 activities** (29 + 1), **1 skipped**, budget **₹18,00,000**, saved in one step |
| 3 | The starter plan's limit is set to 3. Asha makes the 3rd request of the month, then a 4th | Pass: the 3rd is allowed and the 4th gets **ai_limit_reached**; use shows 3 of 3 |
| 4 | With a ₹17,700 bill on file, Sunil and Anil read purchase bills (what Ask's query tool runs as them) | Pass: Sunil sees **0**, Anil sees 1 |
| 5 | The owner opens the firms list and resets the limit | Pass: Mehta Interiors shows **3** AI requests this month; the limit goes back to 100 |

## Server function run (with the stand-in Claude)

- **Refusals and failures:**
  - A call without a user token gets 401.
  - A site engineer drafting a project gets 403.
  - A short brief gets 400 without using up a request.
- **Project setup:**
  - Unknown activity codes and cost heads from Claude are dropped.
  - The draft carries the template list for the review screen.
  - The request goes out with `claude-opus-5-5`, `fallbacks: "default"` and effort `medium`.
- **Bill reading:**
  - The photo is sent as an image.
  - A GSTIN matching one vendor sets the vendor.
  - Two vendors with the same GSTIN leave it unset.
- **Failed answers:** a refusal or an unreadable answer gets 422 `ai_failed`. The request still counts, and its tokens are recorded.
- **At the limit:** the request is refused before Claude is called.
- **DPR draft:**
  - The day's site photo is sent, at low effort.
  - Someone who can't see the project gets 403.
- **Material request:**
  - Known catalogue items keep their ids; unknown ones come back unmatched.
  - The firm's catalogue is sent as a cached system prompt.
- **Ask IPMAPP:**
  - It runs its one read-only `query` tool as the person asking. The admin sees the bill amount; the site engineer's query comes back without it.
  - It stops after 6 tool rounds.

## Web run (localhost:3000)

Signed in as Asha, against the scripted data. The local function has no Claude key, so a live answer was not possible here:
- **Projects → New project** shows a "Plan with AI" button. It opens "Plan a project with AI", with the project form and a brief field.
- **Ask IPMAPP** shows "3 of 100 AI requests used this month". Asking "What is pending payment for Sharma Residence?" reached the `ai` function. Without a key the call failed cleanly: the page showed "Couldn't answer that. Try rephrasing.", kept the question in the box, and the count went to 4 of 100.

## Windows

The release MSIX was built (56 MB) and signed with the local `CN=IPMAPP Local Dev` certificate. Its signature checks as Valid.

## Live Claude call

Not tried. It needs the owner's Anthropic API key in `supabase/functions/.env.local`, which is git-ignored. Every check above used the local stand-in, so the quality of real drafts (prompts, bill reading accuracy, Ask answers) is still unchecked.

## Found and fixed before acceptance

A fresh whole-branch review on the most capable model found 2 critical issues, 3 important ones and 13 minor ones. Each critical and important one was fixed with a test that failed first. The tests are in:
- `supabase/tests/database/061_stage8_review_fixes.test.sql`
- `scripts/test-functions.mjs`
- `app/test/features/ai/review_fixes_8_test.dart`

- **Critical:**
  1. A project's budget could be read through the API by anyone who could see the project. Ask IPMAPP would have shown it to a site engineer. The budget column is now hidden from the API; the app still shows it through the project screen, to managers and people with money rights.
  2. The `ai` function sent no CORS headers, so a browser on the hosted web app could not call it. It now answers the browser's preflight, and every answer, errors included, carries the headers. The local stack's gateway already adds these headers, so the new checks guard against regressions rather than reproducing the failure. Check it once on staging.
- **Important:**
  1. One long Ask answer made every later question fail. Earlier answers are now cut to 4,000 characters in the history.
  2. AI project setup saved the name and details as they were when "Propose a plan" was tapped, even if they were edited later. The form is now locked while a proposal is shown, with an "Edit brief" button to go back.
  3. Bill reading and the material AI could be started twice while a draft was on its way, using two requests and doubling lines. Both now show progress and block a second start.

The minor findings are kept in the stage ledger. The main ones:
- a request is still counted when the draft fails before Claude is called
- Ask has no overall time limit
- iPhone HEIC photos are refused
- the printed bill total is not compared with the computed one
- the emailed DPR report doesn't include the work-done text

## Notes

1. **Voice notes.** A "voice note" for a material request is typed with the phone keyboard's microphone. The app does not record audio, because the Claude API takes text and images, not sound.
2. **Limits.** The monthly AI limit counts requests per IST calendar month, per plan. The defaults are starter 100, growth 300 and scale 1000. The owner changes them under Owner console → AI limits. Stage 9 (plans and subscriptions) will build on this.
3. **Ask IPMAPP's reach.** Ask can read 15 tables of the firm (projects, activities, issues, snags, variations, material requests, purchase bills, payments, sales invoices, client receipts, expenses, vendors, DPRs, leads and BOQ lines). It always reads them as the person asking, inside the firm they asked in.
