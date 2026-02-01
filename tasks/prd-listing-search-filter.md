# PRD: Listing Search & Filtering

## Goal
Add search and filtering to the listings index page and integrate filtered results with the map view.

## Tasks
1. Add filter controls to `ListingLive.Index` — status dropdown, price range (min/max), bedrooms (min), neighbourhood select
2. Update `Listings.list_listings/1` to accept filter params and build dynamic Ecto queries
3. Add a search bar for address text search (ILIKE query)
4. Add sort controls — price asc/desc, newest first
5. Wire map view to show only filtered listings (push filtered results to MapHook)
6. Add URL query params so filtered views are shareable/bookmarkable
7. Write tests for filtered queries

## Acceptance Criteria
- User can filter listings by status, price range, bedrooms, and neighbourhood
- Filters update the listing table and map markers in real-time via LiveView
- Filters persist in the URL as query params
