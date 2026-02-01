# PRD: Playwright-Based Listing Scrapers with Full Data Extraction

## Introduction

Replace the current API-based scrapers for HouseSigma and Realtor.ca with Playwright browser-rendered scrapers that can reliably extract full listing data. The existing API approach has hit walls: HouseSigma requires AES-CTR + RSA-OAEP encryption for detail endpoints, and Realtor.ca's Imperva TLS fingerprinting forces a fragile `System.cmd("curl")` workaround. By rendering actual browser pages with Playwright, we bypass both issues entirely.

The scrapers will target a narrowed filter set ($700K-$850K, freehold/townhome/single detached properties) to keep page counts manageable. Data from both sources merges into a single listing record keyed on MLS ID. A new price history table tracks price changes over time. PostGIS point-in-polygon queries auto-assign each listing to its Calgary community boundary neighbourhood.

## Goals

- Reliably scrape full listing details from both HouseSigma and Realtor.ca using Playwright browser rendering
- Capture both active and recently sold (last 6 months) listings within defined filter criteria
- Deduplicate listings across both sources using MLS ID as the primary key
- Store price history to track changes over time
- Auto-assign listings to neighbourhoods using PostGIS point-in-polygon against Calgary community boundary polygons
- Plot all listings on the map with accurate lat/lng coordinates

## User Stories

### US-001: Add Playwright Infrastructure
**Description:** As a developer, I need a Playwright integration layer so that Elixir can drive a headless browser for scraping.

**Acceptance Criteria:**
- [ ] Node.js Playwright package installed (separate from Phoenix assets, e.g. `scripts/playwright/`)
- [ ] Elixir module (`CalgaryHomeSearch.Scrapers.PlaywrightRunner`) that spawns a Node.js process, sends commands via stdin JSON, and reads results from stdout JSON
- [ ] Runner supports: `navigate(url)`, `wait_for_selector(selector)`, `query_selector_all(selector)`, `get_inner_text(selector)`, `get_attribute(selector, attr)`, `evaluate(js_expression)`
- [ ] Runner handles browser launch, page creation, and cleanup on exit
- [ ] Configurable headless mode (headless by default, visible for debugging)
- [ ] Timeouts are configurable with sensible defaults (30s page load, 10s selector wait)
- [ ] Tests pass with a mock runner that returns canned responses

### US-002: Database Schema Changes — MLS ID and New Fields
**Description:** As a developer, I need the listings table to support MLS ID as a unique key and additional detail fields so we can store comprehensive listing data.

**Acceptance Criteria:**
- [ ] Migration adds columns: `mls_id` (string, unique index), `property_type` (string), `year_built` (integer), `lot_size_sqft` (integer), `parking_spaces` (integer), `property_tax` (integer), `days_on_market` (integer), `sold_price` (integer), `sold_date` (date), `original_list_price` (integer)
- [ ] Migration adds unique index on `mls_id` (partial: WHERE mls_id IS NOT NULL)
- [ ] Listing schema and changeset updated to include new fields
- [ ] `upsert_listing/1` changed to use `mls_id` as the conflict target instead of `listing_url`
- [ ] On conflict, all data fields are updated (not just price/status) so the second scraper's data merges in
- [ ] Existing tests updated and passing
- [ ] `mix ecto.migrate` runs without errors

### US-003: Price History Table
**Description:** As a developer, I need a price history table so we can track when listing prices change over time.

**Acceptance Criteria:**
- [ ] New `price_histories` table: `id` (binary_id), `listing_id` (references listings), `price` (integer, not null), `price_type` (string, not null — "list" or "sold"), `recorded_at` (utc_datetime, not null)
- [ ] `PriceHistory` schema with belongs_to listing
- [ ] Listing schema updated with `has_many :price_histories`
- [ ] Function `Listings.record_price_change/3` that inserts a price history entry only if the price differs from the most recent entry of the same type for that listing
- [ ] Index on `[listing_id, price_type, recorded_at]`
- [ ] Migration runs successfully

### US-004: Realtor.ca Playwright Scraper — Search Results
**Description:** As a developer, I need the Realtor.ca scraper to use Playwright to load search results pages with filtered criteria so we can get listings that match our target profile.

**Acceptance Criteria:**
- [ ] Scraper navigates to Realtor.ca Calgary search with filters: price $700K-$850K, property types: freehold, townhome, single detached (excluding apartments, row houses, condos)
- [ ] Handles both "For Sale" (active) and "Recently Sold" (sold in last 6 months) transaction types
- [ ] Paginates through all result pages (clicks next page, waits for content load)
- [ ] Extracts from each search result card: MLS ID, address, price, bedrooms, bathrooms, property type, listing URL
- [ ] Rate limiting: minimum 3-second delay between page navigations
- [ ] Returns list of listing stubs with enough data to identify and link to detail pages
- [ ] Handles cases where search returns 0 results gracefully
- [ ] Tests with mocked Playwright runner responses

### US-005: Realtor.ca Playwright Scraper — Detail Page Extraction
**Description:** As a developer, I need to scrape individual Realtor.ca listing detail pages to get full property data including price history.

**Acceptance Criteria:**
- [ ] For each listing stub from US-004, navigates to the detail page URL
- [ ] Extracts: full address, list price, sold price (if sold), MLS number, bedrooms, bathrooms, sqft, lot size, year built, property tax, parking spaces, days on market, lat/lng coordinates, property type, listing status
- [ ] Extracts price history entries if available on the page (date + price pairs)
- [ ] Rate limiting: minimum 3-second delay between detail page requests
- [ ] If a detail page fails to load, logs warning and skips (does not abort the entire scrape)
- [ ] Merges detail data with search result stub data
- [ ] Tests with mocked Playwright runner responses

### US-006: HouseSigma Playwright Scraper — Search Results
**Description:** As a developer, I need the HouseSigma scraper to use Playwright to load search results with our target filters so we can access listing data that was previously blocked by API encryption.

**Acceptance Criteria:**
- [ ] Scraper logs into HouseSigma using credentials from environment variables (`HOUSE_SIGMA_EMAIL`, `HOUSE_SIGMA_PASSWORD`)
- [ ] Navigates to Calgary search with filters: price $700K-$850K, house types: detached, semi-detached, townhouse, freehold (excluding condos, apartments)
- [ ] Handles both "For Sale" and "Sold" (last 6 months) tabs/filters
- [ ] Paginates through all result pages
- [ ] Extracts from each result: MLS ID, address, price, bedrooms, bathrooms, property type, listing URL
- [ ] Rate limiting: minimum 3-second delay between page navigations
- [ ] If login fails, logs error and returns empty results (does not crash the worker)
- [ ] Tests with mocked Playwright runner responses

### US-007: HouseSigma Playwright Scraper — Detail Page Extraction
**Description:** As a developer, I need to scrape individual HouseSigma listing detail pages for comprehensive property data and price history.

**Acceptance Criteria:**
- [ ] For each listing stub from US-006, navigates to the detail page
- [ ] Extracts: full address, list price, sold price (if applicable), MLS number, bedrooms, bathrooms, sqft, lot size, year built, property tax, parking, days on market, lat/lng, property type, listing status
- [ ] Extracts sold history / price history timeline if available
- [ ] Rate limiting: minimum 3-second delay between detail page requests
- [ ] Handles failed detail page loads gracefully (skip and continue)
- [ ] Session/login state persists across detail page navigations (single browser session per scrape run)
- [ ] Tests with mocked Playwright runner responses

### US-008: Cross-Scraper Merging Logic
**Description:** As a developer, I need the scrape worker to intelligently merge data from both HouseSigma and Realtor.ca into unified listing records keyed on MLS ID.

**Acceptance Criteria:**
- [ ] `ScrapeListings` worker runs both scrapers and collects all parsed listings
- [ ] Listings from both sources are grouped by MLS ID
- [ ] When both sources have data for the same MLS ID, fields are merged with a priority strategy: non-nil values preferred, Realtor.ca lat/lng preferred (official source), most recent price preferred
- [ ] Merged listing is upserted via `mls_id` conflict target
- [ ] Price history entries are recorded for any price changes detected during upsert
- [ ] Listings that previously existed but are no longer found in either scraper are NOT automatically delisted (they may just be outside the current filter window)
- [ ] Worker logs summary: total found per source, merged count, new inserts, updates
- [ ] Tests verify merge behavior with overlapping and non-overlapping listings

### US-009: PostGIS Integration for Neighbourhood Assignment
**Description:** As a developer, I need PostGIS point-in-polygon queries so that each listing is automatically assigned to the correct Calgary community boundary neighbourhood.

**Acceptance Criteria:**
- [ ] PostGIS extension enabled in the database (`CREATE EXTENSION IF NOT EXISTS postgis`)
- [ ] Migration adds `geometry` column to `neighbourhoods` table (type: `geometry(MultiPolygon, 4326)`) for storing community boundary polygons
- [ ] `SyncGeoLayers` worker updated: after syncing community boundaries GeoJSON, also upserts neighbourhood records with their polygon geometry extracted from the GeoJSON features
- [ ] New function `Listings.assign_neighbourhood/1` that takes a listing with lat/lng and runs `ST_Contains` against all neighbourhood geometries to find the match, then updates the listing's `neighbourhood_id`
- [ ] New function `Listings.assign_all_neighbourhoods/0` that batch-assigns all listings with lat/lng but no `neighbourhood_id`
- [ ] `ScrapeListings` worker calls neighbourhood assignment after upserting listings
- [ ] Spatial index on `neighbourhoods.geometry` column
- [ ] Tests with fixture polygon and point data

### US-010: Update Oban Worker Schedule and Configuration
**Description:** As a developer, I need the Oban workers updated so the Playwright-based scrapers run on an appropriate schedule with proper resource configuration.

**Acceptance Criteria:**
- [ ] `ScrapeListings` worker updated to use the new Playwright-based scrapers
- [ ] Worker queue concurrency set to 1 (only one browser scrape at a time to limit memory)
- [ ] Cron schedule adjustable via config (default: every 12 hours — Playwright scrapes are slower)
- [ ] Worker has a configurable timeout (default: 60 minutes) to prevent runaway browser processes
- [ ] On timeout or crash, any spawned Node.js/browser processes are killed
- [ ] Neighbourhood assignment step runs after listing upserts complete
- [ ] Worker handles partial failures (one scraper fails, other still saves)
- [ ] Existing tests updated

## Functional Requirements

- FR-1: Install Playwright via Node.js in a `scripts/playwright/` directory with its own `package.json`
- FR-2: Create an Elixir `PlaywrightRunner` module that communicates with a Node.js Playwright process via JSON over stdin/stdout using Erlang Ports
- FR-3: Add `mls_id` column with unique partial index to listings table; change upsert conflict target from `listing_url` to `mls_id`
- FR-4: Add detail columns to listings: `property_type`, `year_built`, `lot_size_sqft`, `parking_spaces`, `property_tax`, `days_on_market`, `sold_price`, `sold_date`, `original_list_price`
- FR-5: Create `price_histories` table with foreign key to listings, recording price + type + timestamp
- FR-6: Realtor.ca scraper navigates filtered search (price $700K-$850K, freehold/townhome/single detached, Calgary) via Playwright, paginates results, then visits each listing detail page
- FR-7: HouseSigma scraper authenticates via Playwright form fill, navigates filtered search with same criteria, paginates, then visits each listing detail page
- FR-8: Both scrapers extract: MLS ID, address, price, sold price, bedrooms, bathrooms, sqft, lot size, year built, property tax, parking, days on market, lat/lng, property type, status, price history entries
- FR-9: Scraper filters target property types: detached, semi-detached, townhouse, freehold townhome. Excluded: apartment, condo, row house, duplex
- FR-10: Both scrapers handle "active" and "sold in last 6 months" listings
- FR-11: Cross-scraper merge groups listings by MLS ID, prefers non-nil values, and upserts the merged result
- FR-12: Price changes detected during upsert are recorded in `price_histories`
- FR-13: Enable PostGIS extension; add geometry column to neighbourhoods; populate from community boundaries GeoJSON
- FR-14: After listing upsert, run `ST_Contains` point-in-polygon to assign `neighbourhood_id` for listings with lat/lng
- FR-15: Rate limit all page navigations to minimum 3 seconds between requests
- FR-16: Browser processes are cleaned up on worker completion, timeout, or crash

## Non-Goals

- No scraping of listing photos or photo URLs
- No scraping of agent/broker contact information
- No scraping outside the defined filter criteria (we are not trying to get all Calgary listings)
- No real-time or push-based listing updates — this runs on a cron schedule
- No user-facing scraper controls or manual trigger UI
- No scraping of mortgage calculator or affordability data
- No proxy rotation or CAPTCHA solving — if sites block us, we handle it gracefully and retry next cycle
- No mobile app or browser extension companion

## Technical Considerations

### Playwright Integration Architecture
- Playwright runs as a Node.js child process managed by an Elixir Port
- A small Node.js script (`scripts/playwright/scraper.js`) accepts JSON commands on stdin and writes JSON results to stdout
- Each scrape run launches one browser instance with one or two pages (one per scraper, or sequentially)
- Browser is Chromium in headless mode by default
- The Node.js process is killed when the Elixir Port closes (on worker completion or timeout)

### Dependencies to Add
- `scripts/playwright/package.json` with `playwright` dependency
- PostGIS extension for PostgreSQL (already available in most Postgres Docker images)
- `geo_postgis` hex package for Ecto PostGIS type support

### Performance Considerations
- With narrowed filters ($700K-$850K, specific property types), expect ~200-800 listings per source
- At 3s per page navigation, a full scrape of search results + detail pages could take 20-60 minutes
- Worker timeout should be set to 60 minutes minimum
- Only one scrape worker runs at a time (queue concurrency = 1)
- Neighbourhood assignment can be done as a single batch SQL update (efficient)

### Existing Code Impact
- `lib/calgary_home_search/scrapers/house_sigma.ex` — rewritten to use Playwright instead of Req API calls
- `lib/calgary_home_search/scrapers/realtor_ca.ex` — rewritten to use Playwright instead of curl/Req
- `lib/calgary_home_search/scrapers/scraper.ex` — behaviour may need updating if function signatures change
- `lib/calgary_home_search/listings.ex` — `upsert_listing/1` conflict target changes from `listing_url` to `mls_id`
- `lib/calgary_home_search/scrapers/workers/scrape_listings.ex` — updated for merge logic and neighbourhood assignment
- `lib/calgary_home_search/scrapers/workers/sync_geo_layers.ex` — updated to also populate neighbourhood geometry
- `priv/repo/migrations/` — new migrations for schema changes
- `config/config.exs` — Oban schedule and queue config updates

### Data Merging Strategy
When both scrapers return data for the same MLS ID:
1. Address: prefer Realtor.ca (official MLS source)
2. Price: use the most recently scraped value
3. Lat/Lng: prefer Realtor.ca (tends to be more accurate)
4. Sold price/date: use whichever source has it (HouseSigma often has more sold data)
5. All other fields: prefer non-nil, then most recent

## Success Metrics

- Both scrapers successfully complete a full run without crashing
- Listings table populated with 200+ listings with complete data (MLS ID, address, price, lat/lng, bedrooms, bathrooms, sqft, property type)
- Zero duplicate listings (same MLS ID appearing twice)
- 90%+ of listings have lat/lng coordinates populated
- 90%+ of listings with lat/lng are assigned to a neighbourhood
- Price history entries recorded when prices change between scrape runs
- All listings visible on the map with correct pin placement
- Sold listings visible with sold price data

## Open Questions

1. **Playwright browser binaries in production** — How should Chromium be installed in the production Docker container? We may need to add it to the Dockerfile or use a Playwright Docker base image.
2. **Rate limiting sensitivity** — 3 seconds between pages is a starting point. We may need to increase this if either site starts blocking or showing CAPTCHAs. Should we implement exponential backoff?
3. **HouseSigma sold data depth** — HouseSigma shows extensive sold history. Should we limit to 6 months of sold data to match our stated scope, or capture everything available?
4. **Stale listing handling** — If a listing was previously scraped as "active" but no longer appears in results, should we mark it as "delisted" after N consecutive missed scrapes, or leave its status unchanged?
5. **Browser session reuse** — Should we try to reuse a persistent browser session between cron runs (saves login time for HouseSigma) or start fresh each time (simpler, more reliable)?
