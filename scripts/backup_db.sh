#!/usr/bin/env bash
#
# backup_db.sh — PostgreSQL backup script for Calgary Home Search
#
# Creates a compressed pg_dump of the production database using the
# docker compose postgres container. Backups are stored in ./backups/
# with a timestamped filename and old backups are pruned automatically.
#
# Usage:
#   ./scripts/backup_db.sh                   # manual backup
#
# Cron example (daily at 2 AM):
#   0 2 * * * cd /path/to/calgary-home-search && ./scripts/backup_db.sh >> /var/log/db-backup.log 2>&1
#
# Environment variables (all optional — defaults match docker-compose.yml):
#   BACKUP_DIR          — directory for backups (default: ./backups)
#   BACKUP_RETAIN_DAYS  — days to keep old backups (default: 30)
#   POSTGRES_CONTAINER  — docker compose service name (default: db)
#   POSTGRES_USER       — database user (default: postgres)
#   POSTGRES_DB         — database name (default: calgary_home_search_prod)

set -euo pipefail

BACKUP_DIR="${BACKUP_DIR:-./backups}"
BACKUP_RETAIN_DAYS="${BACKUP_RETAIN_DAYS:-30}"
POSTGRES_CONTAINER="${POSTGRES_CONTAINER:-db}"
POSTGRES_USER="${POSTGRES_USER:-postgres}"
POSTGRES_DB="${POSTGRES_DB:-calgary_home_search_prod}"

TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
BACKUP_FILE="${BACKUP_DIR}/${POSTGRES_DB}_${TIMESTAMP}.sql.gz"

# Ensure backup directory exists
mkdir -p "$BACKUP_DIR"

echo "[$(date --iso-8601=seconds)] Starting backup of ${POSTGRES_DB}..."

# Run pg_dump inside the docker compose postgres container and compress
docker compose exec -T "$POSTGRES_CONTAINER" \
  pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" --no-owner --no-acl \
  | gzip > "$BACKUP_FILE"

# Verify the backup file is non-empty
if [ ! -s "$BACKUP_FILE" ]; then
  echo "[$(date --iso-8601=seconds)] ERROR: Backup file is empty — aborting."
  rm -f "$BACKUP_FILE"
  exit 1
fi

BACKUP_SIZE=$(du -h "$BACKUP_FILE" | cut -f1)
echo "[$(date --iso-8601=seconds)] Backup complete: ${BACKUP_FILE} (${BACKUP_SIZE})"

# Prune backups older than BACKUP_RETAIN_DAYS
PRUNED=$(find "$BACKUP_DIR" -name "${POSTGRES_DB}_*.sql.gz" -type f -mtime +"$BACKUP_RETAIN_DAYS" -print -delete | wc -l)
if [ "$PRUNED" -gt 0 ]; then
  echo "[$(date --iso-8601=seconds)] Pruned ${PRUNED} backup(s) older than ${BACKUP_RETAIN_DAYS} days."
fi

echo "[$(date --iso-8601=seconds)] Done."
