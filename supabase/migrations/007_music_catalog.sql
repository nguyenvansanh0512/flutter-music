-- Owner runs whole file. Keeps legacy text, song UUIDs, Favorites and Playlists.
begin;
do $$ begin
 if to_regclass('public."Songs"') is null or to_regprocedure('public.is_admin()') is null
 or not exists(select 1 from information_schema.columns where table_schema='public' and table_name='Songs' and column_name='id' and data_type='uuid') then
  raise exception '007 requires existing Songs(id uuid) and is_admin().';
 end if;
end $$;
create temporary table catalog_007_snapshot on commit drop as select id from public."Songs";
create temporary table catalog_007_first on commit drop as select to_regclass('public.song_genres') is null as first_run;
create table if not exists public.artists (
 id uuid primary key default gen_random_uuid(),
 name text not null check(char_length(btrim(name)) between 1 and 120),
 bio text not null default '' check(char_length(bio)<=4000),
 image_url text check(image_url is null or image_url ~ '^https://[^[:space:]]+$'),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create table if not exists public.albums (
 id uuid primary key default gen_random_uuid(),
 artist_id uuid references public.artists(id) on delete set null,
 title text not null check(char_length(btrim(title)) between 1 and 200),
 description text not null default '' check(char_length(description)<=4000),
 cover_url text check(cover_url is null or cover_url ~ '^https://[^[:space:]]+$'),
 release_date date,created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create table if not exists public.genres (
 id uuid primary key default gen_random_uuid(),name text not null check(char_length(btrim(name)) between 1 and 100 and name=btrim(name)),
 description text not null default '' check(char_length(description)<=2000)
);
create unique index if not exists genres_name_unique on public.genres(lower(name));
create table if not exists public.song_genres (
 song_id uuid not null references public."Songs"(id) on delete cascade,
 genre_id uuid not null references public.genres(id) on delete cascade,
 primary key(song_id,genre_id)
);
alter table public."Songs" add column if not exists album text;
alter table public."Songs" add column if not exists artist_id uuid references public.artists(id) on delete set null;
alter table public."Songs" add column if not exists album_id uuid references public.albums(id) on delete set null;
alter table public."Songs" add column if not exists track_number integer check(track_number is null or track_number>0);
create index if not exists songs_catalog_artist on public."Songs"(artist_id,id);
create index if not exists songs_catalog_album on public."Songs"(album_id,track_number,id);
create index if not exists albums_artist on public.albums(artist_id,release_date,id);
create index if not exists artists_name on public.artists(name,id);
create index if not exists albums_title on public.albums(title,id);
create index if not exists song_genres_genre on public.song_genres(genre_id,song_id);

-- Genres are labels, not person identities. Do not infer artists/albums from names.
insert into public.genres(name)
select min(btrim(genre)) from public."Songs" where (select first_run from catalog_007_first)
 and char_length(btrim(genre)) between 1 and 100 group by lower(btrim(genre))
on conflict(lower(name)) do nothing;
insert into public.song_genres(song_id,genre_id)
select s.id,g.id from public."Songs" s join public.genres g on lower(g.name)=lower(btrim(s.genre))
where (select first_run from catalog_007_first) on conflict do nothing;

create or replace function public.catalog_updated_at() returns trigger language plpgsql set search_path='' as $$ begin
 new.updated_at:=clock_timestamp();return new;
end $$;
drop trigger if exists catalog_updated_at on public.artists;
create trigger catalog_updated_at before update on public.artists for each row execute function public.catalog_updated_at();
drop trigger if exists catalog_updated_at on public.albums;
create trigger catalog_updated_at before update on public.albums for each row execute function public.catalog_updated_at();

create or replace function public.catalog_album_guard() returns trigger language plpgsql set search_path='' as $$ begin
 if exists(select 1 from public."Songs" s join public.albums a on a.id=s.album_id
 where s.artist_id is not null and a.artist_id is not null and s.artist_id<>a.artist_id
 and ((tg_table_name='Songs' and s.id=new.id) or (tg_table_name='albums' and a.id=new.id))) then
  raise exception 'Song artist and album artist must match' using errcode='23514';
 end if;return null;
end $$;
drop trigger if exists catalog_album_guard on public."Songs";
create constraint trigger catalog_album_guard after insert or update on public."Songs"
deferrable initially deferred for each row execute function public.catalog_album_guard();
drop trigger if exists catalog_album_guard on public.albums;
create constraint trigger catalog_album_guard after update on public.albums
deferrable initially deferred for each row execute function public.catalog_album_guard();

create or replace function public.catalog_legacy_genre() returns trigger language plpgsql set search_path='' as $$ begin
 if tg_op='UPDATE' then
  if old.genre is not distinct from new.genre then return new;end if;
  delete from public.song_genres sg using public.genres g
  where sg.song_id=new.id and sg.genre_id=g.id and lower(g.name)=lower(btrim(old.genre));
 end if;
 if char_length(btrim(new.genre)) between 1 and 100 then
  insert into public.genres(name) values(btrim(new.genre)) on conflict(lower(name)) do nothing;
  insert into public.song_genres(song_id,genre_id) select new.id,id from public.genres
  where lower(name)=lower(btrim(new.genre)) on conflict do nothing;
 end if;return new;
end $$;
drop trigger if exists catalog_legacy_genre on public."Songs";
create trigger catalog_legacy_genre after insert or update of genre on public."Songs"
for each row execute function public.catalog_legacy_genre();

do $$ declare t text;op text;begin
 foreach t in array array['artists','albums','genres','song_genres'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select on public.%I to anon,authenticated',t);
  execute format('grant insert,update,delete on public.%I to authenticated',t);
  execute format('drop policy if exists catalog_read on public.%I',t);
  execute format('create policy catalog_read on public.%I for select to anon,authenticated using(true)',t);
  foreach op in array array['insert','update','delete'] loop
   execute format('drop policy if exists catalog_%s on public.%I',op,t);
   execute format('drop policy if exists catalog_%s_guard on public.%I',op,t);
   if op='insert' then
    execute format('create policy catalog_insert on public.%I for insert to authenticated with check((select public.is_admin()))',t);
    execute format('create policy catalog_insert_guard on public.%I as restrictive for insert to public with check((select public.is_admin()))',t);
   elsif op='update' then
    execute format('create policy catalog_update on public.%I for update to authenticated using((select public.is_admin())) with check((select public.is_admin()))',t);
    execute format('create policy catalog_update_guard on public.%I as restrictive for update to public using((select public.is_admin())) with check((select public.is_admin()))',t);
   else
    execute format('create policy catalog_delete on public.%I for delete to authenticated using((select public.is_admin()))',t);
    execute format('create policy catalog_delete_guard on public.%I as restrictive for delete to public using((select public.is_admin()))',t);
   end if;
  end loop;
 end loop;
end $$;

-- Atomic Admin song + multi-genre write. Legacy clients may still write Songs.
create or replace function public.catalog_save_song(p_data jsonb,p_genres uuid[],p_id uuid default null)
returns uuid language plpgsql security invoker set search_path='' as $$
declare s public."Songs"%rowtype;result uuid;
begin
 if auth.uid() is null or not coalesce(public.is_admin(),false) then raise exception 'Admin required' using errcode='42501';end if;
 if p_data is null or jsonb_typeof(p_data)<>'object' or exists(select 1 from jsonb_object_keys(p_data) k where k not in
 ('title','artist','album','genre','duration','releaseDate','url','coverUrl','lyricsUrl','artist_id','album_id','track_number')) then
  raise exception 'Invalid song fields' using errcode='22023';end if;
 if p_genres is null or cardinality(p_genres)>50 or exists(select 1 from unnest(p_genres) x where x is null or not exists(select 1 from public.genres where id=x)) then
  raise exception 'Invalid genre selection' using errcode='22023';end if;
 if p_id is not null then
  select * into s from public."Songs" where id=p_id for update;
  if not found then raise exception 'Song missing' using errcode='P0002';end if;
 end if;
 s:=jsonb_populate_record(s,p_data);
 if p_id is null then
  insert into public."Songs"(title,artist,album,genre,duration,"releaseDate",url,"coverUrl","lyricsUrl",artist_id,album_id,track_number)
  values(s.title,s.artist,s.album,s.genre,s.duration,s."releaseDate",s.url,s."coverUrl",s."lyricsUrl",s.artist_id,s.album_id,s.track_number) returning id into result;
 else
  update public."Songs" set title=s.title,artist=s.artist,album=s.album,genre=s.genre,duration=s.duration,
   "releaseDate"=s."releaseDate",url=s.url,"coverUrl"=s."coverUrl","lyricsUrl"=s."lyricsUrl",
   artist_id=s.artist_id,album_id=s.album_id,track_number=s.track_number where id=p_id returning id into result;
 end if;
 delete from public.song_genres where song_id=result;
 insert into public.song_genres(song_id,genre_id) select result,x from unnest(p_genres) x on conflict do nothing;
 return result;
end $$;
revoke all on function public.catalog_save_song(jsonb,uuid[],uuid) from public,anon;
grant execute on function public.catalog_save_song(jsonb,uuid[],uuid) to authenticated;
revoke all on function public.catalog_updated_at(),public.catalog_album_guard(),public.catalog_legacy_genre() from public,anon,authenticated;
do $$ begin
 if exists((select id from catalog_007_snapshot except select id from public."Songs") union all
 (select id from public."Songs" except select id from catalog_007_snapshot)) then raise exception 'Song IDs changed unexpectedly';end if;
end $$;
notify pgrst,'reload schema';
commit;
select name,to_regclass('public.'||name) is not null as exists from unnest(array['artists','albums','genres','song_genres']) name;
