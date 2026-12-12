-- Run THIS ENTIRE FILE in the same Supabase project, SQL Editor, role postgres.
-- Clear any text selection before Run. Include BEGIN through COMMIT and final SELECT.
-- Success means the final result contains FOUR rows with status EXISTS.
-- Existing data is preserved. Only this application's policies/trigger are replaced.
-- Bucket names must match .env: songs, song-covers, lyrics (adjust SQL if customized).
-- Transaction rolls back if existing schema is incompatible; inspect before retrying.
begin;

-- Fail clearly before changing anything when run outside a configured Supabase DB.
do $preflight$
declare required_relation text;
begin
  foreach required_relation in array array['auth.users', 'storage.buckets', 'storage.objects']
  loop
    if to_regclass(required_relation) is null then
      raise exception 'Missing prerequisite: %. Run the full script in your Supabase project SQL Editor as postgres.', required_relation;
    end if;
  end loop;
  if to_regprocedure('auth.uid()') is null
     or not exists (select 1 from pg_roles where rolname = 'anon')
     or not exists (select 1 from pg_roles where rolname = 'authenticated') then
    raise exception 'Missing Supabase auth.uid()/API roles. Check the selected project/database.';
  end if;
end;
$preflight$;
-- Bảng Users
CREATE TABLE IF NOT EXISTS public."Users" (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT,
  email TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Bảng Songs
CREATE TABLE IF NOT EXISTS public."Songs" (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title TEXT NOT NULL,
  artist TEXT NOT NULL,
  duration NUMERIC NOT NULL,
  "releaseDate" TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  url TEXT,
  "coverUrl" TEXT,
  genre TEXT,
  "lyricsUrl" TEXT
);

-- Bảng Favorites
CREATE TABLE IF NOT EXISTS public."Favorites" (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  song_id UUID NOT NULL REFERENCES public."Songs"(id) ON DELETE CASCADE,
  added_date TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(user_id, song_id)
);

-- Add optional columns BEFORE indexes that reference them.
alter table public."Songs" add column if not exists url text;
alter table public."Songs" add column if not exists "coverUrl" text;
alter table public."Songs" add column if not exists genre text;
alter table public."Songs" add column if not exists "lyricsUrl" text;

create index if not exists idx_favorites_user_id on public."Favorites"(user_id);
create index if not exists idx_favorites_song_id on public."Favorites"(song_id);
create index if not exists idx_songs_artist on public."Songs"(artist);
create index if not exists idx_songs_genre on public."Songs"(genre);
create index if not exists idx_songs_release_date on public."Songs"("releaseDate" desc);

-- Only SQL Editor / trusted server can grant administrators.
create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.admin_users enable row level security;
revoke all on public.admin_users from public, anon, authenticated;

create or replace function public.is_admin()
returns boolean language sql stable security definer
set search_path = ''
as $$
  select exists(select 1 from public.admin_users where user_id = (select auth.uid()));
$$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

create or replace function public.handle_music_new_user()
returns trigger language plpgsql security definer
set search_path = ''
as $$
begin
  insert into public."Users"(id, name, email)
  values (new.id, new.raw_user_meta_data ->> 'name', new.email)
  on conflict (id) do nothing;
  return new;
end;
$$;
revoke all on function public.handle_music_new_user() from public, anon, authenticated;
drop trigger if exists on_music_user_created on auth.users;
create trigger on_music_user_created after insert on auth.users
for each row execute function public.handle_music_new_user();
-- Repair missing profiles; preserve every existing profile.
insert into public."Users"(id, name, email)
select id, raw_user_meta_data ->> 'name', email from auth.users
on conflict (id) do nothing;

alter table public."Users" enable row level security;
alter table public."Songs" enable row level security;
alter table public."Favorites" enable row level security;
grant usage on schema public to anon, authenticated;
grant select, insert, update on public."Users" to authenticated;
grant select on public."Songs" to anon, authenticated;
grant insert, update, delete on public."Songs" to authenticated;
grant select, insert, delete on public."Favorites" to authenticated;

-- Remove only repository-owned legacy policies, never tables or data.
do $$
declare p record;
begin
  for p in select schemaname, tablename, policyname from pg_policies
    where schemaname = 'public' and (
      (tablename = 'Users' and policyname in ('Users can view own data', 'Users can insert own data', 'Users can update own data')) or
      (tablename = 'Songs' and policyname in ('Anyone can view songs', 'Authenticated users can insert songs', 'Authenticated users can update songs', 'Authenticated users can delete songs')) or
      (tablename = 'Favorites' and policyname in ('Users can view own favorites', 'Users can insert own favorites', 'Users can delete own favorites')) or
      (tablename in ('Users','Songs','Favorites') and left(policyname, 6) = 'music_')
    )
  loop execute format('drop policy %I on %I.%I', p.policyname, p.schemaname, p.tablename); end loop;
end;
$$;
create policy music_users_own on public."Users" for all to authenticated
using (id = (select auth.uid())) with check (id = (select auth.uid()));
-- Restrictive guard also constrains any unknown pre-existing permissive policies.
create policy music_users_guard on public."Users" as restrictive for all to public
using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy music_songs_read on public."Songs" for select to anon, authenticated using (true);
create policy music_songs_insert on public."Songs" for insert to authenticated with check ((select public.is_admin()));
create policy music_songs_update on public."Songs" for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy music_songs_delete on public."Songs" for delete to authenticated using ((select public.is_admin()));
create policy music_songs_insert_guard on public."Songs" as restrictive for insert to public with check ((select public.is_admin()));
create policy music_songs_update_guard on public."Songs" as restrictive for update to public using ((select public.is_admin())) with check ((select public.is_admin()));
create policy music_songs_delete_guard on public."Songs" as restrictive for delete to public using ((select public.is_admin()));
create policy music_favorites_own on public."Favorites" for all to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy music_favorites_guard on public."Favorites" as restrictive for all to public
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Keep existing bucket settings; new buckets are public for getPublicUrl().
insert into storage.buckets(id,name,public) values
('songs','songs',true),('song-covers','song-covers',true),('lyrics','lyrics',true)
on conflict (id) do nothing;
do $$
declare p record;
begin
  for p in select policyname from pg_policies where schemaname='storage' and tablename='objects'
    and (policyname in (
      'Public can read songs','Authenticated users can upload songs','Authenticated users can update songs','Authenticated users can delete songs',
      'Public can read covers','Authenticated users can upload covers','Authenticated users can update covers','Authenticated users can delete covers',
      'Public can read lyrics','Authenticated users can upload lyrics','Authenticated users can update lyrics','Authenticated users can delete lyrics')
      or left(policyname, 14) = 'music_storage_')
  loop execute format('drop policy %I on storage.objects',p.policyname); end loop;
end;
$$;
create policy music_storage_read on storage.objects for select to public
using (bucket_id in ('songs','song-covers','lyrics'));
create policy music_storage_insert on storage.objects for insert to authenticated
with check (bucket_id in ('songs','song-covers','lyrics') and (select public.is_admin()));
create policy music_storage_update on storage.objects for update to authenticated
using (bucket_id in ('songs','song-covers','lyrics') and (select public.is_admin()))
with check (bucket_id in ('songs','song-covers','lyrics') and (select public.is_admin()));
create policy music_storage_delete on storage.objects for delete to authenticated
using (bucket_id in ('songs','song-covers','lyrics') and (select public.is_admin()));
create policy music_storage_insert_guard on storage.objects as restrictive for insert to public
with check (bucket_id not in ('songs','song-covers','lyrics') or (select public.is_admin()));
create policy music_storage_update_guard on storage.objects as restrictive for update to public
using (bucket_id not in ('songs','song-covers','lyrics') or (select public.is_admin()))
with check (bucket_id not in ('songs','song-covers','lyrics') or (select public.is_admin()));
create policy music_storage_delete_guard on storage.objects as restrictive for delete to public
using (bucket_id not in ('songs','song-covers','lyrics') or (select public.is_admin()));
-- Assert before COMMIT; any failure rolls back the complete setup.
do $postflight$
declare required_relation text;
begin
  foreach required_relation in array array['public."Users"', 'public."Songs"', 'public."Favorites"', 'public.admin_users']
  loop
    if to_regclass(required_relation) is null then
      raise exception 'Setup incomplete: missing %', required_relation;
    end if;
  end loop;
end;
$postflight$;
notify pgrst, 'reload schema';
commit;

-- Observable confirmation AFTER COMMIT (four rows). This is not a row-count test.
select current_database() as database_name, current_user as executed_as,
       expected_relation,
       case when to_regclass(expected_relation) is not null then 'EXISTS' else 'MISSING' end as status
from (values ('public."Users"'), ('public."Songs"'), ('public."Favorites"'), ('public.admin_users')) expected(expected_relation);

-- After registering and verifying your intended admin account, run separately:
-- insert into public.admin_users(user_id)
-- select id from auth.users where email = 'YOUR_ADMIN_EMAIL'
-- on conflict (user_id) do nothing;
