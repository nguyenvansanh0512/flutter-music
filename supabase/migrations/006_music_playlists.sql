-- Run this entire file in SQL Editor. No existing table/data is removed.
begin;
do $$ begin
 if to_regclass('public."Songs"') is null or to_regclass('auth.users') is null
    or to_regprocedure('auth.uid()') is null then
  raise exception '006 requires database_setup.sql (Songs, auth.users, auth.uid).';
 end if;
 if not exists(select 1 from information_schema.columns where table_schema='public' and table_name='Songs' and column_name='id' and data_type='uuid') then
  raise exception '006 requires public."Songs".id uuid.';
 end if;
end $$;

create table if not exists public.playlists (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 name text not null check(char_length(btrim(name)) between 1 and 100 and name=btrim(name)),
 description text not null default '' check(char_length(description)<=1000),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 revision bigint not null default 0 check(revision>=0)
);
create table if not exists public.playlist_songs (
 id uuid primary key default gen_random_uuid(),
 playlist_id uuid not null references public.playlists(id) on delete cascade,
 song_id uuid references public."Songs"(id) on delete set null,
 source text not null,
 source_id text not null,
 position bigint not null check(position>=0),
 added_at timestamptz not null default now(),
 constraint playlist_song_identity check (
  (source='supabase' and source_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and (song_id is null or source_id=song_id::text))
  or (source='jamendo' and source_id ~ '^[1-9][0-9]{0,19}$' and song_id is null)
 ),
 constraint playlist_song_unique unique(playlist_id,source,source_id),
 constraint playlist_position_unique unique(playlist_id,position) deferrable initially deferred
);
create index if not exists playlists_owner_updated on public.playlists(user_id,updated_at desc,id);
create index if not exists playlists_owner_name on public.playlists(user_id,name,id);
create index if not exists playlist_songs_native on public.playlist_songs(song_id) where song_id is not null;
-- playlist_position_unique already indexes (playlist_id,position).

create or replace function public.playlist_owner_guard() returns trigger
language plpgsql set search_path='' as $$ begin
 if new.user_id is distinct from old.user_id then
  raise exception 'Playlist owner cannot be changed' using errcode='42501';
 end if;
 new.updated_at:=clock_timestamp();
 return new;
end $$;
drop trigger if exists playlist_owner_guard on public.playlists;
create trigger playlist_owner_guard before update on public.playlists
for each row execute function public.playlist_owner_guard();

-- All item mutations advance the revision, including native FK SET NULL.
create or replace function public.playlist_items_changed() returns trigger
language plpgsql security definer set search_path='' as $$ begin
 update public.playlists set revision=revision+1
 where id=case when tg_op='DELETE' then old.playlist_id else new.playlist_id end;
 return null;
end $$;
drop trigger if exists playlist_items_changed on public.playlist_songs;
create trigger playlist_items_changed after insert or update or delete on public.playlist_songs
for each row execute function public.playlist_items_changed();

alter table public.playlists enable row level security;
alter table public.playlist_songs enable row level security;
drop policy if exists playlists_owner on public.playlists;
create policy playlists_owner on public.playlists for all to authenticated
using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
drop policy if exists playlists_owner_guard on public.playlists;
create policy playlists_owner_guard on public.playlists as restrictive for all to authenticated
using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
drop policy if exists playlist_items_owner on public.playlist_songs;
create policy playlist_items_owner on public.playlist_songs for select to authenticated
using(exists(select 1 from public.playlists p where p.id=playlist_id and p.user_id=(select auth.uid())));
drop policy if exists playlist_items_owner_guard on public.playlist_songs;
create policy playlist_items_owner_guard on public.playlist_songs as restrictive for all to authenticated
using(exists(select 1 from public.playlists p where p.id=playlist_id and p.user_id=(select auth.uid())))
with check(exists(select 1 from public.playlists p where p.id=playlist_id and p.user_id=(select auth.uid())));

revoke all on public.playlists,public.playlist_songs from public,anon,authenticated;
grant select,delete on public.playlists to authenticated;
grant insert(name,description),update(name,description) on public.playlists to authenticated;
grant select on public.playlist_songs to authenticated;

-- SECURITY DEFINER paths are empty; every RPC locks and checks auth.uid(), never a client owner.
create or replace function public.playlist_add_song(p_playlist uuid,p_source text,p_source_id text)
returns void language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid(); native_id uuid; slot bigint;
begin
 perform 1 from public.playlists where id=p_playlist and user_id=who for update;
 if who is null or not found then raise exception 'Playlist not accessible' using errcode='42501'; end if;
 if p_source='supabase' and p_source_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
  native_id:=p_source_id::uuid;
  if not exists(select 1 from public."Songs" where id=native_id) then
   raise exception 'Native track no longer available' using errcode='23503';
  end if;
 elsif p_source='jamendo' and p_source_id ~ '^[1-9][0-9]{0,19}$' then
  native_id:=null;
 else raise exception 'Invalid song identity' using errcode='22023'; end if;
 select coalesce(max(position)+1,0) into slot from public.playlist_songs where playlist_id=p_playlist;
 insert into public.playlist_songs(playlist_id,song_id,source,source_id,position)
 values(p_playlist,native_id,p_source,p_source_id,slot)
 on conflict(playlist_id,source,source_id) do nothing;
end $$;

create or replace function public.playlist_remove_song(p_playlist uuid,p_item uuid)
returns void language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();
begin
 perform 1 from public.playlists where id=p_playlist and user_id=who for update;
 if who is null or not found then raise exception 'Playlist not accessible' using errcode='42501'; end if;
 delete from public.playlist_songs where playlist_id=p_playlist and id=p_item;
end $$;

create or replace function public.playlist_reorder(p_playlist uuid,p_items uuid[],p_revision bigint)
returns void language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid(); current_revision bigint; n bigint;
begin
 select revision into current_revision from public.playlists where id=p_playlist and user_id=who for update;
 if who is null or not found then raise exception 'Playlist not accessible' using errcode='42501'; end if;
 if p_revision is distinct from current_revision then
  raise exception 'Playlist changed. Refresh before reordering.' using errcode='40001';
 end if;
 select count(*) into n from public.playlist_songs where playlist_id=p_playlist;
 if p_items is null or cardinality(p_items)<>n
    or (select count(distinct x) from unnest(p_items) x)<>n
    or exists(select 1 from unnest(p_items) x where x is null or not exists(
      select 1 from public.playlist_songs s where s.playlist_id=p_playlist and s.id=x)) then
  raise exception 'Reorder must contain every playlist item exactly once' using errcode='22023';
 end if;
 update public.playlist_songs s set position=ordered.ordinality-1
 from unnest(p_items) with ordinality as ordered(id,ordinality)
 where s.playlist_id=p_playlist and s.id=ordered.id;
end $$;

revoke all on function public.playlist_owner_guard(),public.playlist_items_changed() from public,anon,authenticated;
revoke all on function public.playlist_add_song(uuid,text,text),public.playlist_remove_song(uuid,uuid),public.playlist_reorder(uuid,uuid[],bigint) from public,anon,authenticated;
grant execute on function public.playlist_add_song(uuid,text,text),public.playlist_remove_song(uuid,uuid),public.playlist_reorder(uuid,uuid[],bigint) to authenticated;
notify pgrst,'reload schema';
commit;

-- Post-COMMIT verification; docs/VERIFY_006.sql performs detailed missing-safe checks.
select 'playlists' as object,to_regclass('public.playlists') is not null as exists
union all select 'playlist_songs',to_regclass('public.playlist_songs') is not null
union all select 'playlist_reorder',to_regprocedure('public.playlist_reorder(uuid,uuid[],bigint)') is not null;
