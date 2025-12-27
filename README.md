# News Scraper Infrastructure

Production-ready PostgreSQL database infrastructure for news scrapers. Designed to support multiple scrapers storing articles in a unified database.

## Features

- **PostgreSQL 16**: Latest stable version with Alpine base image
- **Multi-Scraper Ready**: Unified schema with `source` field for multiple news outlets
- **Migration System**: Version-controlled schema changes
- **Automated Backups**: Daily backups with configurable retention
- **pgAdmin UI**: Optional web interface for database management
- **Performance Tuned**: Optimized PostgreSQL configuration
- **Full-Text Search**: Spanish language support with trigram indexes
- **Health Monitoring**: Comprehensive health check scripts

## Quick Start

```bash
# 1. Initialize environment
make init
# Edit .env and set POSTGRES_PASSWORD

# 2. Start database
make up

# 3. Verify health
make health

# 4. Get connection string for scrapers
make connection-string
```

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    Docker Network                            │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────────┐   │
│  │  PostgreSQL  │  │   pgAdmin    │  │  Backup Service  │   │
│  │   (postgres) │  │  (optional)  │  │   (optional)     │   │
│  │   Port 5432  │  │  Port 5050   │  │   Daily 2 AM     │   │
│  └──────────────┘  └──────────────┘  └──────────────────┘   │
└─────────────────────────────────────────────────────────────┘
                           │
           ┌───────────────┼───────────────┐
           │               │               │
    ┌──────▼──────┐ ┌──────▼──────┐ ┌──────▼──────┐
    │ Alcalor     │ │ La Razón    │ │ El Universal│
    │ Scraper     │ │ Scraper     │ │ Scraper     │
    └─────────────┘ └─────────────┘ └─────────────┘
```

## Directory Structure

```
news-scraper-infra/
├── docker-compose.yml      # Main orchestration file
├── Makefile                # Convenience commands
├── .env.example            # Environment template
├── config/
│   ├── postgresql.conf     # PostgreSQL configuration
│   └── servers.json        # pgAdmin server config
├── init/
│   ├── 00-migrations-table.sql  # Migration tracking
│   ├── 01-extensions.sql        # PostgreSQL extensions
│   ├── 02-schema.sql            # Main schema
│   └── 03-functions.sql         # Utility functions
├── migrations/
│   ├── V001__initial_schema.sql
│   └── V002__add_article_word_count.sql
├── scripts/
│   ├── backup.sh           # Backup script
│   ├── restore.sh          # Restore script
│   ├── migrate.sh          # Migration runner
│   └── health-check.sh     # Health monitoring
└── backups/                # Backup storage
```

## Commands

### Basic Operations

```bash
make up              # Start PostgreSQL
make down            # Stop all services
make logs            # View logs
make ps              # Show running containers
make health          # Run health check
```

### Database Access

```bash
make psql            # Open PostgreSQL shell
make shell           # Open bash in container
make stats           # Show article statistics
```

### Backups

```bash
make backup          # Create backup now
make backup-list     # List available backups
make restore FILE=backups/news_scrapers_20241227.sql.gz
```

### Migrations

```bash
make migrate         # Apply pending migrations
make migrate-status  # Show applied migrations
```

### Admin UI

```bash
make up-admin        # Start with pgAdmin
# Access: http://localhost:5050
# Login: admin@localhost / (from .env)
```

## Database Schema

### Core Tables

#### `articles`
Main table storing all articles from all sources.

| Column | Type | Description |
|--------|------|-------------|
| id | UUID | Primary key |
| source | VARCHAR(50) | News source identifier |
| article_id | VARCHAR(50) | Original article ID |
| url | TEXT | Article URL |
| title | TEXT | Article title |
| subtitle | TEXT | Article subtitle |
| section | VARCHAR(100) | News section |
| author | VARCHAR(255) | Author name |
| location | TEXT | Location/date line |
| publication_date | DATE | Publication date |
| body | TEXT | Plain text content |
| body_html | TEXT | HTML content |
| keywords | TEXT[] | Keywords array |
| scraped_at | TIMESTAMPTZ | When scraped |
| updated_at | TIMESTAMPTZ | Last update |
| word_count | INT | Word count |

**Unique constraint**: `(source, article_id)`

#### `article_images`
Images associated with articles.

| Column | Type | Description |
|--------|------|-------------|
| id | UUID | Primary key |
| article_id | UUID | Foreign key to articles |
| url | TEXT | Image URL |
| caption | TEXT | Image caption |
| position | INT | Display order |

#### `scrape_runs`
Metadata about scraping sessions.

#### `backfill_progress`
Tracks historical backfill progress for resume capability.

#### `schema_migrations`
Tracks applied database migrations.

### Indexes

- Full-text search on `title` and `body` (Spanish)
- Trigram index on `title` for fuzzy search
- B-tree indexes on `source`, `publication_date`, `scraped_at`

### Utility Functions

```sql
-- Get statistics by source
SELECT * FROM get_source_stats();

-- Full-text search
SELECT * FROM search_articles('política veracruz', 'alcalorpolitico', 50);

-- Daily article counts
SELECT * FROM get_daily_counts('alcalorpolitico', 30);
```

## Migrations

### Creating a New Migration

1. Create a file in `migrations/` with format: `V{VERSION}__{description}.sql`
2. Write idempotent SQL (use `IF NOT EXISTS`, `IF EXISTS`)
3. Run `make migrate`

Example:
```sql
-- migrations/V003__add_sentiment_score.sql
ALTER TABLE articles
ADD COLUMN IF NOT EXISTS sentiment_score FLOAT;

CREATE INDEX IF NOT EXISTS idx_articles_sentiment
ON articles(sentiment_score)
WHERE sentiment_score IS NOT NULL;
```

### Migration Best Practices

- Always use `IF NOT EXISTS` / `IF EXISTS` for idempotency
- Never modify existing migrations after deployment
- Test migrations on a copy of production data
- Include rollback comments (but don't auto-rollback)

## Configuration

### Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `POSTGRES_USER` | `scraper` | Database user |
| `POSTGRES_PASSWORD` | **required** | Database password |
| `POSTGRES_DB` | `news_scrapers` | Database name |
| `POSTGRES_PORT` | `5432` | Exposed port |
| `PGADMIN_EMAIL` | `admin@localhost` | pgAdmin login |
| `PGADMIN_PASSWORD` | `admin` | pgAdmin password |
| `BACKUP_RETENTION_DAYS` | `30` | Days to keep backups |

### PostgreSQL Tuning

The `config/postgresql.conf` is tuned for:
- Mix of write-heavy scraping and read queries
- 256MB shared buffers (adjust for available RAM)
- Spanish full-text search by default
- Autovacuum optimized for frequent updates

For production with more RAM, consider:
```
shared_buffers = 1GB
effective_cache_size = 3GB
work_mem = 64MB
```

## Connecting Scrapers

### Connection String

```bash
# Get from make command
make connection-string

# Output:
DATABASE_URL=postgresql://scraper:password@localhost:5432/news_scrapers
```

### From Docker Network

If scrapers run in Docker on the same network:
```
DATABASE_URL=postgresql://scraper:password@news_db:5432/news_scrapers
```

Add to scraper's docker-compose.yml:
```yaml
networks:
  default:
    name: news_scrapers_network
    external: true
```

## Monitoring

### Health Check

```bash
make health
```

Output includes:
- Connection status
- Database size
- Table statistics
- Articles by source
- Recent activity
- Cache performance
- Migration status

### Logs

```bash
# All logs
make logs

# Database only
make logs-db

# Query slow queries (>1s)
docker compose exec postgres cat /var/lib/postgresql/data/pg_log/postgresql-*.log | grep duration
```

## Backup & Recovery

### Automated Backups

Enable with:
```bash
docker compose --profile backup up -d
```

Runs daily at 2:00 AM, keeps 30 days.

### Manual Backup

```bash
make backup
```

### Restore

```bash
# List backups
make backup-list

# Restore specific backup
make restore FILE=backups/news_scrapers_20241227_020000.sql.gz
```

### Disaster Recovery

1. Stop scrapers
2. `make down`
3. `make up`
4. `make restore FILE=<latest_backup>`
5. `make migrate` (if needed)
6. `make health`
7. Restart scrapers

## Troubleshooting

### Cannot connect to database
```bash
# Check if container is running
make ps

# Check logs
make logs-db

# Verify credentials in .env
cat .env
```

### Slow queries
```bash
# Check cache hit ratio
make health

# If < 90%, increase shared_buffers
```

### Disk space issues
```bash
# Check database size
make health

# Vacuum and analyze
make psql
> VACUUM ANALYZE;

# Cleanup old backups
find backups/ -mtime +30 -delete
```

## License

MIT License
