#!/bin/bash
# Database Migration Runner
# Applies pending migrations in order

set -e

MIGRATIONS_DIR="${MIGRATIONS_DIR:-/migrations}"
POSTGRES_HOST="${POSTGRES_HOST:-postgres}"
POSTGRES_PORT="${POSTGRES_PORT:-5432}"
POSTGRES_USER="${POSTGRES_USER:-scraper}"
POSTGRES_DB="${POSTGRES_DB:-news_scrapers}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Run SQL command
run_sql() {
    PGPASSWORD="${POSTGRES_PASSWORD}" psql \
        -h "${POSTGRES_HOST}" \
        -p "${POSTGRES_PORT}" \
        -U "${POSTGRES_USER}" \
        -d "${POSTGRES_DB}" \
        -t -A \
        -c "$1"
}

# Run SQL file
run_sql_file() {
    PGPASSWORD="${POSTGRES_PASSWORD}" psql \
        -h "${POSTGRES_HOST}" \
        -p "${POSTGRES_PORT}" \
        -U "${POSTGRES_USER}" \
        -d "${POSTGRES_DB}" \
        -v ON_ERROR_STOP=1 \
        -f "$1"
}

# Check if migration is applied
is_applied() {
    local version="$1"
    result=$(run_sql "SELECT migration_applied('${version}')")
    [ "$result" = "t" ]
}

# Get checksum of a file
get_checksum() {
    sha256sum "$1" | cut -d' ' -f1
}

echo "=========================================="
echo "Database Migration Runner"
echo "=========================================="
echo "Host: ${POSTGRES_HOST}:${POSTGRES_PORT}"
echo "Database: ${POSTGRES_DB}"
echo "Migrations: ${MIGRATIONS_DIR}"
echo ""

# Wait for database to be ready
log_info "Waiting for database connection..."
until PGPASSWORD="${POSTGRES_PASSWORD}" pg_isready -h "${POSTGRES_HOST}" -p "${POSTGRES_PORT}" -U "${POSTGRES_USER}" -d "${POSTGRES_DB}" > /dev/null 2>&1; do
    sleep 1
done
log_info "Database is ready!"

# Check if migrations directory exists
if [ ! -d "${MIGRATIONS_DIR}" ]; then
    log_warn "Migrations directory not found: ${MIGRATIONS_DIR}"
    exit 0
fi

# Find and sort migration files
MIGRATIONS=$(find "${MIGRATIONS_DIR}" -name "*.sql" -type f | sort)

if [ -z "${MIGRATIONS}" ]; then
    log_info "No migration files found."
    exit 0
fi

# Apply migrations
APPLIED=0
SKIPPED=0

for migration_file in ${MIGRATIONS}; do
    filename=$(basename "${migration_file}")
    # Extract version from filename (e.g., V001__description.sql -> V001)
    version=$(echo "${filename}" | sed 's/__.*//' | sed 's/\.sql$//')
    name=$(echo "${filename}" | sed 's/^V[0-9]*__//' | sed 's/\.sql$//' | sed 's/_/ /g')

    if is_applied "${version}"; then
        log_info "Skipping (already applied): ${filename}"
        ((SKIPPED++))
    else
        log_info "Applying: ${filename}"
        checksum=$(get_checksum "${migration_file}")

        # Begin transaction, apply migration, record it
        if run_sql_file "${migration_file}"; then
            run_sql "SELECT record_migration('${version}', '${name}', '${checksum}')"
            log_info "Successfully applied: ${filename}"
            ((APPLIED++))
        else
            log_error "Failed to apply: ${filename}"
            exit 1
        fi
    fi
done

echo ""
echo "=========================================="
echo "Migration Summary"
echo "=========================================="
echo "Applied: ${APPLIED}"
echo "Skipped: ${SKIPPED}"
echo ""

# Show current migration status
log_info "Current schema version:"
run_sql "SELECT version, name, applied_at FROM schema_migrations ORDER BY applied_at DESC LIMIT 5"
