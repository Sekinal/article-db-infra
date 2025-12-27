-- Migration tracking table
-- This must run first (00-) to enable the migration system

CREATE TABLE IF NOT EXISTS schema_migrations (
    id SERIAL PRIMARY KEY,
    version VARCHAR(255) NOT NULL UNIQUE,
    name VARCHAR(255) NOT NULL,
    applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    checksum VARCHAR(64)
);

COMMENT ON TABLE schema_migrations IS 'Tracks applied database migrations';

-- Function to check if a migration has been applied
CREATE OR REPLACE FUNCTION migration_applied(migration_version VARCHAR(255))
RETURNS BOOLEAN AS $$
BEGIN
    RETURN EXISTS (SELECT 1 FROM schema_migrations WHERE version = migration_version);
END;
$$ LANGUAGE plpgsql;

-- Function to record a migration
CREATE OR REPLACE FUNCTION record_migration(
    migration_version VARCHAR(255),
    migration_name VARCHAR(255),
    migration_checksum VARCHAR(64) DEFAULT NULL
)
RETURNS VOID AS $$
BEGIN
    INSERT INTO schema_migrations (version, name, checksum)
    VALUES (migration_version, migration_name, migration_checksum)
    ON CONFLICT (version) DO NOTHING;
END;
$$ LANGUAGE plpgsql;
