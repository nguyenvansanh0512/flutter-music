-- Read only; safe when migration/table is missing.
select c.conname,pg_get_constraintdef(c.oid) as definition
from pg_constraint c where c.conrelid=to_regclass('public."Favorites"');
select indexname,indexdef from pg_indexes where schemaname='public' and tablename='Favorites';
select policyname,permissive,cmd,roles,qual,with_check from pg_policies
where schemaname='public' and tablename='Favorites';
select grantee,privilege_type from information_schema.role_table_grants
where table_schema='public' and table_name in ('Favorites','admin_users');
select tgname,pg_get_triggerdef(oid) from pg_trigger
where tgrelid=to_regclass('public."Favorites"') and not tgisinternal;
do $verify_data$
declare invalid_rows bigint;
begin
  if (select count(*) from information_schema.columns where table_schema='public' and table_name='Favorites' and column_name in ('source','source_id','song_id'))=3 then
    execute 'select count(*) from public."Favorites" where not ((source=''supabase'' and song_id is not null and source_id=song_id::text) or (source=''jamendo'' and song_id is null and source_id ~ ''^[1-9][0-9]*$'')) or source_id is null'
    into invalid_rows;
    raise notice 'Invalid favorite identities: % (expected 0)',invalid_rows;
  else raise notice 'Migration 003 is missing: no data validation performed.'; end if;
end;
$verify_data$;
-- Final result must be all OK.
select 'Favorites table' as check_name,case when to_regclass('public."Favorites"') is not null then 'OK' else 'MISSING' end as status
union all select 'source/source_id columns',case when
  (select count(*) from information_schema.columns where table_schema='public' and table_name='Favorites'
   and column_name in ('source','source_id') and is_nullable='NO')=2 then 'OK' else 'MISSING' end
union all select 'nullable song_id',case when exists(select 1 from information_schema.columns where table_schema='public' and table_name='Favorites' and column_name='song_id' and is_nullable='YES') then 'OK' else 'MISSING' end
union all select 'identity check',case when exists(select 1 from pg_constraint where conrelid=to_regclass('public."Favorites"') and conname='favorites_source_identity_003') then 'OK' else 'MISSING' end
union all select 'unique index',case when to_regclass('public.favorites_identity_unique_003') is not null then 'OK' else 'MISSING' end
union all select 'RLS',case when exists(select 1 from pg_class where oid=to_regclass('public."Favorites"') and relrowsecurity) then 'OK' else 'MISSING' end
union all select 'owner guard',case when exists(select 1 from pg_policies where schemaname='public' and tablename='Favorites' and policyname='favorites_owner_guard_003' and permissive='RESTRICTIVE') then 'OK' else 'MISSING' end;
