# PRD: Production Deployment

## Goal
Get the app running in production via the docker-compose setup on a home server or VPS.

## Tasks
1. Fix the production `Dockerfile` — `mix phx.gen.release --docker` failed due to Docker Hub timeout, need to manually verify the multi-stage build works
2. Build the Docker image locally: `docker compose build`
3. Set up `.env` with production secrets (`mix phx.gen.secret` for SECRET_KEY_BASE)
4. Test `docker compose up` starts app + postgres, runs migrations via `bin/migrate`
5. Verify health check passes: `curl localhost:4000/health`
6. Add a reverse proxy config (Caddy or nginx) for HTTPS with a domain
7. Set `PHX_HOST` to the actual domain
8. Add backup strategy for the PostgreSQL volume
9. Consider adding Watchtower or similar for auto-updating the container on new image pushes

## Acceptance Criteria
- `docker compose up -d` starts the full stack
- App is accessible on port 4000 (or behind reverse proxy on 443)
- Migrations run automatically on deploy
- Database persists across container restarts
