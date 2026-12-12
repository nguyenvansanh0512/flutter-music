-- Owner executes the whole file. No backfill, no cloud deployment by the app.
begin;
do $$ begin
 if to_regclass('public."Songs"') is null or to_regclass('public.artists') is null
 or to_regclass('public.song_genres') is null or to_regclass('auth.users') is null
 or to_regprocedure('auth.uid()') is null
 or not exists(select 1 from information_schema.columns where table_schema='public' and table_name='Songs' and column_name='id' and data_type='uuid') then
 raise exception '009 requires database setup and migration 007 (Songs UUID, artists, genres, auth).'; end if;
end $$;
create table if not exists public.listening_history(
 id uuid primary key, user_id uuid not null references auth.users(id) on delete cascade,
 source text not null check(source in ('supabase','jamendo')),source_id text not null,
 song_id uuid references public."Songs"(id) on delete set null,
 artist_source_id text,
 started_at timestamptz not null,last_listened_at timestamptz not null,
 ended_at timestamptz,listened_ms bigint not null check(listened_ms between 1 and 14400000),
 duration_ms bigint not null check(duration_ms between 1 and 86400000),
 qualified_play boolean not null,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 check((source='supabase' and source_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') or (source='jamendo' and source_id ~ '^[1-9][0-9]{0,19}$')),
 check((source='supabase' and (song_id is null or song_id::text=source_id)) or (source='jamendo' and song_id is null)),
 check(last_listened_at>=started_at and (ended_at is null or ended_at>=started_at))
);
-- Only deletion receipts, not track metadata; prevents delayed writes resurrecting history.
create table if not exists public.listening_history_controls(user_id uuid primary key references auth.users(id) on delete cascade,cleared_before timestamptz not null);
create table if not exists public.listening_history_deleted(user_id uuid not null references auth.users(id) on delete cascade,id uuid not null,deleted_at timestamptz not null default now(),primary key(user_id,id));
create index if not exists history_user_time on public.listening_history(user_id,last_listened_at desc,id desc);
create index if not exists history_user_started on public.listening_history(user_id,started_at);
create index if not exists history_user_identity on public.listening_history(user_id,source,source_id,last_listened_at desc);
create index if not exists history_qualified_time on public.listening_history(started_at,source,source_id) where qualified_play;
alter table public.listening_history enable row level security;
alter table public.listening_history_controls enable row level security;
alter table public.listening_history_deleted enable row level security;
revoke all on public.listening_history,public.listening_history_controls,public.listening_history_deleted from public,anon,authenticated;
grant select on public.listening_history to authenticated;
drop policy if exists history_read on public.listening_history;
create policy history_read on public.listening_history for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists history_owner_guard on public.listening_history;
create policy history_owner_guard on public.listening_history as restrictive for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));

create or replace function public.history_checkpoint(p_session uuid,p_source text,p_source_id text,p_started timestamptz,p_listened_ms bigint,p_duration_ms bigint,p_artist_id text default null,p_ended boolean default false,p_expected_owner uuid default null)
returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();h public.listening_history;dur bigint:=p_duration_ms;sid uuid;aid text:=p_artist_id;t timestamptz:=clock_timestamp();begin
 if u is null or p_expected_owner is null or u<>p_expected_owner then raise exception 'Session access denied' using errcode='42501'; end if;
 if p_session is null or p_source is null or p_source_id is null or p_started is null or p_listened_ms is null or p_duration_ms is null or p_ended is null
 or p_source not in ('supabase','jamendo') or p_listened_ms not between 1 and 14400000 or p_duration_ms not between 1 and 86400000
 or p_started>t+interval '2 seconds' or p_started<t-interval '24 hours'
 or p_listened_ms>extract(epoch from(t-p_started))*1000+2000 then raise exception 'Invalid history checkpoint' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,9009));
 if exists(select 1 from public.listening_history_controls where user_id=u and cleared_before>=p_started)
 or exists(select 1 from public.listening_history_deleted where user_id=u and id=p_session) then return false; end if;
 select * into h from public.listening_history where id=p_session;
 if found then
 if h.user_id<>u then raise exception 'Session access denied' using errcode='42501'; end if;
 if h.source<>p_source or h.source_id<>p_source_id or h.started_at<>p_started then raise exception 'Session identity is immutable' using errcode='22023';end if;
 if h.ended_at is not null then return true;end if;dur:=h.duration_ms;sid:=h.song_id;aid:=h.artist_source_id;
 else
 if p_source='supabase' then
 if p_source_id !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'Invalid native ID' using errcode='22023';end if;
 select id,artist_id::text,case when duration>0 and duration<=86400 then round(duration*1000)::bigint else p_duration_ms end into sid,aid,dur from public."Songs" where id=p_source_id::uuid;
 if not found then raise exception 'Native track unavailable' using errcode='23503';end if;
 elsif p_source_id !~ '^[1-9][0-9]{0,19}$' or (aid is not null and aid !~ '^[1-9][0-9]{0,19}$') then raise exception 'Invalid Jamendo identity' using errcode='22023';end if;
 end if;
 insert into public.listening_history(id,user_id,source,source_id,song_id,artist_source_id,started_at,last_listened_at,ended_at,listened_ms,duration_ms,qualified_play)
 values(p_session,u,p_source,p_source_id,sid,aid,p_started,t,case when p_ended then t end,p_listened_ms,dur,p_listened_ms>=case when dur>=30000 then 30000 else ceil(dur*.8)::bigint end)
 on conflict(id) do update set listened_ms=greatest(listening_history.listened_ms,excluded.listened_ms),qualified_play=listening_history.qualified_play or excluded.qualified_play,last_listened_at=excluded.last_listened_at,ended_at=excluded.ended_at,updated_at=t;
 delete from public.listening_history_deleted where user_id=u and deleted_at<t-interval '48 hours';
 return true;end $$;

create or replace function public.history_delete(p_id uuid default null,p_all boolean default false,p_expected_owner uuid default null) returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();begin
 if u is null or p_expected_owner is null or u<>p_expected_owner then raise exception 'Session access denied' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,9009));
 if p_all then
 insert into public.listening_history_controls values(u,clock_timestamp()) on conflict(user_id) do update set cleared_before=excluded.cleared_before;
 delete from public.listening_history where user_id=u;
 else
 insert into public.listening_history_deleted(user_id,id) select u,id from public.listening_history where user_id=u and id=p_id on conflict do nothing;
 delete from public.listening_history where user_id=u and id=p_id;
 end if;end $$;

create or replace function public.history_recent() returns setof public.listening_history language sql stable security definer set search_path='' as $$
 select r.* from (select distinct on(source,source_id) * from public.listening_history where user_id=auth.uid() order by source,source_id,last_listened_at desc,id desc) r order by last_listened_at desc,id desc limit 12
$$;
create or replace function public.history_stats(p_days integer default 7) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid();since timestamptz;result jsonb;begin
 if u is null then raise exception 'Sign in required' using errcode='42501';end if;
 if p_days is null or p_days not in(0,7,30) then raise exception 'Invalid range' using errcode='22023';end if;
 since:=case when p_days=0 then '-infinity'::timestamptz else (date_trunc('day',now() at time zone 'Asia/Ho_Chi_Minh')-make_interval(days=>p_days-1)) at time zone 'Asia/Ho_Chi_Minh' end;
 with h as materialized(select * from public.listening_history where user_id=u and started_at>=since),
 tracks as(select source,source_id,count(*) filter(where qualified_play) plays,sum(listened_ms) listened_ms from h group by source,source_id order by plays desc,listened_ms desc,source,source_id limit 20),
 artists as(select source,artist_source_id source_id,max((select a.name from public.artists a where h.source='supabase' and a.id::text=h.artist_source_id)) name,count(*) filter(where qualified_play) plays,sum(listened_ms) listened_ms from h where artist_source_id is not null group by source,artist_source_id order by listened_ms desc,source,artist_source_id limit 10),
 days as(select (started_at at time zone 'Asia/Ho_Chi_Minh')::date as "day",sum(listened_ms) listened_ms from h where started_at>=greatest(since,(date_trunc('day',now() at time zone 'Asia/Ho_Chi_Minh')-interval '89 days') at time zone 'Asia/Ho_Chi_Minh') group by 1 order by 1),
 genres as(select g.id,g.name,sum(h.listened_ms) listened_ms from h join public.song_genres sg on sg.song_id=h.song_id join public.genres g on g.id=sg.genre_id group by g.id,g.name order by listened_ms desc,g.id limit 10)
 select jsonb_build_object('listened_ms',coalesce(sum(listened_ms),0),'sessions',count(*),'qualified_plays',count(*) filter(where qualified_play),'unique_tracks',count(distinct(source,source_id)),
 'songs',coalesce((select jsonb_agg(to_jsonb(tracks)) from tracks),'[]'::jsonb),'artists',coalesce((select jsonb_agg(to_jsonb(artists)) from artists),'[]'::jsonb),
 'days',coalesce((select jsonb_agg(to_jsonb(days)) from days),'[]'::jsonb),'genres',coalesce((select jsonb_agg(to_jsonb(genres)) from genres),'[]'::jsonb),'timezone','Asia/Ho_Chi_Minh') into result from h;
 return result;end $$;

create or replace function public.history_charts(p_period text default 'week',p_local boolean default false) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare since timestamptz;result jsonb;begin
 if auth.uid() is null then raise exception 'Sign in required' using errcode='42501';end if;
 if p_period is null or p_period not in('day','week','month') or p_local is null then raise exception 'Invalid chart period' using errcode='22023';end if;
 since:=date_trunc(p_period,now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
 select coalesce(jsonb_agg(to_jsonb(r)),'[]'::jsonb) into result from(
 select source,source_id,count(*) plays,row_number() over(order by count(*) desc,source,source_id) rank from public.listening_history
 where qualified_play and started_at>=since and (not p_local or source='supabase') group by source,source_id having count(distinct user_id)>=5 order by plays desc,source,source_id limit 20)r;return result;end $$;

revoke all on function public.history_checkpoint(uuid,text,text,timestamptz,bigint,bigint,text,boolean,uuid),public.history_delete(uuid,boolean,uuid),public.history_recent(),public.history_stats(integer),public.history_charts(text,boolean) from public,anon,authenticated;
grant execute on function public.history_checkpoint(uuid,text,text,timestamptz,bigint,bigint,text,boolean,uuid),public.history_delete(uuid,boolean,uuid),public.history_recent(),public.history_stats(integer),public.history_charts(text,boolean) to authenticated;
notify pgrst,'reload schema';
commit;
