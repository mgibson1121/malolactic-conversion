# Phase 13 — Production deployment and distribution

> v2 — 2026-11-01. Status: **approved by the developer 2026-11-01; in progress — WI-1, WI-2 and WI-3 built 2026-11-01 (see `docs/build-phases.md`); WI-3 was built ahead of WI-5 by developer decision so the staging app is never open. **WI-5 passed 2026-11-01 on a dedicated CPU; production size `performance-4x` chosen 2026-11-02** (results in `docs/build-phases.md`). WI-4, WI-6, WI-7 and WI-8 built 2026-11-03 (merged by 2026-11-07); next WI-9, the developer's phone first (D16).** v1 (2026-10-10) was written in a Claude.ai planning session after the developer's usage context and six clarifying answers.
> Read alongside `CLAUDE.md`, `docs/build-phases.md` (Phases 12, 12.1, 12.2), and the two Phase 12 specs.
> **Numbering (resolved 2026-11-01):** this is Phase 13. The former Phase 13 (remaining frontend surfaces), 14 (learning) and 15 (open source) are now 14, 15 and 16 in `docs/build-phases.md`. The "call it Phase 12.3" alternative is moot: 12.3–12.5 are the 2026-10-31 field-test round 2.

---

## 1. Goal

Move the app from "backend on the developer's laptop, phone on the same LAN" to a deployment the developer and his wife use daily from anywhere (Wi-Fi or cellular), with updates that arrive like App Store updates and a single command (or merge) to ship them.

**Usage context (developer, 2026-10-10):** mostly the iPhone app (about 5 sessions for every 1 web session); two users for the foreseeable future; about 5 bottles scanned per session, a few sessions a week; data is a wine collection (not sensitive); the real exposure is the paid OpenAI and Serper keys behind the backend.

## 2. Decisions fixed 2026-10-10

| # | Decision | Reasoning |
|---|---|---|
| D1 | Both users on iPhone. **One shared cellar**; no per-person ratings or notes. | Native SwiftUI app is iOS-only. Per-person attribution would be a schema change and is out of scope. |
| D2 | **Cloud container on Fly.io** (Ashburn, nearest NYC). Fallback if WI-5 fails: Google Cloud Run + Litestream, or a home machine behind a Cloudflare Tunnel. | Chromium needs a real container; SQLite needs a persistent disk. Plain serverless functions are ruled out (ephemeral filesystem; Postgres is forbidden by CLAUDE.md §15). |
| D3 | **One container serves the API and the built web app.** Default `*.fly.dev` HTTPS hostname; **no custom domain now** (can be added later without rework). The developer's laptop may still run the web app locally against the cloud backend. | Same origin, one deploy, no domain cost. |
| D4 | **SQLite on a Fly volume, exactly one machine.** | SQLite is single-writer. No multi-instance. |
| D5 | **Idle auto-stop** (scale to zero). Start at 1 GB RAM; right-size from WI-5 measurements. Fallback: always-on (about $6.69/mo). **Amended by WI-5 (2026-11-01): `performance-1x` (dedicated CPU, 2 GB), about $33/mo-equivalent billed per second while running. A shared CPU's quota throttled Chromium into failing the gate. Always-on fallback is now about $33/mo.** **Then, after a size test (2026-11-02), `performance-4x` (4 dedicated CPUs, 8 GB), chosen by the developer because 1 CPU took 1.9× the laptop's time; 4 CPUs take 1.2×. Always-on would be about $132/mo (estimated; see §4).** | Usage is minutes per week. |
| D6 | **iPhone distribution: TestFlight** (paid Apple Developer Program, $99/yr), **internal testers**. Builds by **Xcode Cloud** (25 compute hours/month included). Wife joins by Apple ID invite. | Only option that is automatable, updates through an app, and avoids per-release App Review. Rejected: free personal-team installs (7-day expiry), ad hoc (manual device IDs, no update prompts), App Store unlisted (review on every release), PWA (discards the native app). |
| D7 | **Two TestFlight groups:** *Developer* receives every build automatically; *Household* receives builds the developer promotes. | A broken build never reaches the wife's phone untested. |
| D8 | **Release rule:** backend auto-deploys on merge to `main` once CI is green. iOS builds on every merge that touches `ios/**`. Promotion to Household is a git tag (`ios-v*`) or one click. | Developer asked for push-and-consume. |
| D9 | **Security:** HTTPS only; per-device bearer token (held in iOS Keychain); rate limits on metered routes; OpenAI monthly spend cap; no accounts or passwords. | Interception on Wi-Fi/cellular is solved by TLS (iOS enforces it). The real risk is someone spending the API keys. Serper is prepaid, so its exposure is capped. VPN-only (Tailscale) rejected as disproportionate for two users and non-sensitive data. |

**Decisions, 2026-11-03 (developer):**

| # | Decision |
|---|---|
| D10 | **Production app name: `malolactic-conversion`** (reserved on Fly 2026-11-03, empty until WI-4). Address `https://malolactic-conversion.fly.dev`, built into the iOS Release build (WI-7). |
| D11 | **Cold start is acceptable** (about 4 s, measured in WI-5). **Idle stop stays**: the server wakes when the app opens; no always-on machine. |
| D12 | **Metered rate limit raised to 100 an hour** per device (was 60); 200 a day unchanged. |
| D13 | **WI-6 deploys only when app code changes** (`backend/`, `shared/`, `web/`, `Dockerfile`, `fly.toml`, package files), not on docs-only merges. |
| D14 | **The one-time database upload leaves WI-4 for its own phase, Phase 13.1** (`docs/specs/2026-11-03-phase-13.1-data-cutover.md`), run after WI-9 so the laptop and cloud copies never both take changes. WI-4 keeps backups and the restore drill, built against an empty production database. |
| D15 | **Backups: Litestream to Cloudflare R2**, continuous while the machine is awake, 30 days of history; Fly volume snapshots as a second layer (see WI-4). |
| D16 | **The developer's phone first** (developer, 2026-11-07). WI-9 is built in two steps: first workflow A (every merge touching `ios/**` → the *Developer* TestFlight group, i.e. the developer's iPhone), then, at WI-10, workflow B and the *Household* group. How a build is promoted to Household (git tag or one click; open item 6) is decided at WI-10, not before. |

## 3. Constraints this phase amends (record at the original claim too)

- **CLAUDE.md §15 "Do not build a hosted backend or cloud database"** — reversed for the backend and its SQLite file. Still no Postgres, no separate cloud database service. (Phase 12 D5 already flagged this.)
- **CLAUDE.md §15 "Do not build multi-user authentication"** — stands. A device token identifies a device, not a person; there are no accounts, roles, or per-person data.
- **CLAUDE.md §6 key custody** — `OPENAI_API_KEY` and `SERPER_API_KEY` move from `.env` to Fly secrets. The iOS Keychain holds only the device token, never the API keys. `.env` stays for local development.
- **Phase 12 D5 "LAN-only"** — superseded for the Release build. Debug builds keep LAN/localhost.
- **§2 repo structure** gains `Dockerfile`, `fly.toml`, `docs/ops/runbook.md`.

## 4. Cost (verified 2026-10-10 unless noted)

| Item | Cost |
|---|---|
| Apple Developer Program | $99/yr (about $8.25/mo) |
| Fly machine, 1 GB (derived: $2.19 for 256 MB + $6/GB) | about $6.69/mo **only while running**; with idle stop, expected cents per month |
| Fly machine, 2 GB (derived) | about $12.69/mo while running |
| Fly volume (3 GB provisioned) | about $0.45/mo |
| Snapshots (first 10 GB free), R2 backup (10 GB free), Xcode Cloud (25 h free), TestFlight, existing GitHub Actions | $0 |
| Egress | $0.02/GB, negligible |
| Custom domain | $0 now; about $10–15/yr later (estimate) |

**Expected all-in: about $9–10/mo with idle stop; about $15/mo always-on at 1 GB; about $21/mo always-on at 2 GB.** (**Revised after WI-5, 2026-11-01:** the machine is `performance-1x`, $33.00/mo in `iad` if it ran continuously (docs.fly.io/about/pricing, read 2026-11-01), billed per second while running, and stopped machines pay only for root filesystem storage. With idle stop, at an assumed 20 running hours a month, about $1/mo, so about $10/mo all-in. Always-on would be about $42/mo all-in. Acceptance criterion 7, a billing period observed, will replace the assumption.) (**Revised again, 2026-11-02:** production is `performance-4x`. The pricing page lists 1x at $33 and 2x at $66 but not 4x; doubling gives about $132/mo continuous. Per second while running, at 5–20 running hours a month, about $1–4/mo, so about $9–12/mo all-in with idle stop. Always-on would be about $141/mo all-in, so idle stop matters.) Apple's $99 is the only up-front cash. Serper pack and OpenAI usage are existing costs; the wife's scans add a small usage-based amount.

## 5. Risks

- **R1 Retailer yield from a datacenter IP.** Retailers may block cloud IPs harder than a home connection (K&L already blocks home). Gate: WI-5.
- **R2 Chromium memory.** Peak is set by render concurrency, not by volume. Measured in WI-5.
- **R3 Cold start.** First request after idle waits for wake-up. Mitigations: compile TypeScript ahead of time (currently `ts-node`), launch Chromium lazily, the app's launch-time list fetch wakes the server early. Measured in WI-5.
- **R4 TestFlight 90-day build expiry.** Builds on merge cover active development; add a scheduled or monthly build so a quiet quarter does not brick both phones.
- **R5 Version skew.** The backend deploys in minutes; phones lag. See WI-8.
- **R6 Migrations on real data.** Phase 12 had a migration re-run bug that turned drafts into saved wines. Prod migrations need a pre-migration backup and a rollback path.
- **R7 SQLite WAL.** The local `wine.db` has a large write-ahead log; copying only the `.db` file would lose data. Use `sqlite3 .backup` (or checkpoint first) for the one-time upload.
- **R8 Public repo.** No secret, token, or signing material is ever committed. Secrets live in Fly, GitHub Actions secrets, and Apple's stores.

## 6. Work items

**Sequence:** WI-0 → WI-1, WI-2 → **WI-5 (gate)** → WI-3, WI-4 → WI-6 → WI-7, WI-8, WI-9 → WI-10 → WI-11. (**Amended 2026-11-03:** WI-3 was built before WI-5; the data upload is Phase 13.1, after WI-9 and before WI-10's household switch-over, D14.)

**WI-0 — Prerequisites (developer; start now, Apple enrollment can take days).** Enroll in the Apple Developer Program. Create a Fly.io account. Get the wife's Apple ID for the TestFlight invite. Set a monthly usage cap on the OpenAI account.

**WI-0 status (2026-11-01):** Apple Developer Program is active (Individual; Team ID `8PZC3RCML7`, the team the iOS project already signs with; renews 2027-10-31; auto-renew is currently off — turn it on or set a reminder, or TestFlight distribution stops). Xcode shows the paid team. Fly.io account created (confirm a payment card is on file). OpenAI monthly spend cap: skipped by developer decision — WI-3's per-device tokens and rate limits are the main control. **Still to do:** create the App Store Connect app record (bundle ID `com.mgibson.WineApp`, Full Access) and add the wife as an App Store Connect user — both before WI-9; Cloudflare R2 account, bucket and scoped API token — before WI-4; `FLY_API_TOKEN` as a GitHub Actions secret — before WI-6; authorize Xcode Cloud's access to the GitHub repo (a UI step) — at WI-9.

**WI-1 — Backend production readiness.** Build step compiling TypeScript to JavaScript and run with `node` (no `ts-node` in production). Bind `0.0.0.0` and read `PORT`/DB path from env. `GET /healthz` (unauthenticated, no DB write). CORS allowlist from env instead of the hard-coded `localhost:5173`. Express serves the built `web/` bundle. Chromium launched lazily with container-safe flags; render concurrency capped by config. Graceful shutdown on SIGTERM: finish in-flight work, checkpoint the WAL, close the DB. Trust the proxy headers.

**WI-2 — Container and Fly configuration.** `Dockerfile` (Node plus Chromium), `fly.toml` (Ashburn, volume mount, one machine, auto-stop/auto-start, minimum machines 0), Fly secrets for the API keys and tokens. Verify the idle-stop behaviour with a volume attached (not yet confirmed). Confirm the draft sweep (runs on start and every 24 h) still behaves under auto-stop.

**WI-3 — Authentication and abuse protection.** Bearer-token middleware (constant-time compare) on every route except `/healthz`. Tokens held as a Fly secret list so each device's token can be revoked independently; issue two (developer, wife) plus one for the web app. Rate limit on the metered routes (`fetch-price`, `fetch-reviews`, `label-scan`, `confirm-retailer-link`, `resolve-retailer-url`). Tests: missing, wrong, and revoked token; `/healthz` stays open. Web app reads its token from local config, never from the bundle.

**WI-3 as built (2026-11-01), differences from the text above:** (1) built **before** WI-5 by developer decision, so the staging app is never unauthenticated; a production start without `DEVICE_TOKENS` refuses to run. (2) `POST /api/tasting-notes` is also rate-limited — it calls GPT for tag extraction. (3) "Every route except `/healthz`" is every `/api` route: the static web bundle stays public, since it holds no secret and a browser must load it to ask for the key. (4) The web app's "local config" is either the browser's `localStorage` (typed once into a prompt) or, for Vite against the cloud, `WINE_ACCESS_KEY` in `.env` added by the dev proxy. Limits: 60/hour, 200/day per device, in memory. **Hourly raised to 100 by the developer, 2026-11-03** (daily stays 200).

**WI-4 — Data safety and migration.** Automatic backup before any schema migration. Nightly off-box backup to Cloudflare R2 (Litestream or a scheduled `.backup`). ~~One-time upload of the local database using `sqlite3 .backup`; verify row counts for wines, tasting notes and settings against the local copy before cutover.~~ **Moved to Phase 13.1 (D14).** Restore drill documented and performed once. Local `wine.db` kept until the developer signs off. **Decided 2026-11-03 (D15): Litestream to Cloudflare R2**, since "nightly" cannot run on a machine that idle stop has stopped. Rejected: a copy at shutdown, which loses a session on a crash, and a scheduled job that wakes the machine, which adds moving parts for a worse result. Fly's automatic daily volume snapshots stay as a second layer.

**WI-4 as built (2026-11-03):**
- Litestream v0.5.17 is in the image, pinned by SHA-256.
- `litestream.yml` syncs every 1 s, snapshots hourly and keeps 720 h of history; the bucket, endpoint and credentials come from Fly secrets.
- `docker-entrypoint.sh` restores the latest backup onto an empty volume (`-if-db-not-exists -if-replica-exists`), then runs the server under `litestream replicate -exec`. On SIGTERM, Litestream signals the server, waits for the drain, then uploads the last changes. `SHUTDOWN_GRACE_MS` was lowered from 55 s to 50 s to leave it room inside the 60 s `kill_timeout`.
- Production refuses to start without the four `LITESTREAM_*` secrets; a staging app opts out with `LITESTREAM_DISABLED=true`.
- `db/migrate.ts` copies the database (`VACUUM INTO`, WAL included) to `<db>.pre-migrate-<timestamp>` before any pending migration runs on a database that holds wines.
- Restore drill: procedure in the runbook, run on the production app before the collection is uploaded. **Performed 2026-11-03: both drills passed**, restoring beside the live database and onto a destroyed-and-recreated volume (results in `docs/build-phases.md`).
- Known limit: if the server exits with an error (the drain timed out), Litestream skips its final upload, so up to about a second of changes could be lost.

**WI-5 — Deployment test (go/no-go gate).** Deploy the container to a staging Fly app. Replay the 14-wine ground-truth set from the cloud and compare against the stored laptop baseline (`validate-reviews-results.json`). Record per-retailer yield, peak memory per scan, and cold-start time. **Pass rule (confirmed by the developer 2026-11-01; no numeric cold-start threshold is fixed — the developer judges it from the measured figure):** the cloud finds a trusted-critic score on at least as many of the 14 wines as the baseline minus one; peak memory fits the chosen size; cold start is acceptable to the developer. **Metered-call arithmetic (CLAUDE.md §15):** about 20–29 Serper credits per wine at first enrichment (Phase 9.2) × 14 wines is roughly 280–410 credits, about $0.40 at $50 per 50,000 credits, plus a small GPT-4o amount. One time; no new metered call is added to the product. **If it fails:** run the same container on a home machine behind a Cloudflare Tunnel, or revisit the host; the remaining work items are unchanged.

**WI-6 — Backend CI/CD.** GitHub Actions job: after CI is green on `main`, `flyctl deploy` using a `FLY_API_TOKEN` secret; post-deploy smoke test against `/healthz` and one authenticated read. Rollback documented as redeploying the previous release. Existing CI jobs unchanged. **Deploys only when app code changes (D13).**

**WI-6 as built (2026-11-03):** a separate workflow, `.github/workflows/deploy.yml`, triggered by CI completing (`workflow_run`) on a green push to `main`. It deploys with `flyctl deploy --remote-only --ha=false` and labels the image `git-<commit>`. Differences from the text above: (1) D13's check compares the new commit with the commit **running on Fly** (read from that label), not with the previous commit, so a failed deploy or a rollback is not missed. It deploys whenever that commit cannot be known. (2) `.dockerignore`, and WI-4's `docker-entrypoint.sh` and `litestream.yml`, join D13's paths, since each changes the image. (3) The smoke test also requires `401` from `/api/wines` without a token, proving production auth is on; the authenticated read uses a dedicated `smoke-test` device token (GitHub secret `SMOKE_DEVICE_TOKEN`, also a pair in `DEVICE_TOKENS`). (4) A manual run deploys `main`'s head once CI has passed on it; that is the first deploy. (5) Until the `FLY_API_TOKEN` secret exists (after WI-4), every run skips with a notice. Setup and rollback are in the runbook. A real deploy is not yet verified.

**WI-7 — iOS production configuration.** Separate Debug and Release configurations: Debug keeps the LAN/localhost server and the local-network exception; Release has the production HTTPS URL built in and no cleartext exceptions. Keychain storage and an "Access key" field in the existing server-settings screen for the device token (entered once; the wife receives hers privately, never through the repo). Remove the "type your server address" step from the Release flow.

**WI-8 — Version compatibility.** The app sends its build number on every request. The backend answers `426` with the minimum supported build when the app is too old, and the app shows "Update available in TestFlight". Policy: API changes are additive until the minimum build is raised deliberately. Note: a change to `shared/types.ts` still regenerates the iOS fixtures in the same PR.

**WI-7 and WI-8 as built (2026-11-03):**
- **Configurations:** Debug uses `ios/WineApp/Info-Debug.plist`, the only plist with `NSAllowsLocalNetworking` and the local-network usage string. Release uses `Info.plist`, which has no App Transport Security exception, so iOS refuses any cleartext request.
- **Server address:** `ServerMode` picks Debug's configurable LAN address (`localhost` in the Simulator) or Release's built-in `https://malolactic-conversion.fly.dev` (D10). Release never asks for an address, and its error screens have no "Change server" button.
- **Access key:** `KeychainAccessKeyStore` keeps one generic-password item (`AfterFirstUnlockThisDeviceOnly`: not synced, not restored to another phone). It is entered in the Server screen's "Access key" field (a secure field) and sent as `Authorization: Bearer` on every request. Release won't show the tabs without a key.
- **401:** a refused stored key is dropped and the screen says "That key wasn't accepted.", mirroring the web app's `AccessKeyGate`. A late 401 for a key since replaced is ignored.
- **Version check (WI-8):** every request carries `X-App-Build` (`CFBundleVersion`). `backend/middleware/min-app-build.ts` answers `426 {error:'update_required', min_build}` when `MIN_IOS_BUILD` is set and the build is lower or not a whole number. It runs after the token check (an unknown caller gets 401, not 426) and before the metered limit (a refused request spends nothing). A request without the header (web, curl, the deploy smoke test) is never refused. Unset `MIN_IOS_BUILD` means no check, and a malformed value stops the server at start.
- On a 426, the app shows "Update available in TestFlight." with Try again.
- **Policy, unchanged:** API changes stay additive until the minimum is raised deliberately.
- **Found on the simulator and fixed:** a plain `SecureField` made iOS offer "Save Password?" after the key was entered. That would put the key in iCloud Keychain and sync it to other devices, against "this device only", so the field is marked `.textContentType(.oneTimeCode)`.
- **Release error copy (developer, 2026-11-03):** "Couldn't <do it>. Check your connection." replaces "… Is the backend running?" in the 16 iOS error lines (`NetworkHint`); Debug and web keep the Phase 12.5 wording.
- **Built by a side session that was stopped before committing; reviewed and finished in the main session.**

**WI-9 — Xcode Cloud and TestFlight.** Workflow A: on merge to `main` touching `ios/**`, archive and distribute to the Developer group automatically. Workflow B: on tag `ios-v*`, distribute to the Household group. A scheduled or monthly build to keep builds inside the 90-day window (confirm Xcode Cloud supports a scheduled start condition; otherwise a monthly tag). Existing GitHub Actions iOS job stays as the PR check. Fallback if Xcode Cloud proves awkward: GitHub Actions plus fastlane. **Added 2026-11-07:** (1) **build numbers.** Every TestFlight upload needs a `CFBundleVersion` higher than the last, and the project's `CURRENT_PROJECT_VERSION` is fixed at 1, so Xcode Cloud must set it per build (its build number; `MIN_IOS_BUILD`, WI-8, compares against the same number). (2) **Order (D16):** workflow A for the developer's phone first; workflow B and the Household group at WI-10.

**WI-9 step 1 as built (2026-11-07): done.** The developer's iPhone runs the TestFlight build against production.
- **Setup:** App Store Connect record "Malolactic Conversion" (bundle ID `com.mgibson.WineApp`; the home-screen name stays "Wine"); internal group `Developer`; Xcode Cloud connected to the GitHub repo.
- **Workflow `TestFlight – Developer`:** `main`, only when `ios/` changes, then Archive, TestFlight internal, `Developer` group. Its settings are in the runbook, since workflows live in App Store Connect.
- **First build failed** at "Preparing build for App Store Connect" after archiving and exporting fine: the app had no icon (the `AppIcon` set was empty). #65 added a 1024×1024 icon, the Xcode Cloud manifest and `ITSAppUsesNonExemptEncryption = NO`.
- **Build 2,** started automatically by #65's merge, reached TestFlight as **0.1 (2)**: version 0.1 from `MARKETING_VERSION`, and the build number is Xcode Cloud's build number. So build numbers increase on their own with no project change, and `MIN_IOS_BUILD` compares against them.
- **No Beta App Review** for the internal group (open item 4).
- **Production's real `DEVICE_TOKENS`** were issued the same day (four pairs, replacing `wi4-drill`). The app took the `matt-iphone` key and loaded the (empty) production cellar.
- **Still to do in WI-9:** workflow B and the Household group (D16, at WI-10), and the scheduled build against the 90-day expiry.

**WI-10 — Household onboarding.** Wife's iPhone: install TestFlight, accept invite, install the app, enter her access key. Short written checklist in the runbook. Verify a scan end to end on her phone over cellular.

**WI-11 — Documentation.** Apply §3's amendments to CLAUDE.md at the original claims. Add a "Phase 13" entry to `docs/build-phases.md`. Create `docs/ops/runbook.md` (deploy, rollback, backup and restore, rotate or revoke a token, add a tester, what to do when a build expires). Documentation delta on the PR per CLAUDE.md §13.

## 7. Rules carried forward

Metered enrichment stays user-initiated; no new automatic call is introduced. Additive tags, `promoted_at` drafts, never blending sources, and every other schema invariant are untouched. Each migration file runs once. No secrets in version control.

## 8. Out of scope

Custom domain; separate staging environment beyond WI-5's test app; push notifications; per-person ratings or notes; Android; public App Store release; the iOS share extension; Cloud Run (kept only as a fallback).

## 9. Open items before building

1. ~~Phase number~~ — resolved 2026-11-01: Phase 13; the former 13–15 are now 14–16.
2. ~~Confirm WI-5's pass rule~~ — confirmed 2026-11-01 (see WI-5).
3. ~~Confirm idle-stop works with a volume attached and the draft sweep (WI-2).~~ Confirmed 2026-11-01 (WI-5): auto-stopped after about 8 idle minutes with the volume attached and drained cleanly; woke in about 3 s; the sweep runs at each start.
4. ~~Confirm internal TestFlight testers skip Beta App Review as expected (first build).~~ Confirmed 2026-11-07: build 0.1 (2) reached the internal Developer group with no review.
5. ~~**WI-4 backup method**~~: decided 2026-11-03, Litestream (D15).
6. **WI-9 promotion to the Household group** (added 2026-11-03): a git tag (`ios-v*`, the default) or one click in App Store Connect. **Deferred to WI-10 (D16, 2026-11-07):** the developer's phone comes first; this is decided when the Household group is set up. **Resolved by Phase 13.2 D2 (2026-12-18, proposed):** one click in App Store Connect, adding an already-tested build to the Household group; the tag workflow is not built. WI-9 step 2 and WI-10 are carried out in `docs/specs/2026-12-18-phase-13.2-household-rollout.md`. **Resolved 2026-12-18 (proposed in `docs/specs/2026-12-18-phase-13.2-household-rollout.md`, D2):** one click in App Store Connect, adding an already-tested build to the Household group; WI-9 step 2 and WI-10 moved to Phase 13.2.

## 10. Acceptance criteria

1. Both phones run the app over cellular and Wi-Fi against the cloud backend, with no laptop involved.
2. A merge to `main` deploys the backend with no manual step; a bad deploy is reversed by redeploying the previous release.
3. A merge touching `ios/**` reaches the developer's phone through TestFlight; a tagged build reaches the wife's phone.
4. A request without a valid token is rejected; revoking one device's token leaves the other working.
5. A restore from backup has been performed once and the data matched. **Met 2026-11-03 (WI-4 drills).**
6. The WI-5 numbers (yield, memory, cold start) are recorded in `build-phases.md`, and the chosen machine size comes from them.
7. Monthly cost has been observed for one billing period and compared with section 4.

**Milestone:** The developer and his wife use the app daily from anywhere; shipping an enhancement is a merge, and consuming it is a TestFlight update.
