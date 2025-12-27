-- V002: Add word count column to articles
-- Example migration showing how to add new columns

-- Add word_count column
ALTER TABLE articles
ADD COLUMN IF NOT EXISTS word_count INT;

-- Populate word count for existing articles
UPDATE articles
SET word_count = array_length(regexp_split_to_array(COALESCE(body, ''), '\s+'), 1)
WHERE word_count IS NULL AND body IS NOT NULL;

-- Add index for querying by word count
CREATE INDEX IF NOT EXISTS idx_articles_word_count ON articles(word_count);

-- Add comment
COMMENT ON COLUMN articles.word_count IS 'Word count of article body';
