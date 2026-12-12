-- Read-only, safe before 007: no SELECT from a possibly missing relation.
with checks as (
 select 'table '||t label,to_regclass('public.'||t) is not null ok
 from unnest(array['artists','albums','genres','song_genres']) t
 union all select 'RLS '||t,coalesce((select relrowsecurity from pg_class where oid=to_regclass('public.'||t)),false)
 from unnest(array['artists','albums','genres','song_genres']) t
 union all select t||' restrictive '||op,exists(select 1 from pg_policy where polrelid=to_regclass('public.'||t) and polname='catalog_'||op||'_guard' and not polpermissive)
 from unnest(array['artists','albums','genres','song_genres']) t cross join unnest(array['insert','update','delete']) op
 union all select 'Songs.'||c,exists(select 1 from information_schema.columns where table_schema='public' and table_name='Songs' and column_name=c)
 from unnest(array['artist','album','genre','artist_id','album_id','track_number']) c
 union all select 'song_genres primary key',exists(select 1 from pg_constraint where conrelid=to_regclass('public.song_genres') and contype='p')
 union all select 'genre reverse index',to_regclass('public.song_genres_genre') is not null
 union all select 'album FK SET NULL',exists(select 1 from pg_constraint where conrelid=to_regclass('public."Songs"') and confrelid=to_regclass('public.albums') and confdeltype='n')
 union all select 'artist FK SET NULL',exists(select 1 from pg_constraint where conrelid=to_regclass('public."Songs"') and confrelid=to_regclass('public.artists') and confdeltype='n')
 union all select 'deferred album guard',exists(select 1 from pg_trigger where tgrelid=to_regclass('public."Songs"') and tgname='catalog_album_guard' and tgdeferrable and tgenabled='O')
 union all select 'legacy genre bridge',exists(select 1 from pg_trigger where tgrelid=to_regclass('public."Songs"') and tgname='catalog_legacy_genre' and tgenabled='O')
 union all select 'Admin save RPC invoker + grant',exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.catalog_save_song(jsonb,uuid[],uuid)') and not p.prosecdef
 and p.proconfig @> array['search_path=""']
 and exists(select 1 from aclexplode(p.proacl) a join pg_roles r on r.oid=a.grantee where r.rolname='authenticated' and a.privilege_type='EXECUTE')
 and not exists(select 1 from aclexplode(p.proacl) a left join pg_roles r on r.oid=a.grantee where (a.grantee=0 or r.rolname='anon') and a.privilege_type='EXECUTE'))
)
select label,case when ok then 'OK' else 'MISSING / CHECK REQUIRED' end status from checks order by label;
-- 33 checks. This does not prove deployment RLS isolation or data quality.
