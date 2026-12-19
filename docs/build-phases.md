# Build Phases
> Wine app project | Placeholder name: [APP_NAME] | Last updated: 2026-09-21
> This file defines the incremental build sequence for the project. Each phase delivers a discrete, testable increment of value. Phases should be completed in order — later phases depend on earlier ones being stable.
> Read alongside `wine-app-product-context.md` (what to build) and `CLAUDE.md` (how to build it).

---

## Phase 1 — Schema definition (Google Sheets) ✅

**Goal:** Define and validate the wine entry schema against real data before building any UI or committing to a database. This is a data-only phase — no frontend, no external enrichment.

**Deliverables:**
- Wine entry schema defined as a Google Sheet with one tab per entity type: `wines`, `tasting_notes`, `advice`
- Schema reflects the Tier 1 / Tier 2 field split defined in `wine-app-product-context.md` Section 3. Tier 1 fields are canonical columns present on every row. Tier 2 fields (`quality_classification`, `vineyard`, `cuvee`, `grape_varieties`) are nullable columns — empty is valid. `name` is not a column — do not add it.
- The `wines` sheet uses four boolean tag columns: `tag_discovered`, `tag_wishlist`, `tag_cellar`, `tag_consumed`. Do not add a `status` column. Every new row defaults to `tag_discovered = true`. Lists are derived by filtering on these columns — there are no separate `cellar`, `wishlist` sheets.
- `cellar_quantity` integer column on the `wines` sheet. Default 0.
- `latest_tasting_note_id` column (UUID, nullable) on the `wines` sheet. Updated on each new note save. Null = no note recorded.
- `tasting_notes` sheet includes a `wine_id` column (UUID, not null) and a `date` timestamp column. Multiple rows per wine are supported — query by `wine_id` for full history, use `latest_tasting_note_id` for most recent only.
- `drinking_window_start` / `drinking_window_end` treated as cached/derived values — overwritten by review data, never manually set
- `my_tags` kept in sync with tags on the `tasting_notes` sheet; GPT-4o tag extraction writes back to the `wines` sheet when a note is saved
- Google Sheets storage adapter in `backend/sheets/` exposing a consistent read/write interface
- Manual entry via the backend API only — no UI at this stage

**Notes:**
- No external enrichment in this phase — all fields populated manually to validate the schema
- A free wine data API was evaluated at this stage and ruled out due to inconsistent data quality; GPT-4o label scanning (Phase 3) is the intended enrichment path
- The Sheets adapter must expose the same interface as the future SQLite adapter — no feature should assume a specific storage implementation

**Milestone:** Real wine entries exist in Google Sheets with both Tier 1 and Tier 2 fields populated from real bottles. The schema feels correct against actual data. Ready to build the POC UI.

---

## Phase 2 — End-to-end POC (skeletal web UI + Google Sheets) ✅

**Goal:** Validate two things in a single rough pass: (1) that the wine object can be created via a minimal UI and stored correctly in the Sheets structure, and (2) that the skeletal UI structure — the core lists a wine entry belongs to — is the right shape for the product. This is a proof of concept, not a polished feature. Speed of learning matters more than code quality at this stage.

**Deliverables:**
- Manual wine entry form: create a wine object by filling in Tier 1 fields (producer, vintage, region, denomination, cellar category). Tier 2 fields (quality_classification, vineyard, cuvee, grape_varieties) included as optional inputs. `name` has been removed — do not include it as a form field. New entries default to `tag_discovered = true`. No scanning or enrichment — user-supplied data only.
- Tag management UI: user can add or remove any of the four boolean tags (`tag_discovered`, `tag_wishlist`, `tag_cellar`, `tag_consumed`) from any wine entry at any time.
- List views: four filterable lists — Discovered, Wishlist, Cellar, Tasting Notes — each derived by filtering the wines sheet on the relevant boolean tag. A wine can appear in multiple lists simultaneously.
- Cellar list displays `cellar_quantity` alongside each entry. Quantity is adjustable inline without opening the full entry.
- Core list alignment proven: a single wine entry correctly appears in multiple lists when multiple tags are set.
- All reads and writes go through the Google Sheets adapter — no database yet
- Web UI only at this stage

**Notes:**
- This phase intentionally uses Google Sheets as the backend so schema changes remain cheap — a new column is a one-line addition, not a migration
- The UI is skeletal on purpose: layout and navigation structure are what's being validated, not visual design or interaction polish
- No external data fetching in this phase; all fields are user-supplied
- If the list structure or wine object shape feels wrong against real data, fix it here before moving to SQLite — that is the explicit purpose of this phase

**Milestone:** A wine entry can be created manually, stored in Google Sheets, and correctly displayed across multiple list views simultaneously via boolean tags. Tag management works. The schema and skeletal UI structure are validated and ready for the SQLite migration.

---

## Phase 3 — Label scanning ✅

**Goal:** Validate the full label scan pipeline — image intake, GPT-4o vision extraction, Tier 1/2 field population, and entry card review — without requiring a native iOS app. The intended production capture surface is the iOS camera (Phase 12); this phase proves the backend pipeline using a web file upload as a pragmatic stand-in.

**Deliverables:**
- GPT-4o vision label scan module in `backend/modules/label-scan/`
- Image resize pipeline: max 1024px on longest side before API call — applied regardless of input source
- Scan returns structured JSON covering all Tier 1 fields (producer, vintage, region, denomination) and Tier 2 fields (quality_classification, vineyard, cuvee, grape_varieties) where extractable. `name` has been removed — do not include it in scan output.
- Tier 2 extraction follows the rules defined in `wine-app-product-context.md` Section 3 — the label scan prompt must explicitly encode these rules, not infer them
- Web UI file upload: user selects or drops a photo of a wine label → scan runs → pre-populated entry card displayed for review → user confirms or adjusts → saves to Sheets
- End-to-end latency target: under 30 seconds from upload to populated entry card

**Notes:**
- The capture surface in this phase is a web file upload (HTML file input accepting image/*), not a native camera. This is intentional — the goal is to validate the scan pipeline, not the capture UX.
- The native iOS camera flow (SwiftUI) is built in Phase 12 — via the system camera picker, not a custom AVFoundation UI (Phase 12 decision D1, 2026-09-21). The backend label scan module does not change at that point — only the capture surface is swapped.
- Raw image input must always be resized to max 1024px before the API call — enforce this in the module regardless of how the image arrives (file upload now, camera later)
- Tier 1 fields that the scan cannot populate must surface a manual entry prompt in the UI — never silently omit
- Tier 2 fields that the scan cannot populate are left null — do not prompt the user unless they choose to edit
- If the OpenAI key is not configured, label scan is unavailable with a clear UI message; manual entry remains available

**Milestone:** A wine label photo uploaded via the web UI produces a populated entry card — with Tier 2 fields extracted where present — in under 30 seconds. The scan pipeline is validated and ready. iOS camera integration is deferred to Phase 12.

---

## Phase 4 — Evaluate (WSET tasting notes) ✅

**Goal:** Record a structured tasting note when consuming a wine. Complete the wine entry object with user-generated evaluation data.

**Deliverables:**
- WSET structured tasting note form with pre-populated options: appearance, nose, palate, conclusions
- Aroma tooltips on primary, secondary, and tertiary aroma fields (nose and palate only): an info icon adjacent to each aroma field label reveals a curated list of example descriptors. Tooltip content is defined in `wine-app-product-context.md` Section 7. Tooltips do not interrupt the form flow — they are opt-in and dismissable.
- Free text notes field
- Voice note upload and transcription via GPT-4o
- Tag extraction from completed notes via GPT-4o
- `my_rating` field: `poor` / `acceptable` / `good` / `very_good` / `outstanding` — aligns with WSET quality scale
- Tags surfaced on the wine entry card

**Association and navigation rules:**
- The Evaluate CTA is available from any list view a wine entry appears in, and from the wine entry creation confirmation screen. There is no tag gate — any wine can be evaluated at any time.
- On save, the tasting note is written to the `tasting_notes` sheet with a `wine_id` foreign key and a `date` timestamp. The `latest_tasting_note_id` on the wine entry is updated. `tag_consumed` is set to true automatically on first note save.
- After saving a note the user is prompted to review their list tags and add or remove any as appropriate. This replaces any "move to consumed" prompt.
- Multiple tasting notes per wine entry are supported. All notes retained. Most recent rating displayed in list views.

**UI notes:**
- HTML is sufficient for this phase — visual design and interaction polish deferred to Phase 12 (mobile) / Phase 14 (web)
- The `flawed` WSET conclusion indicates a technical wine fault and should trigger a distinct fault indicator — not treated as the lowest point on the `my_rating` scale

**Notes:**
- WSET framework is fixed in v1 — do not make it configurable yet
- Tag extraction requires the OpenAI key; if not configured, free text is saved without tags

**Milestone:** A tasting note can be initiated from any list view, saved, and linked to the wine entry. Tags are updated post-save. The wine object is complete for all list use cases.

---

## Phase 4.5 — List management and review access ✅

**Goal:** Complete the list interaction layer. Bottle count management, review access from any list, and the Tasting Notes list as a browsable surface.

**Deliverables:**
- Cellar list: `cellar_quantity` displayed per entry. Inline +/- controls to adjust quantity without opening the full entry.
- Review access from any list: any wine entry with a tasting note (`latest_tasting_note_id` not null) is clickable to open a review history screen showing all notes for that wine sorted by date descending.
- Review drill-down: from the review history screen, individual notes are selectable to view the full structured WSET fields.
- Tasting Notes list: a dedicated browsable list showing all wine entries where `latest_tasting_note_id` is not null, sorted by the date of the most recent note descending. Displays the most recent `my_rating` and WSET quality conclusion inline.
- Tag management accessible from any list view: user can add or remove any boolean tag from a wine entry without navigating away from the list.
- Evaluate CTA confirmed present in all list views for all wine entries regardless of tag state.

**Schema decisions locked in this phase — carried forward to all subsequent phases:**
- The `status` enum (`discovered → wishlist → cellar → consumed`) has been replaced by the additive boolean tag model. Do not reintroduce a `status` column.
- `cellar_quantity` is a direct integer field on the wine entry. Do not derive it from any other field or table.
- `date_first_consumed` replaces `date_consumed`. It is set once on the first tasting note save and never overwritten.
- `latest_tasting_note_id` on the wine entry is updated on every note save. The `tasting_notes` table supports multiple rows per wine.
- Wine identity is `producer` + `denomination` + `vintage`. `name` has been removed permanently.

**Notes:**
- HTML UI is sufficient — polish deferred to Phase 12
- The Tasting Notes list is read-only in this phase — it surfaces existing notes, does not initiate new ones (Evaluate CTA handles that)
- Bottle quantity and tag management are the two interactions most likely to surface schema edge cases — if any gaps are found, fix before proceeding to Phase 5

**Milestone:** Bottle quantity is manageable from the cellar list. Reviews are accessible from any list. The Tasting Notes list is browsable. Tag management works from all list contexts. Schema is stable. Ready for SQLite migration.

---

## Phase 5 — SQLite migration

**Goal:** Schema is validated against real data across Phases 1–4.5. Replace the Google Sheets adapter with SQLite. No feature behaviour changes — the app should behave identically before and after this phase.

**Branch:** `service/sqlite-migration`

**Deliverables:**

### 1. SQLite schema (`backend/db/schema.sql`)

**`wines` table**

| Column | Type | Notes |
|---|---|---|
| `id` | TEXT PRIMARY KEY | UUID — generated by application layer |
| `producer` | TEXT NOT NULL | |
| `denomination` | TEXT NOT NULL | Replaces `name` — do not add a `name` column |
| `vintage` | INTEGER | Nullable — null for NV |
| `region` | TEXT NOT NULL | |
| `appellation` | TEXT | Nullable |
| `quality_classification` | TEXT | Tier 2 — nullable |
| `vineyard` | TEXT | Tier 2 — nullable |
| `cuvee` | TEXT | Tier 2 — nullable |
| `grape_varieties` | TEXT | Tier 2 — nullable; stored as JSON array string |
| `label_image_url` | TEXT | Nullable |
| `tag_discovered` | INTEGER NOT NULL DEFAULT 1 | Boolean: 0 or 1. New rows default to 1. |
| `tag_wishlist` | INTEGER NOT NULL DEFAULT 0 | Boolean: 0 or 1 |
| `tag_cellar` | INTEGER NOT NULL DEFAULT 0 | Boolean: 0 or 1 |
| `tag_consumed` | INTEGER NOT NULL DEFAULT 0 | Boolean: 0 or 1 |
| `cellar_category` | TEXT | `table`, `near_term`, or `long_term` — nullable |
| `cellar_quantity` | INTEGER NOT NULL DEFAULT 0 | |
| `drinking_window_start` | TEXT | ISO date string — nullable. Derived from professional review extraction (Phase 8) when unambiguous — never blended across disagreeing critics, see Phase 8. User-editable at any time, at manual wine-entry creation or later; a manually-set value is never overwritten by a later automated run. |
| `drinking_window_end` | TEXT | ISO date string — nullable. Same rules as `drinking_window_start`. |
| `vintage_rating` | TEXT | `below_avg`, `avg`, `good`, `very_good` — nullable. Displayed as **"Year"** in the UI (developer preference — not a field rename). Sourced from professional review vintage-character extraction (Phase 8) — never blended across critics; populated only when sources agree, otherwise left null. |
| `my_rating` | TEXT | `poor`, `acceptable`, `good`, `very_good`, `outstanding` — nullable |
| `my_tags` | TEXT | JSON array string — kept in sync with tasting note tags |
| `latest_tasting_note_id` | TEXT | UUID FK → `tasting_notes.id` — nullable |
| `wishlist_notes` | TEXT | Nullable |
| `price_paid` | REAL | Nullable |
| `purchased_from` | TEXT | Nullable |
| `date_added` | TEXT NOT NULL | ISO timestamp — set on insert |
| `date_first_consumed` | TEXT | ISO timestamp — set once on first note save, never overwritten |
| `advice_linked` | TEXT | JSON array of `advice.id` UUIDs — nullable; kept in sync by `createAdvice` when linked to a wine |
| `expert_reviews` | TEXT | JSON — nullable; reserved column, not populated by any shipped phase. Early design intent, superseded by `price_data` (Phase 6) and `review_data` (Phase 7) for scores/reviews. Leave in place; do not populate or remove without a separate decision. Cleanup debt noted 2026-07-26: `backend/modules/expert-reviews/` is a leftover empty directory (predates this session's work, not referenced by any current phase or code) — safe to delete, or leave as a placeholder; not blocking anything. Same applies to `backend/modules/reddit/` (also empty, noted 2026-07-28) — a leftover from the original Reddit-based Phase 8 plan, retired before any code was written into it; safe to delete or leave in place, not blocking Phase 8. |
| `community_sentiment` | TEXT | Nullable — reserved for the community-sentiment PoC (Phase 8.5, exploratory, not committed). Phase 8 itself no longer targets these columns — see Phase 8's context note for why the original Reddit-based plan was retired. |
| `community_excerpts` | TEXT | JSON array — nullable; same reservation as `community_sentiment`, see Phase 8.5. |
| `price_data` | TEXT | JSON object — nullable. **The actual storage for all Phase 6 pricing/retailer output** (see Phase 6): `{ price_min, price_avg, price_max, retailers: RetailerResult[], nearest_retailer, fetched_at }`. One blob, not separate flat columns — `price_min`/`price_avg`/`price_max`/`nearest_retailer` are keys inside this JSON, never top-level SQL columns. |
| `retailer_links` | TEXT | JSON object — nullable; keyed by retailer slug (Phase 6.6). User-saved URLs only. |

> **Note (corrected 2026-07-22, refined 2026-07-26):** five of the six rows above — `advice_linked`, `expert_reviews`, `community_sentiment`, `community_excerpts`, `price_data` — already exist in `backend/db/schema.sql`'s base `CREATE TABLE` as of the current codebase but were missing from this table; a documentation gap, not a schema gap. `retailer_links` is the exception: it isn't in `schema.sql` at all — it's added via `ALTER TABLE` in `backend/db/migrations/001_phase6_wine_searcher.sql`, applied at startup by the migration runner alongside that migration's other (vestigial) columns. Functionally identical either way — the column exists in the live DB regardless of which file defines it — but the two are worth distinguishing since one is a base schema field and the other is a migration-added one. That same migration also added flat `ws_price_min` / `ws_price_avg` / `ws_price_max` / `ws_score` / `ws_price_fetched_at` / `ws_retailers` columns from an earlier Wine-Searcher-API-based design that was later abandoned in favor of Serper. **`sqlite-adapter.ts` never reads or writes those `ws_*` columns** — they are vestigial and not part of the live data flow. Build against `price_data` and `retailer_links` only. Removing the `ws_*` columns via a follow-up migration is optional cleanup, not a blocker for Phase 6.6 or Phase 7.

**`tasting_notes` table**

| Column | Type | Notes |
|---|---|---|
| `id` | TEXT PRIMARY KEY | UUID |
| `wine_id` | TEXT NOT NULL | FK → `wines.id` |
| `date` | TEXT NOT NULL | ISO timestamp |
| `my_rating` | TEXT | `poor`, `acceptable`, `good`, `very_good`, `outstanding` — nullable |
| `wset_appearance_clarity` | TEXT | Nullable |
| `wset_appearance_intensity` | TEXT | Nullable |
| `wset_appearance_colour` | TEXT | Nullable |
| `wset_nose_condition` | TEXT | Nullable |
| `wset_nose_intensity` | TEXT | Nullable |
| `wset_nose_aroma_characteristics` | TEXT | JSON array string — nullable |
| `wset_palate_sweetness` | TEXT | Nullable |
| `wset_palate_acidity` | TEXT | Nullable |
| `wset_palate_tannin` | TEXT | Nullable — reds only |
| `wset_palate_body` | TEXT | Nullable |
| `wset_palate_flavour_intensity` | TEXT | Nullable |
| `wset_palate_finish` | TEXT | Nullable |
| `wset_conclusion_quality` | TEXT | `flawed`, `poor`, `acceptable`, `good`, `very_good`, `outstanding` — nullable |
| `free_text` | TEXT | Nullable |
| `extracted_tags` | TEXT | JSON array string — from GPT-4o tag extraction — nullable |

**`advice` table**

| Column | Type | Notes |
|---|---|---|
| `id` | TEXT PRIMARY KEY | UUID |
| `tip` | TEXT NOT NULL | |
| `source_role` | TEXT | `sommelier`, `friend`, `other` — nullable |
| `category` | TEXT | `producer`, `technique`, `region`, `value`, `other` — nullable |
| `wine_id` | TEXT | FK → `wines.id` — nullable; advice may not link to a specific wine |
| `date_added` | TEXT NOT NULL | ISO timestamp |

### 2. Migration runner (`backend/db/migrate.ts`)

- Reads and executes `schema.sql` against the SQLite file
- Idempotent — safe to run multiple times without error
- Database file path: `backend/db/wine.db` — gitignored

### 3. SQLite storage adapter (`backend/modules/storage/sqlite-adapter.ts`)

Implements the existing storage interface (`backend/modules/storage/interface.ts`). The interface must not change — only the implementation.

Adapter rules:
- All database calls are synchronous — `better-sqlite3` is sync by design. Do not introduce async patterns or Promises for database operations.
- The adapter is instantiated once and injected into the router. Do not create multiple database connections.
- JSON fields (`grape_varieties`, `my_tags`, `wset_nose_aroma_characteristics`, `extracted_tags`) are serialised to strings on write and deserialised on read within the adapter. The rest of the app always sees typed arrays, never raw strings.
- Boolean tag columns are stored as integers (0/1) in SQLite. The adapter serialises booleans on write and deserialises on read — the rest of the app never sees raw integers.
- `date_first_consumed` is set once on the first tasting note save for a wine and never overwritten. The adapter must enforce this.

### 4. GitHub Actions CI (`.github/workflows/ci.yml`)

Create the CI workflow file. It runs on every pull request and every push to `main`.

Pipeline steps:
1. `actions/checkout`
2. `actions/setup-node` (Node 20)
3. `npm ci` (root, backend, web)
4. `tsc --noEmit` (backend and web)
5. Backend tests: `npx jest` (unit + integration)
6. Frontend tests: `npx jest` (unit)
7. Build: `tsc` — confirm no type errors in final output

### 5. Adapter swap

In `backend/server.ts`, replace the Sheets adapter instantiation with the SQLite adapter. The Sheets adapter code stays in `backend/sheets/` — do not delete it — but nothing in the active code path imports or instantiates it.

### 6. Seed script (`backend/db/seed.ts`)

Inserts 3–5 real wine entries covering a spread of tag combinations (e.g. one cellar-only, one cellar + wishlist, one consumed with a tasting note). Used to verify the migration and smoke-test list views after setup. Not run in CI — developer runs manually via `npm run seed`.

**Notes:**
- `better-sqlite3` is synchronous — do not introduce async database patterns anywhere in the adapter
- Use an in-memory SQLite database (`:memory:`) for all test runs — do not write to `wine.db` during CI
- The storage adapter interface must not change — only the implementation swaps
- The Google Sheets adapter is retained in `backend/sheets/` for reference but is no longer in the active code path

**Tests:**
All existing backend (56) and frontend (22) tests must pass against the SQLite adapter with zero regressions.

Additional tests for this phase:
- `backend/db/migrate.test.ts` — verify the migration runs successfully against a fresh `:memory:` database
- `backend/modules/storage/sqlite-adapter.test.ts` — unit tests covering: insert, read, update, tag toggle, quantity update, tasting note save with `latest_tasting_note_id` update, and `date_first_consumed` set-once behaviour

**Suggested commit sequence:**
```
chore: add better-sqlite3 dependency
docs: add phase 5 schema tables to build-phases
service: add sqlite schema ddl
service: implement sqlite storage adapter
service: add migration runner
test: add sqlite adapter unit tests
test: add migration integration test
service: swap active storage adapter to sqlite
service: add seed script
chore: add github actions ci workflow
docs: update CLAUDE.md — mark sheets adapter as inactive
```

**PR:**
- Title: `service: sqlite migration — replace sheets adapter`
- Description must cover: what changed, schema decisions inherited from Phase 4.5, confirmation that all 56 backend + 22 frontend tests pass in CI, and the Sheets adapter retention rationale.
- Leave the PR open for developer review — do not merge.

**Milestone:** App runs entirely locally with no dependency on Google Sheets. All tests pass in CI. PR is open on GitHub.

---

## Phase 6 — Price enrichment (Serper + Puppeteer)

**Goal:** Enrich the wine entry with current retail pricing, retailer availability, and attributed critic scores. Phase 6 is not complete until a real wine entry in the database shows populated price, retailer, and score fields from a live run. A manual test against a real bottle is required to close the phase.

**Context and architecture decision:** The original approach — fetching retailer product pages directly via HTTP — was invalidated when Claude Code discovered that Zachys, Woodland Hills, and Benchmark are all SPAs. Server-side fetches return ~768 bytes of empty shell HTML. Two tools replace it:

1. **Serper.dev** — a third-party Google SERP API that queries Google on your behalf and returns structured JSON including Shopping results. Google has already crawled and rendered the SPA pages; Serper returns their indexed data cleanly without any browser required. Free tier: 2,500 queries/month — well above personal usage. Single API key, no domain restrictions, no expiry risk. Note: Google's own Custom Search JSON API is closed to new customers as of 2025 and deprecated January 2027; Serper is the practical replacement.
2. **Puppeteer** — a headless Chromium browser that executes JavaScript so SPA pages render fully before extraction. Used only for Step 2 (score extraction from specific product pages) — not for the Serper query.

**Two-step workflow:**

**Step 1 — Serper query (price + retailer discovery)**
- On scan or manual refresh trigger, the price module sends a query to the Serper API for the wine (`producer + denomination + vintage`)
- Response includes Shopping results and organic results from across the web
- Results are filtered for configured retailer domains — the retailer list is extensible via config, not hardcoded in logic
- Pass 1: filter results for configured preferred retailers (K&L, Zachys, Woodland Hills, Benchmark at launch — expanded to eight retailers in Phase 6.7)
- **Corrected in Phase 7.1 (2026-07-26):** the retailer's own on-site search URL (rendered by `verify-listing.ts` to confirm a price is still live) was being built from the same vintage-qualified query as the Serper Shopping call, causing false negatives on retailers whose own search is a literal token match rather than relevance-ranked. See Phase 7.1 for the fix — the retailer-search URL now uses a vintage-free query; the Serper Shopping query itself is unchanged.
- Pass 2 (fallback): if Pass 1 returns no matches, use the unfiltered Serper results — any wine retailer Google found. Flag these as "other retailers" in the stored data.
- From matching results, extract per retailer: name, price, product URL
- Compute `price_min`, `price_avg`, `price_max` across all matching results
- Identify nearest retailer to NYC using Haversine distance from static retailer coordinate lookup
- Store all results as a point-in-time snapshot in the `price_data` JSON column (see Phase 5 schema) — `price_min`, `price_avg`, `price_max`, `retailers`, `nearest_retailer`, and `fetched_at` are keys inside that one blob, not separate SQL columns

**Step 2 — Puppeteer score extraction (attributed critic scores)**
- For each product URL returned in Step 1, Puppeteer opens the URL in headless Chromium
- Waits for the page to fully render (product data visible in DOM)
- Passes rendered HTML to GPT-4o with a structured extraction prompt
- GPT-4o extracts: any critic scores visibly attributed to a named publication (score value + publication name). Never infer or hallucinate attributions. Never extract tasting note text.
- Results stored per retailer inside the `retailers` array within the `price_data` JSON blob, alongside price and URL
- Runs async — does not block Step 1 results from displaying
- Each retailer page is independent — if one fails, the others continue

> **Superseded 2026-07-19 / 2026-07-20:** Step 2 as described above stopped being viable once every retailer URL the price module produces was confirmed to be a search-results page rather than a real product page (see the Phase 9 "Known gap" note). The GPT-4o call was removed from the pricing path entirely. Attributed critic-score extraction now happens in **Phase 7**, against a real product page located via a different mechanism. The `retailers` array inside `price_data` no longer carries a `critic_scores` field — see Phase 7.

**Retailer configuration (`backend/modules/price/retailers.config.ts`):**

Config-driven — adding a retailer requires only a new entry here, no logic changes:

```typescript
export const RETAILER_CONFIG = [
  { slug: 'kl',        name: 'K&L Wine Merchants',      domain: 'klwines.com',           lat: 40.7580, lng: -73.9855 },
  { slug: 'zachys',    name: 'Zachys',                  domain: 'zachys.com',            lat: 41.0026, lng: -73.6693 },
  { slug: 'woodland',  name: 'Woodland Hills Wine Co.', domain: 'woodlandhillswine.com', lat: 34.1684, lng: -118.6059 },
  { slug: 'benchmark', name: 'Benchmark Wine Group',    domain: 'benchmarkwine.com',     lat: 38.2975, lng: -122.2869 },
]
```

> **Moved to `shared/config/retailers.config.ts` in Phase 7** — both the price and reviews modules need this same retailer metadata, and modules can't import from each other. See Phase 7 for the relocation.

**Serper API setup:**
- Sign up at `serper.dev` — free tier gives 2,500 queries/month, no credit card required
- API key stored in `.env` as `SERPER_API_KEY`
- Add to `.env.example`
- Serper Shopping endpoint: `POST https://google.serper.dev/shopping` with `{ q: "producer denomination vintage wine", gl: "us" }`

**GPT-4o extraction prompt requirements:**
- Input: fully rendered HTML from Puppeteer
- Output: `{ critic_scores: [{ publication: string, score: number }] }`
- Extract only scores visibly attributed to a named publication — never infer or hallucinate
- If no attributed scores found, return empty array
- Prompt documented in `backend/modules/price/PROMPT.md`

> **Moved to `backend/modules/reviews/PROMPT.md` in Phase 7** alongside `gpt-extract.ts` — this prompt was dead code in the price module after Step 2 was removed (above), and is exactly what Phase 7 needs unchanged.

**Puppeteer configuration:**
- Installed via npm: `puppeteer`
- Runs locally — headless Chromium downloaded automatically on first install
- Per-page timeout: 15 seconds — skip retailer gracefully if exceeded
- Standard browser user agent to avoid bot detection
- Do not run Puppeteer in CI — mock using pre-captured HTML fixtures in tests

**Module structure (`backend/modules/price/`):**
```
price/
├── index.ts               # Orchestrates Step 1 and Step 2
├── serper-query.ts        # Serper API call + retailer filtering
├── puppeteer-extract.ts   # Headless browser render + HTML capture
├── verify-listing.ts      # Renders each retailer's search-results page and confirms it still shows a result before trusting Serper's price (added 2026-07-19, replaces the old Step 2 GPT-4o call above) — known fidelity gap found 2026-07-26, see note below
├── retailers.config.ts    # Extensible retailer list with coordinates — moved to shared/ in Phase 7
├── PROMPT.md              # Moved to backend/modules/reviews/ in Phase 7
├── types.ts               # TypeScript types
└── price.test.ts          # Unit tests (mocked Serper responses + HTML fixtures)
```

> **Known fidelity gap, found 2026-07-26 (not yet fixed):** headless Puppeteer can capture a retailer search page before its client-side search has actually finished resolving. Rendering a Zachys search URL with `waitUntil: 'domcontentloaded'` showed 140+ results for a query that, in a real browser after the page fully settles, actually shows 0 — the initial HTML shell carries a stale/placeholder result count that gets replaced once the client-side search resolves. This is a real risk for any headless-Puppeteer "does this page show results" check, `verify-listing.ts`'s `pageShowsNoResults` specifically included: a `domcontentloaded` render can report "results found" when the settled page would show none, the opposite failure direction from the false negatives this module was built to catch. It didn't block Phase 7.2 (which renders a specific known product page, not a search-results page, so this timing issue doesn't apply there), but `verify-listing.ts`'s existing logic hasn't been re-audited against it. Worth its own investigation — e.g. switching to `waitUntil: 'networkidle0'` or waiting for a specific results-count element to stabilize — rather than folding into an unrelated phase.

**Graceful degradation:**
- `SERPER_API_KEY` not configured → return null for all price fields, no error
- Serper returns no matches for preferred retailers → fall back to any retailer results
- Serper returns no results at all → null, no error
- Puppeteer timeout → `critic_scores: []` for that retailer, price/URL from Step 1 retained
- GPT-4o finds no attributed scores → `critic_scores: []`, not an error

**Tests:**
- Unit: Serper response correctly filtered by preferred retailer domains
- Unit: fallback to non-preferred retailers when preferred returns nothing
- Unit: `price_min`/`price_avg`/`price_max` aggregation from known inputs
- Unit: nearest retailer selection using Haversine utility
- Unit: GPT-4o extraction returns correct structure from fixture HTML
- Unit: graceful degradation — no API key returns null without throwing
- Integration: end-to-end with mocked Serper response and mocked Puppeteer fixtures — verify wine entry DB fields are correctly populated

**Phase 6 completion criteria — manual test required:**
1. A real wine bottle is scanned via the web UI
2. The price module runs automatically post-scan
3. Inspect the wine entry: `sqlite3 backend/db/wine.db "SELECT price_data FROM wines ORDER BY date_added DESC LIMIT 1;"` — `price_data` is a single JSON blob (see Phase 5 schema); parse it and confirm `price_min`, `price_avg`, `price_max`, `nearest_retailer`, and `retailers` are all populated. There are no separate flat columns for these.
4. Entry shows non-null values for all price fields within the parsed `price_data` object

~~5. At least one retailer in `price_data.retailers` has a non-empty `critic_scores` array~~ — **dropped 2026-07-19.** Attributed critic-score extraction requires rendering an actual single-product page; every retailer URL this module produces (preferred and fallback alike) is a constructed search-results page, and always will be, since Serper never returns a trustworthy product URL to build one from. Score sourcing is real work — locating the correct product link within a rendered search page, then rendering that page too — and is scoped as its own phase, not folded into pricing. See the Phase 9 "Known gap" note and Phase 7 below for the decision record.

Document the test result in the session summary (which wine, which retailers responded).

**Branch:** `service/price-enrichment`
**PR title:** `service: price enrichment — Serper + Puppeteer`

**Milestone:** A real wine entry in the database has price, retailer, and attributed critic score fields populated via the two-step workflow. The retailer list is config-driven and extensible.

---

## Phase 6.4 — Repo hygiene checkpoint (commit + open pending PRs)

**Goal:** Before continuing into Phase 6.5, bring the local working tree and remote branches back in sync. Several sessions of Phase 6 work (Google CSE → Puppeteer rewrite → Serper.dev replacement) left uncommitted local changes and at least one PR that was never opened. Close that gap first.

**Context:** As of the last session, `feature/detail-and-scan-ui` has unstaged/untracked changes in the local environment (`.claude/settings.local.json` modified; `.claude/launch.json`, `backend/db/wine.db-shm`, `backend/db/wine.db-wal` untracked). The "Detail Modal + Enhanced Scan UI" session (`docs/sessions/2026-05-30-detail-and-scan-ui.md`) explicitly deferred opening a PR ("_To be opened after this commit._") — it was never opened. Phase 6.5 and 6.6 work has since been built on top of this same branch without a PR ever existing for review.

**Deliverables:**

1. **Gitignore audit** — `backend/db/wine.db-shm` and `backend/db/wine.db-wal` are SQLite WAL/shared-memory artifacts and must never be committed. Confirm `backend/db/wine.db*` (or equivalent pattern) is in `.gitignore`; add it if missing. If either file is already tracked, untrack it (`git rm --cached`) without deleting it locally.
2. **Local dev config review** — `.claude/settings.local.json` and `.claude/launch.json` are local tooling config. Confirm whether these are meant to be shared (commit) or developer-local (gitignore). Default to gitignoring unless the developer confirms otherwise.
3. **Stage and commit outstanding source changes** — any remaining legitimate changes on `feature/detail-and-scan-ui` (i.e. not covered by points 1–2) are committed with conventional commit messages matching the existing history style (`service:`, `feat:`, `docs:`, `chore:`, `test:`).
4. **Push and open the deferred PR** — push `feature/detail-and-scan-ui` to `origin` and open the PR that was never created. Title: `feat: detail modal, enhanced scan UI, phase 6 price enrichment (Serper + Puppeteer), phase 6.5/6.6`. Description should cover: the Google CSE → Puppeteer → Serper pivot, the detail modal, the redesigned scan flow, and note that Phase 6's manual completion test is still outstanding.
5. **Reconcile older open PRs** — check the status of PR #2 (`service/sqlite-migration`) and PR #3 (`feature/phase6-wine-searcher`) on GitHub. Both branches are superseded by later work already merged into or built on top of `feature/detail-and-scan-ui`. Confirm whether they're already merged; if not, merge or close them explicitly with a comment pointing to the branch that superseded them, rather than leaving them stale.

**Notes:**
- This is a housekeeping phase, not a feature phase — no new application code should be written here.
- Do not squash or rewrite existing commit history; this phase only adds new commits and opens/reconciles PRs.
- Phase 6 (price enrichment) itself remains open pending its manual completion test — this phase does not close Phase 6, it just cleans up the repo state around it.

**Milestone:** Working tree is clean (`git status` shows no unexpected unstaged/untracked files), the deferred PR for `feature/detail-and-scan-ui` is open on GitHub, and PRs #2 and #3 are either merged or explicitly closed with a superseding-branch note.

---

## Phase 6.5 — Scan review UI + wine detail view

**Goal:** Surface crawled pricing and retailer data meaningfully in two distinct UI contexts: the post-scan review screen and a new read-only wine detail view accessible from any list.

---

### Deliverable 1 — Post-scan review screen: two-tab layout

The existing post-scan screen (where the user reviews and confirms a scanned wine entry before saving) gains a two-tab structure.

**Tab 1 — Wine info**

Displays all fields extracted from the label scan as before. No changes — GPT-4o label scan is the sole source for wine identity fields. If the scan cannot populate a Tier 1 field, surface a manual entry prompt. Do not attempt to fill missing fields from any external source.

**Tab 2 — Price & availability**

Read-only. Populated async — shown as a loading state until results arrive; gracefully empty if nothing found.

Results arrive in two waves:
- **Wave 1 (Serper query, faster):** Average price, retailer list with prices and links, nearest retailer to NYC. Preferred retailers flagged if present; fallback retailers labelled "other retailers".
- **Wave 2 (Puppeteer + GPT-4o, slower):** Attributed critic scores per retailer added as they complete.

> **Note (Phase 7):** Wave 2 as described here never actually populated (see Phase 6's superseded Step 2 note above). Critic scores now arrive from the `reviews` module's own async run, sourced from `review_data`, not from the price module's wave 2. `WineDetailModal`'s critic scores row was repointed accordingly in Phase 7 — see below. This post-scan screen's Tab 2 should get the same treatment when it's next touched, but it is not in scope for Phase 7's deliverables.

Contents when populated:
- **Critic scores** — attributed scores extracted from rendered retailer pages (e.g. "Burghound: 92"). Each displayed with publication name. Omit if none found.
- **Average price** — `price_data.price_avg` formatted as currency. Omit if null.
- **Nearest retailer** — single row: name, price, tappable link. Sourced from `price_data.nearest_retailer`. Nearest to NYC using Haversine distance from retailer config. Omit if no results.

---

### Deliverable 2 — Wine detail view

A new read-only screen accessible by tapping any wine entry from any list view. Replaces any existing tap behaviour on list rows. Compact label/value layout — not a form.

**Fields displayed, in order:**

| Field | Source | Display rule |
|---|---|---|
| Producer | `producer` | Always shown |
| Denomination | `denomination` | Always shown |
| Vintage | `vintage` | Always shown; display "NV" if null |
| Region | `region` | Always shown |
| Quality classification | `quality_classification` | Omit row if null |
| Vineyard / lieu-dit | `vineyard` | Omit row if null |
| Cuvée | `cuvee` | Omit row if null |
| Grape varieties | `grape_varieties` | Omit row if null |
| Status tags | `tag_discovered`, `tag_wishlist`, `tag_cellar`, `tag_consumed` | Display as badges for whichever tags are currently true. All on one row. Read-only. |
| Review link(s) | `retailer_links` | If one or more retailer URLs have been saved (from Phase 6.6 workflow), display each as a tappable link labelled with the retailer name (e.g. "K&L review"). Omit row entirely if none saved. |
| Avg price | `price_data.price_avg` | Labelled "Avg price (crawled retailers)". Omit if null. |
| Critic scores | `review_data` (Phase 7 — was `price_data.retailers[].critic_scores` prior to Phase 7; see note above) | Any attributed scores extracted from retailer product pages (e.g. "Burghound: 92"). Each score shown with publication name. Omit row if none found. |
| Nearest retailer | `price_data.nearest_retailer` | Single closest retailer to NYC — name, price, tappable link. Omit if null. |

**Layout and behaviour rules:**
- Null Tier 2 fields are hidden entirely — no empty rows, no placeholder dashes. The view collapses around what exists.
- Status badges sit together on one row.
- All links open in the default browser — no in-app webview.
- No edit controls, no Evaluate CTA. This is a reference view only.
- Visually more compact than the Add Wine form — tight label/value pairs, not input chrome.
- Back navigation returns to the originating list.

---

**Shared utility:**
- Haversine distance calculation (nearest retailer to NYC) is implemented as a pure function in `shared/utils/proximity.ts`. Retailer coordinates come from `backend/modules/price/retailers.config.ts` defined in Phase 6 (relocated to `shared/config/retailers.config.ts` in Phase 7).

**Schema additions (on top of Phase 6):**
- No new columns required — all fields used in this phase (`price_data.price_avg`, `price_data.retailers`, `price_data.nearest_retailer`, `retailer_links`) already exist per the Phase 5 schema table. `price_avg`, `retailers`, and `nearest_retailer` are keys inside the single `price_data` JSON column, not separate SQL columns. The critic scores row's source column changes to `review_data` in Phase 7 (new column) — see Phase 7 deliverable 6.

**Milestone:** Post-scan screen shows wine info and crawled pricing in separate tabs. Tapping any wine entry from any list opens the compact detail view showing attributed critic scores, avg price, and nearest retailer.

---

## Phase 6.6 — Retailer review links

**Goal:** Surface pre-constructed deep-link searches to trusted fine wine retailers directly from the wine entry card. Enables fast access to professional reviews and tasting notes published on retailer product pages without any scraping or API dependency.

**Context:** Research confirmed that no professional wine publication (Burghound, Vinous, Wine Advocate) offers API access to individual subscribers. The only programmatic access routes require enterprise-level trade memberships costing thousands per year. The retailer deep-link approach achieves the same practical outcome — fast access to trusted reviews — without any ToS exposure. The app constructs the search URL from structured wine entry data; the user taps to open it in their browser.

**Deliverables:**
- Link generator module in `backend/modules/retailer-links/`
- Takes `producer`, `denomination`, `vintage` from the wine entry and constructs retailer-specific search URLs for each configured retailer
- Four retailers configured in v1 (expanded to eight in Phase 6.7 — see below):
  - **K&L Wine Merchants** (`klwines.com`) — highest review density; carries Burghound, Vinous, Wine Spectator, Wine Advocate on product pages
  - **Zachys** (`zachys.com`) — fine wine specialist, NYC-area, strong Burgundy/Bordeaux depth
  - **Woodland Hills Wine Company** (`woodlandhillswine.com`) — trusted retailer with solid review coverage
  - **Benchmark Wine Group** (`benchmarkwine.com`) — fine wine specialist, publishes Burghound, Vinous, Wine Advocate, Wine Spectator, James Suckling
- Wine entry card displays a "Find Reviews" section with one tappable button per retailer (e.g. "Search K&L", "Search Zachys")
- Each button opens the pre-constructed search URL in the user's default browser — no in-app webview
- User can optionally save a URL (either the search query URL or a specific product page URL) back to the wine entry — stored in `retailer_links` keyed by retailer slug
- Saved URLs are displayed as tappable links in the wine detail view (Phase 6.5) in subsequent sessions

**Schema additions:**
- `retailer_links` TEXT — JSON object; keyed by retailer slug (e.g. `{ "kl": "https://...", "zachys": "https://..." }`); nullable; stores user-saved URLs only, not generated search URLs

**Notes:**
- The app never visits retailer sites — it only constructs URL strings and hands them to the OS. No ToS implications.
- Generated search URLs are constructed fresh from wine entry data on each render — they are not stored. Only user-saved URLs are persisted.
- URL construction uses each retailer's native search endpoint where reliable (e.g. `klwines.com/search?query=...`). Verify search URL patterns against each retailer's live site before building — these can change.
- The Burgundy Report (`burgundy-report.com`) is a candidate for a future addition. Its ToS explicitly permits reproduction of tasting notes for currently available wines with attribution, for active subscribers. Deferred — do not build in this phase.

**Milestone:** Wine entry card shows one-tap search buttons for all four retailers, pre-populated with wine identity data. User-saved retailer URLs persist across sessions and appear in the wine detail view.

---

## Phase 6.7 — Retailer list expansion (tri-state)

> **Status check (2026-07-26): scoped here, not yet built in code.** `RETAILER_CONFIG` in both `shared/config/retailers.config.ts` and `backend/modules/retailer-links/retailers.config.ts` still lists exactly the original four retailers (K&L, Zachys, Woodland Hills, Benchmark) — Sokolin, Acker Wines, Wine Library, and Morrell & Company have not been added to either copy. Later doc passages (e.g. the open-questions list) that refer to "the other configured retailers" or an eight-retailer set are describing this phase's intended end state, not the current live config. Don't build further on the assumption that the eight-retailer set already exists until this phase's deliverables actually ship.
>
> **Resolved 2026-07-29:** shipped as part of Phase 7.3, alongside three more developer-nominated retailers (Crush, Flatiron, Thatcher's) and an architectural fix to `backend/modules/retailer-links/retailers.config.ts`, which turned out to be a second, never-migrated duplicate of this same data — see Phase 7.3. `RETAILER_CONFIG` now lists eleven retailers, not eight.

**Goal:** Expand the four-retailer config beyond the original K&L / Zachys / Woodland Hills / Benchmark set to increase coverage of the critic publications the developer actually trusts, with a preference for retailers based in the NYC tri-state area — matching the app's NYC-centric proximity and shipping-risk logic from `wine-app-product-context.md` (heat/transit damage is a named purchasing pain point).

**Context (decided 2026-07-20):** The original four were selected purely for Burghound/Vinous review density, with no geographic constraint — K&L and Benchmark are California-based, Woodland Hills/whwc is Los Angeles. The developer's trusted publication list is broader than originally scoped: Burghound, Vinous, Wine Advocate, Decanter, and Wine Enthusiast. Four tri-state candidates were sourced and vetted against both criteria:

- **Source list:** Cross-referenced against Burghound.com's own published "Wine Retailers" page — a list of Burghound subscriber-retailers Burghound itself vouches for (they explicitly take no paid advertising for this list) — filtered to Connecticut / New Jersey / New York entries.
- **Vetting:** For each tri-state candidate, confirmed via search that its product pages actually display attributed scores from the target publications (not just that the retailer subscribes to Burghound), and checked `robots.txt` on the live site to confirm no blanket automated-access block — same diligence as the K&L `robots.txt` check in Phase 7.

**New retailers added to `RETAILER_CONFIG`, bringing the total to eight:**

| Slug | Name | Domain | Location | Confirmed publications on product pages |
|---|---|---|---|---|
| `sokolin` | Sokolin | `sokolin.com` | Bridgehampton, NY (Hamptons) | Burghound, Vinous, Wine Advocate, Decanter, Wine Enthusiast — all five. Has a dedicated `/wine-ratings` page. |
| `acker` | Acker Wines | `ackerwines.com` | Manhattan, NY (160 W 72nd St) | Wine Advocate, Vinous confirmed |
| `winelibrary` | Wine Library | `winelibrary.com` | Springfield, NJ | Wine Advocate, Vinous, Decanter confirmed |
| `morrell` | Morrell & Company | `morrellwine.com` | Briarcliff Manor, NY (Westchester — relocated from Rockefeller Center) | Wine Advocate confirmed |

```typescript
export const RETAILER_CONFIG = [
  { slug: 'kl',          name: 'K&L Wine Merchants',      domain: 'klwines.com',           lat: 40.7580, lng: -73.9855 },
  { slug: 'zachys',      name: 'Zachys',                  domain: 'zachys.com',            lat: 41.0026, lng: -73.6693 },
  { slug: 'woodland',    name: 'Woodland Hills Wine Co.', domain: 'woodlandhillswine.com', lat: 34.1684, lng: -118.6059 },
  { slug: 'benchmark',   name: 'Benchmark Wine Group',    domain: 'benchmarkwine.com',     lat: 38.2975, lng: -122.2869 },
  { slug: 'sokolin',     name: 'Sokolin',                 domain: 'sokolin.com',           lat: 40.9376, lng: -72.3009 },
  { slug: 'acker',       name: 'Acker Wines',             domain: 'ackerwines.com',        lat: 40.7796, lng: -73.9800 },
  { slug: 'winelibrary', name: 'Wine Library',            domain: 'winelibrary.com',       lat: 40.6976, lng: -74.3421 },
  { slug: 'morrell',     name: 'Morrell & Company',       domain: 'morrellwine.com',       lat: 41.1445, lng: -73.8557 },
]
```

**Notes:**
- `RETAILER_CONFIG` is defined in `backend/modules/price/retailers.config.ts` per Phase 6, relocating to `shared/config/retailers.config.ts` per Phase 7 — this expansion applies wherever the config lives at implementation time.
- Coordinates are approximate (town/street-level), consistent with the precision used for the original four — sufficient for Haversine nearest-retailer ranking, not for driving directions.
- Morrell & Company's address moved out of Manhattan proper to Briarcliff Manor, NY after the Rockefeller Center location closed — still tri-state, just no longer the closest-to-Manhattan option its old address would have suggested.
- Score-display confirmation above is from search-indexed snippets, not a live Puppeteer render — the same "verify empirically" caveat that applied to the original four's Serper/robots.txt findings applies here too. Re-confirm during Phase 6 / Phase 7 implementation, not just at doc-writing time.
- This expansion touches three places downstream: `RETAILER_CONFIG` itself (Pass 1 "preferred retailers" in the price module, Phase 6), the "Four retailers configured in v1" list in Phase 6.6 (retailer deep-links — now eight), and Phase 7's product-page discovery (Step 1 runs the same `site:<domain>` Serper query per retailer, so it scales to eight with no logic change).
- `CLAUDE.md`'s retailer-links module description is updated to reflect eight retailers, for consistency with this file.

**Milestone:** `RETAILER_CONFIG` lists eight retailers. Price module Pass 1, retailer deep-links (Phase 6.6), and review sourcing (Phase 7) all operate over the same eight-retailer set with no per-retailer special-casing beyond what already exists for K&L (the `www.klwines.com` vs. `shop.klwines.com` robots.txt / bot-detection distinction).

---

## Phase 7 — Review & critic score sourcing

**Goal:** Extract attributed critic scores (e.g. "Burghound: 92") from an actual retailer product page — the capability originally described as part of Phase 6's Step 2, split out as its own phase and reordered ahead of community data (decided 2026-07-19): scores/reviews are core research functionality for a purchasing decision, and it made more sense to build that out before the more exploratory community-sentiment layer. Phase 7 is not complete until a real wine entry already in the database shows at least one attributed critic score sourced from a live, rendered retailer product page — the counterpart to Phase 6's completion test, for scores instead of price.

**Why this is a separate module from pricing:** Pricing only needs a page that reliably loads and shows the right listing — a search-results page is fine for that, and every retailer URL the price module produces (preferred and fallback) is deliberately a search-results page, verified live before its price is trusted (`verify-listing.ts`). Review sourcing needs something a search-results page structurally cannot provide: the specific single-product page, because that's where an attributed score actually lives in the DOM. Serper's Shopping endpoint never returns a trustworthy product URL to start from (its `link` field is always a `google.com/search?ibp=oshop` aggregator link — confirmed empirically, see Phase 9), so combining the two concerns into one module was never actually working. See the Phase 9 "Known gap" note for the full decision record.

**Architecture decision — product page discovery via Serper organic search, not on-site search rendering (decided 2026-07-20):** The original plan for Step 1 was to render each retailer's own on-site search-results page with Puppeteer and parse listing links for the correct product — mirroring how the price module verifies listings via `verify-listing.ts`. This was dropped after two findings during scoping:

1. `shop.klwines.com` — K&L's actual e-commerce host, as distinct from the `www.klwines.com` marketing domain — has a permissive `robots.txt` (`Allow: /`, only `/resetpassword` disallowed). Puppeteer *is* blocked from rendering K&L's on-site search page in practice, but that block is bot-detection fingerprinting (Cloudflare/PerimeterX-style), not stated policy — unlike CellarTracker or WineBerserkers, where the ToS explicitly prohibits automated access and the project deliberately stayed away from both. This is a technical obstacle, not an ethical boundary, so it's fair to route around rather than treat K&L as off-limits.
2. A manual test of Google's organic search (a `site:shop.klwines.com` restricted query for a real wine — Domaine Leflaive Puligny-Montrachet 1er Cru "Les Pucelles" 2019) returned direct product URLs (`shop.klwines.com/products/details/1557135`), not the `google.com/search?ibp=oshop` aggregator-link problem that affects the Shopping vertical. Organic results link straight to the source page; only Shopping wraps links in a comparison redirect.

Given both findings, Step 1 uses Serper's organic `/search` endpoint (not `/shopping`) with a `site:`-restricted query, applied to all four retailers — not a K&L-specific patch. This removes a full Puppeteer render pass from Step 1 entirely (it becomes a single Serper API call), and it doesn't depend on any individual retailer's on-site search behaving predictably or being crawlable at all.

**Architecture decision — extraction windowing, not blind truncation (decided 2026-07-24):** Phase 7 was fully built, code-reviewed, and passing 10 mocked unit tests, then live-tested end-to-end against 21 real wines from the actual collection (3 already in the database plus 18 more, for broader coverage) using real Serper/Puppeteer/OpenAI calls. Result: 0 of 21 wines produced any attributed critic score, even though roughly half found genuinely correct product pages on at least one retailer (verified by eyeballing matched URLs — e.g. an exact "Clos des Papes Châteauneuf-du-Pape 2020" match on all three responsive retailers).

Root cause, diagnosed by rendering three confirmed-correct product pages directly and inspecting the raw HTML independent of GPT-4o's interpretation:
- `gpt-extract.ts` truncates rendered HTML to the first 80,000 characters before sending it to GPT-4o (`html.slice(0, 80_000)`) — code inherited unchanged from the pricing module, where it never mattered because pricing only ever rendered search-results pages, not long single-product pages.
- On real product pages this cutoff lands well before the actual review content. Zachys's page rendered at 879,212 characters, with the "Professional Reviews" section starting at offset 384,907 — nearly 5x past the cutoff. Benchmark's page rendered at 189,524 characters, review section at offset 116,366 — also past it. The scores are genuinely on the page; truncation just throws them away before the model ever sees them.
- K&L's page (`shop.klwines.com`) rendered as only ~2,600 characters — a bot-detection stub, not real content. This is a new finding, not the same issue as the truncation bug: K&L blocks Puppeteer on **product** pages too, not just the on-site search page already known to be blocked (see the architecture decision above). The whole Phase 7 design was betting this wouldn't be blocked, and it is.

**K&L decision (2026-07-24): accept as a known gap, do not pursue stealth-Puppeteer or other bot-detection-evasion techniques.** This is a different category of action than the earlier Serper-organic-search decision. Routing product-page *discovery* through Serper instead of K&L's own on-site search was justified as avoiding a technical obstacle without crossing an ethical line (K&L's `robots.txt` is permissive; only their live bot detection blocks direct access, and the project never touches K&L's own search endpoint as a result). Actively masking a headless browser's fingerprint to defeat that same detection system on the product-render step is a step further — it moves from "finding an alternate path" to "circumventing a security control," which is a materially different judgment call the project isn't making here. K&L is expected to contribute zero critic scores going forward; this does not block Phase 7 completion, which only requires at least one retailer to succeed (see completion criteria below), and the other seven configured retailers (Zachys, Benchmark, and the five added in Phase 6.7) are unaffected.

**Chosen fix — a generic score-citation pattern as the primary anchor, not a known-publication list (revised 2026-07-24):** The first pass at this fix anchored windowing on `CRITIC_KEYWORDS` matches — extraction only looked at text near a publication/critic name the app already knew about. That's the wrong shape for what's actually wanted: any attributed score on a page should be captured regardless of whether its publication is one the developer has configured yet. Trust between publications ("Wine Advocate matters more to me than a site I've never heard of") is the developer's own downstream judgment call, not something that should gate whether the data gets captured at all. This wasn't a hypothetical concern: cross-referencing the wines already in the test collection (Barolo, Rioja) against real critic coverage for those regions turned up Tim Atkin (the defining critic for Rioja/Spain), Guía Peñín (Spain's own domestic 100-point guide), Kerin O'Keefe (Wine Enthusiast's Italy critic), and Gambero Rosso (Italy's domestic guide) — none of which were in the original Burgundy/Bordeaux-sourced keyword list. A keyword-gated anchor would have silently missed real, correctly attributed scores on exactly the kind of wine this app is meant to cover.

So the primary anchor is now a generic, publication-agnostic score-citation pattern: a number in a plausible critic-score range (50–100, or a range/plus form like "94-96" / "94+") adjacent to a scoring word ("points", "pts", "/100", "score"), in either ordering ("96 points" or "Points: 96"). This catches a citation's *shape* — number, scoring word, nearby attribution text — without needing to already know the critic or publication involved. `CRITIC_KEYWORDS` no longer gates whether a window gets extracted; it's applied afterward, purely to canonicalize whatever attribution text GPT-4o returns and to flag whether that attribution is already known (see below). An attribution that doesn't match anything in the list still gets captured and stored under its own raw text — a regional guide the developer hasn't configured yet shows up rather than being silently dropped.

A capped full-page fallback (stripped of `<script>`/`<style>`/`<svg>` tags and HTML comments, then truncated at 280,000 characters — verified sufficient for both the Zachys and Benchmark pages after stripping) is still used if the generic pattern finds zero matches at all on a page, so a genuinely unusual citation format still gets a shot at extraction rather than silently returning nothing. This should trigger far less often than it would have under the old keyword-gated design, since the generic pattern doesn't depend on the developer having pre-configured the right names.

This is also the direct answer to the cost problem: each retailer's GPT-4o call is billed independently (`reviews/index.ts` runs one `extractFromRenderedHtml` call per retailer via `Promise.all`, never batched), so a blind 280K-character cap across up to eight configured retailers could run close to $1.40 for one manual "Fetch Reviews" click. Windowing around actual score citations — known or unknown publication alike — sends only the few thousand characters actually surrounding each one, typically well under even the original 80K budget regardless of how large or bloated the source page is, which matters because this app is expected to cast a wide net across all eight retailers routinely, not just spot-check one at a time.

**`CRITIC_KEYWORDS` (`backend/modules/reviews/critic-keywords.ts`) — canonicalization and known/unknown tagging, not a gate (revised 2026-07-24):**

Given whatever attribution text GPT-4o extracted alongside a score, this config is consulted afterward to (a) normalize it to one canonical publication name if it matches an entry, and (b) mark the result `known_publication: true` if so, `false` otherwise — raw attribution text is preserved either way (see the schema addition below). It plays no part in deciding whether a window gets extracted in the first place; the generic score pattern above does that job now.

This is still living data, and still needs periodic updates — critics change publications on a timescale of a couple of years (William Kelley became The Wine Advocate's Editor-in-Chief in April 2024, succeeding Joe Czerwinski, who'd held the role only since December 2021; Neal Martin moved from Wine Advocate to Vinous in 2022) — but a miss here is now low-stakes: an unrecognized publication still shows up in `review_data`, just unnormalized and flagged `known_publication: false`, rather than being silently dropped the way it would have been under the gated design. Same principle as `RETAILER_CONFIG`: a plain data array, imported by the logic that uses it, never inlined into that logic.

Structure:
```typescript
export interface CriticKeyword {
  term: string        // exact text to match against extracted attribution (case-insensitive)
  publication: string // canonical publication name to normalize to
}
```

Known entries, Burgundy/Bordeaux/Rhône-sourced (original research): Wine Advocate, Vinous, Burghound, Wine Spectator, James Suckling, Decanter, Wine Enthusiast, Jeb Dunnuck, International Wine Cellar (legacy, folds into Vinous), plus critic surnames Kelley, Galloni, Neal Martin, Dunnuck, Allen Meadows, Parker, Suckling, Tanzer, Czerwinski, Perrotti-Brown, plus abbreviations WA, JS, RP, BH, JD, WS, WE.

Added 2026-07-24 for regional coverage already known to be needed (Barolo, Rioja — both in the test collection): Tim Atkin (independent, Rioja/Spain's defining critic), Guía Peñín / Peñín Guide (Spain's domestic guide), Kerin O'Keefe → Wine Enthusiast (Italy critic), Luis Gutiérrez → Wine Advocate (Spain critic), Gambero Rosso → Gambero Rosso (Italy's domestic guide, abbreviation GR).

**Two-step workflow:**

**Step 1 — Find the product page** (`backend/modules/reviews/find-product-page.ts`)
- Build a query from the wine entry and a retailer's domain: `site:<domain> "<producer>" "<denomination>" <vintage>`
  > **Corrected in Phase 7.1 (2026-07-26):** appending the vintage here caused false negatives when a retailer carried the wine only under a different vintage's page (observed on Zachys/Clos des Papes). Phase 7.1 drops the vintage from this query and adds vintage-aware ranking of the results that come back instead. See Phase 7.1 for the full fix.
- Send it to Serper's organic search endpoint: `POST https://google.serper.dev/search` with `{ q: "site:<domain> \"<producer>\" \"<denomination>\" <vintage>", gl: "us" }`
- Response is a list of `{ title, link, snippet }` organic results
- Filter/rank results using `isRelevantMatch`-style logic against `title` + `snippet` (reimplemented locally — modules don't import from each other, per `CLAUDE.md` §5), checking for producer + denomination text
- Return the `link` of the best match, or null if nothing relevant is found
- No request is made to the retailer's own site in this step

**Step 2 — Render and extract** (`backend/modules/reviews/index.ts`)
- For each configured retailer, if Step 1 returned a URL, render that specific product page with Puppeteer (15-second timeout, standard browser user agent — same conventions as the price module)
- Strip `<script>`, `<style>`, `<svg>` tags and HTML comments from the rendered HTML (`keyword-window.ts`) — removes the largest sources of page bloat (SPA tracking payloads, inline CSS) without touching visible text or attributes like `alt` text
- Search the stripped text for the generic score-citation pattern (a number 50–100, or a range/plus form, adjacent to "points"/"pts"/"/100"/"score" — see architecture decision above) and extract a bounded window of text around each hit; merge overlapping/nearby windows and concatenate in document order, capped at a combined length safety net. This anchor does not require the nearby attribution to be a publication the app already knows about.
- If zero score-pattern matches are found, fall back to the stripped HTML truncated at 280,000 characters, so an unusual citation format still gets a real extraction attempt rather than silently returning nothing
- Pass the windowed (or fallback capped) text to GPT-4o extraction via `gpt-extract.ts` (moved from `backend/modules/price/`, then updated 2026-07-24 to accept pre-windowed text instead of doing its own blind 80K slice — see deliverables below)
- Output: `{ critic_scores: [{ publication, score, known_publication }] }`. Never infer or hallucinate attribution. Never extract tasting-note prose (copyright boundary — numbers only). After GPT-4o returns whatever attribution text it found (a full publication name, a critic surname, an abbreviation, or something the app has never seen), look it up against `CRITIC_KEYWORDS` in code: on a match, normalize to the canonical publication name and set `known_publication: true`; on no match, keep the raw attribution text as `publication` and set `known_publication: false` — captured either way, never dropped for being unrecognized
- Store per-retailer result: `{ slug, name, product_url, critic_scores, fetched_at }`
- Runs async, does not block the price/scan flow
- Each retailer is independent — if one fails (no match in Step 1, render timeout, no attributed score found), the others continue. K&L is expected to always fail here (bot-blocked at the product-page render, not just the search page — see architecture decision above); this is expected, not a bug to chase.

**Deliverables:**

1. **Move `retailers.config.ts`** from `backend/modules/price/` → `shared/config/retailers.config.ts`. Both `price` and `reviews` need the same retailer metadata (slug, name, domain, coordinates); modules can't import from each other, so shared config has to live in `shared/`. No behaviour change to the price module — only the import path changes.
2. **Move `gpt-extract.ts` and `PROMPT.md`** from `backend/modules/price/` → `backend/modules/reviews/`. This code has been dead in `price/` since the 2026-07-19 fixes removed the Step 2 GPT-4o call there (it was a structural no-op against search-results pages).
3. **New file** `backend/modules/reviews/critic-keywords.ts` — the `CRITIC_KEYWORDS` lookup table described in the architecture decision above (full publication names, critic surnames, and abbreviations, each mapped to a canonical `publication` name). Used only for post-extraction canonicalization and known/unknown tagging — never consulted before a window is extracted. Config-driven, same principle as `RETAILER_CONFIG`: adding a newly discovered critic or publication is a one-line addition here, never a change to matching logic.
4. **New file** `backend/modules/reviews/keyword-window.ts` — strips `<script>`/`<style>`/`<svg>` tags and HTML comments from rendered HTML, searches the result for the generic score-citation pattern (number + scoring word, publication-agnostic), extracts and merges bounded windows around each hit, and falls back to the stripped text truncated at 280,000 characters if no score-pattern matches are found.
5. **Update `gpt-extract.ts`** — no longer does its own `html.slice(0, 80_000)`; instead receives the already-windowed (or fallback-capped) text from `keyword-window.ts`. After GPT-4o returns each `{ publication, score }` pair, look up the returned `publication` string against `CRITIC_KEYWORDS`: normalize and set `known_publication: true` on a match, otherwise keep the raw text and set `known_publication: false`.
6. **New module** `backend/modules/reviews/`:
   ```
   reviews/
   ├── index.ts               # Orchestrates Step 1 (Serper) and Step 2 (Puppeteer + windowing + GPT-4o)
   ├── find-product-page.ts   # Serper organic search + relevance matching
   ├── critic-keywords.ts     # CRITIC_KEYWORDS lookup — canonicalization/known-tagging only, living data (2026-07-24)
   ├── keyword-window.ts      # HTML stripping + generic score-pattern windowing + capped fallback (2026-07-24)
   ├── gpt-extract.ts         # Moved from price/, updated 2026-07-24 to accept pre-windowed text + canonicalize output
   ├── PROMPT.md              # Moved from price/ — unchanged
   ├── types.ts
   └── reviews.test.ts
   ```
7. **Schema addition** — `review_data` TEXT column on `wines`: JSON array, `[{ slug, name, product_url, critic_scores: [{ publication, score, known_publication }], fetched_at }]`. `known_publication` is `true` when `publication` was normalized via `CRITIC_KEYWORDS`, `false` when it's raw text from an attribution the app didn't already recognize — this is what lets a future UI pass distinguish trusted/known sources from unvetted ones without re-deriving it at display time. Nullable column; empty array if no retailer returned a match. This is a real new column — an actual `ALTER TABLE wines ADD COLUMN review_data TEXT` migration, unlike `price_data`/`retailer_links` which already exist (see Phase 5 schema note).
8. **Remove `critic_scores` from the `retailers` array shape** inside `price_data` (in the price module's types) — it has been a guaranteed-empty field since the 2026-07-19 fixes and is being replaced by `review_data`. This is a type-level change only (JSON blob shape, not a DB migration) but should ship in the same PR to avoid the two fields coexisting in a confusing half-dead state.
9. **Repoint the wine detail view** (`WineDetailModal` — the actual shipped component name; corrected 2026-07-26, built in Phase 6.5) — the "Critic scores" row currently reads from `price_data.retailers[].critic_scores`, which can never populate that field. Update it to read from `review_data` instead. This is a required fix, not a deferred one — the row has been silently broken since Phase 6.5 shipped.

**Graceful degradation:**
- Serper returns no relevant organic result for a retailer → skip that retailer for that wine, no error
- Puppeteer render of the product page times out (15s) → skip that retailer, others continue — this is the expected outcome for K&L specifically (bot-blocked at render), not treated as a fault
- No score-citation pattern matches found on a rendered page → fall back to stripped-and-capped (280K) full-page text, not an error
- GPT-4o finds no attributed score on a rendered page (windowed or fallback text) → `critic_scores: []`, not an error
- `SERPER_API_KEY` or `OPENAI_API_KEY` not configured → module returns empty `review_data`, no error (consistent with existing modules)

**Tests:**
- Unit: relevance matching correctly picks the right organic result from fixture Serper responses (match and no-match cases)
- Unit: `keyword-window.ts` — the generic score pattern matches both orderings ("96 points", "Points: 96") and range/plus forms ("94-96", "94+"); matches a citation from a publication not in `CRITIC_KEYWORDS` at all (proving capture isn't gated on the known list); overlapping windows are merged rather than duplicated; zero-match input correctly falls through to the stripped/capped fallback
- Unit: GPT-4o extraction returns correct structure from windowed-text fixtures, including: known-publication canonicalization (a window containing "Kelley: 96" normalized to `{ publication: "Wine Advocate", known_publication: true }`) and unknown-publication passthrough (a window citing a publication not in `CRITIC_KEYWORDS` returns the raw attribution text with `known_publication: false`, not dropped)
- Unit: graceful degradation — no API key, no match, render timeout — all return empty/null without throwing
- Integration: end-to-end with mocked Serper response + mocked product-page HTML fixture — verify `review_data` is correctly populated on the wine entry
- Regression fixtures: the three real rendered pages captured during the 2026-07-24 live test (K&L's ~2,600-character bot-detection stub, Zachys's 879,212-character page, Benchmark's 189,524-character page) are known-good/known-bad cases — use them directly as fixtures rather than synthesizing new ones, since they already demonstrate the failure this rework fixes
- Do not run Puppeteer in CI — mock with HTML fixtures, same rule as Phase 6

**Notes:**
- This is the natural home for the professional-review BYOK question (Burghound, Vinous, Wine Advocate) if a viable individual-subscriber path ever emerges — see "Open questions affecting phases"
- The `CRITIC_KEYWORDS` list is expected to need periodic updates as critics change publications or new ones are added to what the developer tracks — treat this the same way Phase 9 treats retailer search-URL liveness: an ongoing maintenance item, not a one-time build task. Because capture no longer depends on this list (see architecture decision above), a stale entry only means a publication shows up unnormalized/`known_publication: false` rather than missing entirely — lower stakes than before, but still worth tidying up periodically. See "Open questions affecting phases."

**Phase 7 completion criteria — manual test required:**
1. A real wine bottle already in the database (with existing price data from Phase 6) is run through the reviews module
2. Inspect: `sqlite3 backend/db/wine.db "SELECT review_data FROM wines WHERE id = '<id>';"`
3. At least one retailer entry in `review_data` has a non-empty `critic_scores` array, sourced from an actual rendered product page (not a search-results page). K&L is not expected to contribute and its absence does not block this criterion — see the K&L decision above.

Document the test result in the session summary (which wine, which retailers responded).

**Branch:** `service/review-score-sourcing`
**PR title:** `service: review & critic score sourcing (Phase 7)`

**Milestone:** A real wine entry shows at least one attributed critic score sourced from an actual rendered retailer product page (not a search-results page) — the counterpart to Phase 6's completion test, for scores instead of price. `review_data` is populated independently of `price_data`. The wine detail view's critic scores row displays correctly for the first time since Phase 6.5.

---

## Phase 7.1 — Retailer search query genericization (price + reviews)

> **RETRACTED — no bug confirmed (2026-07-26):** Claude Code tested the specific mechanism described below against real live queries before implementing, and it did not reproduce for the exact case cited as evidence (Zachys / Clos des Papes / 2020): Serper's organic search found the correct 2020 listing near the top whether or not the vintage was included in the query; Zachys's own on-site search returned 140+ results for both the vintage-qualified and vintage-free URLs; and the actual production `pageShowsNoResults()` function returned `false` (no false "no results" signal) against both real rendered pages. No code was changed.
>
> Source of the original observation, confirmed with the developer: the "4 correct results across vintages" behavior was seen by typing "Clos des Papes" directly into Zachys.com's own search bar in a browser — a manual test of the retailer's website, not a run of the app's price or reviews module. That observation is actually consistent with Claude Code's findings, not in tension with them: Zachys's search is broad/fuzzy and returns a wide result set regardless of an added vintage token, which is exactly what both tests found. The inference that the *app's* query construction must therefore be "too specific" and dropping results doesn't hold — nothing demonstrates the app itself producing a false negative for this retailer.
>
> Conclusion: no code fix is warranted from what's been shown so far. This section is retracted, not merely pending — treat it as closed unless a real run of the price or reviews module (not a manual retailer-website search) is observed returning a missing or empty result for a wine known to be in stock. Left in place, unedited below, as a record of what was tried and disproven.
>
> **Update (2026-07-26, later same day):** the real bug surfaced separately — the developer directly clicked the "Find Reviews" search button in the UI (not a manual retailer-website search) and got zero results for Clos des Papes at Zachys, then confirmed a simplified manual query worked. That button's query is built by `backend/modules/retailer-links/index.ts`, a *third* independent copy of this query-building logic distinct from both `price/retailer-search-url.ts` (what was tested above) and `reviews/find-product-page.ts` — the three modules each maintain their own copy per `CLAUDE.md` §5, and they'd drifted. See **Phase 7.2** for the confirmed fix and the guided-confirmation workflow built around it.

**Goal:** Fix a shared false-negative bug: both the price module's retailer-search verification and the reviews module's product-page discovery build their search query by appending the wine's vintage as a literal token, and neither Zachys's own site search nor Google's `site:`-restricted organic search reliably matches on that exact combination — even though the retailer clearly carries the wine, just possibly under a different vintage's listing. Query construction was too specific; this phase makes it generic where it needs to be, while preserving the vintage-aware tagging that already exists downstream.

**Context (found 2026-07-26):** Manually searching Zachys for "Clos des Papes" (no vintage) returns four correct product-page results — all genuinely Clos des Papes Châteauneuf-du-Pape, just for different vintages. That's the desired outcome: the retailer does carry the wine, across several vintages, and any of those pages is a legitimate candidate. But both modules that search retailers programmatically append the vintage to the query before searching, which risks returning nothing when the exact vintage phrase isn't indexed the way a plain-name search is — a false negative, not evidence the retailer doesn't carry the wine.

This is the same root-cause pattern in two places:

1. **Price module (`backend/modules/price/index.ts`)** — `buildQuery()` builds one combined string (`producer + denomination + vintage`) used both for the Serper Shopping API call and, via `serper-query.ts` → `retailer-search-url.ts`, for the constructed URL that `verify-listing.ts` renders to confirm a retailer's live search still backs up Serper's price (`verifyStillListed` / `pageShowsNoResults`). Google Shopping's own ranking is relevance-based and tolerant of the extra vintage token — that part isn't the problem. A retailer's own on-site search box is typically far more literal, so the vintage-qualified query risks `pageShowsNoResults` returning true (or simply not surfacing a result) even when the retailer's page is real and current, just for a different vintage — and `verifyStillListed` then drops the retailer entirely instead of surfacing it with a `vintage_mismatch` badge, which is exactly the mechanism already built to handle this correctly once a result comes back.
2. **Reviews module (`backend/modules/reviews/find-product-page.ts`)** — `buildQuery()` appends the vintage (unquoted) to the Serper organic `site:`-restricted query. Same risk: if the exact vintage isn't indexed the way the query expects, Step 1 returns nothing for a retailer that clearly carries the wine under a different vintage's page — which then never gets a chance to be rendered or checked for a critic score in Step 2 at all.

**Fix — drop vintage from the query used to search, keep (or add) vintage matching in the ranking/tagging step that follows:**

**Price module:**
- `itemToRetailerResult()` and `buildFallbackResult()` (`serper-query.ts`) already receive the `wine: WineIdentity` object and already compute `matched_vintage` / `vintage_mismatch` from the Serper Shopping item's own title — that logic is correct and unchanged. The only change: when calling `buildRetailerSearchUrl(retailer, query)` / `buildFallbackUrl(item.source, query)`, use a vintage-free query (`producer + denomination` only, derived from `wine.producer`/`wine.denomination` already in scope) instead of the vintage-qualified `query` string threaded in from `index.ts`. The Serper Shopping call itself (`index.ts`'s `fetchPriceData`, `querySerper(query, ...)`) keeps the full vintage-qualified query unchanged — that call goes to Google's own relevance-ranked index, not a retailer's own search box, and isn't the part that's failing.
- No change to `verify-listing.ts` itself — `pageShowsNoResults` just now renders a page built from a query that reliably surfaces the retailer's real listings, so a genuine "no results" signal means what it says.

**Reviews module:**
- `find-product-page.ts`'s `buildQuery(wine, domain)` drops the vintage token: `site:<domain> "<producer>" "<denomination>"` only.
- Since this can now return organic results spanning multiple vintages (as directly observed for Zachys), `findProductPage()` needs the same vintage-ranking step the price module already has: parse a vintage year from each relevant result's `title` + `snippet` (reimplemented locally, same convention as `isRelevantMatch` already is in this file — modules don't import from each other), prefer the result whose parsed vintage matches `wine.vintage` exactly, and fall back to the first relevant match if no exact vintage is found — never return null just because the specific vintage isn't available, matching the price module's "never drop for vintage, tag it instead" principle.
- `findProductPage()`'s return value needs to carry that mismatch signal forward, since Step 2 renders whatever page Step 1 returns, and a critic score from a different vintage's page shouldn't be presented as if it's for the vintage in the cellar. Change the return type from `string | null` to `{ url: string; matched_vintage: number | null; vintage_mismatch: boolean } | null`.
- `reviews/index.ts` carries `matched_vintage` / `vintage_mismatch` through into the stored per-retailer result: `{ slug, name, product_url, critic_scores, fetched_at, matched_vintage, vintage_mismatch }` — same field names as the price module's `RetailerResult`, for consistency across both modules.
- `review_data`'s JSON shape gains these two fields per retailer entry. This is a type-level/JSON-shape change only (still the same `review_data` TEXT column from Phase 7) — no new migration required.

**Deliverables:**
1. `backend/modules/price/serper-query.ts` — `itemToRetailerResult()` and `buildFallbackResult()` build the retailer-search URL from a vintage-free query derived from `wine.producer`/`wine.denomination`, not the vintage-qualified `query` parameter. `index.ts`'s Serper Shopping call is unchanged.
2. `backend/modules/reviews/find-product-page.ts` — `buildQuery()` drops the vintage token. Add a locally-reimplemented year-extraction helper (same pattern as `extractYearFromTitle` in the price module's `serper-query.ts` — not imported, since modules don't import from each other). `findProductPage()` ranks relevant results by exact-vintage match first, falls back to the first relevant match otherwise, and returns `{ url, matched_vintage, vintage_mismatch }` instead of a bare URL string.
3. `backend/modules/reviews/index.ts` and `types.ts` — thread `matched_vintage` / `vintage_mismatch` from Step 1 into the stored per-retailer `review_data` entry.
4. Re-run the Phase 6 and Phase 7 manual completion tests against Clos des Papes specifically (the wine that surfaced this bug) to confirm: the price module no longer drops Zachys for this wine, and the reviews module finds and renders a product page (exact vintage if available, otherwise the closest available vintage, correctly flagged) instead of returning nothing.

**Tests:**
- Unit: `buildRetailerSearchUrl`/`buildFallbackUrl` receive a vintage-free query even when the wine has a known vintage
- Unit: `serper-query.ts`'s existing `matched_vintage`/`vintage_mismatch` computation is unaffected (still derived from the Serper Shopping item's own title, not from the query)
- Unit: `find-product-page.ts` — a fixture Serper organic response with multiple vintage-variant results correctly prefers the exact-vintage match; a fixture with no exact-vintage match falls back to the first relevant result with `vintage_mismatch: true` rather than returning null
- Integration: mocked Zachys-style fixture reproducing the observed case (query without vintage returns 4 relevant results across vintages) — confirm the module selects a page and doesn't return empty-handed
- Regression fixture: capture the actual Clos des Papes / Zachys organic search response that surfaced this bug and use it directly as a test fixture, same practice as the three real HTML pages captured for the Phase 7 windowing fix

**Notes:**
- This does not change `isRelevantMatch` in either module — producer/denomination relevance filtering is a separate, already-correct concern from vintage specificity. Only the vintage token's role changes: it moves from a query-time hard filter (causing false negatives) to a post-hoc ranking/tagging signal (already proven correct in the price module, now applied the same way in reviews).
- This is a targeted bug fix inside already-shipped Phase 6 and Phase 7 modules — it does not change either phase's completion status, milestone, or external interface beyond the two per-retailer vintage fields added to `review_data`.

**Branch:** `fix/retailer-search-query-genericization`
**PR title:** `fix: drop vintage from retailer search queries, rank by vintage post-hoc instead`

**Milestone:** Searching for a wine known to be carried under multiple vintages (Clos des Papes at Zachys) no longer returns a false negative in either the price module or the reviews module — the retailer surfaces correctly, tagged with `vintage_mismatch` when the matched page isn't the exact vintage in the cellar, instead of disappearing from results entirely.

---

## Phase 7.2 — Guided retailer search with confirmed-URL extraction

**Goal:** Fix the real, now-confirmed bug behind the original report, and build the manual fallback workflow it was actually pointing at. The "Find Reviews" button's generated search URL includes the wine's vintage; for Clos des Papes at Zachys this returns zero results on Zachys's own site, even though a plain producer + denomination query returns the correct listing (confirmed directly by the developer clicking the button, then manually simplifying the search). Beyond the query fix, replace the current "open a link, then maybe remember to paste a URL back later" behavior with a guided one: click search → find the product yourself → copy its URL → switch back to the app → the app notices and offers to save it → saving immediately extracts price, vintage, and critic scores from that exact page.

**Root cause, now correctly identified:** The button's search URL is generated by `backend/modules/retailer-links/index.ts`'s `buildQuery()`, which appends the vintage — a *third*, independently-duplicated copy of the same query-building pattern already present in `backend/modules/price/index.ts` and `backend/modules/reviews/find-product-page.ts` (each module maintains its own copy per the "modules don't import from each other" convention in `CLAUDE.md` §5, and the three copies had drifted apart). Phase 7.1's retraction tested the *price* module's on-site search behavior (`price/retailer-search-url.ts`, exercised via `verify-listing.ts`) and found nothing wrong — correctly, but that's a different module's copy of similar-looking code, not the one behind the actual button. The developer's own reproduction (click button → zero results; simplify query manually → correct results) is the real signal, and it points at `retailer-links/index.ts` specifically.

**UX intent — this is a fallback, reached for when automation comes up empty, not a parallel always-on path:** Phase 7's fully-automated discovery (Serper organic search → Puppeteer → GPT-4o, no human involved) is unchanged and continues to run as the default. When it finds a match and GPT-4o extracts a score, that automated result takes precedence — this phase does not second-guess or override it. The primary use case for the guided manual flow is the opposite case: automation returned nothing for a wine, and the developer wants to personally check the retailers they trust rather than accept an empty result. The UI should make this legible — for a retailer where `review_data` already has a result, show it; for a retailer where automation found nothing, that's exactly where the "Search <Retailer>" button becomes the primary next action, not a redundant option sitting next to an automated result that already answered the question.

**Deliverables:**

1. **Broaden the button's query.** `backend/modules/retailer-links/index.ts`'s `buildQuery()` drops the vintage token — `producer + denomination` only. This directly fixes the observed failure without depending on further reproduction of exactly why Zachys's search behaves this way for this specific combination; it matches the query the developer confirmed works when searching manually.

2. **Guided-confirmation flow, replacing today's one-way "click button, hope to remember to paste a URL back" behavior:**
   - User clicks "Search <Retailer>" for a wine where automated review sourcing found nothing — opens the (now broader) search URL in the default browser, same as today otherwise.
   - User finds the correct product on the retailer's site and copies its URL (standard browser action — address bar copy, or right-click → Copy Link).
   - User switches back to the app tab. On regaining focus/visibility (`document.visibilitychange` / `window.onfocus`), the web app checks the clipboard (`navigator.clipboard.readText()`, behind a one-time permission grant) for a URL whose hostname matches the retailer that was just searched. The app needs to track, client-side, which retailer/wine a search was just opened for, so it knows what to check the clipboard against.
   - If a matching URL is found, show a lightweight confirmation ("Save this Zachys product link for [wine]?"). If clipboard read fails, permission is denied, or no matching URL is found, fall back to a manual "paste URL" field so the flow can still be completed — graceful degradation, not the primary path.
   - On confirmation, the URL is saved (existing `retailer_links` mechanism, via `PATCH /:id`) and immediately triggers extraction against that exact page — no separate "now click Extract" step.

3. **New extraction endpoint/orchestration** (`backend/routes/wines.ts` — the route layer can import from both `price` and `reviews`, which can't import from each other): `POST /:id/confirm-retailer-link` given `{ slug, url }`:
   - Renders `url` with Puppeteer (reuse `reviews/puppeteer-extract.ts`'s `renderPageHtml`).
   - Runs the existing keyword-window + GPT-4o extraction pipeline (`reviews/keyword-window.ts` + `reviews/gpt-extract.ts`), extended to also extract the vintage stated on the page — `gpt-extract.ts`'s output shape and prompt gain a `vintage: number | null` field alongside the existing `price`, `url`, `critic_scores`.
   - Writes results to **both** schemas from this single extraction, since the existing UI reads price from `price_data` and scores from `review_data` separately: updates (or inserts) this retailer's entry in `price_data.retailers[]` (`price`, `url` now the real product page, `is_search_results_page: false`, `matched_vintage`, `vintage_mismatch`) and this retailer's entry in `review_data` (`product_url`, `critic_scores`, `fetched_at`), then recomputes `price_data.price_min`/`price_avg`/`price_max`/`nearest_retailer` the same way `fetchPriceData` already does.
   - Also saves the confirmed URL into `retailer_links[slug]`, same as today's manual-save mechanism.

4. **Frontend (`WineDetailModal.tsx`):** track "awaiting confirmation for retailer X on wine Y" client-side state when a search button is clicked; add the focus/visibility listener + clipboard check + confirmation UI + manual-paste fallback; call the new confirm endpoint on save. Surface the "Search <Retailer>" affordance as the primary action specifically for retailers where `review_data` has no entry yet — not as a redundant option next to an already-populated automated result.

**Graceful degradation:**
- Clipboard permission denied → manual paste field is shown instead, no error
- Clipboard has no URL matching the searched retailer's domain → no confirmation prompt appears; manual paste field remains available
- Puppeteer render or GPT-4o extraction fails on a confirmed URL → the URL is still saved to `retailer_links` (so the user doesn't lose their find), but no price/vintage/score data populates; treat as retryable, not a lost state

**Known limitation, found 2026-07-26 during implementation:** `keyword-window.ts` windows the rendered page around score citations, which is exactly right for critic scores but means price text sitting outside those windows never reaches GPT-4o. On the real Clos des Papes / Zachys test, this correctly extracted 5 critic scores but returned `price: null`, even though a price was visible on the page — not a bug (the extraction prompt correctly returns null rather than guessing at a price it wasn't shown), but a real gap if price accuracy on confirmed links ever matters as much as the scores do. Not fixed here; worth its own pass (e.g. a second, separate price-anchored window, or including a fixed head/price-region slice of the page alongside the score windows) if it turns out to matter in practice.

**Tests:**
- Unit: `retailer-links/index.ts`'s `buildQuery()` no longer includes vintage
- Unit: confirm-URL extraction correctly writes to both `price_data.retailers[]` and `review_data`, and recomputes aggregate price stats
- Unit: extraction prompt/shape returns `vintage` alongside existing fields; graceful null when not statable from the page
- Integration: mocked confirm-flow end to end — given a URL, verify both schemas update correctly
- Frontend: clipboard-check-on-focus logic (mock `navigator.clipboard`, mock visibility change) triggers the confirmation prompt only when the clipboard URL's hostname matches the pending retailer, and only surfaces as the primary action when `review_data` has no entry for that retailer

**Manual completion test:**
1. Click "Search Zachys" for Clos des Papes — confirm the opened URL no longer includes a vintage token and returns real results (not zero)
2. Manually find and copy the correct product URL, switch back to the app, confirm the save prompt appears and the save completes
3. Confirm price, vintage, and critic scores (if present on the page) populate on the wine entry from that single confirmed URL, and that this didn't touch or override any retailer where automated review sourcing had already found a result

**Branch:** `feature/guided-retailer-search`
**PR title:** `feat: guided retailer search with confirmed-URL extraction`

**Milestone:** The "Find Reviews" button's search reliably returns results for wines carried under a different vintage (fixing the originally reported Zachys/Clos des Papes failure). For a retailer where automated review sourcing found nothing, manually confirming the correct product extracts price, vintage, and critic scores from that exact page and populates both the price and review sections of the wine entry — without needing separate manual re-entry, and without overriding any retailer where automation already succeeded.

---

## Phase 7.3 — Open-web fallback for review sourcing + retailer list expansion

**Context (decided 2026-07-29):** Two things prompted this phase together, both about where attributed critic scores can come from. First, Phase 6.7's four tri-state retailers (Sokolin, Acker Wines, Wine Library, Morrell & Company) were fully specced and vetted back on 2026-07-20 but never actually landed in `shared/config/retailers.config.ts` — the phase's own "status check" note flagged this gap as of 2026-07-26. That gap is closed as part of this phase. Second, the developer flagged three more retailers with a personal shopping relationship and consistent review coverage — Crush Wine & Spirits, Flatiron Wines & Spirits, and Thatcher's Wine — and asked whether review sourcing could be opened up past a fixed named list altogether, since the actual goal (attributed expert reviews) doesn't depend on which retailer happens to host them.

**Goal:** Two changes, one config and one architectural. Config: bring `RETAILER_CONFIG` to eleven retailers — the original four, Phase 6.7's four, and three developer-nominated ones. Architecture: give the reviews module (Phase 7) an open-web fallback pass, so review sourcing isn't limited to whatever's in the configured list at all — mirroring the price module's existing Pass 1 (preferred) / Pass 2 (open fallback) pattern, which the reviews module never had.

**Deliverables:**

1. **`shared/config/retailers.config.ts` expanded to eleven retailers** (landed 2026-07-29): Sokolin (`sokolin.com`, Bridgehampton NY), Acker Wines (`ackerwines.com`, Manhattan), Wine Library (`winelibrary.com`, Springfield NJ), Morrell & Company (`morrellwine.com`, Briarcliff Manor NY) — closing the Phase 6.7 gap — plus Crush Wine & Spirits (`crushwineco.com`, Manhattan), Flatiron Wines & Spirits (`nyc.flatiron-wines.com` — the NYC-specific subdomain, not the shared root domain that also serves their SF store; **reversed 2026-10-11, Phase 12.2 WI-6:** reviews and host matching now use the registrable domain `flatiron-wines.com` so `sf.` pages count, and the NYC host survives only as `storefrontHost` for links and nearest-retailer distance), and Thatcher's Wine (`thatcherswine.com`, Brentwood/LA — not tri-state, included for review coverage only, will essentially never win nearest-retailer ranking). Each new entry includes a `matchKeyword` for Serper shopping-source matching, consistent with the existing four.
   - **Not yet done for any of the seven new retailers:** a verified on-site search URL pattern. `price/retailer-search-url.ts` and `retailer-links/build-search-url.ts` both fall through to a generic `https://<domain>/search?q=` guess for any slug not in their explicit switch statement — unverified, same caveat Phase 6.7 already flagged for its own four before this phase shipped them. Live-check each with Puppeteer (same method as the original four, Phase 6 2026-07-19) before trusting search-button click-throughs or price-verification against these seven.
2. **Fixed a stale duplicate found while doing the above:** `backend/modules/retailer-links/retailers.config.ts` was a local copy of `RETAILER_CONFIG` that Phase 7's own documentation said would move to `shared/config/` — it never did, so `retailer-links` had been silently stuck at the original four retailers regardless of what the price/reviews modules' shared config contained. Deleted; `retailer-links/index.ts` and `build-search-url.ts` now import `RETAILER_CONFIG`/`RetailerConfig` from `@shared/config/retailers.config` directly, same as `price` and `reviews` already did. `retailer-links.test.ts` updated to expect all eleven slugs.
3. **Open-web fallback pass in the reviews module** (`backend/modules/reviews/find-product-page.ts`, `index.ts`) — **specced here 2026-07-29, but this PR's diff never actually touched either file; the code did not exist despite this document and the PR's own title (#11, "review sourcing open fallback") saying otherwise. Actually implemented 2026-08-02**, prompted by a user question that assumed it was already live and got a description of the current per-retailer-only behavior instead. See `docs/sessions/2026-08-02-review-sourcing-drift-analysis.md` for how this doc/code gap was found — it's the same "written down as done, never verified" failure mode as the code-duplication drift documented there, just between docs and code instead of between two code copies.

   As implemented: when the configured-retailer loop (Step 1 against every `RETAILER_CONFIG` entry) produces zero critic scores for a wine — not zero matched retailers; a retailer whose page rendered but cited no score still counts as "nothing" — `fetchReviewData` (`reviews/index.ts`) runs one additional Serper organic search via `findFallbackProductPage` (`find-product-page.ts`) *without* a `site:` restriction — `"<producer>" "<denomination>" <vintage> review`, exactly as specced, no cuvee/vineyard — and applies the same `isRelevantMatch` relevance filter already used for configured-retailer results (now shared via `@shared/utils/wine-match.ts`, see Phase 7.3's later drift-fix). If a relevant, non-denylisted result comes back, it's rendered with Puppeteer and run through the existing extraction pipeline unchanged, same as specced.
   - **Gated on Pass 1 yielding nothing**, not run unconditionally — implemented as specced (`hasAnyScore` check in `fetchReviewData` before calling `fetchFallbackReview`).
   - **Denylist guardrail:** implemented as `shared/config/denylisted-domains.ts` (`isDenylistedDomain`), applied to fallback candidates before relevance ranking, regardless of what Serper returns.
   - **Store fallback results distinctly:** `ReviewResult`/`RetailerReview` gained `source: 'configured' | 'fallback'` (backend and shared types). Configured-retailer results (both automated and `confirm-retailer-link`'s manual confirmation) are tagged `'configured'`; the fallback result is tagged `'fallback'` and given a synthesized slug/name derived from the result's domain (e.g. `fallback-amsterwine-com`), since it isn't backed by a `RETAILER_CONFIG` entry. No UI built yet to visually distinguish the two — the field exists, display is still open.

**Graceful degradation:** As specced — the open fallback finding nothing relevant returns no additional result, not an error. A wine already fully covered by a configured retailer never triggers the fallback call at all.

**Tests (implemented 2026-08-02, `backend/modules/reviews/reviews.test.ts`):**
- Unit: the fallback pass is not triggered when a configured retailer already returned a critic score (asserted via a request-count check: no Serper query without a `site:` token was ever sent)
- Unit: the fallback pass excludes CellarTracker/WineBerserkers domains even when Serper returns them as organic results
- Unit: a `review_data` entry sourced via fallback is tagged `source: 'fallback'`; a configured-retailer entry is tagged `source: 'configured'`
- Integration-style: mocked Serper organic response (no `site:` restriction) + mocked product-page HTML — a fallback result populates `review_data` when every configured retailer returns nothing
- Unit: fallback pass returns no additional result (not an error) when it also finds nothing

**Phase 7.3 completion criteria — all done as of 2026-08-02:**
1. ~~Confirm all retailers appear in both `RETAILER_CONFIG` and the "Search <Retailer>" buttons rendered by `retailer-links`~~ — covered by `retailer-links.test.ts`.
2. ✅ **Done 2026-08-02, live `fetchReviewData` run, real Serper/Puppeteer/OpenAI:** `2018 Château du Petit Thouars Chinon L'Epée` (zero configured-retailer coverage) correctly triggered the fallback pass, which found a relevant open-web page (`wine-searcher.com`) and populated `review_data` with a `source: 'fallback'` entry. Also confirmed on `2015 La Rioja Alta "904 Selección Especial" Gran Reserva Rioja` — K&L rendered but cited no score (correctly still counts as "nothing," per the `hasAnyScore` gate, not "a retailer matched"), the fallback fired, found `thewinestop.com`, and populated a second `source: 'fallback'` entry. (Neither open-web page's rendered text happened to contain an extractable score citation in this run — `critic_scores: []` on both — but the gate-fire-and-populate behavior itself, which is what this criterion tests, is confirmed.)
3. ✅ **Done 2026-08-02, same live-run method:** `Clos des Papes Châteauneuf-du-Pape` (covered by 8 of 12 configured retailers, including JJ Buckley with 7 real critic scores — Decanter 98, Wine Advocate 97, Vinous 96, Jeb Dunnuck 98, and more) correctly did **not** trigger the fallback pass — all 8 results tagged `source: 'configured'`, zero `fallback` entries. Reproduced twice for consistency. Also confirmed on `Screaming Eagle Cabernet Sauvignon 2018` (K&L and JJ Buckley both found real scores, e.g. Wine Advocate 100, James Suckling 100) — fallback correctly stayed dormant there too.

**Branch:** `service/review-sourcing-open-fallback` (original PR #11, retailer-list expansion) → actual fallback-pass code landed 2026-08-02 as PR #14 (`feature/review-sourcing-open-web-fallback`, stacked on `fix/review-query-dedup-and-jj-buckley-gap`) → cherry-picked into `main` via `merge-open-web-fallback-into-main` once the dedup fix's own PR (#13) had already merged separately (squash-merge history made a direct PR from the dedup branch re-show already-merged content, so the fallback-pass commit was cherry-picked onto a fresh branch off `main` instead).
**PR title (original, inaccurate as shipped):** `service: open-web fallback for review sourcing + retailer list expansion (Phase 7.3)`

**Milestone:** `RETAILER_CONFIG` lists twelve retailers as of 2026-08-02 (see `CLAUDE.md` §5), consistently reflected everywhere it's consumed. Review sourcing is no longer limited to a fixed named list — when every configured retailer finds nothing, an open web search gets one attempt before the wine is left with no review data at all. Unit/integration-tested, and now live-end-to-end-verified (completion criteria #2–3 above, real API calls, 2026-08-02). Phase 7.3 is complete.

---

## Phase 8 — Professional review parsing extension (drinking windows, vintage character, value signal) ✅ — live-validated 2026-08-02

**Context — supersedes the original Reddit-based plan (decided 2026-07-28):** This phase was originally scoped as a Reddit API + GPT-4o community-sentiment layer. That plan is retired. Reddit closed self-service Data API registration under its Responsible Builder Policy (announced late 2025); every new OAuth token now requires a manual approval ticket, and personal/hobbyist use cases are reported — via Reddit's own developer community and help documentation — to be rejected or ignored at a high rate, with moderator tooling and funded research prioritized instead. The unofficial `.json` endpoint that would have been a free fallback was itself shut down by Reddit on 2026-05-28 (announced on r/modnews, no deprecation window, confirmed via direct testing returning 403). Reddit's own commercial tier requires a contract, reported at a four-to-five-figure annual minimum, and isn't self-service at any price. Third-party resellers (Apify actors, redditapis.com, and similar) offering self-service pay-per-call access are, by their own descriptions, scraping Reddit's public pages with rotated residential proxies rather than using a licensed relationship — the same category of unauthorized automated access already ruled out for CellarTracker and WineBerserkers (`CLAUDE.md` §15). No option survived that combination of self-service, affordable, and consistent with the project's own ToS principle.

Reassessing the actual goal behind the community layer — balancing professional review scores with independent signal, and specifically filling the gap where professional reviews under-deliver on drinking-window guidance — the decision was to redirect that need at its source rather than keep chasing a community data provider: extend the extraction already running against retailer product pages (Phase 7) to pull more of the structured signal those same pages already contain, rather than add an entirely new external data source. A YouTube-based community-sentiment approach was scoped as a possible alternative and may still be tried — see **Phase 8.5**, a small, explicitly optional PoC, not a dependency of this phase.

**Goal:** Extend the Phase 7 reviews module's GPT-4o extraction — already running against real, rendered retailer product pages — to also capture, per critic citation: a drinking window, a vintage-character read, and an explicit value/deal signal, when the source text states one. No new data source, no new fetch — same rendered pages, same extraction pass, more structured fields pulled from it. Phase 8 is not complete until a real wine entry already in the database (with existing `review_data` from Phase 7) shows at least one of these three new fields populated from a live extraction run.

**Deliverables:**

1. **Extend the GPT-4o extraction prompt** (`backend/modules/reviews/PROMPT.md`, `gpt-extract.ts`) to additionally extract, per score citation window already being processed:
   - `drinking_window`: `{ start: number | null, end: number | null } | null` — a year range, if the citation states one. Extract only years explicitly stated ("drink 2028–2040"); never infer or interpolate.
   - `vintage_character`: one of `below_avg` / `avg` / `good` / `very_good`, or `null` — populated only when the source characterizes the vintage as a whole (not just this specific wine), which critics frequently do even in a single-wine review ("2019 was an excellent vintage in Barolo"). Map the source's own language to the fixed enum; if the source doesn't characterize the vintage broadly, leave null.
   - `deal`: `boolean` — `true` only when the source explicitly signals strong value/QPR ("overdelivers for the price," "great value," "fairly priced"); `false`/absent otherwise. Not inferred from a score-to-price ratio — text-stated only.
   - Same copyright boundary as Phase 7 applies to all three: structured facts only, extracted the same way a numeric score already is. Never quote, paraphrase at length, or store the source's actual sentence — the extraction prompt must explicitly instruct GPT-4o to output the derived fact only, not source text.
2. **Extend `review_data`'s JSON shape** — each entry in a retailer's `critic_scores` array gains the three optional fields above, alongside the existing `{ publication, score, known_publication }`. Type-level change only, same as Phase 7.1's `matched_vintage`/`vintage_mismatch` addition — no new migration required, `review_data` already exists as a column (Phase 7).
3. **Populate the wine-level `drinking_window_start`/`drinking_window_end` and `vintage_rating` columns from `review_data` — without blending across critics** (`CLAUDE.md` §15, "do not blend or synthesise data across sources" — this phase is bound by the same rule Phase 6/7 already follow for price and scores):
   - If exactly one critic in `review_data` provides a drinking window (or vintage character), populate the wine-level field from it.
   - If more than one critic provides a window (or character) and they disagree, leave the wine-level field `null` — do not average, blend, or pick one silently. The UI (once built) is expected to show each critic's window/character distinctly, the same way `critic_scores` already shows each publication's score distinctly, rather than collapsing them into one number.
   - **The wine-level field is user-editable at any time — manually creating or overriding it is always preserved.** This reverses the field's original "cached/derived, never manually set" documentation (see schema section above) — the developer specifically wants to set or correct a drinking window by hand, whether at manual wine-entry creation or later research, and an automated run must never silently overwrite a value the user has set. The adapter must track whether a value was set manually vs. derived (e.g. a provenance marker — implementation detail for whoever builds this) so a later automated extraction pass doesn't clobber it.
4. **UI label note (for whichever phase builds the frontend — Phase 10/12):** `vintage_rating` should be labeled "Year" in the UI, not "Vintage Rating" — developer preference, for clarity. No functional change, just the display label to carry forward into Phase 10's prototypes.
5. **Product page URLs, already captured in `review_data.product_url` since Phase 7, are the durable manual-reference mechanism** — no change needed here, just confirming the existing field already satisfies "let me click through and read the real review myself." Never used to re-fetch or re-render beyond this module's own refresh cycle.

**Explicitly tabled — do not build without revisiting:** A "why" field explaining the reasoning behind a drinking window (e.g. "high tannin, needs time to resolve" vs. "already balanced, no rush") was considered and set aside 2026-07-28. It's less cleanly fact-based than the three fields above — a short reasoning phrase risks drifting into paraphrased or lightly-reworded source prose, a harder line to hold consistently than a date range, an enum value, or a boolean. Revisit only if a reliably structured (non-prose) way to capture it is found — e.g. a fixed set of reasoning categories (tannin-driven, acid-driven, already-balanced) rather than freeform text.

**Graceful degradation:** Same pattern as Phase 7 — a citation window with no drinking-window language present returns `drinking_window: null` for that entry, not an error. No broad vintage characterization on the page → `vintage_character: null`. No value language → `deal: false`. A wine with disagreeing critic windows leaves the wine-level field `null`, an expected state, not a bug — the per-critic data is still present in `review_data`.

**Implemented 2026-08-05 — the step-3 UI expectation, drinking windows only.** `WineCard` and `WineDetailModal` now fall back to the per-critic windows from `review_data` when the wine-level `drinking_window` is `null`, each attributed to the critic who stated it (`web/src/utils/drinkingWindows.ts`, `web/src/components/AttributedDrinkingWindows.tsx`). This is the display behaviour step 3 above already anticipated, not a change to the derivation rule — `derive-wine-level.ts` is untouched, the field still goes `null` on disagreement, and nothing is averaged or collapsed, so §15 stands unamended.

Two notes for whoever picks this up next:
- **`vintage_character` was deliberately left out of this pass.** It is gated by the identical unanimity rule in the same function and has the identical failure mode, but per `build-phases.md` line 906's finding, real citations characterize the specific wine far more often than the vintage as a whole — so `null` there is usually absence of data, not disagreement, and the disagreement display would rarely fire. Worth doing when the UI build revisits the "Year" badge.
- **Fill rate is unchanged.** This makes disagreement visible; it does not make the wine-level field populate more often. How often two or more critics actually state conflicting windows is still unmeasured — nothing counts it. If empty fields on well-covered wines remain the real complaint, measure that before reopening the rule itself.

**Tests:**
- Unit: extraction prompt output shape — `drinking_window`/`vintage_character`/`deal` all correctly parsed from fixture text, and all three correctly return `null`/`false` when the source text doesn't mention them
- Unit: the non-blending rule — a fixture with two critics citing different drinking windows for the same wine correctly leaves the wine-level `drinking_window_start`/`drinking_window_end` `null`, while both critics' windows are still present in their respective `review_data` entries
- Unit: manual-override protection — once a wine's `drinking_window_start`/`drinking_window_end` has been manually set, a subsequent automated extraction run does not overwrite it
- Unit: `vintage_character` only populates from broad-vintage language, not from a wine-specific tasting note that happens to mention a year
- Regression: reuse the same three real HTML page fixtures captured for Phase 7's windowing fix (K&L bot-detection stub, Zachys, Benchmark) to confirm the extended prompt doesn't regress existing `critic_scores` extraction

**Phase 8 completion criteria — ✅ done, live-validated 2026-08-02:**
1. ~~A real wine bottle already in the database (with existing `review_data` from Phase 7) is run through the extended extraction~~ — validated via a direct live `fetchReviewData` call (real Serper/Puppeteer/OpenAI, not mocked) rather than through the app's DB-backed UI flow; the extraction pipeline is identical either way, and criterion #3's "sourced from a real rendered product page, not hallucinated" bar is what actually matters here. See below.
2. Inspect: `sqlite3 backend/db/wine.db "SELECT drinking_window_start, drinking_window_end, vintage_rating, review_data FROM wines WHERE id = '<id>';"` — not run against a DB row for this validation pass (see #1); the populated field was observed directly in the `fetchReviewData` return value instead.
3. ✅ **At least one of the three new fields is populated, sourced from a real rendered product page:** `Clos des Papes Châteauneuf-du-Pape`, retailer JJ Buckley Fine Wines (`jjbuckley`), critic Decanter, score 98, `drinking_window: { start: 2029, end: 2045 }` — extracted live from JJ Buckley's real rendered product page on 2026-08-02. The same run's other six JJ Buckley citations (Wine Spectator, Jeb Dunnuck, TheWineCellarInsider.com, Wine Advocate, James Suckling, Vinous) all correctly returned `vintage_character: null, deal: false` — consistent with commit `4a2bc64`'s (PR #12) prior finding that real citations are almost always wine-specific tasting notes rather than broad vintage assessments, so `null` is the expected common case for those two fields, not a bug.

**Branch:** `service/review-extraction-extension`
**PR title:** `service: extend review extraction — drinking windows, vintage character, value signal (Phase 8)`

**Milestone:** A real wine entry shows drinking window and/or vintage character and/or a value/deal flag, sourced from the same retailer product pages Phase 7 already renders — attributed per critic, never blended, and user-editable without being silently overwritten by a later automated run. Confirmed live 2026-08-02 (see completion criteria above). Phase 8 is complete.

---

## Phase 8.5 — Community sentiment PoC (YouTube)

**Status: optional, exploratory. Not a dependency of Phase 8 or any later phase — build only if there's appetite to spend a small, bounded amount of time validating it.**

**Goal:** Determine whether YouTube Data API v3 comment threads on wine review videos can produce genuinely useful community-sentiment synthesis, now that Reddit access is closed off (see Phase 8's context note). This is a spike, not a committed feature — the explicit success bar is whether it adds real signal beyond what Phase 8's professional-review extraction already provides, not whether it technically works.

**Why YouTube specifically:** Of the alternatives researched 2026-07-28 (Vivino, Delectable, wine forums, X/Twitter, social-listening tools, Reddit resellers), YouTube Data API v3 was the only option that is simultaneously: an official, documented API (not scraping); genuinely self-service (create a project, enable the API, get a key — no approval queue); and free within a quota generous enough for personal volume (10,000 units/day; `commentThreads.list` costs 1 unit/call, `search.list` costs 100). Every other option researched failed at least one of those three — Vivino/Delectable explicitly prohibit scraping and have no API; wine forums have no public API; X/Twitter's affordable tier only searches the last 7 days, useless for accumulated vintage consensus; social-listening tools with Reddit coverage start at $29+/month and aren't licensed Reddit partnerships anyway; Reddit's own official paid tier requires a contract at a four-to-five-figure annual minimum.

**Scope for the PoC:**
- A small standalone script (not a shipped module) against ~10 real wines from the collection, spanning the regions actually cellared (Burgundy, Barolo, Rioja, Rhône)
- Query cascade: `{producer} {denomination} {vintage} review` → drop vintage → `{producer} {denomination} review` → drop to producer + region level → region + vintage "vintage report" as a last resort. Stop at the first tier that returns a passing match; `search.list` is the quota-expensive call (100 units vs. 1 for reading comments), so don't run every tier by default.
- Relevance verification before trusting a match — reuse the shape of `isRelevantMatch` (price module) / Phase 7's organic-result relevance filter: does the video title/description actually reference the producer and (when available) the vintage. A cheap GPT-4o classification pass on title + description + channel name is an acceptable fallback for ambiguous cases.
- Pool comments from 2–3 relevant videos per wine, not just one — a single video's comment section is reaction to one reviewer, not community sentiment
- Feed pooled comments to GPT-4o for synthesis, same extraction-boundary rule as everything else: structured output, never store or reproduce comment text verbatim beyond what's needed for the synthesis call itself
- Manual eyeball review of the output across all ~10 test wines — is the synthesis actually useful, or is it thin/generic/off-topic

**Explicitly not in scope for the PoC:** production error handling, caching, the trusted-reviewer-list integration, or any UI. If the PoC clears the usefulness bar, those become a real follow-up phase; if it doesn't, this section is the record of why it wasn't pursued further.

**`community_sentiment`/`community_excerpts` columns** (reserved since Phase 5, see schema section) are held for this phase's eventual output if it's adopted — not populated by anything currently.

**Milestone:** A clear yes/no on whether YouTube-sourced community sentiment is worth building into a real module — backed by looking at actual synthesis output against real wines from the collection, not a theoretical assessment.

---

## Phase 9 — Data review checkpoint

**Goal:** Before building the frontend, verify that the enriched wine object is returning useful, accurate output in practice across all data layers (crawled pricing, attributed scores, drinking window / vintage character / value-signal extraction, retailer links).

**Deliverables:**
- Manual review of 10–20 real wine entries enriched with crawled pricing, review extraction (scores, drinking windows, vintage character, value signal), and retailer links
- Verify the price crawl is returning results for the wines in the collection across the four configured retailers
- ~~Verify attributed critic scores are being extracted correctly from K&L and Benchmark product pages~~ — moved to Phase 7; see "Known gap" note below for why this was split out of pricing rather than fixed here
- Verify retailer search URLs resolve correctly for the four configured retailers (Phase 6.6)
- **Re-verify the four retailer search URL patterns in `backend/modules/price/retailer-search-url.ts` are still live** — render each pattern with Puppeteer (real JS execution; a static/curl fetch cannot catch a client-side-only search bug — see 2026-07-19 finding below) and confirm the DOM actually reflects the query, not just that the page returns 200. Current patterns: `shop.klwines.com/products?searchText=`, `zachys.com/search?q=`, `whwc.com/search-results/?search_query=`, `benchmarkwine.com/search?q=`. These were last verified live on 2026-07-19 (Zachys, Woodland Hills, Benchmark via direct Puppeteer render; K&L via an archived `web.archive.org` snapshot — K&L's own site blocks direct automated access, see below). The Woodland Hills Wine Co. domain (`woodlandhillswine.com`) had already gone dead and been replaced by `whwc.com` once before this check — treat retailer domain and search-param changes as an ongoing risk, not a one-time fix.
- Identify any schema gaps, data quality issues, or missing fields
- Update wine entry schema and storage adapter if required
- Document any recurring data quality issues as known limitations (e.g. wines not found by crawl)

**Additional fixes landed 2026-07-19 (verify these in this phase too):**
- Serper shopping results are now filtered for relevance (`isRelevantMatch` in `serper-query.ts`) before being accepted as a price for a wine — a listing whose title doesn't contain distinguishing words from both the producer and denomination is discarded rather than shown as a (possibly wrong) price. `fetchPriceData` now returns an explicit empty `PriceData` (non-null, `retailers: []`) rather than `null` when nothing relevant is found, and `PriceSection.tsx` renders a "No matching listings found" message for this case instead of showing a blank/dashed price row.
- Matched listings now carry `matched_vintage` (parsed from the listing title) and `vintage_mismatch` (true when it differs from the wine entry's own vintage). Both the "nearest retailer" row and each per-retailer row show a badge with the matched year whenever it's known — a neutral "confirmed" badge when it matches the wine entry's vintage, a warning badge when it doesn't. Vintage-mismatched retailers stay visible (for transparency) but are excluded from `price_min`/`price_avg`/`price_max` and from nearest-retailer selection, so a confirmed wrong-vintage price can't set the headline numbers.
- **Fixed 2026-07-19:** the K&L search URL was using the wrong query param (`search=`) — `shop.klwines.com/products?search=<query>` silently ignores it and serves the full unfiltered catalog ("10000+ Results") regardless of query. The real param is `searchText`, not `search`; `retailer-search-url.ts` and `price.test.ts` were updated accordingly.
- **Fixed 2026-07-19 (later same day):** the K&L fix above only matched Serper's `source` field when it was exactly "K&L Wine Merchants" (`.includes('k&l')`). Serper has been observed returning that merchant's name formatted differently — "K & L Wine Merchants" (spaced ampersand), "KLWines.com" (no ampersand) — and the literal substring check silently missed those, falling through to the Pass 2 fallback path instead. Both sides of the comparison are now stripped to bare alphanumerics before matching (`serper-query.ts`), so formatting drift in Serper's data can't break the match.
- **Fixed 2026-07-19 (later same day):** the "google shop empty details page" bug — a retailer link landing on a Google Shopping product page that says "Details aren't available for this product" — turned out not to be K&L-specific. Serper's `link` field is *always* a `google.com/search?ibp=oshop` product deep-link, for every merchant, with no exception; it was only ever fixed for the four preferred retailers (via `retailer-search-url.ts`'s constructed site-search URLs). Every Pass 2 fallback retailer was still using that raw broken link directly, so the same failure kept reappearing on whichever new fallback retailer Serper happened to surface next (observed live: Piggly Wiggly, Divine Cellar, Mandara Wine, Vintage Wine Merchants, Berry Bros. & Rudd). Fallback retailers now get a constructed Google *web* search URL (merchant name + wine query) instead — a page that reliably loads, generically, for any retailer, rather than a per-retailer patch.
- **Fixed 2026-07-19 (later same day):** a price could be shown for a retailer whose own live search doesn't actually return the wine (observed: a K&L price shown for Domaine Rousseau Gevrey-Chambertin 2019 that K&L's own search turns up nothing for). Root cause: the *price* attached to a retailer always comes from Serper's Google Shopping snapshot, which can be stale relative to what the retailer's site currently lists (delisted, sold out, an aged-out index entry) — nothing was checking whether the retailer's live page still backed up that price. `verify-listing.ts` now renders every retailer's constructed search URL and checks for an explicit "no results" signal in the page text (retailer-agnostic phrase matching, not per-site scraping); a retailer is dropped entirely if its own live search doesn't confirm it. A failed/timed-out render is treated as inconclusive, not evidence of delisting, so it doesn't unfairly penalize a retailer for an infra hiccup. This replaced the old GPT-4o Step 2 call, which was already a no-op for every retailer (see "Known gap," below) and just added latency/cost for a guaranteed-null result.
- **Fixed 2026-07-19 (later same day):** two listing shapes were skewing `price_min`/`price_avg`/`price_max` — a 6-pack/case listing (priced for 6+ bottles) and a non-standard bottle size like a magnum (1.5L, priced well above a standard 750ml bottle, often more than a simple 2x multiplier due to rarity premium). `pack-format.ts` parses pack quantity ("6-Pack", "Case of 6", "6 x 750ml", "dozen") and bottle size (explicit "1.5L"/"375ml", or named formats — Magnum, Half Bottle, Jeroboam, Imperial, etc.) out of the listing title. Same treatment as vintage_mismatch: flagged listings stay visible (badged — "6-pack", "1.5L") but are excluded from the aggregate price stats and nearest-retailer selection.

**Known gap carried in from Phase 6 — resolved 2026-07-19, superseded 2026-07-20:** Preferred-retailer results point Puppeteer/GPT-4o (Step 2) at a constructed *search-results* page rather than a specific product page, because Serper's returned link could never be trusted as a real product URL. The Step 2 extraction prompt explicitly returns null scores for search-results pages, so attributed critic score extraction was not working for any retailer, preferred or fallback. Of the three options this note originally raised — (a) have Puppeteer follow the top search result to a real product page, (b) accept search-results-only links and drop Step 2 entirely, (c) find another data source for scores — **(b) was chosen** for the pricing path, and the GPT-4o Step 2 call was removed from it entirely (replaced by the "no results" verification pass described above, which needed a Puppeteer render anyway). Review/critic-score sourcing moved to its own phase, **Phase 7**, where it was resolved differently than a Puppeteer-follows-search-result approach: rather than following a link discovered via the retailer's own on-site search (option (a), which also runs into K&L's bot detection on that endpoint), Phase 7 uses Serper's organic web search with a `site:`-restricted query to go straight to a real product URL, bypassing both Serper's broken Shopping links and each retailer's own search page.

**Notes:**
- This is not a build phase — it is a structured review before committing to a UI
- Any schema changes made here should be treated as migrations, not rewrites
- The goal is confidence that the data model supports the full range of UI use cases before the frontend is built

**Milestone:** Enriched wine object is validated in practice. No known schema gaps. Ready to design UI.

**Executed 2026-08-04 against a 14-wine batch. Outcome: failed — see Phase 9.1.** The review found the enriched object is not yet trustworthy enough to build a UI against. Headline finding: nine Château Lafleur critic scores (Decanter 100, Wine Advocate 99) were stored against Château Grand Village, a ~$30 wine, and only three of the batch's extractions were unambiguously the right wine *and* the right vintage. Full evidence in `docs/sessions/2026-08-04-core-functionality-defect-taxonomy.md`. Phase 10 should not start until 9.1 closes.

---

## Phase 9.1 — Wine identity matching remediation

**Goal:** Fix the root cause behind Phase 9's failed data review, so the enriched wine object can be trusted before any UI is built against it.

**Root cause:** the four dimensions of wine identity — producer, appellation, bottling, vintage — were each handled by a different mechanism in a different module, and no code path evaluated all four. The relevance check accepted any single producer word found anywhere in a page's title *or body*, never checked the vintage, and returned a boolean that could not express "right producer, right appellation, wrong vintage" — which is what most of the batch's results actually were.

Note this is the second remediation of the same symptom class. The 2026-08-02 pass correctly diagnosed logic duplication across the three modules and deduplicated it into `shared/`; that fix held and should not be redone. The defects recurred anyway, because duplication was the mechanism rather than the cause.

**Full execution spec:** `docs/specs/2026-08-04-phase-9.1-identity-matching-remediation.md` — work items, agreed decisions, acceptance criteria, and commit sequence.

**Deliverables — all code work complete 2026-08-05:**
- Graded per-dimension matcher in `shared/utils/wine-match.ts` (`scoreMatch` → `match`/`mismatch`/`unknown` per dimension) replacing the boolean `isRelevantMatch`, which is retained only as a thin wrapper. Both discovery paths migrated to score, filter and *rank* candidates — the old `.find()` took whichever result Serper ranked first, which is why a shop indexing both the 2022 and the 2020 yielded the 2020.
- Page vintage and match verdict carried onto `RetailerReview` (`page_vintage`, `vintage_gap`, `match`) and `RetailerPrice` (`vintage_verdict`). `GptPageExtraction.vintage` was already being computed and dropped on the floor; it now revises the vintage dimension of the verdict, since the rendered page is evidence where the search title is a guess. Wrong-vintage scores are kept and labelled, and excluded from `drinking_window`/`vintage_rating` derivation.
- Vintage removed from constructed retailer search URLs — `buildSearchQuery` (with vintage, to Serper) split from `buildLinkQuery` (without, to the shop's own literal search). Mirrors the Phase 7.2 decision `retailer-links/` already made. Cause of all six reported dead links.
- Diacritic folding and honorific stripping applied to query building, not just matching, plus an honorific-relaxed producer variant inserted early in the retry sequence (7 of the 14 batch wines begin with "Domaine").
- Pass 1 preferred-retailer short-circuit removed — both passes merge, deduplicated by consumed Serper item, capped at 8. Retailer discovery cross-fed between `price/` and `reviews/` via the router, in both directions.
- Honest empty states: K&L's entry gated on Serper actually having shown a K&L listing (which restored reachability of `emptyPriceData()`), three-valued `VerificationState` with a positive producer-presence signal, URL-shape guard before spending a render + GPT-4o call, fallback hygiene for already-attempted and known-unrenderable domains, `wine-searcher.com` denylisted.
- Ground-truth regression suite from the 14 wines (`backend/tests/fixtures/ground-truth-wines.ts`, run offline in CI), and `validate-reviews.ts` reporting per-stage per-retailer outcomes with the `MatchVerdict` behind every acceptance and rejection, plus vintage accuracy.
- `snapshot-enrichment.ts` + a committed "before" snapshot. Running its `diff` against the unchanged database independently reproduces the analysis from the stored JSON: 30 retailer URLs containing a vintage token, 9 critic scores on a wrong producer, 0 scores carrying a vintage verdict.

**Remaining:** purge and re-run the 14 wines against the fixed pipeline, and produce the before/after diff. Deferred pending the developer's go-ahead — it clears live data and spends real Serper/OpenAI budget.

**Test position at hand-off:** 318 backend tests (13 suites) and 40 web tests green; `tsc --noEmit` clean in both. Baseline before the phase was 249.

**Key decisions (agreed 2026-08-04, fixed):**
- Vintage **ranks and labels, never rejects** — a shop whose only page is two vintages off still yields that page
- No hard-coded vintage tolerance in the pipeline; the gap is recorded and a single display-layer constant (start at ±3) decides what renders as flagged. Vintage variation is region-dependent, so a fixed threshold is advisory, not a rule
- The deterministic matcher decides which page is worth paying to render; a model-side identity check on the rendered page is a second gate, returning *what wine the page is about* rather than a verdict

**Notes:**
- Branch `fix/wine-identity-matching`; PR open for review
- `pickSingleAgreeing`'s unanimity rule is flagged in code but deliberately unchanged — it needs a product decision. It gets *worse* as coverage improves: Mangot derived `vintage_rating` from a single critic out of 12, while any genuine two-critic difference yields null. Decide before the UI depends on `drinking_window`/`vintage_rating`.
- `RetailerPrice.vintage_mismatch` keeps its "confirmed different year" meaning and its existing role in the price stats; the new `vintage_verdict` is what makes the previously-invisible `unknown` case visible. Flipping `unknown` to count as a mismatch would have quietly excluded a lot of real listings from `price_min/avg/max`, which is a product call, not a bug fix.
- Label scan accuracy is a real upstream problem surfaced by this batch (`producer: "Montus"` for Château Montus, `denomination: "Vin de France"` for a Bordeaux Supérieur, cuvee/vineyard null on all 14) but is explicitly out of scope: the fix here is for the modules to tolerate imprecise identity, not for the scan to stop producing it

**Milestone:** No stored critic score belongs to a different producer; every score carries a vintage or an explicit unknown; the 14-wine batch re-runs clean. Phase 9's milestone can then be re-attempted.

---

## Phase 9.2 — Enrichment cost reduction (Serper budget)

**Status:** WI-1 through WI-7 landed — WI-1–6 on 2026-08-12, WI-7 (the live 14-wine
calibration re-run) on 2026-08-15, both on `service/phase-9.2-serper-cost-reduction`
(one commit per work item, per the spec's §5 sequence). See
`docs/specs/2026-08-12-phase-9.2-enrichment-cost-reduction.md` §3 for the measured
before/after figures.

**Goal:** Bring per-wine Serper spend down without narrowing retailer coverage or reopening any Phase 9.1 decision.

**Trigger:** Serper credits consuming faster than expected during Phase 9 validation, noticed 2026-08-12. Measured against current code, one wine enriched through both buttons costs **~42 credits, ~90% of it `fetch-reviews`** — not pricing, which is a single `/shopping` call.

**Root cause — structural, not a defect:** `fetchReviewData` searches every entry in `RETAILER_CONFIG`, and `findProductPageDetailed` issues up to four progressively-broader `site:`-scoped queries per retailer, retrying whenever a variant returns zero organic results — the normal outcome for the smaller shops. `RETAILER_CONFIG` went from 4 entries (`63160d4`, Phase 7) to 11 (`92c9d42`, Phase 7.3, 2026-07-29) to 12 (`9aafe88`, JJ Buckley, 2026-08-02); the per-wine query cost was never revisited across that 3× expansion. The list has not changed since 2026-08-02 — this is the cost of growth that already happened, not of a recent change. Nothing auto-fetches: both routes are already behind explicit buttons, so deferring work to a click is only available for fallback product-URL resolution (WI-6).

**Full execution spec:** `docs/specs/2026-08-12-phase-9.2-enrichment-cost-reduction.md` — work items, cost model, seed tier assignment, commit sequence, acceptance criteria.

**Deliverables:**
- **WI-1 — Serper call accounting.** `shared/utils/serper-client.ts` wrapping every outbound call, counting *attempts* (a `fetchWithRetry` retry is a billed request), attributed per wine via `AsyncLocalStorage` opened at the route. `GET /api/debug/serper-usage`. Lands first; nothing else in the phase is evaluable without a baseline.
- **WI-2 — Skip unrenderable domains in the configured review loop.** `UNRENDERABLE_DOMAINS` already exists but is consulted only by the fallback passes, so every wine still spends a full variant ladder on `klwines.com` before a render Phase 7 documented as permanently bot-blocked. Guaranteed-empty since the feature shipped. K&L stays in `RETAILER_CONFIG` — `price/` needs it for `klItemSeen` and `buildKlLinkOnlyResult`.
- **WI-3 — Tier the review retailer list.** New `reviewTier: 'primary' | 'extended'` on `RetailerConfig`. Extended retailers are searched only when the primary pass yields no critic score, reusing the existing `!results.some(r => r.critic_scores.length > 0)` predicate so all three escalation gates share one definition of "found nothing." Cost, not trust.
- **WI-4 — Freshness guard on both enrichment routes.** TTL (price 7 days, reviews 30 — different kinds of fact, not different priorities) with `?force=true` bypass, plus in-flight coalescing so a double-click cannot spend twice. UI shows "updated N days ago" with a secondary "Refresh anyway".
- **WI-5 — Per-wine negative probe memory.** Migration `004_phase9_2_probe_log.sql` adds `review_probe_log`; a retailer that returned `zero_results` for a bottling is not re-asked for `NEGATIVE_PROBE_TTL_DAYS` (start 90).
- **WI-6 — Resolve fallback product URLs on click.** Removes up to 5 `/search` calls per price fetch spent upgrading links on shops the user does not buy from; replaced by `POST /:id/resolve-retailer-url`, one credit at the moment of intent, persisted.
- **WI-7 — Calibrate tiers from the 14-wine re-run.** Per-retailer yield table in `validate-reviews.ts`, ranked on scores-per-credit.

**Key decisions (fixed 2026-08-12):**
- **No retailer is removed from `RETAILER_CONFIG`.** Coverage stays; only *when* each shop is searched changes. Shrinking the list would reintroduce the JJ Buckley failure mode from `docs/sessions/2026-08-02-review-sourcing-drift-analysis.md` — a retailer with real content producing a result indistinguishable from "we looked and found nothing."
- **Query-variant reduction (four variants → two) is deferred, not rejected.** It is the only proposed change with a known recall cost — the Woodland Hills / Fèvre miss that motivated the relaxation in the first place. Revisit only if still over budget after this phase.
- **`UNRENDERABLE_DOMAINS` and `reviewTier` stay separate mechanisms.** The first is a technical fact about whether a page can be read; the second is a product judgement about coverage versus cost. Conflating them would label a readable low-yield shop "unrenderable."
- **Negative caching applies to `zero_results` only** — never `request_failed`. Phase 9.1's central lesson was that "the search failed" and "the search ran and found nothing" are different facts; a cache that collapses them re-creates the 2026-08-05 data-loss defect with a longer fuse.
- Enrichment stays user-initiated. No auto-enrichment or background refresh is introduced here.

**Notes:**
- The seed tier assignment in the spec is drawn from the 2026-08-04 batch and is **explicitly provisional** — that evidence predates Phase 9.1, whose headline defect was scores attributed to the wrong wine, so "retailer X yielded 5 scores" may mean five scores for a different wine. WI-7 replaces it with measured numbers.
- Morrell is seeded `extended` despite demonstrably carrying attributed reviews (the Jean-Marc Vincent case); it failed on query shape, which Phase 9.1's honorific relaxation has since fixed, and has never been measured post-fix. Strong promotion candidate.
- WI-7 consumes the same 14-wine re-run already outstanding under Phase 9.1 ("purge and re-run… deferred pending the developer's go-ahead"). Run it once and take both outputs from it.
- Expected position: first enrichment of a new wine ~20–29 credits against a ~42 baseline, depending on the primary-tier hit rate; **re-enrichment of an already-enriched wine drops to ~0–5.** That second figure is invisible in per-wine math and is likely the larger real-world saving.
- Phase 10 is not blocked on this phase — 9.1's milestone is. This is budget hygiene that should land before the 14-wine re-run spends real money, not before UI work starts.

**Milestone:** Every Serper call is attributed and counted; a re-enriched wine costs approximately nothing; a wine covered by the primary tier never pays for the extended one; and no cost measure has turned a failed search into a stored "found nothing."

---

## Phase 9.3 — Discovery review UI (post-scan / add-wine decision screen)

**Status:** Spec written 2026-08-16; WI-1 through WI-7 landed the same day on
`feature/discovery-review-ui`. Full backend (405/409, 4 intentional skips) and
web (89/89) suites green, `tsc --noEmit` clean in both projects.

**Goal:** Rebuild the one screen the developer sees in the first ten seconds after a scan
or a manual add, which hadn't been touched since Phase 6.5 and had drifted out of step
with everything Phases 7–9.2 built. Reorder it around the developer's stated priorities:
reviews first (the signal that answers "is this worth keeping"), then whether a preferred
retailer carries the wine, then a wishlist/cellar/discovered decision, then a price sanity
check.

**Trigger:** Developer review of the running app, 2026-08-16, alongside recent PR history.
Four concrete gaps, each verified against the code:
- `cellar_category` is asked for at creation (both `LabelScanFlow` and `AddWineForm`) but
  read nowhere else in the app — dead weight at exactly the wrong moment.
- Only price auto-fetches post-scan; reviews — the developer's top priority — are never
  fetched during discovery at all, only later from the wine's card.
- `+ Add Wine` has no post-save screen whatsoever — `AddWineForm`'s `onSubmit` returns
  `void` and `App.tsx` closes the form immediately, so a manually-added wine gets zero
  decision support, unlike a scanned one.
- Stale "Wine-Searcher" copy/comments remain in `LabelScanFlow.tsx`, `WineCard.tsx`, and
  `WineDetailModal.tsx` from before the Phase 6 pivot to Serper — the abandoned
  Wine-Searcher-era query the developer recalled seeing.

**Full execution spec:** `docs/specs/2026-08-16-phase-9.3-discovery-review-ui.md` — work
items, current-state findings, cost arithmetic, commit sequence, acceptance criteria.

**Deliverables:**
- `cellar_category` no longer collected at creation (schema/column left in place,
  documented as reserved — same treatment as `expert_reviews`/`community_sentiment`).
- `AddWineForm` and `LabelScanFlow` unified behind one new post-save `DiscoveryReview`
  screen, built entirely from Phase 9.2's existing enrichment plumbing
  (`useEnrichmentAction`, `fetchWineReviews`/`fetchWinePrice`, `EnrichmentFreshness`,
  `PriceSection`, `CriticScoreBadges`) — no new backend route, no new Serper call site.
- New screen order: identity → **Fetch Reviews** (click-gated, first and most prominent)
  → preferred-retailer carry-check (frontend-only summary, zero new cost) → price
  (unchanged auto-fetch) → wishlist/cellar tag decision → done.
- Label image dropped from both the pre-save and post-save screens — `label_image_url`
  was already hardcoded `null` at creation in both paths, so nothing persisted is lost.
- All "Wine-Searcher" copy and comments retired from the three files that still had them.

**Key decisions (fixed in the spec, 2026-08-16):**
- **Net new Serper calls introduced: zero.** This phase reorders and unifies existing
  enrichment actions; it does not add a call, query variant, or fallback pass.
- **Reviews stay click-gated**, even as the top-priority action — auto-firing them on
  every save would spend ~12–42 credits regardless of whether the wine is kept, and
  directly contradicts Phase 9.2's fixed decision ("Enrichment stays user-initiated. No
  auto-enrichment or background refresh.").
- **`cellar_category` is not migrated out** — stopped being asked for, not deleted.
- **No delete/discard endpoint added.** One doesn't exist today (`wines.ts` exposes
  POST/GET/PATCH only); worth its own phase if wanted, not bundled here.

**Notes:**
- Builds directly on Phase 9.2's `useEnrichmentAction`/`EnrichmentFreshness` mechanism —
  do not build a second enrichment path for the discovery screen.
- Web only; no iOS work in this phase.

**Milestone:** A wine created via either Scan Label or + Add Wine lands on the same
Discovery Review screen, sees reviews first, learns whether a preferred retailer carries
it, makes an explicit wishlist/cellar decision, and can sanity-check price — all without
adding a single new outbound Serper call.

---

## Phase 9.4 — Scan-first enrichment and the draft/promote decision

**Status:** Spec written 2026-08-19; WI-1 through WI-8 landed the same day on
`feature/discovery-review-ui`. Backend (424, 4 intentional skips) and web (120/120)
suites green, `tsc --noEmit` clean in both projects. Manually verified end-to-end via
the `+ Add Wine` path (draft creation, disabled/enabled Save to Collection, promotion
into the Wishlist tab, and Discard actually removing the row) — the scan-triggered
auto-fire path is covered by the automated suites only, deliberately, to avoid spending
live Serper/GPT-4o credits during verification.

**Goal:** Phase 9.3 put reviews at the top of the post-scan screen but left them
click-gated, so the signal that decides whether a wine is worth keeping still arrived
*after* the wine was already in the collection. Move the fetch earlier and the
commitment later, together: price and the `primary` review tier fire automatically the
moment GPT-4o label parsing returns, so the seconds spent verifying the parsed fields
are the seconds the search needs; a scanned wine is persisted immediately (enrichment
needs a row to attach to) but stays a **draft** — invisible to every list, count, and
query — until the developer picks at least one list tag and presses **Save to
Collection**.

**Trigger:** Developer review of the shipped Phase 9.3 code, 2026-08-19, plus the
measured Phase 9.2 WI-7 batch (`validate-reviews-results.json`) — the cost arithmetic
behind bounding auto-fire to the primary tier. Same session, the developer confirmed the
Serper billing state had drifted (recorded as "2,500 queries/month" since Phase 6; the
free allowance was actually one-time and is gone), which fed directly into deciding
*where* the primary-tier boundary should sit: on latency and GPT-4o spend, not Serper
credits, which turned out to have plenty of headroom.

**Full execution spec:** `docs/specs/2026-08-19-phase-9.4-scan-first-enrichment.md` —
work items, cost arithmetic, commit sequence, acceptance criteria.

**Deliverables:**
- `promoted_at` (nullable ISO timestamp) on `wines` — migration
  `005_phase9_4_draft_promotion.sql`, backfilled so every pre-existing row stays visible.
  `NULL` means draft. `listWines` filters `promoted_at IS NOT NULL` unless
  `WineFilter.include_drafts` is set; `getWine` returns drafts unconditionally.
- `tag_discovered`'s default flips from `true` to `false` (Zod schema, storage adapter,
  every frontend creation path) — it is no longer set automatically anywhere.
- `POST /api/wines/:id/promote` — sets the three list tags and `promoted_at` (idempotent:
  a second promote updates tags, leaves `promoted_at` at its original value); 400 when no
  tag is supplied.
- `DELETE /api/wines/:id` — discard; 409 when the wine has a tasting note. Backs both an
  explicit Discard/Cancel and a sweep (`server.ts`) that deletes drafts older than 24h on
  startup and every 24h thereafter.
- `?tier=primary|full` on `POST /:id/fetch-reviews` — `primary` runs only the primary
  retailer tier and returns, whether or not it found a score; defaults to `full` so
  `WineCard`/`WineDetailModal`'s existing buttons are unchanged. No new Serper call site —
  a parameter on the existing route.
- Tier-aware reviews TTL (`reachedExtendedTier`, `enrichment-cache.ts`) — a `tier=full`
  request is only served from cache when the stored `review_data` came from a run that
  itself reached the extended tier, inferred from `review_probe_log` rather than a new
  column. Otherwise a primary-only auto-fire's result would silently satisfy an
  escalation click for up to 30 days.
- `LabelScanFlow.tsx` rebuilt around `createWine` firing immediately after `scanLabel`
  resolves (not at Continue) — the edit/confirm screen is now a PATCH form over the real
  row. A free client-side duplicate check (`web/src/utils/duplicateMatch.ts` — moved
  to `shared/utils/duplicate-match.ts` in Phase 12 so iOS can reach it via
  `POST /api/wines/duplicate-check` — reusing `scoreMatch`) runs first against the promoted wines already in the collection; a
  confident match skips straight to that wine's Discovery Review screen at zero cost, a
  vintage mismatch surfaces a notice but still creates a new draft.
- `DiscoveryReview.tsx` renders two modes off `wine.promoted_at`: draft (three-way
  Discovered/Wishlist/Cellar select, Save to Collection disabled until one is picked,
  Discard) and promoted (the pre-9.4 behaviour, unchanged). `autoFireReviews` prop joins
  the primary-tier search already under way via the same coalescing/TTL mechanism price
  has always used — no parallel fetch path.

**Key decisions (fixed in the spec, 2026-08-19):**
- **Auto-fire is bounded to the `primary` review tier, on the scan path only, once per
  wine, after the free duplicate check.** Extended tier, merchant probes, and the
  open-web fallback stay behind a click. The manual `+ Add Wine` path gets the
  draft/promote treatment but not the automatic review fetch — a hand-typed wine has no
  parse to verify and no waiting time to fill.
- **The boundary is justified on latency and GPT-4o spend, not Serper cost.** The
  measured batch showed Serper credits have far more headroom than assumed — the
  original "fire the whole ladder" proposal was affordable too — but three sequential
  Serper→Puppeteer→GPT-4o escalation stages would leave half of all scans sitting on a
  spinner past the point where the verification work is done.
- **Draft state is a `promoted_at` timestamp, not a fifth tag or "all tags false."** A
  boolean encoding makes an abandoned scan indistinguishable from a wine the developer
  deliberately removed from every list, which defeats both the sweep and any list-query
  performance guarantee.
- **A confident duplicate match spends nothing** — client-side `scoreMatch` against the
  already-loaded, already-promoted wine list, before any row is created or any call
  fired.

**Notes:**
- Existing backend/web test fixtures that predate `promoted_at` were updated in place
  (price/reviews module fixtures, `sqlite-adapter.test.ts`'s `listWines` helpers,
  `AddWineForm.test.tsx`'s `tag_discovered` expectation) — the failures were the schema
  change surfacing correctly, not regressions.
- `backend/db/seed.ts` now promotes each seeded wine immediately after creating it, since
  `createWine` starts every row as a draft.
- Web only; no iOS work in this phase.

**Milestone:** A scan of a wine not already in the collection shows critic scores on the
Discovery Review screen without a click whenever the primary tier finds one; a scan of a
wine already in the collection issues zero metered calls; nothing reaches any list
without an explicit Save to Collection; an abandoned draft is gone within 24 hours.

---

## Phase 10 — UX design and prototyping

**Status:** In progress, started 2026-08-25. The plan as originally written below (flow diagrams in Claude.ai, prototypes handed to Magic Patterns) was never executed — this entry now records what actually happened instead of what was planned.

**Goal:** Map out the full application experience before writing any frontend code.

**What changed and why:**
- **No Magic Patterns, no Cursor.** The toolchain is deliberately all-Claude — Claude.ai/Cowork for planning and design, Claude Code for execution — both because a single-tool chain is simpler than a multi-tool handoff and because part of this project's purpose is learning to use Claude well end-to-end, not only shipping the app. The original plan named Magic Patterns before any UI design work had started; it was dropped without ever being tried. See `docs/CLAUDE.md` §12.
- **Design happens as a multi-artboard canvas** built with Claude's Design skill and published as a Claude.ai Artifact, not as static diagrams handed to a separate prototyping tool. The developer reviews it in place and leaves comments directly on the design; a later session re-reads the artifact, addresses the comments, and republishes a new version — no export/handoff step.
- **This pass started web-first, not mobile-first**, reversing the note below — the developer's stated reasoning: easier to design the whole picture at desktop scale and adapt down to mobile than the reverse. This is a statement about how this design pass sequences itself, not a reversal of iOS-as-primary-surface as a product decision (Phase 12 below still holds).
- **First pass covered all six hotspots** (Capture, Research, Evaluate, Cellar, Wishlist + Purchasing, Learn) in one canvas, built from real rows in the live `wine.db` rather than placeholder content — so the design surfaces real gaps (a thin Cellar and Wishlist, an empty Advice archive, only two saved tasting notes) instead of hiding them behind sample data.
- **First round of developer feedback (2026-08-25, 5 comments on the canvas):** the data presentation needs more visual presence generally; add quick add/remove list-tagging directly from the Discovered list rather than only from a detail panel; critic-score display needs to pick one prioritized review from a definable preferred-source list rather than showing every score found; cut "each source in its own voice" as UI copy — it doesn't add anything; and figure out how to visually distinguish GPT-inferred conclusions (vintage character, "Deal" badges) from raw sourced facts. To be addressed in the next design iteration.

**Context found while starting this phase (2026-08-25):** `main` is 39 commits behind the `feature/discovery-review-ui` branch and does not contain Phase 9.3's Discovery Review screen or any of Phase 9.4 — the only thing that landed on `main` after Phase 9.2 is a docs-sync PR (#25). The actually-running app, and the one this design pass is grounded in, is the unmerged branch: four tabs (Discovered / Wishlist / Cellar / Tasting Notes) rather than the six-hotspot navigation modeled in the design canvas, Scan Label and + Add Wine as header actions rather than nav destinations, and Discovery Review / Evaluate / Wine Detail as modals rather than routes. This is a real process gap worth its own PR and merge to `main`, independent of the design work here.

**Deliverables:**
- Flow/screen design produced directly in Claude (the Design skill's canvas), reviewed and iterated via comments on the published Artifact
- Mockups are reference only — not imported into the codebase
- iOS-shaped screens still to come, extending the same visual language established in the web-first pass

**Milestone:** Full UX flow documented and designed, developer feedback incorporated. Ready to build frontend.

---

## Phase 10.5 — Close UI/backend gaps

**Goal:** The real backend and the real `web/src` frontend were both built incrementally
since Phase 6.5, ahead of any formal design pass — and by the time Phase 10's design
canvas was finalized, a follow-up audit
(`docs/specs/2026-09-03-phase-10-v2-backend-gap-analysis.md`) found the two had drifted
from what that design assumed. This phase closes those gaps on both ends, following the
gap-analysis doc's "recommended order of work" section item by item.

**Context — what the gap analysis found:**
- **§2.1, a route bug, not a missing feature.** `WineFilter.include_drafts` and its
  storage-layer implementation (`sqlite-adapter.ts`) already existed and were already
  tested — but `GET /api/wines` never read `req.query.include_drafts`, so there was no
  way to call the API and get drafts back at all.
- **§2.2, no `wine_color` field** — blocked the Cellar tab's red/white split.
- **§2.3, no `cellar_capacity` field** — the "Capacity used: %" stat had nothing to
  compute from.
- **§2.4, no search endpoint** — every tab's design assumed a search box scoped to that
  tab's contents; `GET /wines` supported only exact-match filters.
- **§2.7, retailer-link resolution states** — click-triggered resolution
  (`resolveOneRetailerUrl`, Phase 9.2 WI-6) already worked, but the link gave no visual
  cue while a click was resolving, and an unresolved search link looked identical to a
  resolved product link.
- Several other items (quick add/remove tagging, a rating filter, per-critic drinking
  windows, preferred-retailer distinction) were already fully supported end-to-end and
  only needed a UI control — see the gap doc §1 for the full "already supported" list.

**Decisions made this phase (developer, 2026-09-03):**
- Add `wine_color: 'red' | 'white' | 'rosé' | null` as a new Tier 2 column, rather than
  dropping the Cellar tab's red/white split. Same nullable-by-design treatment as
  `quality_classification` — no provenance/`*_source` tracking, since nothing
  auto-derives it beyond a one-time label-scan extraction and a manual `PATCH` is
  expected to simply overwrite it.
- Add a `cellar_capacity` app-level setting, rather than dropping the capacity stat. New
  singleton `app_settings` table (one row, `id = 1` via `CHECK`) — no per-wine field, and
  no existing KV/settings pattern in this codebase to extend, so this is a genuinely new
  table, exposed via new `GET`/`PUT /api/settings` (`backend/routes/settings.ts`).
- Scope is backend **and** frontend, not backend-only — the real `web/src` app gets wired
  to actually use every fix, not just the API surface.

**Deliverables:**
- `backend/db/migrations/006_phase10_5_wine_color.sql`,
  `007_phase10_5_app_settings.sql` — new column + new table, following the existing
  numbered-migration convention exactly (see `003_phase8_provenance.sql` and
  `005_phase9_4_draft_promotion.sql` as the two closest precedents).
- `shared/types.ts`/`shared/validation.ts`: `WineColor`, `AppSettings`, `WineFilter.q`,
  `SettingsSchema`.
- `sqlite-adapter.ts`: `wine_color` threaded through `rowToWine`/`createWine`/`updateWine`
  exactly where `quality_classification` already is; `q` added to `listWines`'s existing
  `clauses`/`params` accumulation pattern as an `OR`-grouped `LIKE` across
  `producer`/`denomination`/`vineyard`/`cuvee`; new `getSettings`/`updateSettings`
  methods. The Phase 1-4 reference-only `SheetsAdapter` was also kept compiling —
  `wine_color` appended as `sheets/columns.ts`'s 33rd wine column per that file's own
  "append-only" rule, `app_settings` given `getSettings`/no-op-throwing `updateSettings`
  stubs, matching `deleteWine`'s existing "not supported on this adapter" precedent.
- `backend/routes/wines.ts`: `include_drafts` and `q` wired into `GET /`'s filter
  (2 lines — everything else already worked). New `backend/routes/settings.ts`, mounted
  in `server.ts`.
- `backend/modules/label-scan/`: `wine_color` added as a Tier 2 extraction field
  (`SYSTEM_PROMPT`, `LabelScanResult`), same "omit rather than guess" discipline as the
  other Tier 2 fields — never inferred from `grape_varieties`, since many grapes can be
  vinified more than one way.
- `web/src/App.tsx`: a debounced search box (300ms) scoped to the active tab's own filter
  (`AND`, not `OR`, per the design doc's thread `76dbe89f`); a rating-select for the
  Tasting Notes tab; `cellar_capacity` fetched once and passed to the new stat tile;
  differentiated the top-level list-fetch error (a response that reached the server now
  shows its real message; the generic "is the backend running" copy is reserved for an
  actual network-level failure).
- New `web/src/components/CellarStats.tsx` (+ test) — capacity-used stat tile with an
  inline edit affordance, and region allocation bars (grouped by `region`, **not**
  `appellation` — `appellation` is a dead schema column nothing populates; `region` is
  `NOT NULL` and always real, a deliberate correction of the design mockup's language to
  match actual data) split red/white/rosé/unknown by `wine_color`, summed by
  `cellar_quantity`. Neither existed in the shipped app before this phase — only the
  design-canvas mockup had them.
- `web/src/components/WineCard.tsx`: the Discovered tab now shows a lighter 2-3-chip quick
  add/remove row (Wishlist / Cellar / ✕ Remove) instead of the full 4-way tag toggle,
  reusing the existing `toggleTag`/`onTagUpdate` wiring — design doc §3.3. Every other tab
  keeps the full toggle row. `wine_color` renders as a badge alongside the other
  identity/Tier 2 fields on both `WineCard` and `WineDetailModal`.
- `web/src/components/AddWineForm.tsx` and `LabelScanFlow.tsx`'s edit step: a `wine_color`
  select next to the other Tier 2 field inputs.
- `web/src/components/RetailerViewLink.tsx`: three link states, not one — a resolved
  product link (unchanged), an unresolved search link (now visibly dashed, with a title
  attribute naming it as a search), and a "Resolving…" state while the click-triggered
  fetch is in flight (previously silent — the link just sat on "View" with no visual cue).
- `backend/jest.config.ts`: fixed `testMatch` to include `db/**` — found while adding the
  new migration tests, since `backend/db/migrate.test.ts` matched none of the three
  existing patterns (`__tests__/`, `tests/`, `modules/**`) and had therefore never
  actually run under `npm test` or CI, silently, since it was written.

**Explicitly out of scope:** allocation-drift-vs-target (needs a target-allocation field
that doesn't exist and is Phase 15/17 scope, not in the gap doc); the SensorPush
environment widget (§2.6, no integration exists — already flagged elsewhere); the
six-hotspot sidebar nav from the original Phase 10 canvas; a new route-level test harness
(no `supertest`/route tests exist anywhere in this codebase — not introduced here, stayed
inside the existing storage-adapter-level test pattern).

**Verification:** All backend (`jest`) and frontend (`vitest`) tests pass; `tsc --noEmit`
clean on both. Manually verified end-to-end in the browser against the real dev database:
search (producer/denomination match, region correctly excluded per spec), cellar capacity
set/edit/persist across reload, region allocation bars, Discovered-tab quick chips
(add/remove round-tripped through the real API and reflected correctly on the Wishlist/
Cellar tabs), Tasting Notes rating filter, `wine_color` entered via Add Wine → promoted
through Discovery Review → displayed as a badge on the Cellar tab, and the retailer
link's unresolved-search title/styling. Test data added during manual verification was
removed from the dev database afterward.

**Milestone:** The gap-analysis doc's "recommended order of work" is closed item by item.
Real backend and real frontend match what the finalized Phase 10 design assumed.

---

## Phase 10.6 — Documentation catch-up after Phase 10.5

**Status:** Documentation only. No code changes.

**Goal:** Phase 10.5 (PR #30, merged 2026-09-03) shipped all four backend/schema gaps the
2026-09-03 gap analysis identified — exactly as scoped, verified by direct code review
against the actual diff, not just against commit messages — and, per a scope decision made
directly with the developer during that build, also shipped the corresponding frontend
(search box, `CellarStats.tsx`, Discovered-tab quick tag chips, three-state retailer
links), which the original plan had left for Phase 12. What Phase 10.5 did **not** do was
apply its own fifth deliverable: corrections to `wine-app-product-context.md` and to the
design-requirements doc's advice-capture reasoning. This phase closes that gap.

**Context:** Two independent things were happening in parallel on 2026-09-03 — a
Claude.ai/Cowork session drafting Phase 10.5 against the same gap-analysis doc, and the
Claude Code session that actually built and merged it — without the first's draft ever
reaching the second (see the session note on doc-sync drift, `docs/sessions/
2026-09-03-phase-10.5-gap-closure.md` and its counterpart in Claude.ai project context).
The Claude Code session's version is what's real: it's merged, and its scope decision
(backend + frontend, confirmed with the developer directly) supersedes the original
backend-only plan. Reviewing the merged PR against that original plan found:

- All four technical deliverables match precisely: the `include_drafts`/`q` route fix,
  `wine_color` (vision-only extraction, never inferred from `grape_varieties` or
  denomination convention, null on ambiguity), `cellar_capacity` via a new `app_settings`
  singleton table, and the `q` search param (`LIKE` across
  producer/denomination/vineyard/cuvee). Migrations `006`/`007` match the original spec
  almost verbatim.
- One naming deviation, not being changed: the settings route shipped as `GET`/`PUT
  /api/settings`, not `GET`/`PATCH` as originally specified. The `PUT` handler accepts a
  partial body via `SettingsSchema.partial()`, so it behaves like a PATCH despite the
  verb — not a REST purity issue worth an API break on a single-developer local app, but
  worth having on record so nobody "fixes" it expecting a `PATCH` route to already exist.
- The doc-correction deliverable did not land: `docs/wine-app-product-context.md` had no
  `wine_color` field-table entry, no note on the new settings mechanism, and its
  `cellar_category` and community-sentiment entries still read as open/unresolved even
  though both were decided 2026-09-03. The design-requirements doc's advice-capture line
  ("no backing code exists yet (Phase 12)") was still uncorrected.

**Deliverables:**

1. **`docs/wine-app-product-context.md`:**
   - Added `wine_color` to the Tier 2 field table (Section 3), matching the shipped rule
     exactly — extracted from explicit label cues only, no provenance tracking (same
     precedent as `quality_classification`).
   - Updated the Cellar tab's (Section 4.4) "Collection visualisation" and "Capacity
     indicator" gain-creator bullets from aspirational to shipped, crediting Phase 10.5
     and noting what's still Phase 12 work (the drinking-window flat-list view).
   - Updated `community_sentiment`/`community_excerpts` field notes (Section 3) from
     "reserved for an optional PoC" to "descoped, not merely paused."
   - Marked `price_paid`, `purchased_from`, and `wishlist_notes` as captured-but-deferred
     in their own field-table rows, so their absence from any card/detail view doesn't
     read as an oversight to a future session.
   - Section 8: moved the `cellar_category` question and the YouTube community-sentiment
     question from "Remaining" to "Resolved," with the actual 2026-09-03 decisions, and
     added a Resolved entry recording Phase 10.5's gap closure itself.
2. **`docs/specs/2026-09-01-phase-10-v2-web-ui-design-requirements.md` §4:** corrected the
   advice-capture bullet's stated reason — the backend exists and is wired; the UI is
   deferred by product choice, not by a missing backend. The scoping decision (don't
   design that screen now) is unchanged.
3. **This entry** — recording the reconciliation itself, so a future session reading
   Phase 10.5 isn't left wondering why its own deliverable 5 doesn't match reality.
4. **Phase 15 note (below; was Phase 14 until 2026-11-22):** what Phase 10.5 already shipped, so Phase 15 doesn't
   re-implement it.

**Explicitly not changed:** no code. The `PUT`-vs-`PATCH` naming on `/api/settings` is
documented above, not fixed. The Cellar tab's drinking-window flat-list view
(ready to drink / needs more time / no window identified) — the thing that actually
resolves the `cellar_category` question in the UI, not just in documentation — is still
Phase 12 work.

**Milestone:** `wine-app-product-context.md` and the design-requirements doc agree with
what Phase 10.5 actually shipped. No open question or field note in either doc
contradicts merged code.

---

## Phase 11 — Apply UI to backend & local integration testing

**Goal:** Take the app as it stands after Phase 10.5/10.6 — a real backend and a real `web/src` frontend, built incrementally since Phase 6.5 and reconciled against the finalized Phase 10 design — and verify, feature by feature, that the UI is fully wired to the backend and behaves correctly running locally. This is an integration and verification pass, not a rebuild: where the running app still diverges visually from the Phase 10 design canvas, apply that correction to the existing components rather than starting over.

**Deliverables:**
- Run the full stack locally (`backend` + `web`, via `npm run dev` or equivalent) and manually exercise every shipped feature against the real `wine.db`: the four-tab navigation, Scan Label and + Add Wine flows, the Discovery Review screen (draft and promoted modes), tag management from every list, tasting notes, price and review enrichment (including the guided retailer-search confirmation flow), retailer links, `CellarStats`, search, and settings.
- Apply the finalized Phase 10 design (colors, typography, spacing, component layout from the published Claude Design canvas) to `web/src` wherever the currently-running app still diverges from it — visual/layout correction only, not new functionality.
- Carry forward the one still-genuinely-open item from Phase 10's first round of developer feedback (2026-08-25): a visual distinction between GPT-inferred conclusions and raw sourced facts. **Correction (Phase 11):** the other carryover item this line used to list — "critic-score display prioritized from a definable preferred-source list" — is resolved, not open. `docs/specs/2026-09-01-phase-10-v2-web-ui-design-requirements.md` §3.5 explicitly decided *not* to build prioritization for this design pass ("show every critic score found, each attributed to its publication, not one prioritized score"), reasoning that prioritizing would reverse the standing "each source in its own voice" principle without the developer actually having made that call; `docs/specs/2026-09-03-phase-10-v2-backend-gap-analysis.md` §2.5 independently reached the same conclusion. Phase 11 does not implement prioritization and should not be re-proposed by a future session reading this file. **Superseded 2026-10-05 (developer, Phase 12.1 WI-10):** the developer has now decided to prioritise trusted sources for the **order of critic scores and the list-card badge** — same vintage first, trusted sources first within it. It is still display and ordering only: scores are never blended and every score stays visible on detail. The "should not be re-proposed" instruction above applied to the Phase 11 design pass and no longer applies.
- Produce and work through a punch list of anything found broken or unwired during local testing — a button that doesn't call its route, a field that doesn't render, a stale copy reference — fixing it in this phase rather than deferring it.
- Reconcile branch state: Phase 10's "context found" note flagged `main` as 39 commits behind `feature/discovery-review-ui` and missing Phase 9.3/9.4 entirely. Confirm `main` reflects the actually-running app (merge if it still doesn't) so "what's on `main`" and "what's running locally" stop being two different answers.

**Notes:**
- This phase is verification and integration against what already exists, not new feature construction — the six-hotspot navigation restructure is closed (see "Open questions affecting phases"), the native iOS app is Phase 12 (Mobile build), and the SensorPush environment module and allocation-drift view remain Phase 14 (Remaining frontend surfaces) scope.
- Any gap found here that needs net-new backend capability (not just wiring or display) belongs in a later phase, not squeezed into this one.

**Milestone:** Every feature shipped through Phase 10.5 runs correctly end-to-end against the real backend on localhost, the running app matches the finalized Phase 10 design wherever they'd diverged, and `main` reflects the app that was actually tested.

---

## Phase 11.1 — Warm restyle from a second Claude Design canvas (states, edge cases & scale)

**Status:** Design complete and applied to `web/src` (2026-09-16) — see `docs/specs/2026-09-16-phase-11.1-warm-restyle-design-requirements.md` for the full spec; this entry is the phase-log summary.

**Goal:** Independently re-derive the Phase 10 visual design using a different Claude product (Claude in Cowork's Design skill, not the Claude.ai Design skill used for Phase 10) as a deliberate cross-check — does the same brief converge on the same UI across different Anthropic surfaces — then, based on developer feedback on that independent pass, produce a revised canvas that applies a new visual system to the app's actual shipped surfaces (four tabs, their modals, and real data states) rather than an idealized information architecture.

**Decision recorded 2026-09-16 — toolchain:** Per §12, Claude in Cowork's Design skill (Cowork's "Design (canvas)" artifact type) was used alongside the existing Claude.ai Design-skill + Artifact workflow, as an explicit, developer-approved exception for this one exploratory pass. Phase 10's Claude.ai Design-skill workflow remains the default; this is recorded here because §12 requires an explicit developer decision before any non-standard design tool touches this project.

**Decision recorded 2026-09-16 — navigation:** The developer reviewed the independent (blind) canvas and asked to keep its left-nav sidebar concept for the real four-tab IA (Discovered / Wishlist / Cellar / Tasting Notes), replacing the top tab-bar shell. This explicitly reverses `docs/specs/2026-09-01-phase-10-v2-web-ui-design-requirements.md` §2, which had decided *against* a sidebar for these four tabs ("build on the real shipped navigation... not the six-hotspot sidebar... this renders inside the tab-bar shell, not a sidebar-nav page"). That 2026-09-01 decision is superseded for the sidebar-vs-tab-bar question specifically; its other conclusions (evolve the real components, don't invent new IA) stand and are what this canvas's codebase-grounded pass followed.

**Deliverables:**
- A second Claude Design canvas ("Wine App — Design (Independent Pass)"), 11 artboards total, built against the actual codebase (`shared/types.ts`, `web/src/App.tsx`, and the component files listed in the spec) rather than the design brief alone:
  - Four shipped tabs with sidebar nav: Cellar, Discovered, Wishlist, Tasting Notes — each with real Tier 1/Tier 2 fields, the additive tag model, Sourced-badge handling for derived drinking windows/vintage ratings, and multi-critic score display with no averaging.
  - Three modals: Discovery Review (draft-mode save flow), Wine Detail (full pricing table with verified/unverified/vintage-mismatch/non-standard-format/link-only retailer badges), and Evaluate (WSET tasting-note form, including the tannin-skipped-for-white-wine behavior).
  - Four reference sheets added in this pass: Empty States, Error States (copy taken verbatim from `WineList.tsx`, `AddWineForm.tsx`, `EvaluateForm.tsx`, `LabelScanFlow.tsx`, `RetailerLinksSection.tsx`), Edge Cases (NV vintage, all four tags active at once, disputed drinking windows, an unnormalized critic source, zero price matches, capacity over 100%, long-name wrapping), and Dense Data (an 11-region allocation table, a proposed compact list row, and a "kitchen sink" wine card with every optional field populated).
  - A new warm token set — `--bg:#FBF7F1`, `--surface:#FFFFFF`, `--accent:#7A2333` (burgundy), `--accent-2:#B08A3E` (gold), Domine (display) + Work Sans (body) — replacing the current dark palette (`--bg:#121212`, `--blue:#1D6AE5`, `--yellow:#FFC729`, Newsreader/Manrope) live in `web/src/index.css`.
- `docs/specs/2026-09-16-phase-11.1-warm-restyle-design-requirements.md` — the full spec: token mapping table, per-artboard provenance against real component files, what must be preserved exactly (Tier 1/2 collapse, additive tags, Sourced marker, non-blending critic scores, draft/promote, user-initiated metered enrichment), and open questions before implementation.

**Notes:**
- The canvas was built by reading the real schema and components first, per the developer's explicit instruction after reviewing an initial blind/idealized pass — that blind pass's six-hotspot "in the wild vs. at home" split was explicitly rejected by the developer as not matching how the app is actually used (the two blend in practice, except for the scan-capture workflow).

**Implementation (2026-09-16, same day):** Applied directly against the canvas's own artboards (read node-for-node — exact `:root` token blocks and per-screen markup — rather than re-derived from this doc's prose), not just the spec. `web/index.html`, `web/src/index.css`, and `web/src/App.tsx`'s nav markup changed; every other component file re-themes automatically since none has a hardcoded color (confirmed before starting). Judgment calls the canvas settled that this doc's prose spec didn't spell out, recorded in `index.css` inline where they land:
- Tags (discovered/wishlist/cellar) are no longer color-coded by type — every artboard shows them as the same accent pill; consumed stays muted as the one past-tense tag.
- The old 5-hue status system (positive/warn/error/blue/yellow) collapses to 4 (green/accent/accent-2/red-pill) — warn → accent-2, error → red-pill.
- Secondary/utility buttons (Refresh Price, Search Retailers, Fetch Reviews, view tasting-note history, etc.) are neutral everywhere in the canvas, not accent-outlined — only a handful of primary actions (Add Wine, Save, an active list toggle, Evaluate) keep color, and Evaluate specifically gets its own accent-2 (gold) rather than the primary accent.
- Rating-badge levels the canvas's illustrative sample data never exercised (`my_rating` poor/acceptable/outstanding; `vintage_rating` avg/below_avg/very_good) are extrapolated onto the 4-hue palette, ordinal low-to-high — worth a developer eyeball live, per this phase's own §4.
- The four-tier text hierarchy (text/dim/secondary/tertiary) collapses to the canvas's two tiers (text/muted).
- Added a `max-width: 860px` sidebar→top-bar collapse — not in the (desktop-only, 1280px) canvas, needed so the app stays usable on a phone, which it was before this restyle.

Verified: full web test suite (131 tests, unchanged — no test depended on the old dark-theme classes or `.tab-nav` structure) and `tsc && vite build` pass; visually walked Cellar, Discovered (quick-tag row), Wine Detail modal (retailer verification/mismatch/format/link-only badges), and Evaluate (WSET radio-pill selection) against a live backend, plus a phone-width check of the sidebar collapse.

Still open, per this phase's own §4 (not attempted here — need a developer decision or missing artboards first, not a visual guess): the `DenseData` compact list row, and dedicated artboards for `TastingNoteHistory`'s and the creation modals' (`LabelScanFlow`, `AddWineForm`) own internal steps — those components got the token/radius/font restyle but no new layout.

**Milestone:** The warm restyle is live in `web/src` end to end — sidebar nav, every shipped tab, all three modals, and their real data states (verification/mismatch/link-only badges, disputed drinking windows, drafts) render in the new system with no regressions to the existing test suite or backend wiring.

---

## Phase 12 — Mobile build (native iOS)

**Goal:** Ship a native iPhone app that is the primary daily surface for the
collection — a dashboard landing, four browsable lists, a compressed wine card,
and label capture from the phone's own camera — consuming the existing backend
API. No schema changes. (Originally "no new endpoints" as well — amended
2026-09-23, see "Backend changes" below.)

**Full specs:**
- `docs/specs/2026-09-20-phase-12-mobile-ios.md` — product scope, navigation,
  screen inventory, open decisions
- `docs/specs/2026-09-20-phase-12-mobile-implementation.md` — build contract:
  state model, error/empty copy, truncation rules, disclosure behaviour, QA list
- `docs/design/phase-12-mobile-mockups.html` — four iPhone 17 Pro artboards

**Target device:** iPhone 17 Pro, 402 × 874 pt logical. Portrait only. Must
survive 393 pt and 440 pt without redesign. No iPad, no landscape, no watch,
no widgets, no offline mode, no push.

**Deliverables:**
- Swift + SwiftUI app, iOS 18 minimum, `URLSession` + `Codable` against the
  existing Express API. Hand-written Swift models mirroring `shared/types.ts`.
- Five-item bottom tab bar: Cellar (dashboard landing) · Discovered · Scan
  (raised centre action, presents a modal) · Wishlist · Notes.
- Cellar dashboard, one vertical scroll, full-width widget cards: capacity,
  scan CTA, **ready to drink / needs time / no window** (this closes the
  `cellar_category` question — see `wine-app-product-context.md` §8), region
  allocation, colour split, recently added, then the cellar list itself. One
  `GET /api/wines?tag_cellar=true` + one `GET /api/settings` feeds all of it.
- Compressed wine card: three lines plus a right rail, 96–112 pt, no buttons.
  Actions move to swipe (Evaluate / quantity / tag chips) and long-press.
  At least three cards fully visible in portrait; five to six on a list screen.
- Truncation contract: producer·denomination one line tail-truncated; the
  badge run drops items right-to-left by priority rather than wrapping; critic
  scores show highest + `+N`; the retailer table is collapsed by default and
  shows nearest + 2 when open.
- Label capture via the system camera picker (`UIImagePickerController`), not a
  custom AVFoundation UI. Resize to max 1024 px **on device** before upload,
  matching `backend/modules/label-scan`'s existing rule.
- Scan → free duplicate check (`POST /api/wines/duplicate-check`) → draft → Discovery Review, with the
  `?tier=primary` auto-fire, exactly as Phase 9.4 built it.
- A dark token set derived from the Phase 11.1 warm palette — the real usage
  context is a dim cellar, restaurant or shop. Follows system appearance; no
  in-app switch.

**Rules carried forward, not re-litigated:**
- Metered enrichment stays user-initiated. No fetch-on-appear, no
  fetch-on-pull-to-refresh, no automatic retry on a paid endpoint. Auto-fire
  exists in exactly one place: the scan path, primary tier, once per wine,
  after the free duplicate check. *(Amended 2026-09-26: price for a wine with
  no stored price data is also fetched once, on first open — see "Price
  fetch-once rule" below and `CLAUDE.md` §15.)*
- Additive boolean tags, no `status` enum. `promoted_at == nil` means draft.
- Critic scores are never blended; the card's highest-score display is
  truncation with a `+N` affordance, **not** the source prioritization Phase 11
  explicitly declined to build. *(Amended 2026-10-05: the developer has since decided to order scores by trusted-source preference, same vintage first — Phase 12.1 WI-10. Still never averaged.)*
- `*_source == 'derived'` keeps the Sourced marker. A null `drinking_window`
  (critic disagreement) stays null and shows attributed per-critic windows on
  detail only.
- Tier 2 nulls collapse — no empty rows, no placeholder dashes.

**Decisions confirmed 2026-09-21 (see the product spec §8):**
- Label capture uses the system camera picker (`UIImagePickerController`), not
  a custom AVFoundation UI — familiar, faster to build, and iOS's own camera
  screen is already well-designed. Traded away: an in-app alignment guide/
  auto-capture, which nothing here currently needs.
- The web app goes **desktop-only** going forward. Phase 11.1's 860px
  sidebar→top-bar mobile collapse is retired rather than maintained — the iOS
  app is now the phone experience, and there's no longer a good reason to pay
  the design/testing cost of two responsive targets. See Phase 15's own entry (Phase 14 until 2026-11-22)
  for the follow-up work this implies.
- Manual **+ Add Wine** lives behind a small "+" in the Cellar tab's nav bar,
  plus an "Enter manually" link on the scan screen — available in two natural
  places without needing its own tab or a dedicated button competing with Scan.
- **LAN-only for v1.** The app only works on the same network as the backend.
  A cloud-hosted backend that authorized devices could reach from anywhere is
  deliberately **out of scope for this phase** and deferred to its own future
  phase — see "Open questions affecting phases" below; that future phase would
  need to explicitly revisit `CLAUDE.md` §15's no-hosted-backend constraint,
  not just add to it.

**Backend changes (decided 2026-09-23, at build start):** the "no new
endpoints" rule collided with two real needs once the spec was checked against
the code. Both resolved in favour of a small, unmetered backend change rather
than a phone-side workaround:
- **`POST /api/wines/duplicate-check`** — the scan path's free duplicate check
  is `scoreMatch`, which lives in TypeScript. The alternative was a Swift port
  of wine identity, i.e. a second definition to keep in sync by hand — exactly
  what `CLAUDE.md` §5's "one definition, one place" forbids. `findDuplicate`
  moved from `web/src/utils/duplicateMatch.ts` to
  `shared/utils/duplicate-match.ts`; the web still calls it in-process, iOS
  calls it over HTTP. Local DB read only, no metered call, so the Phase 9.4
  auto-fire exception is unchanged: it still fires only after this check.
- **`latest_tasting_note_date` on every wine read** — the Notes tab sorts by
  and shows the latest note's date, which `WineEntry` didn't carry (only the
  note's id). Derived by a correlated subquery, not a column — no migration.

**Duplicate check is bottling-aware and always asks (2026-09-30, device testing):**
a scanned Sesta di Sopra Brunello was offered as a duplicate of the developer's
Sesta di Sopra *Magistra* — same producer, denomination and vintage, different
wine. `findDuplicate` now also compares bottling (`cuvee`, `vineyard`,
`quality_classification`, all optional/nullish on `DuplicateCheckSchema`, so older
callers are unaffected):
- both sides name a bottling with no significant word in common → not a duplicate;
- only one side names one → still offered, with `bottling: { existing, scanned }`
  on the outcome;
- an exact bottling match wins over a looser candidate.
Web and iOS both render the question as "Same wine?" with the two identities
side by side and any bottling difference spelled out: **Same wine — open it**
or **Different wine — add it** (a new draft row with its own id). Still zero
metered calls before the answer.

**Detail screen reports stored enrichment back to the lists (2026-10-01, device
testing):** refreshed critic scores for La Rioja Alta were saved by the backend
but vanished from the list and on reopening the wine. The lists hold their own
copy of each wine and the detail screen opens from it; `WineDetailModel` only
reported list-membership changes. Every successful price/review fetch, retailer
resolve and saved link now calls `onChanged`, so the lists reload (free GETs).

**Identity lessons from device testing, applied (2026-10-01):** La Rioja Alta's
Gran Reserva 904 2015 priced nothing on three refreshes. Its cuvée was stored
as the label subtitle "Selección Especial", every shop sells it as "Gran
Reserva 904", and "no bottling word present → mismatch" rejected all but one
of ~25 listings. Five changes, all in `shared/` so web, iOS and every backend
module agree (rules in `CLAUDE.md` §5):
- descriptors confirm but never reject a bottling (`GENERIC_BOTTLING_WORDS`),
  in `scoreMatch` and `findDuplicate`;
- review queries quote naming words, not the label's whole phrase;
- `identityOf(wine)` replaces four hand-built identities (classification was
  missing from three);
- the live "still listed" check uses the matcher's producer rule
  (`mentionsProducer`) instead of its own copy, which lacked the legal-form
  and spacing fixes. "Sestadisopra" listings were failing it;
- the scan prompt asks for the name a wine is sold under, numbers included.
Replayed on the real listings: 1 of 15 correct listings kept before, 15 of 15
after. With a descriptor-only cuvée, 5 of the producer's other wines (Viña
Ardanza, Alberdi, Arana) also pass. With the cuvée "904", 0 do. A
descriptor-only cuvée can't separate a producer's wines; the data has to name
the wine.

**Bottle format read from the product page on resolve (2026-10-01):** B-21
priced La Rioja Alta 904 2015 at $199.98 as a 750ml. It was a magnum. Its
Google Shopping title carried no size, and that title is the only text a
fallback retailer's listing has at fetch time, so the pack/format exception
(`pack-format.ts`: badge it, keep it out of min/avg/max) never fired. The
page's own `<h1>` says "(1.5L)". When a retailer's link is resolved to its
product page (the "View" tap), the page is now rendered locally (no Serper
credit) and its headline (`<h1>`, `og:title`, `<title>`, never the body,
where size pickers list every format) runs through the same parser
(`pageStatedFormat`). The format can only be upgraded: an already-flagged
listing keeps its flag, and a page that can't be read changes nothing.
Listings already resolved before this change aren't re-checked.

**A scan's background lookups reach the lists (2026-10-04, device testing):**
Collina Dalla Valle 2016 showed nothing after scanning, nothing on reopening,
then scores on refresh that vanished again. Two causes:
- A new wine's price and review lookups take about a minute, because each
  shop's page is rendered and read. Collina was saved four seconds before its
  price landed. Save reloads the lists at that moment, and the results
  arriving later told no one. `ScanFlowModel.onEnrichmentLanded` now reloads
  the lists whenever a lookup lands, even after the modal has closed.
- The detail screen opens from the list's copy, and the price-once guard had
  already counted the scan's lookup. `WineDetailModel.reload()` re-reads the
  wine (a free GET) before anything else runs on open.
The scores vanishing after a refresh was the pre-#39 build still on the
device. Also: two quick taps on one retailer link each resolved it (4
credits); `resolve-retailer-url` is now coalesced like `fetch-price`.

**Cellar list newest first; "Recently added" removed (2026-10-04, developer
decision):** three new bottles read as "not in the cellar". They were there,
as the last three rows. `GET /api/wines` has no `ORDER BY`, so it returns
oldest first, and the list put each new bottle under the widgets and every
older wine, while "Recently added" showed the same three at the top. The
widget is gone, and `CellarDashboardModel.listedWines()` sorts by `date_added`
descending (a readiness filter keeps that order). Both Phase 12 specs are
amended. Discovered and Wishlist are unchanged.

**The wine's own name is never read as a bottle format (2026-10-04):** Franck
Balthazar's Cornas Chaillot 2020 came back with all five listings flagged
"12L" and no price. "Balthazar" is a 12-litre bottle, and the format parser
read the producer's name in every title. CVNE's "Imperial" Rioja would read as
a 6-litre one. `extractPackFormat` and `pageStatedFormat` now take the wine's
producer, cuvée and vineyard and blank those words out before looking for a
format. Numeric sizes ("1.5L", "6 x 750ml") and a real "Balthazar" on another
wine are still read.

**Backend restarts were saving unsaved drafts (2026-10-05):** a Cornas whose
save had failed came back after a restart as saved, but in no list.
`runMigration` re-ran every migration file on every start and relied on
"duplicate column name" errors to make that harmless. 005's backfill `UPDATE
wines SET promoted_at = date_added WHERE promoted_at IS NULL` ran again each
time, turning every open draft into a saved wine stamped with its creation
time. Fixed with a `schema_migrations` table, so each file runs once. A file
whose ADD COLUMN already exists is recorded as applied and the rest of it
skipped, so an existing database doesn't get one last re-run. Checked on a
copy of the real database: the draft stayed a draft, and there were 78 saved
wines before and after. Two rows were affected since 005 shipped, both
tonight: Franck Balthazar Cornas 2020 and Domaine de Villaine Rully 1er Cru
2020.
  Rejected: one `GET` per row on the phone (N+1 over LAN on every tab load),
  and dropping the date from the spec.

**Build status (2026-09-23):** backend changes above are built and tested, awaiting review.
iOS foundation landed on `feature/phase-12-ios-app` — Xcode project (`ios/`),
Swift models mirroring `shared/types.ts`, API client, six-state `LoadState`,
theme tokens (light + dark), the five-tab shell, the Cellar dashboard widgets,
the list screens and a first cut of the compressed card, plus XCTest suites
decoding fixtures exported from the real storage adapter
(`backend/scripts/export-ios-fixtures.ts`). That first slice was written
before Xcode was installed and compiled cleanly once it was.

**Build status (2026-09-24):** Xcode 27 installed; the app builds and runs on
an iPhone 17 Pro simulator (iOS 27) against the real backend and collection,
and the iOS suite passes 43/43. Added since: the scan flow (system camera,
library and manual fallbacks, duplicate check, draft review with the
primary-tier auto-fire, Save/Discard) and manual add behind the Cellar "+".
Running against real data found two bugs no fixture had caught, both fixed —
see the rule below.

**Identity bugs found on the first real iPhone scans (2026-09-30).** Three
scans in one evening exposed three matcher gaps, none of them iOS bugs, all
fixed in `shared/utils/wine-match.ts`. The binding rules are in `CLAUDE.md` §5.
- "La Rioja Alta, **S.A.**": the legal suffix was quoted into every review
  query, so all eleven retailers returned zero results.
- "**Sestadisopra**", the label's one-word styling, never matched "Sesta di
  Sopra" on a shelf.
- That estate's **Rosso** di Montalcino was accepted as its Brunello, because
  "montalcino" alone counted as appellation agreement. That produced a $42.01
  price for a roughly $100 wine.

Re-scored against the real Serper Shopping titles for that wine, the fixed
matcher accepts the three genuine Sesta di Sopra Brunello listings and rejects
the Rosso and three other Montalcino estates. Existing wines recover with
"Refresh anyway", which already clears the negative-probe memory the bad
queries wrote.

**Build status (2026-09-24, later):** PR #34 merged. On
`feature/phase-12-ios-detail` (PR #35):
- The iOS CI job runs on every PR (macos-15, the latest installed Xcode,
  the first available iPhone simulator). It passed on its first run.
- The wine detail screen: Research, Retailers and Reviews disclosure
  groups; metered Fetch/Refresh with the web's "Refresh anyway" two-tap
  pattern; tap-time retailer URL resolution.
- The WSET Evaluate form, with the post-save tag review.
- Swipe and long-press card actions, optimistic with rollback.

The iOS suite passed 59/59 at that point.

**Build status (2026-09-26):** PR #35 merged. On `feature/phase-12-ios-finish`:
- **Fonts.** Domine and Work Sans are bundled: variable TTFs from
  `google/fonts`, SIL OFL, with the licences shipped alongside. They're
  registered through `UIAppFonts`, including on the UIKit nav titles, and a
  test fails if either family stops loading.
- **Price fetch-once rule.** See its own entry below and `CLAUDE.md` §15.
- **Find reviews.** A port of `RetailerLinksSection`, with the guided flow
  adapted for the phone. The web opens the retailer in a new tab and reads
  the clipboard when the tab regains focus. iOS prompts "Allow Paste" on
  every programmatic clipboard read, so that flow would nag on every use.
  Instead, Search opens the retailer in an in-app browser, and **"Use this
  page"** sends the browser's current URL to `confirm-retailer-link`. It is
  enabled only on that retailer's own domain (the web's `hostnameMatches`
  rule) and never on the search URL itself, and it asks for confirmation
  first, because the call is a Puppeteer render plus one GPT-4o extraction.

The iOS suite passes 66/66. **Remaining:** the implementation spec's §13 QA
checklist, walked on a device (Dynamic Type, dark appearance, VoiceOver, a
real scan). This is the testing step the developer holds for themselves.

**Build status (2026-10-05):** PRs #36–#45 merged. The app has been in daily
use on the developer's iPhone against the real collection since 2026-09-30.
Eleven defects found that way are fixed; each has a dated note below. The full
account, including data changed directly and the **open backlog** with the
options already discussed, is in
`docs/sessions/2026-10-05-phase-12-device-testing.md`. Suites: iOS 74, web
128, backend 505. The §13 QA checklist is still the developer's.

**Stored enrichment JSON is older than its types (found 2026-09-24).**
`price_data` and `review_data` are stored as JSON written by whichever phase
last fetched them, so real rows predate fields that later phases added. In the
developer's 52 promoted wines, 46 retailer rows had no `verification` or
`vintage_verdict`, 44 reviews had no `source` or `match`, 21 retailer rows had
no `link_only`, and 13 scores had no `deal`. `shared/types.ts` declares all of
these required. The web copes because JavaScript reads a missing field as
`undefined`; strict Swift decoding failed the whole list. The iOS decoders now
default each missing field to what the web renders for `undefined`, and the
fixture exporter emits a legacy-shaped wine to keep that tested. Any new
client, and any new code that reads these blobs, should make the same
assumption.

**Price fetch-once rule (developer decision, 2026-09-26).** Asked whether
the web `DiscoveryReview`'s long-standing auto-fetch of price on mount should
be tightened to match §15, the developer answered the other way: *"The app
should fetch prices once and then give me the option to refresh. I don't need
a fresh call each time the page is loaded."* So:
- A wine with no stored `price_data` is priced once, automatically, when first
  opened. That covers iOS detail, draft review, manual add and duplicate
  "Open it", plus web `DiscoveryReview` and `WineDetailModal`.
- After that, price changes only on Refresh Price.
- A per-session guard (`PriceOnce.swift` / `priceOnce.ts`) makes "once" hold
  even when a fetch fails.
- Reviews are unchanged.

`CLAUDE.md` §15 carries the binding version with its boundaries and
arithmetic.

A small product call made while building, recorded so it isn't re-derived: on
the Ready-to-drink widget, a wine **past** the end of its window counts under
**Ready now** (it's still the answer to "what should I open tonight"), and the
three counts are **wines, not bottles**, because tapping a segment filters the
list of wines.

**Milestone:** A native iPhone app running on device against the local backend
where the Cellar tab opens on a dashboard showing capacity, ready-to-drink
counts and allocation; at least three wine cards are fully visible in portrait;
the centre button captures a label and produces a populated draft in under 30
seconds; and every list, tag toggle, quantity change, evaluation and enrichment
action available on the web is reachable on the phone.

---

## Phase 12.1 — Field-test UX remediation (web + iOS)

**Status:** Built 2026-10-10 on `feature/phase-12.1-field-test-ux` (backend, web, iOS); PR open. WI-0 (data cleanup) done 2026-10-10 on the developer's go-ahead (seven rows deleted, Viña Tondonia's Discovered tag cleared; backup kept). Session record: `docs/sessions/2026-10-10-phase-12.1.md`. Built **before** Phase 12.2.

**Goal:** Fix the interface and data-flow half of the developer's 2026-10-04 device-test feedback, on **both** frontends. The feedback came from the iOS app but most of it is not iOS-specific; each item names what changes on each surface. The enrichment-accuracy half is Phase 12.2.

**Trigger:** The developer loaded the real cellar through the iOS app and wrote down what felt wrong (~35 notes). They were grouped, checked against `main` @ `2fa7c5c` and the live database, and de-duplicated against the fixes in PRs #36–#46. Items already fixed there are not repeated.

**Decisions fixed (developer, 2026-10-04 / 05):**
- Both frontends; two phases (12.1 UI/data-flow first, 12.2 accuracy second).
- **One primary drinking window, critic windows informational.** The primary window (the developer's own, else the derived one when critics agree) drives list badges and Ready-to-drink counts; per-critic windows are shown on detail only, visibly distinct. **"Check window"** is a list-view-only flag for a wine with no primary window whose critics disagree; setting a window in Edit clears it. The Ready widget gains a fourth segment.
- **Edit screen** for a saved wine (identity, colour, **Your price** — a manual price that wins everywhere, with the automated price becoming informational —, **drinking window**), with a **"Refresh searches now?"** prompt when an identity field changed on a wine that already has data. Declining keeps the data, flagged "may not match".
- **Tasting notes outlive the wine.** Migration 008 makes `tasting_notes.wine_id` nullable and snapshots producer/denomination/vintage/vineyard/cuvée onto each note; deleting a wine no longer 409s on notes.
- **Hard refresh:** two dedicated buttons (Reviews; Price & retailers), replacing the "Refresh anyway" text link, each stating its credit cost. *(Credit figure removed in Phase 12.3 WI-1.)*
- **Preview screen** shows avg/high/low, ratings with the vintage each applies to, nearest retailer (tappable), and further retailers collapsed. Every critic/price state is explicit (looking / found / nothing found / failed) — the block never silently disappears, and "found but not counted" says why.
- **Scan transition:** "Scan successful — pulling details", then the preview as soon as a critic score lands or after 3 s.
- **Every tappable link is underlined.** "Reviews" holding the developer's tasting notes becomes **"My Review"**. Verified/Unverified badges explain themselves (definitions from `VerificationState`).
- **Critic scores are ordered by trusted-reviewer preference, same vintage first** (reverses Phase 11): the first item is the list-card badge; scores are still never blended and all stay visible on detail. The trusted set is config (Burghound, Vinous, Wine Advocate, Decanter, Wine Enthusiast, Wine Spectator, Tim Atkin, Guía Peñín, Gambero Rosso).
- **WI-0 is approved** — the two duplicate wine rows (Balthazar, Rully) are deleted by Claude Code in the first PR, and Viña Tondonia (4 bottles, confirmed) loses its Discovered tag so it sits in the Cellar only.

**Deliverables:** WI-0 one-time cleanup of duplicate wine rows — two pairs plus Taittinger ×4 and one Sestadisopra row (each deletion developer-approved; the last five added 2026-10-10) · WI-1 Edit screen · WI-2 primary/informational windows + Check window + fourth Ready segment (backend-derived `window_status`, one definition) · WI-3 delete + notes independence (migration 008) · WI-4 preview states and contents · WI-5 scan transition · WI-6 Save-to-collection affordances · WI-7 Price & retailers grouping + Hard refresh · WI-8 labels, explanations, link style, colour-display bug · WI-9 preview/saved parity (converge iOS's two enrichment paths) · WI-10 critic score order and the card badge (backend-computed `critic_summary`, trusted set in config).

**Rules carried forward:** metered enrichment stays user-initiated (no new automatic call); critic scores and windows are never blended, and a manual window is never overwritten by an automated run; additive tags; each migration file runs once and 008 is verified on a copy of the real database.

**Supersedes:** the Phase 12 implementation spec §6.4 rule "if it finds nothing, the block disappears rather than showing an empty state mid-task"; and, for the card badge and ordering, the Phase 11 decision not to prioritise sources (see the amended notes at Phase 11, the Phase 12 implementation spec §7.2 and the iOS spec §5.3).

**Milestone:** A wine scanned in the field shows what was found — or plainly that nothing was — within seconds; what the preview shows is exactly what the saved wine shows; a saved wine can be edited, its window set, and deleted without losing its tasting notes; and nothing on either surface asks the developer to guess what a badge, button or missing number means.

---

## Phase 12.2 — Enrichment accuracy and transparency

**Status:** In progress (2026-10-11). PR 1 built on `service/phase-12.2-enrichment-accuracy`: WI-0 `explain-wine`, WI-1 (`excluded`, `headline_basis`, certain packs/cases/magnums counted per 750 ml), WI-3 (headline page read, ≥ 1.75× ratio trigger), the price half of WI-2 (2.5× gap rule, `price_groups`), WI-6 (registrable domains), the tolerant year parse (WI-5) and the plural-name fix (WI-4, Girardin). PR 2 built on `service/phase-12.2-bottling-ladder`: the matcher half of WI-2 (extra and missing modifiers, the T1–T4 review ladder with tier marker and explainer sheet, "Which bottling is yours?" + `POST /:id/choose-bottling` + migration 010 on web and iOS) and WI-5 discovery via the page's own other-vintage links (D12). Developer answers 2026-10-11: cuvée-descriptor seed list confirmed; an omitted vineyard counts as a different bottling; "Refresh with this bottling" deferred; no sheet download. WI-7 spike run 2026-10-11 (6 Serper queries, search only): recommendation **no**, recorded in the session note and the source-evaluation log. WI-8 before/after recorded in the session note (`backend/scripts/snapshot-12-2.ts`). Session record: `docs/sessions/2026-10-11-phase-12.2.md`. Spec: `docs/specs/2026-10-05-phase-12.2-enrichment-accuracy-and-transparency.md`. Built **after** Phase 12.1.

**Goal:** Make price and review enrichment right when it answers and honest when it doesn't, working evidence-first: replay each failing case against stored data for free, find the failing stage, fix it in `shared/` or the owning module, and lock the case in as a regression fixture.

**Trigger:** The 2026-10-04 device test plus a read-only look at the live database (Marcoux Châteauneuf-du-Pape, Vietti Barolo, Girardin Chassagne, Domaine du Pavillon Pommard, Joseph Colin Saint-Aubin, De Villaine Rully, Cavalli Amarone, Cielo d'Ulisse). The developer's stated priority: *the same wine title with an identifier that makes it more special will be common* — the pipeline must tell a plain bottling from a premium one.

**Lessons the evidence supports (verify, then build in):** specificity is asymmetric (a candidate that *adds* a naming word the wine never claimed is evidence of a different bottling); descriptors such as "Vieilles Vignes" mark a separate cuvée in some regions though "Gran Reserva" does not; a bimodal price spread is ambiguity, not an outlier — the Vietti fence appears to have dropped the right price and kept the wrong cluster; a lone listing cannot be outlier-checked and needs a product-page pack/size read; a retailer is a registrable domain, not a host (Flatiron `nyc.` vs `sf.`); silence must be explained.

**Deliverables:** WI-0 `explain-wine` — per-stage, free replay from stored data, plus ground-truth fixtures for every case · WI-1 `price_data.excluded` / `headline_basis` and 750 ml-equivalent pricing for certain packs, cases and magnums (counted, tagged, headline marked estimated) · WI-2 bottling ambiguity (extra and missing names in both directions, a narrow-then-widen escalation for reviews and links, a 2.5× price-gap rule, a "Which bottling is yours?" prompt that re-scores locally with zero Serper calls) · WI-3 pack/size read for headline-driving listings and a ratio fence for ≥3 comparables · WI-4 trace the total-silence cases (Girardin, Cavalli, Cielo d'Ulisse) · WI-5 adjacent-vintage discovery and extraction (Rully; a tolerant year parser for slugs like "2o24") · WI-6 retailer matching by registrable domain for reviews (Flatiron) · WI-7 **spike** on producer technical sheets / PDFs as a facts-only source (Bichot) · WI-8 regression and rollout.

**Rules carried forward:** state the calls-per-wine arithmetic before any change that adds a metered call (WI-2, 3, 6 add none); vintage ranks and labels but never rejects; only a name can reject a bottling; never blend across sources; structured facts only from third-party text; one definition, one place.

**Decisions added 2026-10-10 (developer; spec D8–D14):** modifiers matter in both directions (a plain wine must not pick up a Monvigliero-style page, nor the reverse). Reviews and retailer links stay narrow when at least one trusted same-vintage score comes from an exact-identity page, and widen — labelled, and marked on the card — when not; fixed rules decide, GPT-4o only reports each page's modifier. Price shows no single average when counted per-750 ml prices span ≥ 2.5× (both groups shown, nothing dropped). An expensive listing with no stated size has its page read first, then follows the packs rule (D7 unchanged). Adjacent vintages follow the page's own links (zero Serper). Tier words stay lenient but labelled. "Covalli" (not "Cavalli") is the correct spelling; Cielo d'Ulisse is Podere Le Ripi Brunello 2020 and already has data. The spec's *Interpretations to confirm in review* lists the readings still to be checked.

**Ladder refinement 2026-10-10:** review matching walks four rungs and stops at the first that yields a score — T1 exact wine + vintage + trusted-critic score; T2 exact wine, other vintages nearest first (any score); T3 different bottling, same vintage; T4 different bottling ±1–3 years. ±3 years is the single "similar vintage" rule and the derived drinking window may use pages within it (labelled approximate). The detail card shows the tier with an underlined ⓘ opening an explainer bottom sheet; "Which bottling is yours?" is a banner + bottom sheet (triggers: ≥ 2 modifiers, 2.5× price split, or tier 3) that re-scores locally with zero Serper calls and persists "plain" in a new nullable column.

**Milestone:** Every case from the 2026-10-04 test either returns correct data or states, on screen, the stage that stopped it; a wine whose plain and premium bottlings both appear in the results is flagged and the developer is asked which one is theirs.

---

## Phase 12.3 — Field-test round 2: label and display cleanups

**Status:** Built 2026-10-31 on `feature/phase-12.3-label-cleanups` (web + iOS); PR open. Spec: `docs/specs/2026-10-31-phase-12.3-to-12.5-field-test-round-2.md`. Session record: `docs/sessions/2026-10-31-phase-12.3.md`. Built after 12.2, before 12.4.

**Trigger:** The developer's 2026-10-31 mobile test of 12.1 + 12.2 (round 2). The notes and the developer's same-day decisions are in the spec; 12.3 is the UI half that needs no matching logic, 12.4 the data half, 12.5 the price/critic redesign and copy pass.

**Goal:** Remove noise the developer can infer unaided and fix labels, before touching matching logic.

**Deliverables (built):** WI-1 Hard refresh without credit figures, web and iOS (buttons and the iOS confirmation; `force=true`, the probe-memory clear and the two-tap confirmation unchanged; figures kept for the Edit prompt) · WI-2 "Find reviews" → **"Trusted Retailers"** (each row already read "Search" beside the retailer's name); the "different bottling?" tag loses its "?" · WI-3 critic rows show the year only, never "N yrs earlier/later" (`vintage_delta` stays in the data; price rows never showed a delta) · WI-4 Tier 3a/3b → **3/4** in `shared/types.ts`, the ladder, the bottling-prompt trigger (reason `tier3` → `different_bottling`), web, iOS, tests and docs.

**Finding (WI-4):** the spec's one-time rewrite of stored tier values had nothing to rewrite. The ladder is derived on every read and never stored; the live database held no `3a`/`3b` anywhere (0 of 72 wines; the dismissed-prompt signatures are modifier words). No migration was written. The clients still map the old names (web `ladderOf` → shared `normalizeLadder`; iOS `LadderTier` at decode) because a backend not restarted since the rename still sends them.

**Milestone:** Nothing on the detail card asks the developer to do arithmetic or decode a tier name that isn't in the sequence 1–4.

---

## Phase 12.4 — Field-test round 2: matching, coverage and data fixes

**Status:** In progress (2026-10-31) on `service/phase-12.4-matching-and-data`, draft PR #51. Built: WI-0 replay (six fixtures; one live Shopping query, which Serper billed at 2 credits), WI-1 (±3-year display window, derived `price_window`), WI-2 option (a) (Kermit Lynch and Astor priced from their own pages, `reviewTier: 'none'`; Pass 2 no longer requires a Serper `link`), WI-4 (an answer sticks; URL path words aren't bottlings; derived `bottling_answer`), WI-5 (the 12L rows were stale data from 21 minutes before #44; one Hard refresh fixed them; "N bottles" now reads as a pack), colour as a matching dimension (developer decision), and WI-6 as a dry run only (11 red / 11 white / 11 open; nothing written). Completed 2026-11-01 on `service/phase-12.4-remaining`: WI-3 (one retailer order, `price_window.order`), WI-7 (traced: the iOS client's 30 s timeout gave up on lookups that then finished and stored, so "nothing found" read as "failed"; fixed with a 240 s enrichment timeout, a re-read before saying "failed", and a derived `enrichment_outcome`), the WI-6 write path (migration 011 `wine_color_source`, `--apply` from a reviewed file, Sourced marker; not yet applied to the developer's database), and a fix found on the way: fetch-price was dropping every Phase 12.2 aggregate field on save. Live check 2026-10-31: the 2019 La Crau headline now comes from 2019 listings, Kermit Lynch reads $105, 2019, sold out, and Littorai at Astor is correctly left unpriced. Session record: `docs/sessions/2026-10-31-phase-12.4.md`. Spec: `docs/specs/2026-10-31-phase-12.3-to-12.5-field-test-round-2.md`.

**Goal:** Fix what the 2026-10-31 notes show to be wrong or missing in the data. **Deliverables:** WI-0 replay the six cases as red fixtures · WI-1 one ±3-year display window (`SIMILAR_VINTAGE_YEARS`) for critic rows, price listings, the retailer list and the ladder, display only · WI-2 why Kermit Lynch and Astor are missing (price/link retailers only, `reviewTier: 'none'`; find the dropping stage before building; option (a) organic discovery or (b) Search link only, developer to choose) · WI-3 one retailer comparator (nearest, preferred A–Z, others A–Z) · WI-4 a bottling answer that sticks · WI-5 1.5L shown as 12L · WI-6 wine colour for imported wines (decision pending; dry run first) · WI-7 an explicit `outcome` (`found` / `none_found` / `none_counted` / `failed`).

---

## Phase 12.5 — Field-test round 2: price and critic redesign, copy pass

**Status:** In progress (2026-11-01) on `feature/phase-12.5-price-critic-redesign`. Built: WI-1 (backend `price_state`, one line per state on both clients), WI-2 (priced rows only; search links under Trusted Retailers), WI-3 (every critic score, one compact line each, short tier header, one-sentence sheet — checked on the iPhone 17 Pro simulator against the real data), WI-4 (Exact match). WI-5 steps 1–2 done: `docs/specs/2026-11-01-phase-12.5-copy-audit.md` (44 proposals) and the full 714-string CSV — the developer accepted all 44 on 2026-11-01 and they are applied on web and iOS (WI-5 complete). Session record: `docs/sessions/2026-11-01-phase-12.5.md`. Spec as above. Web + iOS.

**Goal:** Make the price and critic blocks readable at a glance on a phone, and cut the app's copy to what a reader needs. **Deliverables:** WI-1 backend `price_state` (eight states, one line each) · WI-2 Trusted Retailers is the only home for search links · WI-3 critic declutter (one compact line per score, every score visible, no collapse) · WI-4 "Exact match" badge (Tier 1 header, exact-identity same-vintage retailer rows) · WI-5 copy audit (extract → propose → developer vetoes → change) · WI-6 docs.

---

## Phase 13 — Production deployment and distribution

**Status:** Spec approved 2026-11-01 (`docs/specs/2026-10-10-phase-13-production-deployment.md`, v2). **In progress** — WI-1, WI-2 and WI-3 built 2026-11-01 on `feature/phase-13-production-deployment` (WI-3 moved ahead of WI-5 by developer decision, so the staging app is never open); **WI-5 (the deployment gate) passed 2026-11-01; production size `performance-4x` chosen 2026-11-02** (below); WI-4 is next. **Decisions 2026-11-03** (spec D10–D14): production app `malolactic-conversion` (reserved on Fly); cold start accepted and idle stop kept; hourly metered limit 100; WI-6 deploys only on app-code changes; the one-time data upload moves to **Phase 13.1**. Still open: WI-9's promotion step (tag or click). **Moved 2026-12-18:** WI-9 step 2 (the Household group and promotion), WI-10 and the household half of the milestone are now **Phase 13.2**. **WI-4 backup method decided the same day: Litestream to R2 (D15)**; built on `service/phase-13-wi4-litestream` (below). **WI-6 (deploy on merge) built 2026-11-03** (#59; below). **WI-4 (#60, #61), WI-7 and WI-8 (#63) merged by 2026-11-07.** **WI-9 step 1 done 2026-11-07:** the developer's iPhone runs TestFlight build **0.1 (2)** against production with its own key (details below). Was: **Next: WI-9, the developer's phone first** (spec D16, 2026-11-07): workflow A to the Developer TestFlight group, with Xcode Cloud setting the build number (the project is fixed at 1). Workflow B, the Household group and the promotion method (tag or click) wait for WI-10. WI-0 prerequisites are partly done — see the spec.

**Open follow-ups (optional; in no work item yet, recorded 2026-11-07):**
- The web app still says "Is the backend running?" in four files (`App.tsx`, `EvaluateForm.tsx`, `LabelScanFlow.tsx`, `AddWineForm.tsx`); the iPhone Release build says "Check your connection." since #63.
- One shared Chromium (draft PR #58) measured slightly slower on the laptop; it should be measured on a Fly machine before deciding.
- The Woodland Hills render timeouts disappeared on 4 CPUs (WI-5 size test); nothing left to fix unless they come back.

**Built so far (2026-11-01):**
- **WI-1 — backend production readiness.** `npm run build -w backend` compiles to `backend/dist/` (`tsc` → `tsc-alias` for `@shared/*` → copy `schema.sql` + `migrations/`, failing the build if they are missing, because `migrate.ts` silently skips an absent migrations directory). `backend/app.ts` (`createApp`) split from `server.ts`. Env-driven `PORT`/`HOST`/`WINE_DB_PATH`/`CORS_ORIGINS`/`WEB_DIST_DIR`. `GET /healthz` (no auth, no database). The same process serves `web/dist` with an SPA fallback that never swallows `/api`. `trust proxy` set. SIGTERM/SIGINT drain in-flight requests (`SHUTDOWN_GRACE_MS`, default 55 s), then `closeStorage()` checkpoints the WAL and closes the database. Chromium is still launched per render (already lazy), now behind a process-wide cap, `shared/utils/render-gate.ts` (`RENDER_CONCURRENCY`, uncapped when unset). Previously one price fetch's `Promise.all` could start several browsers at once. Container-safe flags added (`--disable-dev-shm-usage`, `--disable-gpu`). Puppeteer moved to `dependencies`.
- **WI-2 — container and Fly configuration.** Root `Dockerfile` (two stages, Node 22 because Puppeteer 25 needs ≥ 22.12; the runtime stage installs Debian's `chromium` via apt and points Puppeteer at it with `PUPPETEER_EXECUTABLE_PATH`, then proves Puppeteer can launch it before the build succeeds), `.dockerignore` (no `.env`, no `*.db*`), `fly.toml` (`iad`, volume `wine_data` → `/data`, 3 GB, one machine, `auto_stop_machines = "stop"`, `min_machines_running = 0`, `kill_timeout` 60 s above the 55 s drain, `/healthz` check, 1 GB shared CPU, `RENDER_CONCURRENCY = 2`). **First builds (2026-11-01):** the original runtime stage used Puppeteer's downloaded Chrome with `npx puppeteer browsers install chrome --install-deps`. It failed on Fly's builder twice: first because `--install-deps` runs `apt-get satisfy` without `apt-get update`, and again after adding the update, with the underlying error not captured. That approach was replaced by Debian's Chromium, the common pattern for this. The trade-off is that the Chromium version is Debian's (bookworm-security tracks Chrome stable) rather than the exact build Puppeteer pins; the build-time launch check covers the pairing. **Since verified (WI-5):** the image builds on Fly's remote builder, and the build-time launch check passes. Previously not verified: a successful image build, and the spec's open item 3, whether idle-stop works with the volume attached, is checked at first deploy. The draft sweep needs no change: under auto-stop it runs on every wake-up rather than daily, and it is idempotent.
- **WI-3 — authentication and abuse protection** (built before WI-5 by developer decision, 2026-11-01). Every `/api` route requires `Authorization: Bearer <device token>` (`backend/middleware/device-auth.ts`; `DEVICE_TOKENS` = `name:token,…`, constant-time compare, revoke by removing a pair). `/healthz`, CORS preflights and the static web bundle stay open. Production refuses to start without tokens; locally, no tokens = auth off, as before. Per-device limit on the metered routes (`backend/middleware/metered-rate-limit.ts`): label scan, tasting-note create (GPT tags; added to the spec's list), and fetch-price / fetch-reviews / resolve-retailer-url / confirm-retailer-link. 60 an hour (raised to 100 by the developer, 2026-11-03), 200 a day, `429` + `Retry-After`, in memory. Web: `apiFetch` attaches the key from `localStorage`; `AccessKeyGate` asks for it after a 401 and drops a refused key; the Vite dev proxy can add `WINE_ACCESS_KEY` for local-against-cloud. **Checked in the browser** against the compiled server in production mode on localhost, with a test token and an empty database: prompt after the first 401, "not accepted" for a wrong key, app loads with the right one (`/api` 401 → 200). **Not yet:** the iOS app sends no token until WI-7, so phones cannot use a token-protected backend before then. LAN debug use is unaffected.
- **WI-5: deployment test (go/no-go gate), PASSED 2026-11-01.** Staging app `malolactic-conversion-mg` (empty database, staging-only device token).
  - **Idle stop with the volume (spec open item 3): confirmed.** Auto-stopped after about 8 idle minutes, with a clean drain in the log; woke on request in about 3 s of boot. **Cold start: about 4.2 s** wall-clock for the first `/healthz` on `shared-cpu-1x`; acceptability is the developer's call.
  - **Run 1, `shared-cpu-1x`/1 GB: failed.** A trusted-critic score on 2 of 14 wines, against 5 of 14 in the stored laptop baseline (2026-08-15), with at least 4 needed. 30 renders failed against 0 on the laptop, spread over 11 of 12 retailers. Cause: Fly's shared-CPU quota (6.25% of a core per vCPU once a burst balance of at most ~500 s is spent). `/proc/stat` showed 67% steal since boot, so the VM got about 13% of the CPU it asked for, and even example.com took 16–26 s once throttled. Peak memory about 640 MB (Fly dashboard).
  - **Run 2, `performance-1x`/2 GB, plus a fresh same-day laptop run: passed.** Fly 7 of 14 wines with a trusted-critic score, laptop **7 of 14**, the same seven wines (8 of 14 with any score on both). The August baseline was stale: the fresh laptop run shows the same rise in "no relevant match" (17 → 36) as Fly, so that change came from the pipeline, not the cloud. Retailer-level depth is a little lower on Fly: 11 retailer pages gave a score against 14 on the laptop, and 8 renders failed (Woodland Hills 4, Thatcher's 2, Zachys 1, Flatiron 1; 0 on the laptop). Woodland's pages are heavy (11 s seen in a probe) against the 15 s page timeout. K&L and Wine Library served Cloudflare "Just a moment…" challenges to the datacenter IP (spec R1); K&L already blocks the home connection. Run time 5 min 49 s (laptop 3 min). CPU steal about 0.3%. **Peak memory about 0.9 GB of 2 GB** (minimum `MemAvailable` 1.10 GB of 2.02 GB, sampled every 3 s) at `RENDER_CONCURRENCY = 2`. That is more than the throttled run used, because unthrottled work overlaps, and why 1 GB would have been too tight.
  - **Size after run 2: `performance-1x` (dedicated CPU, 2 GB)**, superseded by the size test below.
  - **Metered spend:** two Fly runs plus one laptop run of the 14-wine set, roughly $1.20 of Serper plus some GPT-4o. The spec budgeted one run.
  - **Size test, 2026-11-02** (developer: one CPU's "twice as long" is too long). A second staging app (`wine-wi5-sizes-mg`, since deleted) ran the same 14-wine check on larger dedicated sizes, with the render cap raised to use the extra cores. Same-day laptop: 181 s.

    | Size | Render cap | Time | Per wine | vs laptop | Wines with a trusted score | Retailer pages with a score | Render failures | Peak memory |
    |---|---|---|---|---|---|---|---|---|
    | Laptop (Apple M3, 4P+4E) | uncapped | 181 s | 12.9 s | 1.0× | 7/14 | 14 | 0 | — |
    | performance-1x / 2 GB | 2 | 349 s | 24.9 s | 1.9× | 7/14 | 11 | 8 | ~0.9 GB |
    | performance-2x / 4 GB | 3 | 250 s | 17.9 s | 1.4× | 7/14 | 12 | 3 | ~1.2 GB |
    | performance-4x / 8 GB | 4 | 221 s | 15.8 s | 1.2× | 7/14 | 15 | 0 | ~1.6 GB |

    Returns diminish: the CPUs sat idle for about 45% (2x) and 63% (4x) of the run, so the remaining gap is waiting on Serper, OpenAI and retailer servers, plus each M3 core being about 1.4× faster than a Fly core. An 8-CPU machine would buy little. On 4 CPUs the render failures (Woodland Hills, Thatcher's) disappeared, so they were CPU starvation, not blocking. Prices billed per second: 2x $66/mo-equivalent (docs.fly.io, read 2026-11-01); 4x not listed on the page, presumably $132 by the doubling pattern. **Chosen by the developer, 2026-11-02: `performance-4x` (4 CPUs, 8 GB), `RENDER_CONCURRENCY = 4`**, now in `fly.toml`; spec D5 and §4 revised (an estimated $1–4/mo with idle stop). Spend: two more runs, about $0.80 of Serper plus some GPT-4o.
  - **Follow-up, not blocking:** Woodland Hills render timeouts in the cloud. A longer page timeout for that retailer may recover them; measure before changing it.
- **WI-4: data safety (built 2026-11-03; deployed to production and restore drill passed the same evening).**
  - Litestream v0.5.17 runs in the image (SHA-256 pinned): every change goes to Cloudflare R2 about once a second while the machine is awake, with hourly snapshots and 30 days of history.
  - `docker-entrypoint.sh` restores onto an empty volume, then runs the server under `litestream replicate -exec`. On SIGTERM, Litestream signals the server, waits for its drain (`SHUTDOWN_GRACE_MS` now 50 s), then uploads the last changes.
  - Production refuses to start without the four `LITESTREAM_*` secrets (`LITESTREAM_DISABLED=true` for staging).
  - `db/migrate.ts` copies a database holding wines to `<db>.pre-migrate-<timestamp>` before any pending migration (spec R6), with tests.
  - The data upload moved to Phase 13.1, whose import step now runs in the entrypoint before Litestream.
  - **Production deployed** from this branch: `malolactic-conversion`, `performance-4x`/8 GB, idle stop on. A volume and seven secrets: the four `LITESTREAM_*` set by the developer, the two API keys, and a **temporary drill token** (`wi4-drill`, held only by the session) as `DEVICE_TOKENS`, until the developer issues the three real device tokens. The image built on Fly's builder (checksum verified, `litestream version` ran). First boot: "no matching backups found", replicating to bucket `malolactic-conversion-backups`, first snapshot complete. Smoke: `/healthz` ok, `401` without a token, `[]` with one.
  - **Restore drill 1, beside the live database: passed.** A test wine and `cellar_capacity` 123 were written through the API. `litestream restore -o /tmp/drill.db` gave the same counts (1 wine, 0 notes), the same wine and setting, and `integrity_check` = ok.
  - **Restore drill 2, lost volume: passed.** `cellar_capacity` was set to 124 and the machine stopped at once: a clean shutdown (Litestream signalled the server, the server drained and exited 0, Litestream uploaded and shut down, about 5 s in all). Then the machine and its volume were **destroyed**, a fresh volume was created and the app redeployed. On the empty volume the entrypoint restored from R2: the same wine (same id) and capacity **124**, so the change written just before shutdown survived. Litestream logs nothing for a successful restore; the absence of "no matching backups found" is the sign.
  - Test data removed afterwards; production is empty, awaiting Phase 13.1. Spec acceptance criterion 5 (a restore performed once, data matched) is met.
- **WI-7 + WI-8: iOS production configuration and version check (2026-11-03).**
  - Debug keeps the LAN setup (`Info-Debug.plist`, the only plist with `NSAllowsLocalNetworking`). Release (`Info.plist`, no App Transport Security exception) has `https://malolactic-conversion.fly.dev` built in, so it can't send cleartext.
  - The device access key lives in the Keychain (this device only), is entered once in the Server screen, and is sent as `Authorization: Bearer`. A 401 drops a refused key and asks again, like the web app.
  - Every request carries `X-App-Build`. The backend's `MIN_IOS_BUILD` check answers `426` to older builds, after the token check and before the metered limit, and the app shows "Update available in TestFlight."
  - Tests: 12 backend, 20 iOS (`ios/WineAppTests/Phase13Tests.swift`). The full iOS suite has 191 tests, 190 passed. The Keychain round-trip skips in unsigned runs (CI) and **passed in a signed run**.
  - **Checked on the simulator** against a throwaway token-protected backend:
    - Debug: a 401 opened the Server screen ("The server needs this phone's access key."); a wrong key gave "That key wasn't accepted."; the right key loaded the cellar, and it survived a relaunch (Keychain).
    - With `MIN_IOS_BUILD` above the app's build: "Update available in TestFlight."
    - Release: opened with `malolactic-conversion.fly.dev` fixed and only the key field, and its built `Info.plist` has no App Transport Security key.
    - **Fixed along the way:** iOS offered "Save Password?" for the key field, which would sync the key to other devices, so it's now marked `.textContentType(.oneTimeCode)`.
  - **Release error copy changed (developer, 2026-11-03):** the 16 iOS error lines read "Couldn't <do it>. Check your connection." in Release (`NetworkHint`); Debug and the web app keep "… Is the backend running?". Recorded at the Phase 12.5 rule and in the copy audit.
  - A side session built most of it and was stopped before committing; the main session reviewed the uncommitted work, moved it onto current `main` and finished it.
- **WI-9 step 1: Xcode Cloud and TestFlight for the developer's phone (2026-11-07).**
  - **Setup:** App Store Connect record "Malolactic Conversion" (`com.mgibson.WineApp`), internal group `Developer`, Xcode Cloud connected to GitHub, and workflow `TestFlight – Developer` (`main` + `ios/` changes → Archive → TestFlight internal → Developer; settings in the runbook).
  - **Build 1 failed** at "Preparing build for App Store Connect". Its logs showed the archive and all three exports had succeeded, but the app had **no icon** (an empty `AppIcon` set), which Apple's upload check rejects. #65 added the icon (the developer's photo, approved for the public repo), the Xcode Cloud manifest and `ITSAppUsesNonExemptEncryption = NO`.
  - **Build 2** was started automatically by #65's merge and reached TestFlight as **0.1 (2)**. Xcode Cloud sets the build number, with no Beta App Review for internal testers.
  - **Production's real device keys** were set (four pairs; `wi4-drill` removed). A first attempt pasted the runbook's `…` placeholders literally, and production refused to start ("token … shorter than 32 characters") until the real set went in: fail-closed working as designed. The runbook now issues the keys with one command that never shows them.
  - **Result:** TestFlight app installed on the developer's iPhone; the key was accepted and the empty production cellar loaded.
  - **GitHub Actions:** the PR check took about 12½ minutes, mostly the iOS job. It's free for this public repo and separate from Xcode Cloud's 25 included hours.
- **WI-6 — backend CI/CD (2026-11-03).** New workflow `.github/workflows/deploy.yml` ("Deploy backend"); `ci.yml` unchanged. It runs on `workflow_run` after CI completes, and acts only on a green CI run for a push to `main`. A `plan` job decides and a `deploy` job runs `flyctl deploy --remote-only --app malolactic-conversion --ha=false --image-label git-<commit>`, then smoke-tests production: `/healthz` returns ok (retried for a minute, so a stopped machine can wake), `/api/wines` without a token is `401`, and with the `SMOKE_DEVICE_TOKEN` secret it is `200` with a JSON list. The response body is never printed (public repo). **Deploys only on app-code changes (D13):** the plan job reads the running release's image label (`fly releases --json`, newest `complete` release) and diffs that commit against the new one over `backend/ shared/ web/ Dockerfile .dockerignore docker-entrypoint.sh litestream.yml fly.toml package.json package-lock.json`. `.dockerignore` was added to D13's list because it changes what goes into the image, and WI-4's `docker-entrypoint.sh` and `litestream.yml` because the image copies them. Comparing with what is live, rather than with the previous commit, means a failed deploy, a run dropped from the queue, a multi-commit push or a rollback is never missed. It deploys when in doubt: no release yet, a release without the label, the commit not in history, or `fly releases` failing. Manual runs (`workflow_dispatch`, `main` only) deploy `main`'s head once CI has passed on it, which is the route for the first deploy. `concurrency: fly-deploy-production` allows one deploy at a time and never cancels a running one. **Safe to merge before WI-4:** without the `FLY_API_TOKEN` secret every run skips with a notice in the run summary. With that secret but no `SMOKE_DEVICE_TOKEN`, the run fails before deploying. The runbook's "Deploy and rollback" section holds the setup (an app-scoped deploy token from `fly tokens create deploy`; a `smoke-test` pair added to `DEVICE_TOKENS`), how to watch a deploy, and rollback (`fly releases --image`, then `fly deploy --image <previous>`). **Checked:** `actionlint` (with shellcheck) passes. The plan script was run locally against a stub `flyctl` for eleven cases: no token, smoke token missing, first deploy, unlabelled release, `releases` failing, same commit, older commit, docs-only change, app change, unknown commit, manual run off `main`. The smoke script was run against the compiled server in production mode with a test token: it passes, and fails visibly on a wrong token and on a dead `/healthz`. **Not yet verified (needs WI-4's production volume and secrets):** a real deploy, and that Fly's release `ImageRef` carries the `git-<commit>` label. If it does not, every CI-green push deploys, which is safe but loses the D13 skip.
- **Also fixed:** `web`'s `build` script ran plain `tsc`, which wrote `.js` files beside every source in `web/src/` and `shared/`; ts-jest then loaded `shared/validation.js` and failed. Now `tsc --noEmit && vite build`. CI's build step runs both production builds and boots the compiled backend (`/healthz`, `/api/wines`, the web page).
- **Verified locally:** the compiled server, installed with production dependencies only, migrates a fresh database (11 migrations), serves the API and web app, resolves Puppeteer, and exits cleanly on SIGTERM with the WAL folded in. With WI-3: backend 795 tests and web 260 tests pass.

> **Renumbering (2026-11-01, developer):** this phase takes number 13. The former Phase 13 (remaining frontend surfaces), 14 (learning) and 15 (open source) are now **14, 15 and 16**. Specs and session notes dated before 2026-11-01 still use the old numbers (13 = remaining frontend surfaces, 14 = learning, 15 = open source). Phases 12.3–12.5 are the 2026-10-31 field-test round 2, so the spec's original "call it 12.3" alternative no longer applied.

**Goal:** Move the app from "backend on the developer's laptop, phone on the same LAN" to a cloud deployment that the developer and his wife use daily from anywhere (Wi-Fi or cellular), with iPhone updates arriving through TestFlight and the backend shipping on merge to `main`.

**Decisions (fixed 2026-10-10, spec §2):**
- One shared cellar; both users on iPhone; no per-person ratings or notes.
- Fly.io container (Ashburn), exactly one machine, SQLite on a Fly volume. One container serves the API and the built web app on the default `*.fly.dev` hostname (no custom domain). Idle auto-stop (scale to zero), starting at 1 GB. Fallbacks if WI-5 fails: Cloud Run + Litestream, or a home machine behind a Cloudflare Tunnel.
- TestFlight internal testers through the paid Apple Developer Program, built by Xcode Cloud. Two groups: Developer (every build) and Household (promoted builds only).
- Security: HTTPS only, per-device bearer tokens (iOS Keychain), rate limits on metered routes, no accounts or passwords.
- Backend auto-deploys on merge to `main` once CI is green; iOS builds on merges that touch `ios/**`; promotion to Household is a git tag (`ios-v*`) or one click.

**WI-5 go/no-go gate — pass rule (confirmed by the developer 2026-11-01):** the cloud finds a trusted-critic score on at least as many of the 14 ground-truth wines as the stored laptop baseline minus one (`validate-reviews-results.json`); peak memory per scan fits the chosen machine size; and cold-start time is acceptable to the developer (no numeric threshold fixed — judged from the measured figure).

**Deliverables (work items):** WI-0 prerequisites · WI-1 backend production readiness · WI-2 container and Fly configuration · WI-3 authentication and abuse protection · WI-4 data safety and migration (backups; one-time upload via `sqlite3 .backup`) · **WI-5 deployment test (gate)** · WI-6 backend CI/CD · WI-7 iOS production configuration · WI-8 version compatibility (`426` with the minimum build) · WI-9 Xcode Cloud and TestFlight · WI-10 household onboarding · WI-11 documentation. Sequence: WI-0 → WI-1, WI-2 → WI-5 → WI-3, WI-4 → WI-6 → WI-7, WI-8, WI-9 → WI-10 → WI-11.

**Constraints amended (applied to `CLAUDE.md` in WI-11):** §15 "no hosted backend or cloud database" is reversed for the backend and its SQLite file (still no Postgres, no separate database service); "no multi-user authentication" stands (a device token identifies a device, not a person); API keys move from `.env` to Fly secrets; Phase 12 D5 "LAN-only" is superseded for Release builds only.

**Rules carried forward:** metered enrichment stays user-initiated and no new automatic metered call is introduced. WI-5 spends a one-time ~280–410 Serper credits (about $0.40) plus a small amount of GPT-4o usage. No secrets, tokens or signing material in version control. Each migration file runs once.

**Out of scope:** custom domain, a staging environment beyond WI-5's test app, push notifications, per-person ratings or notes, Android, public App Store release, the iOS share extension, Cloud Run (fallback only).

**Milestone:** The developer and his wife use the app daily from anywhere; shipping an enhancement is a merge, and consuming it is a TestFlight update. Acceptance criteria are in the spec, §10.

---

## Phase 13.1 — Data cutover: the collection moves to the cloud

**Status:** Spec drafted 2026-11-03 (`docs/specs/2026-11-03-phase-13.1-data-cutover.md`), for developer review. Built after Phase 13's WI-4 and WI-6–WI-9, before WI-10's household switch-over. **WI-1 (pending-import on start) built 2026-11-07** on `feature/phase-13.1-wi1-pending-import`: `backend/db/pending-import.ts`, run from `docker-entrypoint.sh` before Litestream, then `litestream reset` after an import. **WI-2 (runbook "Data cutover") and WI-3 (`backend/scripts/cutover-counts.ts`) built the same day** on the same branch (#67). **Cutover run 2026-11-08** (steps 1–5: 72 wines and 2 tasting notes imported; the R2 restore drill matched row for row) **and step 6 on 2026-11-15** (`All counts match.` through the API; acceptance criterion 1). The record is in the spec under §7. Production is now the live copy; the laptop's `wine.db` is frozen until sign-off. Spot-checks on the phone and web passed 2026-11-15 (step 7). Real scans on the developer's phone worked (step 8; one found the gap fixed in #69). **Signed off by the developer 2026-11-15: Phase 13.1 is done.** The household phone's first scan happens with Phase 13 WI-10.

**Goal:** Move the laptop's `wine.db` to the production app once, at the moment the phones can switch, so the laptop and cloud copies never both take changes.

**Why its own phase (developer, 2026-11-03):** Phase 13 WI-4 included the upload, but the sequence put it before the deploy pipeline and before any phone could reach the cloud. That left two bad choices: keep using the laptop (the copies diverge) or go without the phone app for the gap.

**Deliverables:** WI-1, a pending-import on server start (`<WINE_DB_PATH>.import` is integrity-checked and moved into place, keeping the previous file beside it); WI-2, the cutover steps in the runbook (freeze the laptop → `sqlite3 .backup` copy → upload → restart → compare counts → spot-check → a real scan on each phone); WI-3, a script that compares laptop and production counts.

**Rules carried forward:** no new metered call; the laptop original is kept until the developer signs off; rollback before any cloud write is "keep using the laptop".

**Milestone:** Both phones and the web app use the cloud copy of the full collection; the counts matched at cutover; the laptop backend is retired to development on a copy.


**Field-test fix, 2026-11-15 (step 8):** of the two first cloud scans, one showed no reviews or prices before Save. That Littorai label scanned with no denomination, and the scan path fires nothing on a partial identity, by design. The iOS review screen now fires price and the primary review tier once the missing field is filled in, instead of waiting for Save (CLAUDE.md §15, amended). The web already did this from its scan card's Continue. The two scans also left a likely duplicate (Littorai 2024 with no denomination, and Littorai The Pivot Vineyard, Sonoma Coast 2024), because the first had no denomination for the duplicate check to compare.

---

## Phase 13.2 — Household rollout: the app on her phone

**Status:** Proposed 2026-12-18 (`docs/specs/2026-12-18-phase-13.2-household-rollout.md`), for developer review; not started. Finishes Phase 13 WI-9 step 2 and WI-10. Phases 14 onward keep their numbers.

**Goal:** Her iPhone runs the same TestFlight app against the same production cellar, with her own revocable access key, and gets an update only after the developer has run that exact build himself.

**What exists:** production, her key (`household-iphone`, issued 2026-11-07), per-device rate limits, the Release build with the key in the Keychain, and Xcode Cloud workflow A to the Developer group. **What is missing:** a Household TestFlight group and her App Store Connect user, a promotion method, anything that keeps a promoted build inside TestFlight's 90-day expiry, a list refresh when the app returns to the foreground (two phones, one cellar), and written onboarding.

**Decisions proposed (D1–D7):** promote by adding an already-tested build to Household in App Store Connect, one click (not a tag-triggered second workflow); Household has automatic distribution off; the first promoted build is the one on his phone now; the key is delivered in person by AirDrop, never through a message; one shared cellar, no per-person attribution; lists reload on foreground at most once a minute, free `GET` only.

**Work items:** WI-0 preconditions (her iOS version and Apple ID, her key in the password manager, Apple Developer Program auto-renew) · WI-1 App Store Connect user and Household group · WI-2 foreground refresh (check first, then a small iOS change) · WI-3 promote and onboard (pre-promotion check on his phone, her install, Automatic Updates on) · WI-4 two-phone verification on cellular, including a revocation check with a throwaway token and a paper lost-phone drill · WI-5 keep builds alive (promote at least every 60 days) · WI-6 documentation.

**Cost:** no new metered call. A second person scanning adds about 1,700–2,100 Serper credits a month at the stated usage pattern, about $2 a month (arithmetic in spec §7).

**Milestone:** The developer and his wife both use the app daily from anywhere; shipping an enhancement is a merge, and consuming it is a TestFlight update that he has promoted to her phone with one click.

---

## Phase 14 — Polishing

**Status:** Spec drafted 2026-11-22 (`docs/specs/2026-11-22-phase-14-polishing.md`), for developer review. WI-1 built (see Progress below), the rest not started. **Numbering:** inserted as Phase 14 on 2026-11-22; the former Phases 14, 15 and 16 are now 15, 16 and 17 (the same move as Phase 13's insertion on 2026-11-01). Older specs and session notes keep the numbers current when they were written.

**Goal:** Make the scan's retailer and critic lookups behave as the developer expects: they start by themselves, search every retailer the app knows, show each result the moment it arrives, and always show that they are still working, including after the wine is saved.

**Why (developer field test, 2026-11-22):** after a photo scan the lookups were confusing. Only four primary retailers ran on their own; "Search more retailers" appeared only when none found a score and then ran five stages in a row behind one skeleton, with nothing saved until the end; after Save the detail screen said "Not fetched" while the search was still running; and a tap on "Fetch Reviews" then started a second search. Findings F1–F8 are in the spec.

**Decisions (D1–D8, spec §3):** the click-gated escalation is retired and CLAUDE.md §15 amended (credits are prepaid and plentiful); Stage A searches every renderable configured retailer at once, Stage B (merchant probes and open web) runs automatically only when Stage A leaves no Tier 1 result; results are saved per retailer and read by polling the free `GET`; a running search is shown everywhere the wine appears (scan review, detail, list row); the interstitial stays at most 3 s ("Setting up your review…"); the job survives Fly's idle stop through saved progress, a heartbeat, a SIGTERM that waits for jobs, and one automatic resume; manual add, price-once and Refresh/Hard refresh are unchanged; `?tier=primary` keeps working for old builds.

**Work items:** WI-0 staging spike (concurrency, Stage B yield, idle-stop timing; sets the constants) → WI-1 job state and API → WI-2 pipeline → WI-3 durability → WI-4 iOS → WI-5 price status → WI-6 web parity → WI-7 docs → WI-8 field test.

**Progress:** WI-1 built 2026-11-22 (job state and API: migration 012, `enrichment_job`, the per-wine registry, attach-to-running, cancellation on discard and identity edit; PR open). **WI-2 and WI-3 built 2026-11-22** (the pipeline: every shop at once, saved as each lands, Stage B gated on Tier 1; the durability: heartbeat, SIGTERM wait, interrupted-on-read, resume; `kill_timeout` 120 s). **WI-6 built 2026-11-22** (the web app: the same states and wording as iOS, no tier, no "Search more retailers" anywhere). All of Phase 14's work is built and merged. **WI-0 (staging spike) and WI-8 (field test) were dropped by the developer on 2026-11-22**, who will test through normal use; the constants they would have set (concurrency 6, shutdown 110 s / 120 s) remain unmeasured defaults. **WI-5 built 2026-11-22** (the price lookup as a job: one per wine, joined, cancelled by a discard or an identity edit, shown as "Checking prices…" wherever the wine appears; server and iOS). **WI-4 built 2026-11-22** (the iOS app: a running search is shown everywhere the wine appears, scores arrive under a skeleton, nothing is click-gated, a search outlives its screen and its request).  The work items are otherwise not started. WI-0 (the staging spike) still decides the concurrency constant and whether Stage B earns its cost; WI-1 does not depend on either. Differences from the spec are listed under WI-1 status in the spec.

**Cost:** about 27–32 Serper credits a scan against about 10 (ceiling about 40), 6–19% of the prepaid pack over six months; about one extra render and GPT-4o extraction a wine. Arithmetic in spec §6.

**Milestone:** scan a bottle, watch scores appear one at a time under a skeleton that says how many shops are left, save mid-search and see the same search running on the wine; no "Search more retailers" anywhere.

---

## Phase 15 — Remaining frontend surfaces (web + iOS extras)

**Goal:** Everything the validated data model and scan pipeline still need that
isn't the core mobile app (Phase 12) or already shipped: web parity with what
Phase 12 introduces, an iOS share-sheet extension as its own app target, the
SensorPush environment module, and the allocation-drift view.

**Deliverables:**
- Web app parity with anything Phase 12 introduces (the web app is otherwise
  complete through Phase 11.1)
- iOS share-sheet extension: scan a bottle encountered online by sharing a
  photo or URL from another app. A separate app target with its own
  entitlements — deliberately not part of the Phase 12 main-app build.
- SensorPush environment monitoring module (`backend/modules/environment/`)
- Allocation drift view (target distribution vs. actual) — blocked on a
  target-allocation field that does not exist yet
- **Remove Phase 11.1's 860px sidebar→top-bar mobile collapse** (decided
  2026-09-21, Phase 12 D2): the web app goes desktop-only now that the iOS app
  is the phone experience. This is a deliberate removal of shipped, working
  behavior for product reasons, not a bug fix — verify nothing else (e.g. a
  narrow-window desktop use case) depended on the collapse before deleting it.

**Removed from this phase:**
- The React web frontend, the iOS app, the native camera flow, and the Cellar
  drinking-window flat list all ship in Phase 12.
- The six-hotspot navigation restructure is **closed, not deferred** — it was
  rejected by the developer in Phase 11.1 (the blind pass's six-hotspot split
  didn't match how the app is actually used in practice), and Phase 12's
  five-tab bar is a second independent answer to the same question. Recorded
  under "Open questions affecting phases" as resolved so a future session does
  not re-propose it.

**Notes:**
- This phase's original scope (full web + iOS frontend build, all six
  hotspots) has been distributed elsewhere: the core iOS app and its capture
  surface are Phase 12; the web app itself was substantially completed across
  Phase 10.5 and Phase 11.1 (search, `CellarStats`, quick tag chips, retailer
  link states, warm restyle, sidebar nav) ahead of this phase ever starting.
- Implement from the Phase 10 Claude Design canvas and Phase 11.1's warm
  restyle as visual reference — do not import prototype code.

**Milestone:** Web app has parity with everything Phase 12 introduced. The iOS
share-sheet extension, SensorPush module, and allocation-drift view are live.

---

## Phase 16 — Learning features

**Goal:** Build the compounding knowledge layer. Requires sufficient data in the system to make quizzes and pattern surfaces meaningful.

**Deliverables:**
- Pattern quiz: flashcard-style, producer-to-region associations, label recognition, village tasting note characteristics, good/bad vintage years by region
- Vintage index: year-by-year quality rating per region, visible in cellar and on wine entries
- Advice archive: all captured tips searchable by category, linked to wine entries
- Live-updating wine entries: drinking windows and vintage ratings refreshed as new reviews are published

**Notes:**
- This phase requires a meaningful volume of real data in the system — do not build quizzes against an empty or sparse dataset
- The advice archive depends on conversation capture being implemented (Phase 2); verify that data exists before building the archive UI
- Vintage index's underlying data is `vintage_rating`, extracted per wine in Phase 8 (professional review vintage-character extraction) and accumulated over time — this phase aggregates what Phase 8 has already been collecting, not a new data source. Flagged 2026-07-28 as a personal-reference/edification goal — see "Open questions affecting phases."

**Milestone:** The app actively teaches rather than just stores. Pattern recognition and fluency features are live.

---

## Phase 17 — Open source release

**Goal:** Make the app generic and shareable. Abstract away hardcoded assumptions to support other users with their own API keys and preferences.

**Deliverables:**
- BYOK configuration UI for all API keys and subscription credentials (OpenAI, Serper, SensorPush, plus YouTube if Phase 8.5's PoC is adopted)
- Retailer link configuration: allow additional retailers to be added beyond the four defaults
- LLM provider made configurable — not hardcoded to OpenAI GPT-4o
- Onboarding flow for new users: configure credentials, set cellar capacity, set target allocation
- Documentation: README, setup guide, API key configuration instructions
- Repository made public on GitHub

**Notes:**
- This phase requires revisiting the credential and module interface architecture — making LLM provider configurable is a non-trivial change
- Multi-user authentication remains out of scope — this is still a single-user app, shared as open source for others to self-host
- All hardcoded assumptions (reviewer lists, default allocation targets) must be made configurable before release

**Milestone — Open source release:** App is self-hostable by others. Repository is public. Setup documentation is complete.

---

## Open questions affecting phases

- [ ] Free wine data API: no suitable free API identified for enrichment; GPT-4o label scanning (Phase 3) is the primary enrichment path. Revisit if a reliable free option emerges.
- [ ] GPT-4o Mini evaluation: test against GPT-4o for label scanning after Phase 3 is stable — potential 75% cost reduction for clean labels
- [ ] Serper Shopping coverage: verify Serper returns Shopping results for Burgundy, Barolo, and Rioja wines from the four configured retailers before closing Phase 6
- [ ] K&L NYC store coordinates: confirm whether K&L has a NYC store and update `retailers.config.ts` accordingly; fall back to San Francisco flagship if not
- [x] Puppeteer score extraction coverage: **resolved 2026-07-19 — not deferred to "check coverage," moved to Phase 7.** Confirmed structurally, not just empirically, that no retailer can return an attributed score under the current pricing-URL design (every retailer URL is a search-results page; the extraction prompt is a no-op against those by design). Scoped as its own phase, scheduled ahead of community data, rather than a Phase 6 fix.
- [x] **Serper organic search coverage for review sourcing:** validated 2026-07-24 via a live test against 21 real collection wines — Step 1 (Serper organic search + `site:` filtering) reliably found genuinely correct product pages on roughly half the wines tested, across multiple retailers per wine in several cases. Step 1 is not the bottleneck; the extraction bug diagnosed the same day (see Phase 7's keyword-windowing architecture decision) was.
- [ ] **New 2026-07-24 — `CRITIC_KEYWORDS` maintenance:** the critic/publication lookup table (`backend/modules/reviews/critic-keywords.ts`) is living data, expected to drift as critics change publications (already observed twice during research: William Kelley succeeded Joe Czerwinski as The Wine Advocate's Editor-in-Chief in April 2024; Neal Martin moved Wine Advocate → Vinous in 2022) or as the developer discovers new publications/critics worth tracking. Lower stakes than originally scoped — since the generic score-pattern anchor (see Phase 7 architecture decision) no longer gates capture on this list, a stale or missing entry just means a real publication shows up unnormalized with `known_publication: false` rather than being missed entirely. Revisit periodically; no fixed cadence yet.
- [ ] **New 2026-07-24 — keyword-window hit rate:** the 280,000-character stripped/capped fallback and the window-merging logic in `keyword-window.ts` were designed against three real captured pages (K&L, Zachys, Benchmark). Validate the generic score-pattern anchor against a broader sample of retailers during Phase 7 testing before treating the 280K cap or window sizing as settled — the project's history (K&L search param, Serper Shopping links, the 80K truncation bug itself) is that fixes validated against one or two examples tend to need a second pass once more real sites are exercised. Note (2026-07-26): Sokolin, Acker, Wine Library, and Morrell weren't in `RETAILER_CONFIG` yet at the time this was written — see Phase 6.7's status check — so "broader sample" meant Woodland Hills plus repeat testing on the existing four, not the eight-retailer set this bullet originally implied. **Update 2026-07-29:** `RETAILER_CONFIG` now has all eleven retailers (Phase 7.3) — this validation gap is now wider than originally scoped, not narrower; still open.
- [ ] **New 2026-07-26 — Puppeteer `domcontentloaded` fidelity gap:** `verify-listing.ts`'s `pageShowsNoResults` (and any similar headless-render "does this page show results" check) may be reading a stale/placeholder result count from the initial HTML shell rather than the client-side-resolved page — observed on a Zachys search URL that showed 140+ results at `domcontentloaded` but 0 once the page actually settled. Needs its own investigation (e.g. `waitUntil: 'networkidle0'`, or waiting on a specific DOM signal) — see the note in Phase 6's module structure above. **Still not fixed for `price/verify-listing.ts`.**
  - **Confirmed 2026-07-29 to also affect `reviews/puppeteer-extract.ts`'s single-*product*-page render** (a differently-shaped failure than the count-based one above): re-running the identical `domcontentloaded` render against a real product page (amsterwine.com, not in `RETAILER_CONFIG` — encountered via manual developer testing) 2 times returned a page missing a client-side-rendered description paragraph; re-running it 7 more times all included it — a genuine intermittent race between `domcontentloaded` firing and a client-side data fetch resolving, not a deterministic gap. **Partial mitigation applied in Phase 8:** `renderPageHtml` now waits a fixed `POST_LOAD_SETTLE_MS` (1.5s) after `domcontentloaded` before reading page content — 6/6 in a follow-up test with the fix applied. Deliberately not switched to `networkidle0`/`networkidle2`: validated only against one uncontrolled external site (not one of the 8 configured retailers), and the existing `domcontentloaded` choice was itself deliberate — real retailer sites with persistent analytics/chat connections can prevent network-idle from ever firing, which would turn a slow-but-working render into an outright timeout. The fixed-delay approach doesn't carry that risk. `price/verify-listing.ts`'s count-based check above is a different failure shape (stale count vs. missing content) and was not touched.
- [ ] Burgundy Report integration: ToS explicitly permits reproduction of currently available wine tasting notes for active subscribers with attribution. Evaluate as a future addition after Phase 6.6 is stable.
- [ ] Professional review BYOK (Burghound, Vinous, Wine Advocate): confirmed no API available to individual subscribers. Deferred indefinitely — revisit only if a viable individual-subscriber API becomes available.
- [x] Reddit community-sentiment layer: closed off 2026-07-28. Self-service Data API registration ended under Reddit's Responsible Builder Policy; the unofficial `.json` fallback was itself shut down 2026-05-28; the official commercial tier requires a contract at a four-to-five-figure annual minimum; third-party resellers are unlicensed scraping, inconsistent with the project's own CellarTracker/WineBerserkers principle (`CLAUDE.md` §15). Superseded by Phase 8's professional-review-extraction approach; a YouTube-based alternative is a separate, optional PoC — see Phase 8.5.
- [ ] Drinking-window reasoning/rationale text: considered for Phase 8, tabled 2026-07-28 — less cleanly fact-based than a date range, enum, or boolean; risks drifting into stored prose. Revisit only if a reliably structured (non-prose) capture method is found.
- [ ] Cumulative vintage-quality knowledge base by region: flagged 2026-07-28 as a personal-reference/edification idea — accumulate Phase 8's `vintage_rating` extractions across the collection into a region/year reference the developer can browse. Likely just Phase 16's (Learning features, Phase 15 until 2026-11-22) already-planned Vintage index deliverable, once enough Phase 8 data exists — probably not a separate feature, but noted here so it isn't lost.
