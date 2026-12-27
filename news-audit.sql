-- Run in the Supabase SQL Editor (or psql) for the morning dispatch project.
-- Pure single-SELECT read-only query so Supabase SQL Editor shows every section
-- in one result table instead of hiding earlier statements behind ROLLBACK.
-- No article body, subscriber, policy expression, or secret is printed.
WITH
targets(name) AS (VALUES ('news'), ('daily_digest'), ('news_events')),
roles(name) AS (VALUES ('anon'), ('authenticated')),
grants AS (
  SELECT
    1 AS sort_group,
    'grants' AS section,
    t.name || ':' || r.name AS item,
    jsonb_build_object(
      'relation', t.name,
      'client_role', r.name,
      'relation_exists', c.oid IS NOT NULL,
      'role_exists', u.oid IS NOT NULL,
      'rls_enabled', c.relrowsecurity,
      'bypass_rls', u.rolbypassrls,
      'schema_usage', has_schema_privilege(u.oid, n.oid, 'USAGE'),
      'can_read_columns', has_any_column_privilege(u.oid, c.oid, 'SELECT'),
      'update_granted', has_any_column_privilege(u.oid, c.oid, 'UPDATE'),
      'insert_granted', has_any_column_privilege(u.oid, c.oid, 'INSERT'),
      'delete_granted', has_table_privilege(u.oid, c.oid, 'DELETE'),
      'truncate_granted', has_table_privilege(u.oid, c.oid, 'TRUNCATE')
    ) AS details
  FROM targets t CROSS JOIN roles r
  LEFT JOIN pg_namespace n ON n.nspname = 'public'
  LEFT JOIN pg_class c ON c.relnamespace = n.oid AND c.relname = t.name
  LEFT JOIN pg_roles u ON u.rolname = r.name
),
policies AS (
  SELECT
    2 AS sort_group,
    'policies' AS section,
    tablename || ':' || cmd || ':' || permissive || ':' || array_to_string(roles, ',') AS item,
    jsonb_build_object(
      'tablename', tablename,
      'cmd', cmd,
      'permissive', permissive,
      'roles', roles,
      'policies', count(*)
    ) AS details
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename IN ('news', 'news_events', 'daily_digest')
  GROUP BY tablename, cmd, permissive, roles
),
news_freshness AS (
  SELECT
    3 AS sort_group,
    'news_freshness' AS section,
    source_type AS item,
    jsonb_build_object(
      'source_type', source_type,
      'articles', count(*),
      'newest_publication_taipei', max(parsed_ts) AT TIME ZONE 'Asia/Taipei',
      'older_than_24h', max(parsed_ts) < now() - interval '24 hours',
      'unparseable_published', count(*) FILTER (WHERE published IS NOT NULL AND parsed_ts IS NULL)
    ) AS details
  FROM (
    SELECT
      source_type,
      published,
      CASE
        WHEN published::text ~ '^\d{4}-\d{2}-\d{2}([T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?([Zz]|[+-]\d{2}(:?\d{2})?)?)?$'
        THEN published::timestamptz
      END AS parsed_ts
    FROM public.news
    WHERE source_type IN ('tech', 'stock')
  ) n
  GROUP BY source_type
),
digest_freshness AS (
  SELECT
    4 AS sort_group,
    'digest_freshness' AS section,
    'daily_digest' AS item,
    jsonb_build_object('newest_digest_date', max(digest_date)) AS details
  FROM public.daily_digest
),
ingestion_columns AS (
  SELECT
    5 AS sort_group,
    'ingestion_columns' AS section,
    table_name || '.' || column_name AS item,
    jsonb_build_object(
      'table_name', table_name,
      'column_name', column_name,
      'data_type', data_type
    ) AS details
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name IN ('news', 'news_events', 'daily_digest')
    AND column_name IN ('created_at', 'fetched_at', 'inserted_at', 'ingested_at', 'synced_at', 'updated_at')
)
SELECT section, item, details
FROM (
  SELECT * FROM grants
  UNION ALL SELECT * FROM policies
  UNION ALL SELECT * FROM news_freshness
  UNION ALL SELECT * FROM digest_freshness
  UNION ALL SELECT * FROM ingestion_columns
) report
ORDER BY sort_group, item;
