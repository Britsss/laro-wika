-- Run with authorized administrator access against wsyzvaukhyclkjtyjezr.
-- Read-only metadata and counts: never exports student rows or Auth identities.
select current_database() as database_name,
 (select count(*) from auth.users) as auth_identity_count,
 (select coalesce(jsonb_agg(tablename order by tablename),'[]')
    from pg_catalog.pg_tables where schemaname='public') as public_tables;
select table_schema,table_name from information_schema.tables
 where table_schema='supabase_migrations' order by table_name;
-- If schema_migrations exists, inspect its version/name columns separately.
-- Existing records or conflicting lw_* tables require a private isolation review.
