-- SQL Editor / postgres. Run the entire file. No cloud execution by the agent.
begin;
do $preflight$
begin
  if to_regclass('public."Favorites"') is null or to_regclass('public."Songs"') is null
     or to_regclass('public."Users"') is null or to_regclass('public.admin_users') is null
     or to_regprocedure('public.is_admin()') is null then
    raise exception '003 prerequisite missing. Apply database_setup.sql first.';
  end if;
  if not exists (
    select 1 from pg_constraint where conrelid=to_regclass('public."Favorites"')
    and contype='f' and confrelid=to_regclass('public."Songs"') and confdeltype='c'
    and conkey=array[(select attnum from pg_attribute where attrelid=to_regclass('public."Favorites"') and attname='song_id')]::smallint[]
  ) then raise exception '003 requires Favorites.song_id FK to Songs with ON DELETE CASCADE; inspect existing schema.'; end if;
end;
$preflight$;
lock table public."Favorites" in share row exclusive mode;
select set_config('music003.before_count',(select count(*)::text from public."Favorites"),true);

alter table public."Songs" add column if not exists album text;
alter table public."Favorites" add column if not exists source text not null default 'supabase';
alter table public."Favorites" add column if not exists source_id text;
update public."Favorites" set source_id=song_id::text
where source='supabase' and source_id is null;
do $data_check$
begin
  if exists(select 1 from public."Favorites" where source_id is null or
    not ((source='supabase' and song_id is not null and source_id=song_id::text)
      or (source='jamendo' and song_id is null and source_id ~ '^[1-9][0-9]*$'))) then
    raise exception '003 incompatible Favorites rows. Inspect data; nothing was deleted.';
  end if;
end;
$data_check$;
alter table public."Favorites" alter column song_id drop not null;
alter table public."Favorites" alter column source_id set not null;
do $constraint$
begin
  if not exists(select 1 from pg_constraint where conrelid=to_regclass('public."Favorites"') and conname='favorites_source_identity_003') then
    alter table public."Favorites" add constraint favorites_source_identity_003 check (
      (source='supabase' and song_id is not null and source_id=song_id::text)
      or (source='jamendo' and song_id is null and source_id ~ '^[1-9][0-9]*$'));
  end if;
end;
$constraint$;
create unique index if not exists favorites_identity_unique_003 on public."Favorites"(user_id,source,source_id);
create index if not exists favorites_user_date_003 on public."Favorites"(user_id,added_date desc,id desc);

-- Compatibility for older clients that send only user_id/song_id.
create or replace function public.music_favorite_identity_003()
returns trigger language plpgsql set search_path='' as $$
begin
  if new.source='supabase' and new.source_id is null then new.source_id:=new.song_id::text; end if;
  return new;
end;
$$;
revoke all on function public.music_favorite_identity_003() from public,anon,authenticated;
drop trigger if exists music_favorite_identity_003 on public."Favorites";
create trigger music_favorite_identity_003 before insert or update on public."Favorites"
for each row execute function public.music_favorite_identity_003();

alter table public."Favorites" enable row level security;
-- A restrictive guard constrains any pre-existing permissive policy too.
drop policy if exists favorites_owner_guard_003 on public."Favorites";
drop policy if exists favorites_select_003 on public."Favorites";
drop policy if exists favorites_insert_003 on public."Favorites";
drop policy if exists favorites_delete_003 on public."Favorites";
create policy favorites_owner_guard_003 on public."Favorites" as restrictive for all to public
using (user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy favorites_select_003 on public."Favorites" for select to authenticated using(user_id=(select auth.uid()));
create policy favorites_insert_003 on public."Favorites" for insert to authenticated with check(user_id=(select auth.uid()));
create policy favorites_delete_003 on public."Favorites" for delete to authenticated using(user_id=(select auth.uid()));
revoke all on public."Favorites" from anon;
revoke update,truncate,references,trigger on public."Favorites" from public,authenticated;
grant select,insert,delete on public."Favorites" to authenticated;

do $postflight$
begin
  if (select count(*) from public."Favorites") <> current_setting('music003.before_count')::bigint then
    raise exception '003 changed Favorites row count unexpectedly.';
  end if;
  if not exists(select 1 from pg_class where oid=to_regclass('public."Favorites"') and relrowsecurity) then
    raise exception '003 RLS is not enabled.';
  end if;
end;
$postflight$;
notify pgrst,'reload schema';
commit;
select '003 applied' as status, source,count(*) as favorites from public."Favorites" group by source;
-- Empty Favorites returns zero rows above: confirm with docs/VERIFY_003.sql.
