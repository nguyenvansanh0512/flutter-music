-- READ ONLY. Safe before setup: missing relations produce MISSING, not 42P01.
-- Run the ENTIRE file in the same project as database_setup.sql.
-- The FINAL result is the existence summary; earlier results show schema details.

select table_schema,table_name,column_name,data_type,is_nullable
from information_schema.columns
where table_schema='public' and table_name in ('Users','Songs','Favorites','admin_users')
order by table_name,ordinal_position;

-- to_regclass returns NULL when missing. Never cast a missing name to ::regclass.
select conrelid::regclass as table_name,conname,pg_get_constraintdef(oid) as definition
from pg_constraint
where conrelid in (to_regclass('public."Users"'),to_regclass('public."Songs"'),
                  to_regclass('public."Favorites"'),to_regclass('public.admin_users'));

select tablename,indexname,indexdef from pg_indexes
where schemaname='public' and tablename in ('Users','Songs','Favorites','admin_users');

select n.nspname as schema_name,c.relname,c.relrowsecurity
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in ('Users','Songs','Favorites','admin_users');

select schemaname,tablename,policyname,permissive,roles,cmd,qual,with_check
from pg_policies
where (schemaname='public' and tablename in ('Users','Songs','Favorites','admin_users'))
   or (schemaname='storage' and tablename='objects');

select tgname,pg_get_triggerdef(oid) from pg_trigger
where tgrelid=to_regclass('auth.users') and not tgisinternal;

-- Dynamic query prevents parse-time errors if Storage itself is unavailable.
-- Inspect bucket results in the SQL Editor Messages/Notices panel.
do $verify_storage$
declare bucket_name text; is_public boolean; bucket_exists boolean;
begin
  if to_regclass('storage.buckets') is null then
    raise notice 'MISSING: storage.buckets (Storage is unavailable in this database)';
  else
    foreach bucket_name in array array['songs','song-covers','lyrics']
    loop
      execute 'select exists(select 1 from storage.buckets where id=$1)'
        into bucket_exists using bucket_name;
      if not bucket_exists then
        raise notice 'MISSING BUCKET: %', bucket_name;
      else
        execute 'select public from storage.buckets where id=$1'
          into is_public using bucket_name;
        raise notice 'BUCKET: %, public=%', bucket_name,is_public;
      end if;
    end loop;
  end if;
end;
$verify_storage$;

-- Final summary: includes exact-case names and hints for lowercase/wrong-schema tables.
with expected(schema_name,relation_name) as (
  values ('public','Users'),('public','Songs'),('public','Favorites'),
         ('public','admin_users'),('auth','users'),('storage','buckets'),('storage','objects')
)
select current_database() as database_name,current_user as executed_as,
       format('%I.%I',e.schema_name,e.relation_name) as expected_relation,
       case when to_regclass(format('%I.%I',e.schema_name,e.relation_name)) is null
            then 'MISSING' else 'EXISTS' end as status,
       (select string_agg(format('%I.%I',n.nspname,c.relname),', ' order by n.nspname,c.relname)
        from pg_class c join pg_namespace n on n.oid=c.relnamespace
        where lower(c.relname)=lower(e.relation_name) and c.relkind in ('r','p')
          and n.nspname not in ('pg_catalog','information_schema')) as similar_table_names
from expected e
union all
select current_database(),current_user,'public.is_admin()',
       case when to_regprocedure('public.is_admin()') is null then 'MISSING' else 'EXISTS' end,null
order by expected_relation;