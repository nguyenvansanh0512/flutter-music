-- Safe on an uninitialized project: reports MISSING rather than 42P01.
select check_name,case when ok then 'OK' else 'MISSING / CHECK REQUIRED' end status from(
 select 'listening_history' check_name,to_regclass('public.listening_history') is not null ok union all
 select 'controls',to_regclass('public.listening_history_controls') is not null union all
 select 'deletion receipts',to_regclass('public.listening_history_deleted') is not null union all
 select 'owner RLS',exists(select 1 from pg_class where oid=to_regclass('public.listening_history') and relrowsecurity) union all
 select 'restrictive guard',exists(select 1 from pg_policy where polrelid=to_regclass('public.listening_history') and polname='history_owner_guard' and not polpermissive) union all
 select 'session UUID key',exists(select 1 from pg_constraint where conrelid=to_regclass('public.listening_history') and contype='p') union all
 select 'native FK SET NULL',exists(select 1 from pg_constraint where conrelid=to_regclass('public.listening_history') and confrelid=to_regclass('public."Songs"') and confdeltype='n') union all
 select 'checkpoint RPC',to_regprocedure('public.history_checkpoint(uuid,text,text,timestamp with time zone,bigint,bigint,text,boolean,uuid)') is not null union all
 select 'delete RPC',to_regprocedure('public.history_delete(uuid,boolean,uuid)') is not null union all
 select 'recent RPC',to_regprocedure('public.history_recent()') is not null union all
 select 'stats RPC',to_regprocedure('public.history_stats(integer)') is not null union all
 select 'charts RPC',to_regprocedure('public.history_charts(text,boolean)') is not null union all
 select 'user time index',to_regclass('public.history_user_time') is not null union all
 select 'no client write grant',not exists(select 1 from information_schema.role_table_grants where table_schema='public' and table_name in('listening_history','listening_history_controls','listening_history_deleted') and grantee in('anon','authenticated','PUBLIC') and privilege_type in('INSERT','UPDATE','DELETE'))
)checks;
