-- Utility functions for news scrapers database

-- Function to get article statistics by source
CREATE OR REPLACE FUNCTION get_source_stats()
RETURNS TABLE (
    source VARCHAR(50),
    total_articles BIGINT,
    earliest_date DATE,
    latest_date DATE,
    articles_last_7_days BIGINT,
    articles_last_30_days BIGINT
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        a.source,
        COUNT(*)::BIGINT as total_articles,
        MIN(a.publication_date) as earliest_date,
        MAX(a.publication_date) as latest_date,
        COUNT(*) FILTER (WHERE a.scraped_at >= NOW() - INTERVAL '7 days')::BIGINT as articles_last_7_days,
        COUNT(*) FILTER (WHERE a.scraped_at >= NOW() - INTERVAL '30 days')::BIGINT as articles_last_30_days
    FROM articles a
    GROUP BY a.source
    ORDER BY total_articles DESC;
END;
$$ LANGUAGE plpgsql;

-- Function to search articles with full-text search
CREATE OR REPLACE FUNCTION search_articles(
    search_query TEXT,
    source_filter VARCHAR(50) DEFAULT NULL,
    limit_count INT DEFAULT 100
)
RETURNS TABLE (
    id UUID,
    source VARCHAR(50),
    title TEXT,
    publication_date DATE,
    url TEXT,
    rank REAL
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        a.id,
        a.source,
        a.title,
        a.publication_date,
        a.url,
        ts_rank(to_tsvector('spanish', COALESCE(a.title, '') || ' ' || COALESCE(a.body, '')),
                plainto_tsquery('spanish', search_query)) as rank
    FROM articles a
    WHERE
        to_tsvector('spanish', COALESCE(a.title, '') || ' ' || COALESCE(a.body, ''))
        @@ plainto_tsquery('spanish', search_query)
        AND (source_filter IS NULL OR a.source = source_filter)
    ORDER BY rank DESC
    LIMIT limit_count;
END;
$$ LANGUAGE plpgsql;

-- Function to get daily article counts
CREATE OR REPLACE FUNCTION get_daily_counts(
    source_filter VARCHAR(50) DEFAULT NULL,
    days_back INT DEFAULT 30
)
RETURNS TABLE (
    publication_date DATE,
    article_count BIGINT
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        a.publication_date,
        COUNT(*)::BIGINT as article_count
    FROM articles a
    WHERE
        a.publication_date >= CURRENT_DATE - days_back
        AND (source_filter IS NULL OR a.source = source_filter)
    GROUP BY a.publication_date
    ORDER BY a.publication_date DESC;
END;
$$ LANGUAGE plpgsql;

-- Trigger to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Apply trigger to articles table
DROP TRIGGER IF EXISTS update_articles_updated_at ON articles;
CREATE TRIGGER update_articles_updated_at
    BEFORE UPDATE ON articles
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

-- Grant execute permissions on functions
GRANT EXECUTE ON FUNCTION get_source_stats() TO PUBLIC;
GRANT EXECUTE ON FUNCTION search_articles(TEXT, VARCHAR, INT) TO PUBLIC;
GRANT EXECUTE ON FUNCTION get_daily_counts(VARCHAR, INT) TO PUBLIC;
