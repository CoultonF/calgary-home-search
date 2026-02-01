# PRD: Realtor.ca Scraper Adapter

## Goal
Flesh out the `RealtorCa` scraper adapter to fetch active Calgary listings from Realtor.ca's internal JSON API and upsert them into the listings table.

## Background
- The `Scraper` behaviour and `RealtorCa` stub already exist at `lib/calgary_home_search/scrapers/realtor_ca.ex`
- Realtor.ca exposes an unauthenticated POST API at `https://api2.realtor.ca/Listing.svc/PropertySearch_Post`
- No sign-in required — just POST with form-encoded search parameters
- The `ScrapeListings` Oban worker already calls the adapter on a 6-hour cron

## API Details
- **Endpoint:** `POST https://api2.realtor.ca/Listing.svc/PropertySearch_Post`
- **Content-Type:** `application/x-www-form-urlencoded`
- **Key parameters:**
  - `CultureId=1` (English)
  - `ApplicationId=1`
  - `PropertySearchTypeId=1` (residential)
  - `TransactionTypeId=2` (for sale)
  - `LatitudeMin=50.84` / `LatitudeMax=51.21` / `LongitudeMin=-114.32` / `LongitudeMax=-113.86` (Calgary bounding box)
  - `PriceMin` / `PriceMax` (optional filters)
  - `BedRange=0-0` (any) or specific
  - `BathRange=0-0` (any) or specific
  - `CurrentPage=1`
  - `RecordsPerPage=50`
- **Response:** JSON with `Results` array containing listing objects

## Tasks
1. Implement `fetch_listings/1` — POST to the API with Calgary bounding box, paginate through all results
2. Implement `parse_listing/1` — map Realtor.ca JSON fields to our Listing schema fields (address, price, bedrooms, bathrooms, sqft, lat, lng, listing_url)
3. Add upsert logic — match on `listing_url` to avoid duplicates, update price/status on re-scrape
4. Handle pagination — the API returns `CurrentPage` and `TotalPages`, loop until done
5. Add rate limiting — minimum 2-second delay between page requests to avoid being blocked
6. Add user-agent header to mimic a browser
7. Update the `ScrapeListings` worker to call `RealtorCa.fetch_listings/1` and bulk-insert results
8. Write tests with mocked HTTP responses

## Acceptance Criteria
- Running `ScrapeListings` populates the listings table with real Calgary listings
- Re-running does not create duplicates (upserts on listing_url)
- Prices, coordinates, and bedroom/bathroom counts are parsed correctly
- Rate limiting prevents API blocks
