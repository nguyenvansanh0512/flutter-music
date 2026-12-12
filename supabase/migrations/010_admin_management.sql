-- Owner runs whole file. Read-only RPCs; no private user data or new write grants.
begin;
do $$ begin
 if to_regclass('public.song_genres') is null or to_regclass('public.albums') is null
 or to_regprocedure('public.is_admin()') is null or not exists(select 1 from information_schema.columns
 where table_schema='public' and table_name='Songs' and column_name='created_at') then
 raise exception '010 requires setup and migration 007 (Songs.created_at, catalog, is_admin).'; end if;
end $$;
create index if not exists songs_admin_created on public."Songs"(created_at desc,id);
create or replace function public.admin_catalog_overview() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Admin required' using errcode='42501';end if;
 return jsonb_build_object('songs',(select count(*) from public."Songs"),
 'artists',(select count(*) from public.artists),'albums',(select count(*) from public.albums),
 'genres',(select count(*) from public.genres),
 'added_30_days',(select count(*) from public."Songs" where created_at>=now()-interval '30 days'),
 'distribution',coalesce((select jsonb_agg(to_jsonb(d)) from
 (select g.id,g.name,count(sg.song_id) songs from public.genres g left join public.song_genres sg on sg.genre_id=g.id
 group by g.id,g.name order by count(sg.song_id) desc,g.id limit 12)d),'[]'::jsonb));
end $$;
create or replace function public.admin_song_page(p_term text default '',p_offset integer default 0,
 p_sort text default 'newest',p_artist uuid default null,p_album uuid default null,p_genre uuid default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Admin required' using errcode='42501';end if;
 if p_offset<0 or p_offset>100000 or length(p_term)>120 or p_sort not in('newest','title','release') then
 raise exception 'Invalid admin page' using errcode='22023';end if;
 with page as (select s.*,coalesce((select jsonb_agg(g.name order by g.name) from public.song_genres sg
 join public.genres g on g.id=sg.genre_id where sg.song_id=s.id),'[]'::jsonb) genres
 from public."Songs" s where (p_artist is null or s.artist_id=p_artist) and(p_album is null or s.album_id=p_album)
 and(p_genre is null or exists(select 1 from public.song_genres sg where sg.song_id=s.id and sg.genre_id=p_genre))
 and(p_term='' or strpos(lower(s.title),lower(p_term))>0 or strpos(lower(s.artist),lower(p_term))>0)
 order by case when p_sort='title' then lower(s.title) end,
 case when p_sort='release' then s."releaseDate" end desc nulls last,
 case when p_sort='newest' then s.created_at end desc nulls last,s.id limit 26 offset p_offset),
 numbered as(select to_jsonb(page) r,row_number() over() n from page)
 select jsonb_build_object('rows',coalesce(jsonb_agg(r order by n) filter(where n<=25),'[]'::jsonb),
 'has_more',count(*)>25) into result from numbered;
 return result;
end $$;
revoke all on function public.admin_catalog_overview(),public.admin_song_page(text,integer,text,uuid,uuid,uuid) from public,anon;
grant execute on function public.admin_catalog_overview(),public.admin_song_page(text,integer,text,uuid,uuid,uuid) to authenticated;
notify pgrst,'reload schema';
commit;
