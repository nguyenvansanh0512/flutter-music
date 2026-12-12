-- Optional compatibility rollback ONLY after reading DATABASE_MIGRATION_003.md.
-- Keeps every row and all additive columns/constraints. Never run by default.
begin;
do $guard$
begin
  if to_regclass('public."Favorites"') is null then
    raise exception 'Favorites is missing.';
  end if;
  if exists(select 1 from public."Favorites" where source<>'supabase' or song_id is null) then
    raise exception 'Rollback refused: external Favorites exist. Keep migration 003; do not delete user data.';
  end if;
end;
$guard$;
alter table public."Favorites" alter column song_id set not null;
notify pgrst,'reload schema';
commit;
select 'Compatibility restored; additive columns retained' as status;