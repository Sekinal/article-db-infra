# News Scraper Infrastructure Makefile
# Convenience commands for database management

.PHONY: help up down logs ps health backup restore migrate shell psql clean

# Default environment file
ENV_FILE ?= .env

# Include environment variables if file exists
ifneq (,$(wildcard $(ENV_FILE)))
    include $(ENV_FILE)
    export
endif

help: ## Show this help
	@echo "News Scraper Infrastructure"
	@echo ""
	@echo "Usage: make [target]"
	@echo ""
	@echo "Targets:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

# =============================================================================
# Docker Compose Commands
# =============================================================================

up: ## Start PostgreSQL database
	docker compose up -d postgres
	@echo "Waiting for database to be ready..."
	@sleep 3
	@make health

up-admin: ## Start PostgreSQL + pgAdmin web UI
	docker compose --profile admin up -d
	@echo "pgAdmin available at http://localhost:5050"

up-all: ## Start all services (db + admin + backup)
	docker compose --profile admin --profile backup up -d

down: ## Stop all services
	docker compose --profile admin --profile backup down

down-clean: ## Stop and remove volumes (WARNING: deletes data!)
	@echo "WARNING: This will delete all data!"
	@read -p "Are you sure? (yes/no): " confirm && [ "$$confirm" = "yes" ]
	docker compose --profile admin --profile backup down -v

logs: ## Show logs (follow mode)
	docker compose logs -f

logs-db: ## Show only database logs
	docker compose logs -f postgres

ps: ## Show running containers
	docker compose ps

# =============================================================================
# Database Operations
# =============================================================================

health: ## Run health check
	@docker compose exec postgres sh -c '\
		POSTGRES_HOST=localhost \
		POSTGRES_PASSWORD=$${POSTGRES_PASSWORD} \
		/bin/bash -c "$(cat scripts/health-check.sh)"' 2>/dev/null || \
	./scripts/health-check.sh

psql: ## Open psql shell
	docker compose exec postgres psql -U $${POSTGRES_USER:-scraper} -d $${POSTGRES_DB:-news_scrapers}

shell: ## Open bash shell in postgres container
	docker compose exec postgres /bin/bash

# =============================================================================
# Backup & Restore
# =============================================================================

backup: ## Create database backup
	@mkdir -p backups
	docker compose exec postgres sh -c '\
		POSTGRES_HOST=localhost \
		POSTGRES_PASSWORD=$${POSTGRES_PASSWORD} \
		/backup.sh'

restore: ## Restore from backup (usage: make restore FILE=backups/file.sql.gz)
ifndef FILE
	@echo "Usage: make restore FILE=backups/backup_file.sql.gz"
	@echo ""
	@echo "Available backups:"
	@ls -lh backups/*.sql.gz 2>/dev/null || echo "No backups found"
else
	docker compose exec -T postgres sh -c '\
		POSTGRES_HOST=localhost \
		POSTGRES_PASSWORD=$${POSTGRES_PASSWORD} \
		gunzip -c /backups/$(notdir $(FILE)) | psql -U $${POSTGRES_USER:-scraper} -d $${POSTGRES_DB:-news_scrapers}'
endif

backup-list: ## List available backups
	@ls -lh backups/*.sql.gz 2>/dev/null || echo "No backups found"

# =============================================================================
# Migrations
# =============================================================================

migrate: ## Run pending migrations
	docker compose exec postgres sh -c '\
		POSTGRES_HOST=localhost \
		POSTGRES_PASSWORD=$${POSTGRES_PASSWORD} \
		MIGRATIONS_DIR=/migrations \
		/bin/bash /scripts/migrate.sh'

migrate-status: ## Show migration status
	docker compose exec postgres psql -U $${POSTGRES_USER:-scraper} -d $${POSTGRES_DB:-news_scrapers} \
		-c "SELECT version, name, applied_at FROM schema_migrations ORDER BY applied_at DESC"

# =============================================================================
# Development
# =============================================================================

init: ## Initialize environment file from example
	@if [ ! -f .env ]; then \
		cp .env.example .env; \
		echo "Created .env from .env.example"; \
		echo "Please edit .env and set POSTGRES_PASSWORD"; \
	else \
		echo ".env already exists"; \
	fi

reset: down-clean up migrate ## Reset database (WARNING: deletes data!)

stats: ## Show article statistics
	docker compose exec postgres psql -U $${POSTGRES_USER:-scraper} -d $${POSTGRES_DB:-news_scrapers} \
		-c "SELECT * FROM get_source_stats()"

# =============================================================================
# Connection String
# =============================================================================

connection-string: ## Print connection string for scrapers
	@echo "DATABASE_URL=postgresql://$${POSTGRES_USER:-scraper}:$${POSTGRES_PASSWORD}@localhost:$${POSTGRES_PORT:-5432}/$${POSTGRES_DB:-news_scrapers}"
