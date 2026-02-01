# PRD: HouseSigma Scraper Adapter

## Goal
Implement the `HouseSigma` scraper adapter to fetch Calgary listings from HouseSigma, which requires authentication.

## Background
- Stub exists at `lib/calgary_home_search/scrapers/house_sigma.ex`
- HouseSigma requires a free account (email/password sign-up)
- Listing data is behind auth — need to capture and manage session tokens
- HTML parsing via Floki is needed for some data; some endpoints return JSON

## Auth Flow
1. User creates a free HouseSigma account manually
2. Store credentials in `.env` as `HOUSE_SIGMA_EMAIL` and `HOUSE_SIGMA_PASSWORD`
3. Adapter authenticates via their login endpoint, stores session cookie
4. Session cookie is reused across requests until it expires, then re-auth

## Tasks
1. Reverse-engineer the HouseSigma login flow using browser devtools (document endpoints and required headers)
2. Implement session management — login, store cookie, detect expiry, re-login
3. Implement `fetch_listings/1` — search Calgary area with bounding box or city filter
4. Implement `parse_listing/1` — extract fields from HTML (Floki) or JSON response
5. Add env vars to `.env.example`: `HOUSE_SIGMA_EMAIL`, `HOUSE_SIGMA_PASSWORD`
6. Add config to `config/runtime.exs` to read the env vars
7. Add upsert logic matching on `listing_url`, set `listing_source: "house_sigma"`
8. Write tests with mocked HTTP responses

## Acceptance Criteria
- With valid credentials in `.env`, the adapter fetches and parses HouseSigma listings
- Session is reused across multiple requests within a scrape run
- Listings are upserted without duplicates
- If credentials are missing, the worker logs a warning and skips gracefully
