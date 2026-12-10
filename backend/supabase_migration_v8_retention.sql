-- ============================================
-- Migration V8: Long-Term Storage Retention
-- Keeps at least 400 completed articles per source AND per category,
-- clears raw original_content once rewritten, and prunes old logs.
-- ============================================

CREATE OR REPLACE FUNCTION public.prune_old_storage()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  deleted_articles int := 0;
  deleted_failed int := 0;
  cleared_raw int := 0;
BEGIN
  UPDATE articles
  SET original_content = NULL
  WHERE rewrite_status = 'completed'
    AND original_content IS NOT NULL;
  GET DIAGNOSTICS cleared_raw = ROW_COUNT;

  WITH ranked AS (
    SELECT
      id,
      COALESCE(published_at, created_at) AS effective_date,
      ROW_NUMBER() OVER (
        PARTITION BY source_id
        ORDER BY published_at DESC NULLS LAST, created_at DESC
      ) AS source_rank,
      ROW_NUMBER() OVER (
        PARTITION BY COALESCE(ai_category, 'General')
        ORDER BY published_at DESC NULLS LAST, created_at DESC
      ) AS category_rank
    FROM articles
    WHERE rewrite_status = 'completed'
  )
  DELETE FROM articles
  WHERE id IN (
    SELECT id
    FROM ranked
    WHERE source_rank > 400
      AND category_rank > 400
      AND effective_date < NOW() - INTERVAL '3 days'
  );
  GET DIAGNOSTICS deleted_articles = ROW_COUNT;

  DELETE FROM articles
  WHERE rewrite_status IN ('failed', 'permanently_failed')
    AND COALESCE(published_at, created_at) < NOW() - INTERVAL '3 days';
  GET DIAGNOSTICS deleted_failed = ROW_COUNT;

  DELETE FROM duplicate_logs WHERE created_at < NOW() - INTERVAL '7 days';
  DELETE FROM system_alerts  WHERE created_at < NOW() - INTERVAL '7 days';
  DELETE FROM cron_runs      WHERE started_at < NOW() - INTERVAL '7 days';

  RETURN jsonb_build_object(
    'cleared_raw', cleared_raw,
    'deleted_articles', deleted_articles,
    'deleted_failed', deleted_failed
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.prune_old_storage() TO anon, authenticated;
