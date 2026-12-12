-- Deployment prerequisite for music-catalog; run whole file, never by agent on cloud.
begin;
create table if not exists public.music_catalog_quota (
 user_id uuid primary key references auth.users(id) on delete cascade,
 window_start timestamptz not null,
 requests integer not null default 0 check(requests>=0),
 searches integer not null default 0 check(searches>=0)
);
alter table public.music_catalog_quota enable row level security;
revoke all on public.music_catalog_quota from public,anon,authenticated;
create or replace function public.consume_music_catalog_quota(p_search boolean default false)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 who uuid:=auth.uid(); stamp timestamptz:=clock_timestamp();
 row_data public.music_catalog_quota%rowtype;
begin
 if who is null then raise exception 'Authentication required' using errcode='42501'; end if;
 insert into public.music_catalog_quota(user_id,window_start) values(who,stamp) on conflict(user_id) do nothing;
 select * into row_data from public.music_catalog_quota where user_id=who for update;
 stamp:=clock_timestamp();
 if stamp>=row_data.window_start+interval '1 minute' then
  row_data.window_start:=stamp;row_data.requests:=0;row_data.searches:=0;
 end if;
 -- Application limits, not claimed Jamendo quota: 60 total / 12 searches per minute.
 if row_data.requests>=60 or (coalesce(p_search,false) and row_data.searches>=12) then
  return jsonb_build_object('allowed',false,'retry_after',greatest(1,ceil(extract(epoch from row_data.window_start+interval '1 minute'-stamp))::integer));
 end if;
 update public.music_catalog_quota set window_start=row_data.window_start,requests=row_data.requests+1,
 searches=row_data.searches+case when coalesce(p_search,false) then 1 else 0 end where user_id=who;
 return jsonb_build_object('allowed',true,'retry_after',0);
end;
$$;
revoke all on function public.consume_music_catalog_quota(boolean) from public,anon,authenticated;
grant execute on function public.consume_music_catalog_quota(boolean) to authenticated;
notify pgrst,'reload schema';
commit;
