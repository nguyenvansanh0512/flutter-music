-- Safe when schema/RPCs are missing.
select label,case when ok then 'OK' else 'MISSING / CHECK REQUIRED' end status from (
 select 'overview RPC' label,to_regprocedure('public.admin_catalog_overview()') is not null ok union all
 select 'song page RPC',to_regprocedure('public.admin_song_page(text,integer,text,uuid,uuid,uuid)') is not null union all
 select 'created index',to_regclass('public.songs_admin_created') is not null union all
 select 'overview secure search_path',exists(select 1 from pg_proc where oid=to_regprocedure('public.admin_catalog_overview()') and prosecdef and proconfig @> array['search_path=""']) union all
 select 'song page secure search_path',exists(select 1 from pg_proc where oid=to_regprocedure('public.admin_song_page(text,integer,text,uuid,uuid,uuid)') and prosecdef and proconfig @> array['search_path=""']) union all
 select 'anonymous RPC revoked',not exists(select 1 from information_schema.routine_privileges where routine_schema='public' and routine_name in('admin_catalog_overview','admin_song_page') and grantee in('PUBLIC','anon') and privilege_type='EXECUTE')
) checks;
