#!/bin/bash
# Database Health Check Script
# Checks connection, performance, and data statistics

set -e

POSTGRES_HOST="${POSTGRES_HOST:-localhost}"
POSTGRES_PORT="${POSTGRES_PORT:-5432}"
POSTGRES_USER="${POSTGRES_USER:-scraper}"
POSTGRES_DB="${POSTGRES_DB:-news_scrapers}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

ok() { echo -e "${GREEN}[OK]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
fail() { echo -e "${RED}[FAIL]${NC} $1"; }

run_sql() {
    PGPASSWORD="${POSTGRES_PASSWORD}" psql \
        -h "${POSTGRES_HOST}" \
        -p "${POSTGRES_PORT}" \
        -U "${POSTGRES_USER}" \
        -d "${POSTGRES_DB}" \
        -t -A \
        -c "$1" 2>/dev/null
}

echo "=========================================="
echo "Database Health Check"
echo "=========================================="
echo "Host: ${POSTGRES_HOST}:${POSTGRES_PORT}"
echo "Database: ${POSTGRES_DB}"
echo ""

# 1. Connection check
echo "1. Connection..."
if PGPASSWORD="${POSTGRES_PASSWORD}" pg_isready -h "${POSTGRES_HOST}" -p "${POSTGRES_PORT}" -U "${POSTGRES_USER}" -d "${POSTGRES_DB}" > /dev/null 2>&1; then
    ok "Database is accepting connections"
else
    fail "Cannot connect to database"
    exit 1
fi

# 2. Database size
echo ""
echo "2. Database Size..."
db_size=$(run_sql "SELECT pg_size_pretty(pg_database_size('${POSTGRES_DB}'))")
ok "Database size: ${db_size}"

# 3. Table statistics
echo ""
echo "3. Table Statistics..."
article_count=$(run_sql "SELECT COUNT(*) FROM articles")
image_count=$(run_sql "SELECT COUNT(*) FROM article_images")
run_count=$(run_sql "SELECT COUNT(*) FROM scrape_runs")
ok "Articles: ${article_count}"
ok "Images: ${image_count}"
ok "Scrape runs: ${run_count}"

# 4. Source breakdown
echo ""
echo "4. Articles by Source..."
run_sql "SELECT source, COUNT(*) as count FROM articles GROUP BY source ORDER BY count DESC"

# 5. Recent activity
echo ""
echo "5. Recent Scraping Activity (last 7 days)..."
recent=$(run_sql "SELECT COUNT(*) FROM articles WHERE scraped_at >= NOW() - INTERVAL '7 days'")
ok "Articles scraped in last 7 days: ${recent}"

# 6. Connection count
echo ""
echo "6. Active Connections..."
connections=$(run_sql "SELECT COUNT(*) FROM pg_stat_activity WHERE datname = '${POSTGRES_DB}'")
max_connections=$(run_sql "SHOW max_connections")
ok "Active: ${connections} / Max: ${max_connections}"

# 7. Cache hit ratio
echo ""
echo "7. Cache Performance..."
cache_ratio=$(run_sql "SELECT ROUND(100.0 * SUM(heap_blks_hit) / NULLIF(SUM(heap_blks_hit) + SUM(heap_blks_read), 0), 2) FROM pg_statio_user_tables")
if [ -n "$cache_ratio" ] && [ "$cache_ratio" != "" ]; then
    if (( $(echo "$cache_ratio > 90" | bc -l) )); then
        ok "Cache hit ratio: ${cache_ratio}%"
    else
        warn "Cache hit ratio: ${cache_ratio}% (consider increasing shared_buffers)"
    fi
else
    ok "No cache data yet (new database)"
fi

# 8. Pending migrations
echo ""
echo "8. Schema Migrations..."
if run_sql "SELECT 1 FROM schema_migrations LIMIT 1" > /dev/null 2>&1; then
    migration_count=$(run_sql "SELECT COUNT(*) FROM schema_migrations")
    latest=$(run_sql "SELECT version || ' (' || name || ')' FROM schema_migrations ORDER BY applied_at DESC LIMIT 1")
    ok "Applied migrations: ${migration_count}"
    ok "Latest: ${latest}"
else
    warn "Migration tracking table not found"
fi

# 9. Disk usage by table
echo ""
echo "9. Table Sizes..."
run_sql "SELECT relname as table, pg_size_pretty(pg_total_relation_size(relid)) as size FROM pg_catalog.pg_statio_user_tables ORDER BY pg_total_relation_size(relid) DESC LIMIT 5"

echo ""
echo "=========================================="
echo "Health check completed at $(date)"
echo "=========================================="
