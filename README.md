# Calgary Home Search

Personal repository for tracking and researching homes for purchase in the Calgary area.

## Stack

- **Elixir + Phoenix LiveView 1.8** with Tailwind CSS + daisyUI
- **Ecto + PostgreSQL 16**
- **Oban** for background scraping jobs
- **Req + Floki** for HTTP requests and HTML parsing
- **MapLibre GL JS** via LiveView JS hooks
- **Nix flake** for reproducible dev environment

## Development Setup

### With Dev Container (recommended)

Open the project in VS Code and use the "Reopen in Container" command. The dev container uses Nix for all tooling.

### With Nix (local)

```bash
# Enter the dev shell
nix develop

# Install deps and setup database
mix setup

# Start Phoenix server
mix phx.server
```

### Without Nix

Install Elixir 1.18+, Erlang/OTP 27+, Node.js 22+, and PostgreSQL 16.

```bash
mix deps.get
mix ecto.setup
npm install --prefix assets
mix phx.server
```

Visit [`localhost:4000`](http://localhost:4000) for the map view.

## Production

```bash
cp .env.example .env
# Edit .env with your SECRET_KEY_BASE (generate with: mix phx.gen.secret)

docker compose build
docker compose up -d

# Run migrations
docker compose exec app bin/migrate
```

## Routes

| Path | Description |
|------|-------------|
| `/` | Map view (landing page) |
| `/listings` | Listing CRUD |
| `/neighbourhoods` | Neighbourhood CRUD |
| `/health` | Health check (JSON) |
| `/dev/dashboard` | LiveDashboard (dev only) |

## Scraper Architecture

Scraper adapters implement the `CalgaryHomeSearch.Scrapers.Scraper` behaviour:
- `RealtorCa` - Realtor.ca JSON API
- `HouseSigma` - HouseSigma HTML parsing with Floki

Oban workers run on a schedule:
- `ScrapeListings` - every 6 hours
- `SyncGeoLayers` - daily at 3 AM UTC

## Map Layers

GeoJSON data cached from Calgary Open Data:
- Community Boundaries
- Parks Pathways
- Parks and Bike Map
- Listing markers (from app database, clustered)
