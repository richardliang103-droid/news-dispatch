-- Run in the SQL editor for the morning dispatch project. Read-only.
-- No article, subscriber, policy expression or secret is printed.
BEGIN TRANSACTION READ ONLY;
SET LOCAL statement_timeout = '15s';

-- Table and column grants are distinct from row-level authorization.
-- An effective write grant calls for review, not proof that a write succeeds.
WITH targets(name) AS (VALUES ('news'), ('daily_digest'), ('news_events')),
roles(name) AS (VALUES ('anon'), ('authenticated'))
SELECT t.name AS relation, r.name AS client_role,
       c.oid IS NOT NULL AS relation_exists,
       u.oid IS NOT NULL AS role_exists,
       c.relrowsecurity AS rls_enabled,
       u.rolbypassrls AS bypass_rls,
       has_schema_privilege(u.oid, n.oid, 'USAGE') AS schema_usage,
       has_any_column_privilege(u.oid,c.oid,'SELECT') AS can_read_columns,
       has_any_column_privilege(u.oid,c.oid,'UPDATE') AS update_granted,
       has_any_column_privilege(u.oid,c.oid,'INSERT') AS insert_granted,
       has_table_privilege(u.oid,c.oid,'DELETE') AS delete_granted,
       has_table_privilege(u.oid,c.oid,'TRUNCATE') AS truncate_granted
FROM targets t CROSS JOIN roles r
LEFT JOIN pg_namespace n ON n.nspname='public'
LEFT JOIN pg_class c ON c.relnamespace=n.oid AND c.relname=t.name
LEFT JOIN pg_roles u ON u.rolname=r.name
ORDER BY 1,2;

SELECT tablename, cmd, permissive, roles, count(*) AS policies
FROM pg_policies
WHERE schemaname='public' AND tablename IN ('news','news_events','daily_digest')
GROUP BY tablename,cmd,permissive,roles ORDER BY 1,2;

-- Only these client-facing tables are in scope. No writes or permissions changes.
-- If a required relation is absent the earlier report identifies it.
SELECT source_type, count(*) AS articles,
       max(published::timestamptz) AT TIME ZONE 'Asia/Taipei' AS newest_publication_taipei,
       max(published::timestamptz) < now() - interval '24 hours' AS older_than_24h
FROM public.news WHERE source_type IN ('tech','stock')
GROUP BY source_type ORDER BY source_type;

SELECT max(digest_date) AS newest_digest_date FROM public.daily_digest;

-- Detect possible ingestion timestamps. Confirm their semantics with the writer.
SELECT table_name,column_name,data_type
FROM information_schema.columns
WHERE table_schema='public' AND table_name IN ('news','news_events','daily_digest')
  AND column_name IN ('created_at','fetched_at','inserted_at','ingested_at','synced_at','updated_at')
ORDER BY 1,2;
ROLLBACK;
