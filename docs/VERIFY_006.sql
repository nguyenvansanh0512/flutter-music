-- Read-only; safe even before migration 006. No direct query of missing tables.
with checks(label,ok) as (
 values
 ('playlists table',to_regclass('public.playlists') is not null),
 ('playlist_songs table',to_regclass('public.playlist_songs') is not null),
 ('playlists RLS',coalesce((select relrowsecurity from pg_class where oid=to_regclass('public.playlists')),false)),
 ('playlist_songs RLS',coalesce((select relrowsecurity from pg_class where oid=to_regclass('public.playlist_songs')),false)),
 ('owner guard trigger',exists(select 1 from pg_trigger where tgrelid=to_regclass('public.playlists') and tgname='playlist_owner_guard' and tgenabled='O')),
 ('item revision trigger',exists(select 1 from pg_trigger where tgrelid=to_regclass('public.playlist_songs') and tgname='playlist_items_changed' and tgenabled='O')),
 ('owner restrictive policy',exists(select 1 from pg_policy where polrelid=to_regclass('public.playlists') and polname='playlists_owner_guard' and not polpermissive)),
 ('item restrictive policy',exists(select 1 from pg_policy where polrelid=to_regclass('public.playlist_songs') and polname='playlist_items_owner_guard' and not polpermissive)),
 ('unique song identity',exists(select 1 from pg_constraint where conrelid=to_regclass('public.playlist_songs') and conname='playlist_song_unique' and contype='u')),
 ('deferred unique position',exists(select 1 from pg_constraint where conrelid=to_regclass('public.playlist_songs') and conname='playlist_position_unique' and contype='u' and condeferrable)),
 ('identity check',exists(select 1 from pg_constraint where conrelid=to_regclass('public.playlist_songs') and conname='playlist_song_identity' and contype='c')),
 ('add RPC',to_regprocedure('public.playlist_add_song(uuid,text,text)') is not null),
 ('remove RPC',to_regprocedure('public.playlist_remove_song(uuid,uuid)') is not null),
 ('reorder RPC',to_regprocedure('public.playlist_reorder(uuid,uuid[],bigint)') is not null),
 ('anonymous has no table grants',not exists(select 1 from information_schema.role_table_grants where table_schema='public' and table_name in ('playlists','playlist_songs') and grantee in ('anon','PUBLIC'))),
 ('client has no direct item writes',not exists(select 1 from information_schema.role_table_grants where table_schema='public' and table_name='playlist_songs' and grantee='authenticated' and privilege_type in ('INSERT','UPDATE','DELETE'))),
 ('client cannot write owner',not exists(select 1 from information_schema.role_column_grants where table_schema='public' and table_name='playlists' and column_name='user_id' and grantee='authenticated' and privilege_type in ('INSERT','UPDATE'))),
 ('RPC auth grant and no public grant',
   (select count(*)=3 from pg_proc p where p.oid in (
      to_regprocedure('public.playlist_add_song(uuid,text,text)'),
      to_regprocedure('public.playlist_remove_song(uuid,uuid)'),
      to_regprocedure('public.playlist_reorder(uuid,uuid[],bigint)'))
    and p.prosecdef and p.proconfig @> array['search_path=""']
    and exists(select 1 from aclexplode(p.proacl) a join pg_roles r on r.oid=a.grantee where r.rolname='authenticated' and a.privilege_type='EXECUTE')
    and not exists(select 1 from aclexplode(p.proacl) a left join pg_roles r on r.oid=a.grantee where (a.grantee=0 or r.rolname='anon') and a.privilege_type='EXECUTE')))
)
select label,case when ok then 'OK' else 'MISSING / CHECK REQUIRED' end as status
from checks order by label;
-- OK proves schema/grants presence, not end-to-end cloud isolation for two Users.
