# PRD: Geo Layer Sync & Map Display

## Goal
Run the `SyncGeoLayers` worker to populate Calgary open data layers and display them on the map with toggle controls.

## Background
- `SyncGeoLayers` worker is fully implemented and ready to run
- `MapLive` and `MapHook` already support `update_layers` events and toggle controls
- Three layers are configured: Community Boundaries, Parks Pathways, Parks and Bike Map
- Data sources are free Calgary Open Data endpoints (no auth)

## Tasks
1. Run `SyncGeoLayers` manually to verify it fetches and stores GeoJSON correctly
2. Verify `MapLive` loads layers from DB and pushes to the JS hook on mount
3. Test layer toggle controls show/hide layers on the map
4. Style layers appropriately — community boundaries as semi-transparent fill with stroke, pathways as colored lines, parks as green fill
5. Add layer legend to the map panel
6. Consider adding a manual "Refresh Layers" button in the UI for admin use
7. Verify the daily cron schedule works (Oban cron: `0 3 * * *`)

## Acceptance Criteria
- Map displays Calgary community boundaries as polygon overlays
- Parks pathways render as line overlays
- Layer toggles show/hide each layer independently
- GeoJSON data is cached in the DB and not re-fetched on every page load
