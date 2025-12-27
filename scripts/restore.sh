#!/bin/bash
# PostgreSQL Restore Script for News Scrapers Database
# Usage: ./restore.sh backup_file.sql.gz

set -e

if [ -z "$1" ]; then
    echo "Usage: $0 <backup_file.sql.gz>"
    echo ""
    echo "Available backups:"
    ls -lh /backups/*.sql.gz 2>/dev/null || echo "No backups found in /backups/"
    exit 1
fi

BACKUP_FILE="$1"

if [ ! -f "${BACKUP_FILE}" ]; then
    echo "Error: Backup file not found: ${BACKUP_FILE}"
    exit 1
fi

echo "=========================================="
echo "Starting restore at $(date)"
echo "Backup file: ${BACKUP_FILE}"
echo "=========================================="

# Warning prompt
echo ""
echo "WARNING: This will DROP and recreate all tables!"
echo "All existing data will be LOST!"
echo ""
read -p "Are you sure you want to continue? (yes/no): " confirm

if [ "$confirm" != "yes" ]; then
    echo "Restore cancelled."
    exit 0
fi

echo ""
echo "Restoring database..."

# Decompress and restore
gunzip -c "${BACKUP_FILE}" | PGPASSWORD="${POSTGRES_PASSWORD}" psql \
    -h "${POSTGRES_HOST:-postgres}" \
    -U "${POSTGRES_USER:-scraper}" \
    -d "${POSTGRES_DB:-news_scrapers}" \
    --single-transaction \
    --set ON_ERROR_STOP=on

echo ""
echo "=========================================="
echo "Restore completed at $(date)"
echo "=========================================="
