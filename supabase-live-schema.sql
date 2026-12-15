


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "public";


ALTER SCHEMA "public" OWNER TO "pg_database_owner";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE OR REPLACE FUNCTION "public"."admin_catalog_overview"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Admin required' using errcode='42501';end if;
 return jsonb_build_object('songs',(select count(*) from public."Songs"),
 'artists',(select count(*) from public.artists),'albums',(select count(*) from public.albums),
 'genres',(select count(*) from public.genres),
 'added_30_days',(select count(*) from public."Songs" where created_at>=now()-interval '30 days'),
 'distribution',coalesce((select jsonb_agg(to_jsonb(d)) from
 (select g.id,g.name,count(sg.song_id) songs from public.genres g left join public.song_genres sg on sg.genre_id=g.id
 group by g.id,g.name order by count(sg.song_id) desc,g.id limit 12)d),'[]'::jsonb));
end $$;


ALTER FUNCTION "public"."admin_catalog_overview"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_song_page"("p_term" "text" DEFAULT ''::"text", "p_offset" integer DEFAULT 0, "p_sort" "text" DEFAULT 'newest'::"text", "p_artist" "uuid" DEFAULT NULL::"uuid", "p_album" "uuid" DEFAULT NULL::"uuid", "p_genre" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare result jsonb;begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Admin required' using errcode='42501';end if;
 if p_offset<0 or p_offset>100000 or length(p_term)>120 or p_sort not in('newest','title','release') then
 raise exception 'Invalid admin page' using errcode='22023';end if;
 with page as (select s.*,coalesce((select jsonb_agg(g.name order by g.name) from public.song_genres sg
 join public.genres g on g.id=sg.genre_id where sg.song_id=s.id),'[]'::jsonb) genres
 from public."Songs" s where (p_artist is null or s.artist_id=p_artist) and(p_album is null or s.album_id=p_album)
 and(p_genre is null or exists(select 1 from public.song_genres sg where sg.song_id=s.id and sg.genre_id=p_genre))
 and(p_term='' or strpos(lower(s.title),lower(p_term))>0 or strpos(lower(s.artist),lower(p_term))>0)
 order by case when p_sort='title' then lower(s.title) end,
 case when p_sort='release' then s."releaseDate" end desc nulls last,
 case when p_sort='newest' then s.created_at end desc nulls last,s.id limit 26 offset p_offset),
 numbered as(select to_jsonb(page) r,row_number() over() n from page)
 select jsonb_build_object('rows',coalesce(jsonb_agg(r order by n) filter(where n<=25),'[]'::jsonb),
 'has_more',count(*)>25) into result from numbered;
 return result;
end $$;


ALTER FUNCTION "public"."admin_song_page"("p_term" "text", "p_offset" integer, "p_sort" "text", "p_artist" "uuid", "p_album" "uuid", "p_genre" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."catalog_album_guard"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin
 if exists(select 1 from public."Songs" s join public.albums a on a.id=s.album_id
 where s.artist_id is not null and a.artist_id is not null and s.artist_id<>a.artist_id
 and ((tg_table_name='Songs' and s.id=new.id) or (tg_table_name='albums' and a.id=new.id))) then
  raise exception 'Song artist and album artist must match' using errcode='23514';
 end if;return null;
end $$;


ALTER FUNCTION "public"."catalog_album_guard"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."catalog_legacy_genre"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin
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


ALTER FUNCTION "public"."catalog_legacy_genre"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."catalog_save_song"("p_data" "jsonb", "p_genres" "uuid"[], "p_id" "uuid" DEFAULT NULL::"uuid") RETURNS "uuid"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."catalog_save_song"("p_data" "jsonb", "p_genres" "uuid"[], "p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."catalog_updated_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin
 new.updated_at:=clock_timestamp();return new;
end $$;


ALTER FUNCTION "public"."catalog_updated_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."consume_music_catalog_quota"("p_search" boolean DEFAULT false) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."consume_music_catalog_quota"("p_search" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."handle_music_new_user"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  insert into public."Users"(id, name, email)
  values (new.id, new.raw_user_meta_data ->> 'name', new.email)
  on conflict (id) do nothing;
  return new;
end;
$$;


ALTER FUNCTION "public"."handle_music_new_user"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."history_charts"("p_period" "text" DEFAULT 'week'::"text", "p_local" boolean DEFAULT false) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare since timestamptz;result jsonb;begin
 if auth.uid() is null then raise exception 'Sign in required' using errcode='42501';end if;
 if p_period is null or p_period not in('day','week','month') or p_local is null then raise exception 'Invalid chart period' using errcode='22023';end if;
 since:=date_trunc(p_period,now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
 select coalesce(jsonb_agg(to_jsonb(r)),'[]'::jsonb) into result from(
 select source,source_id,count(*) plays,row_number() over(order by count(*) desc,source,source_id) rank from public.listening_history
 where qualified_play and started_at>=since and (not p_local or source='supabase') group by source,source_id having count(distinct user_id)>=5 order by plays desc,source,source_id limit 20)r;return result;end $$;


ALTER FUNCTION "public"."history_charts"("p_period" "text", "p_local" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."history_checkpoint"("p_session" "uuid", "p_source" "text", "p_source_id" "text", "p_started" timestamp with time zone, "p_listened_ms" bigint, "p_duration_ms" bigint, "p_artist_id" "text" DEFAULT NULL::"text", "p_ended" boolean DEFAULT false, "p_expected_owner" "uuid" DEFAULT NULL::"uuid") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $_$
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
 return true;end $_$;


ALTER FUNCTION "public"."history_checkpoint"("p_session" "uuid", "p_source" "text", "p_source_id" "text", "p_started" timestamp with time zone, "p_listened_ms" bigint, "p_duration_ms" bigint, "p_artist_id" "text", "p_ended" boolean, "p_expected_owner" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."history_delete"("p_id" "uuid" DEFAULT NULL::"uuid", "p_all" boolean DEFAULT false, "p_expected_owner" "uuid" DEFAULT NULL::"uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."history_delete"("p_id" "uuid", "p_all" boolean, "p_expected_owner" "uuid") OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."listening_history" (
    "id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "source" "text" NOT NULL,
    "source_id" "text" NOT NULL,
    "song_id" "uuid",
    "artist_source_id" "text",
    "started_at" timestamp with time zone NOT NULL,
    "last_listened_at" timestamp with time zone NOT NULL,
    "ended_at" timestamp with time zone,
    "listened_ms" bigint NOT NULL,
    "duration_ms" bigint NOT NULL,
    "qualified_play" boolean NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "listening_history_check" CHECK (((("source" = 'supabase'::"text") AND ("source_id" ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::"text")) OR (("source" = 'jamendo'::"text") AND ("source_id" ~ '^[1-9][0-9]{0,19}$'::"text")))),
    CONSTRAINT "listening_history_check1" CHECK (((("source" = 'supabase'::"text") AND (("song_id" IS NULL) OR (("song_id")::"text" = "source_id"))) OR (("source" = 'jamendo'::"text") AND ("song_id" IS NULL)))),
    CONSTRAINT "listening_history_check2" CHECK ((("last_listened_at" >= "started_at") AND (("ended_at" IS NULL) OR ("ended_at" >= "started_at")))),
    CONSTRAINT "listening_history_duration_ms_check" CHECK ((("duration_ms" >= 1) AND ("duration_ms" <= 86400000))),
    CONSTRAINT "listening_history_listened_ms_check" CHECK ((("listened_ms" >= 1) AND ("listened_ms" <= 14400000))),
    CONSTRAINT "listening_history_source_check" CHECK (("source" = ANY (ARRAY['supabase'::"text", 'jamendo'::"text"])))
);


ALTER TABLE "public"."listening_history" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."history_recent"() RETURNS SETOF "public"."listening_history"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
 select r.* from (select distinct on(source,source_id) * from public.listening_history where user_id=auth.uid() order by source,source_id,last_listened_at desc,id desc) r order by last_listened_at desc,id desc limit 12
$$;


ALTER FUNCTION "public"."history_recent"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."history_stats"("p_days" integer DEFAULT 7) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."history_stats"("p_days" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."is_admin"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists(select 1 from public.admin_users where user_id = (select auth.uid()));
$$;


ALTER FUNCTION "public"."is_admin"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."music_favorite_identity_003"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  if new.source='supabase' and new.source_id is null then new.source_id:=new.song_id::text; end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."music_favorite_identity_003"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."playlist_add_song"("p_playlist" "uuid", "p_source" "text", "p_source_id" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $_$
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
end $_$;


ALTER FUNCTION "public"."playlist_add_song"("p_playlist" "uuid", "p_source" "text", "p_source_id" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."playlist_items_changed"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ begin
 update public.playlists set revision=revision+1
 where id=case when tg_op='DELETE' then old.playlist_id else new.playlist_id end;
 return null;
end $$;


ALTER FUNCTION "public"."playlist_items_changed"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."playlist_owner_guard"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin
 if new.user_id is distinct from old.user_id then
  raise exception 'Playlist owner cannot be changed' using errcode='42501';
 end if;
 new.updated_at:=clock_timestamp();
 return new;
end $$;


ALTER FUNCTION "public"."playlist_owner_guard"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."playlist_remove_song"("p_playlist" "uuid", "p_item" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare who uuid:=auth.uid();
begin
 perform 1 from public.playlists where id=p_playlist and user_id=who for update;
 if who is null or not found then raise exception 'Playlist not accessible' using errcode='42501'; end if;
 delete from public.playlist_songs where playlist_id=p_playlist and id=p_item;
end $$;


ALTER FUNCTION "public"."playlist_remove_song"("p_playlist" "uuid", "p_item" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."playlist_reorder"("p_playlist" "uuid", "p_items" "uuid"[], "p_revision" bigint) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."playlist_reorder"("p_playlist" "uuid", "p_items" "uuid"[], "p_revision" bigint) OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."Favorites" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "song_id" "uuid",
    "added_date" timestamp with time zone DEFAULT "now"(),
    "source" "text" DEFAULT 'supabase'::"text" NOT NULL,
    "source_id" "text" NOT NULL,
    CONSTRAINT "favorites_source_identity_003" CHECK (((("source" = 'supabase'::"text") AND ("song_id" IS NOT NULL) AND ("source_id" = ("song_id")::"text")) OR (("source" = 'jamendo'::"text") AND ("song_id" IS NULL) AND ("source_id" ~ '^[1-9][0-9]*$'::"text"))))
);


ALTER TABLE "public"."Favorites" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."Songs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "title" "text" NOT NULL,
    "artist" "text" NOT NULL,
    "duration" numeric NOT NULL,
    "releaseDate" timestamp with time zone NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"(),
    "url" "text",
    "coverUrl" "text",
    "genre" "text",
    "lyricsUrl" "text",
    "album" "text",
    "artist_id" "uuid",
    "album_id" "uuid",
    "track_number" integer,
    CONSTRAINT "Songs_track_number_check" CHECK ((("track_number" IS NULL) OR ("track_number" > 0)))
);


ALTER TABLE "public"."Songs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."Users" (
    "id" "uuid" NOT NULL,
    "name" "text",
    "email" "text",
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."Users" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."admin_users" (
    "user_id" "uuid" NOT NULL
);


ALTER TABLE "public"."admin_users" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."albums" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "artist_id" "uuid",
    "title" "text" NOT NULL,
    "description" "text" DEFAULT ''::"text" NOT NULL,
    "cover_url" "text",
    "release_date" "date",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "albums_cover_url_check" CHECK ((("cover_url" IS NULL) OR ("cover_url" ~ '^https://[^[:space:]]+$'::"text"))),
    CONSTRAINT "albums_description_check" CHECK (("char_length"("description") <= 4000)),
    CONSTRAINT "albums_title_check" CHECK ((("char_length"("btrim"("title")) >= 1) AND ("char_length"("btrim"("title")) <= 200)))
);


ALTER TABLE "public"."albums" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."artists" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "name" "text" NOT NULL,
    "bio" "text" DEFAULT ''::"text" NOT NULL,
    "image_url" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "artists_bio_check" CHECK (("char_length"("bio") <= 4000)),
    CONSTRAINT "artists_image_url_check" CHECK ((("image_url" IS NULL) OR ("image_url" ~ '^https://[^[:space:]]+$'::"text"))),
    CONSTRAINT "artists_name_check" CHECK ((("char_length"("btrim"("name")) >= 1) AND ("char_length"("btrim"("name")) <= 120)))
);


ALTER TABLE "public"."artists" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."genres" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "name" "text" NOT NULL,
    "description" "text" DEFAULT ''::"text" NOT NULL,
    CONSTRAINT "genres_description_check" CHECK (("char_length"("description") <= 2000)),
    CONSTRAINT "genres_name_check" CHECK (((("char_length"("btrim"("name")) >= 1) AND ("char_length"("btrim"("name")) <= 100)) AND ("name" = "btrim"("name"))))
);


ALTER TABLE "public"."genres" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."listening_history_controls" (
    "user_id" "uuid" NOT NULL,
    "cleared_before" timestamp with time zone NOT NULL
);


ALTER TABLE "public"."listening_history_controls" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."listening_history_deleted" (
    "user_id" "uuid" NOT NULL,
    "id" "uuid" NOT NULL,
    "deleted_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."listening_history_deleted" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."music_catalog_quota" (
    "user_id" "uuid" NOT NULL,
    "window_start" timestamp with time zone NOT NULL,
    "requests" integer DEFAULT 0 NOT NULL,
    "searches" integer DEFAULT 0 NOT NULL,
    CONSTRAINT "music_catalog_quota_requests_check" CHECK (("requests" >= 0)),
    CONSTRAINT "music_catalog_quota_searches_check" CHECK (("searches" >= 0))
);


ALTER TABLE "public"."music_catalog_quota" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."playlist_songs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "playlist_id" "uuid" NOT NULL,
    "song_id" "uuid",
    "source" "text" NOT NULL,
    "source_id" "text" NOT NULL,
    "position" bigint NOT NULL,
    "added_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "playlist_song_identity" CHECK (((("source" = 'supabase'::"text") AND ("source_id" ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::"text") AND (("song_id" IS NULL) OR ("source_id" = ("song_id")::"text"))) OR (("source" = 'jamendo'::"text") AND ("source_id" ~ '^[1-9][0-9]{0,19}$'::"text") AND ("song_id" IS NULL)))),
    CONSTRAINT "playlist_songs_position_check" CHECK (("position" >= 0))
);


ALTER TABLE "public"."playlist_songs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."playlists" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "name" "text" NOT NULL,
    "description" "text" DEFAULT ''::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "revision" bigint DEFAULT 0 NOT NULL,
    CONSTRAINT "playlists_description_check" CHECK (("char_length"("description") <= 1000)),
    CONSTRAINT "playlists_name_check" CHECK (((("char_length"("btrim"("name")) >= 1) AND ("char_length"("btrim"("name")) <= 100)) AND ("name" = "btrim"("name")))),
    CONSTRAINT "playlists_revision_check" CHECK (("revision" >= 0))
);


ALTER TABLE "public"."playlists" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."song_genres" (
    "song_id" "uuid" NOT NULL,
    "genre_id" "uuid" NOT NULL
);


ALTER TABLE "public"."song_genres" OWNER TO "postgres";


ALTER TABLE ONLY "public"."Favorites"
    ADD CONSTRAINT "Favorites_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."Favorites"
    ADD CONSTRAINT "Favorites_user_id_song_id_key" UNIQUE ("user_id", "song_id");



ALTER TABLE ONLY "public"."Songs"
    ADD CONSTRAINT "Songs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."Users"
    ADD CONSTRAINT "Users_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."admin_users"
    ADD CONSTRAINT "admin_users_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."albums"
    ADD CONSTRAINT "albums_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."artists"
    ADD CONSTRAINT "artists_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."genres"
    ADD CONSTRAINT "genres_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."listening_history_controls"
    ADD CONSTRAINT "listening_history_controls_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."listening_history_deleted"
    ADD CONSTRAINT "listening_history_deleted_pkey" PRIMARY KEY ("user_id", "id");



ALTER TABLE ONLY "public"."listening_history"
    ADD CONSTRAINT "listening_history_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."music_catalog_quota"
    ADD CONSTRAINT "music_catalog_quota_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."playlist_songs"
    ADD CONSTRAINT "playlist_position_unique" UNIQUE ("playlist_id", "position") DEFERRABLE INITIALLY DEFERRED;



ALTER TABLE ONLY "public"."playlist_songs"
    ADD CONSTRAINT "playlist_song_unique" UNIQUE ("playlist_id", "source", "source_id");



ALTER TABLE ONLY "public"."playlist_songs"
    ADD CONSTRAINT "playlist_songs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."playlists"
    ADD CONSTRAINT "playlists_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."song_genres"
    ADD CONSTRAINT "song_genres_pkey" PRIMARY KEY ("song_id", "genre_id");



CREATE INDEX "albums_artist" ON "public"."albums" USING "btree" ("artist_id", "release_date", "id");



CREATE INDEX "albums_title" ON "public"."albums" USING "btree" ("title", "id");



CREATE INDEX "artists_name" ON "public"."artists" USING "btree" ("name", "id");



CREATE UNIQUE INDEX "favorites_identity_unique_003" ON "public"."Favorites" USING "btree" ("user_id", "source", "source_id");



CREATE INDEX "favorites_user_date_003" ON "public"."Favorites" USING "btree" ("user_id", "added_date" DESC, "id" DESC);



CREATE UNIQUE INDEX "genres_name_unique" ON "public"."genres" USING "btree" ("lower"("name"));



CREATE INDEX "history_qualified_time" ON "public"."listening_history" USING "btree" ("started_at", "source", "source_id") WHERE "qualified_play";



CREATE INDEX "history_user_identity" ON "public"."listening_history" USING "btree" ("user_id", "source", "source_id", "last_listened_at" DESC);



CREATE INDEX "history_user_started" ON "public"."listening_history" USING "btree" ("user_id", "started_at");



CREATE INDEX "history_user_time" ON "public"."listening_history" USING "btree" ("user_id", "last_listened_at" DESC, "id" DESC);



CREATE INDEX "idx_favorites_song_id" ON "public"."Favorites" USING "btree" ("song_id");



CREATE INDEX "idx_favorites_user_id" ON "public"."Favorites" USING "btree" ("user_id");



CREATE INDEX "idx_songs_artist" ON "public"."Songs" USING "btree" ("artist");



CREATE INDEX "idx_songs_genre" ON "public"."Songs" USING "btree" ("genre");



CREATE INDEX "idx_songs_release_date" ON "public"."Songs" USING "btree" ("releaseDate" DESC);



CREATE INDEX "playlist_songs_native" ON "public"."playlist_songs" USING "btree" ("song_id") WHERE ("song_id" IS NOT NULL);



CREATE INDEX "playlists_owner_name" ON "public"."playlists" USING "btree" ("user_id", "name", "id");



CREATE INDEX "playlists_owner_updated" ON "public"."playlists" USING "btree" ("user_id", "updated_at" DESC, "id");



CREATE INDEX "song_genres_genre" ON "public"."song_genres" USING "btree" ("genre_id", "song_id");



CREATE INDEX "songs_admin_created" ON "public"."Songs" USING "btree" ("created_at" DESC, "id");



CREATE INDEX "songs_catalog_album" ON "public"."Songs" USING "btree" ("album_id", "track_number", "id");



CREATE INDEX "songs_catalog_artist" ON "public"."Songs" USING "btree" ("artist_id", "id");



CREATE CONSTRAINT TRIGGER "catalog_album_guard" AFTER INSERT OR UPDATE ON "public"."Songs" DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION "public"."catalog_album_guard"();



CREATE CONSTRAINT TRIGGER "catalog_album_guard" AFTER UPDATE ON "public"."albums" DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION "public"."catalog_album_guard"();



CREATE OR REPLACE TRIGGER "catalog_legacy_genre" AFTER INSERT OR UPDATE OF "genre" ON "public"."Songs" FOR EACH ROW EXECUTE FUNCTION "public"."catalog_legacy_genre"();



CREATE OR REPLACE TRIGGER "catalog_updated_at" BEFORE UPDATE ON "public"."albums" FOR EACH ROW EXECUTE FUNCTION "public"."catalog_updated_at"();



CREATE OR REPLACE TRIGGER "catalog_updated_at" BEFORE UPDATE ON "public"."artists" FOR EACH ROW EXECUTE FUNCTION "public"."catalog_updated_at"();



CREATE OR REPLACE TRIGGER "music_favorite_identity_003" BEFORE INSERT OR UPDATE ON "public"."Favorites" FOR EACH ROW EXECUTE FUNCTION "public"."music_favorite_identity_003"();



CREATE OR REPLACE TRIGGER "playlist_items_changed" AFTER INSERT OR DELETE OR UPDATE ON "public"."playlist_songs" FOR EACH ROW EXECUTE FUNCTION "public"."playlist_items_changed"();



CREATE OR REPLACE TRIGGER "playlist_owner_guard" BEFORE UPDATE ON "public"."playlists" FOR EACH ROW EXECUTE FUNCTION "public"."playlist_owner_guard"();



ALTER TABLE ONLY "public"."Favorites"
    ADD CONSTRAINT "Favorites_song_id_fkey" FOREIGN KEY ("song_id") REFERENCES "public"."Songs"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."Favorites"
    ADD CONSTRAINT "Favorites_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."Songs"
    ADD CONSTRAINT "Songs_album_id_fkey" FOREIGN KEY ("album_id") REFERENCES "public"."albums"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."Songs"
    ADD CONSTRAINT "Songs_artist_id_fkey" FOREIGN KEY ("artist_id") REFERENCES "public"."artists"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."Users"
    ADD CONSTRAINT "Users_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."admin_users"
    ADD CONSTRAINT "admin_users_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."albums"
    ADD CONSTRAINT "albums_artist_id_fkey" FOREIGN KEY ("artist_id") REFERENCES "public"."artists"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."listening_history_controls"
    ADD CONSTRAINT "listening_history_controls_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."listening_history_deleted"
    ADD CONSTRAINT "listening_history_deleted_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."listening_history"
    ADD CONSTRAINT "listening_history_song_id_fkey" FOREIGN KEY ("song_id") REFERENCES "public"."Songs"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."listening_history"
    ADD CONSTRAINT "listening_history_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."music_catalog_quota"
    ADD CONSTRAINT "music_catalog_quota_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."playlist_songs"
    ADD CONSTRAINT "playlist_songs_playlist_id_fkey" FOREIGN KEY ("playlist_id") REFERENCES "public"."playlists"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."playlist_songs"
    ADD CONSTRAINT "playlist_songs_song_id_fkey" FOREIGN KEY ("song_id") REFERENCES "public"."Songs"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."playlists"
    ADD CONSTRAINT "playlists_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."song_genres"
    ADD CONSTRAINT "song_genres_genre_id_fkey" FOREIGN KEY ("genre_id") REFERENCES "public"."genres"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."song_genres"
    ADD CONSTRAINT "song_genres_song_id_fkey" FOREIGN KEY ("song_id") REFERENCES "public"."Songs"("id") ON DELETE CASCADE;



ALTER TABLE "public"."Favorites" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."Songs" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."Users" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."admin_users" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."albums" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."artists" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "catalog_delete" ON "public"."albums" FOR DELETE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_delete" ON "public"."artists" FOR DELETE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_delete" ON "public"."genres" FOR DELETE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_delete" ON "public"."song_genres" FOR DELETE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_delete_guard" ON "public"."albums" AS RESTRICTIVE FOR DELETE USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_delete_guard" ON "public"."artists" AS RESTRICTIVE FOR DELETE USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_delete_guard" ON "public"."genres" AS RESTRICTIVE FOR DELETE USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_delete_guard" ON "public"."song_genres" AS RESTRICTIVE FOR DELETE USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_insert" ON "public"."albums" FOR INSERT TO "authenticated" WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_insert" ON "public"."artists" FOR INSERT TO "authenticated" WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_insert" ON "public"."genres" FOR INSERT TO "authenticated" WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_insert" ON "public"."song_genres" FOR INSERT TO "authenticated" WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_insert_guard" ON "public"."albums" AS RESTRICTIVE FOR INSERT WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_insert_guard" ON "public"."artists" AS RESTRICTIVE FOR INSERT WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_insert_guard" ON "public"."genres" AS RESTRICTIVE FOR INSERT WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_insert_guard" ON "public"."song_genres" AS RESTRICTIVE FOR INSERT WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_read" ON "public"."albums" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "catalog_read" ON "public"."artists" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "catalog_read" ON "public"."genres" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "catalog_read" ON "public"."song_genres" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "catalog_update" ON "public"."albums" FOR UPDATE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_update" ON "public"."artists" FOR UPDATE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_update" ON "public"."genres" FOR UPDATE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_update" ON "public"."song_genres" FOR UPDATE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_update_guard" ON "public"."albums" AS RESTRICTIVE FOR UPDATE USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_update_guard" ON "public"."artists" AS RESTRICTIVE FOR UPDATE USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_update_guard" ON "public"."genres" AS RESTRICTIVE FOR UPDATE USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "catalog_update_guard" ON "public"."song_genres" AS RESTRICTIVE FOR UPDATE USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "favorites_delete_003" ON "public"."Favorites" FOR DELETE TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "favorites_insert_003" ON "public"."Favorites" FOR INSERT TO "authenticated" WITH CHECK (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "favorites_owner_guard_003" ON "public"."Favorites" AS RESTRICTIVE USING (("user_id" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "favorites_select_003" ON "public"."Favorites" FOR SELECT TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



ALTER TABLE "public"."genres" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "history_owner_guard" ON "public"."listening_history" AS RESTRICTIVE TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "history_read" ON "public"."listening_history" FOR SELECT TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



ALTER TABLE "public"."listening_history" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."listening_history_controls" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."listening_history_deleted" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."music_catalog_quota" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "music_favorites_guard" ON "public"."Favorites" AS RESTRICTIVE USING (("user_id" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "music_favorites_own" ON "public"."Favorites" TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "music_songs_delete" ON "public"."Songs" FOR DELETE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "music_songs_delete_guard" ON "public"."Songs" AS RESTRICTIVE FOR DELETE USING (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "music_songs_insert" ON "public"."Songs" FOR INSERT TO "authenticated" WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "music_songs_insert_guard" ON "public"."Songs" AS RESTRICTIVE FOR INSERT WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "music_songs_read" ON "public"."Songs" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "music_songs_update" ON "public"."Songs" FOR UPDATE TO "authenticated" USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "music_songs_update_guard" ON "public"."Songs" AS RESTRICTIVE FOR UPDATE USING (( SELECT "public"."is_admin"() AS "is_admin")) WITH CHECK (( SELECT "public"."is_admin"() AS "is_admin"));



CREATE POLICY "music_users_guard" ON "public"."Users" AS RESTRICTIVE USING (("id" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK (("id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "music_users_own" ON "public"."Users" TO "authenticated" USING (("id" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK (("id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "playlist_items_owner" ON "public"."playlist_songs" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."playlists" "p"
  WHERE (("p"."id" = "playlist_songs"."playlist_id") AND ("p"."user_id" = ( SELECT "auth"."uid"() AS "uid"))))));



CREATE POLICY "playlist_items_owner_guard" ON "public"."playlist_songs" AS RESTRICTIVE TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."playlists" "p"
  WHERE (("p"."id" = "playlist_songs"."playlist_id") AND ("p"."user_id" = ( SELECT "auth"."uid"() AS "uid")))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."playlists" "p"
  WHERE (("p"."id" = "playlist_songs"."playlist_id") AND ("p"."user_id" = ( SELECT "auth"."uid"() AS "uid"))))));



ALTER TABLE "public"."playlist_songs" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."playlists" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "playlists_owner" ON "public"."playlists" TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "playlists_owner_guard" ON "public"."playlists" AS RESTRICTIVE TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



ALTER TABLE "public"."song_genres" ENABLE ROW LEVEL SECURITY;


GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



REVOKE ALL ON FUNCTION "public"."admin_catalog_overview"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_catalog_overview"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."admin_catalog_overview"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."admin_song_page"("p_term" "text", "p_offset" integer, "p_sort" "text", "p_artist" "uuid", "p_album" "uuid", "p_genre" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_song_page"("p_term" "text", "p_offset" integer, "p_sort" "text", "p_artist" "uuid", "p_album" "uuid", "p_genre" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."admin_song_page"("p_term" "text", "p_offset" integer, "p_sort" "text", "p_artist" "uuid", "p_album" "uuid", "p_genre" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."catalog_album_guard"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."catalog_album_guard"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."catalog_legacy_genre"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."catalog_legacy_genre"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."catalog_save_song"("p_data" "jsonb", "p_genres" "uuid"[], "p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."catalog_save_song"("p_data" "jsonb", "p_genres" "uuid"[], "p_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."catalog_save_song"("p_data" "jsonb", "p_genres" "uuid"[], "p_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."catalog_updated_at"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."catalog_updated_at"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."consume_music_catalog_quota"("p_search" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."consume_music_catalog_quota"("p_search" boolean) TO "service_role";
GRANT ALL ON FUNCTION "public"."consume_music_catalog_quota"("p_search" boolean) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."handle_music_new_user"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."handle_music_new_user"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."history_charts"("p_period" "text", "p_local" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."history_charts"("p_period" "text", "p_local" boolean) TO "service_role";
GRANT ALL ON FUNCTION "public"."history_charts"("p_period" "text", "p_local" boolean) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."history_checkpoint"("p_session" "uuid", "p_source" "text", "p_source_id" "text", "p_started" timestamp with time zone, "p_listened_ms" bigint, "p_duration_ms" bigint, "p_artist_id" "text", "p_ended" boolean, "p_expected_owner" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."history_checkpoint"("p_session" "uuid", "p_source" "text", "p_source_id" "text", "p_started" timestamp with time zone, "p_listened_ms" bigint, "p_duration_ms" bigint, "p_artist_id" "text", "p_ended" boolean, "p_expected_owner" "uuid") TO "service_role";
GRANT ALL ON FUNCTION "public"."history_checkpoint"("p_session" "uuid", "p_source" "text", "p_source_id" "text", "p_started" timestamp with time zone, "p_listened_ms" bigint, "p_duration_ms" bigint, "p_artist_id" "text", "p_ended" boolean, "p_expected_owner" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."history_delete"("p_id" "uuid", "p_all" boolean, "p_expected_owner" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."history_delete"("p_id" "uuid", "p_all" boolean, "p_expected_owner" "uuid") TO "service_role";
GRANT ALL ON FUNCTION "public"."history_delete"("p_id" "uuid", "p_all" boolean, "p_expected_owner" "uuid") TO "authenticated";



GRANT ALL ON TABLE "public"."listening_history" TO "service_role";
GRANT SELECT ON TABLE "public"."listening_history" TO "authenticated";



REVOKE ALL ON FUNCTION "public"."history_recent"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."history_recent"() TO "service_role";
GRANT ALL ON FUNCTION "public"."history_recent"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."history_stats"("p_days" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."history_stats"("p_days" integer) TO "service_role";
GRANT ALL ON FUNCTION "public"."history_stats"("p_days" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."is_admin"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."is_admin"() TO "anon";
GRANT ALL ON FUNCTION "public"."is_admin"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."is_admin"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."music_favorite_identity_003"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."music_favorite_identity_003"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."playlist_add_song"("p_playlist" "uuid", "p_source" "text", "p_source_id" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."playlist_add_song"("p_playlist" "uuid", "p_source" "text", "p_source_id" "text") TO "service_role";
GRANT ALL ON FUNCTION "public"."playlist_add_song"("p_playlist" "uuid", "p_source" "text", "p_source_id" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."playlist_items_changed"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."playlist_items_changed"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."playlist_owner_guard"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."playlist_owner_guard"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."playlist_remove_song"("p_playlist" "uuid", "p_item" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."playlist_remove_song"("p_playlist" "uuid", "p_item" "uuid") TO "service_role";
GRANT ALL ON FUNCTION "public"."playlist_remove_song"("p_playlist" "uuid", "p_item" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."playlist_reorder"("p_playlist" "uuid", "p_items" "uuid"[], "p_revision" bigint) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."playlist_reorder"("p_playlist" "uuid", "p_items" "uuid"[], "p_revision" bigint) TO "service_role";
GRANT ALL ON FUNCTION "public"."playlist_reorder"("p_playlist" "uuid", "p_items" "uuid"[], "p_revision" bigint) TO "authenticated";



GRANT SELECT,INSERT,DELETE,MAINTAIN ON TABLE "public"."Favorites" TO "authenticated";
GRANT ALL ON TABLE "public"."Favorites" TO "service_role";



GRANT ALL ON TABLE "public"."Songs" TO "anon";
GRANT ALL ON TABLE "public"."Songs" TO "authenticated";
GRANT ALL ON TABLE "public"."Songs" TO "service_role";



GRANT ALL ON TABLE "public"."Users" TO "anon";
GRANT ALL ON TABLE "public"."Users" TO "authenticated";
GRANT ALL ON TABLE "public"."Users" TO "service_role";



GRANT ALL ON TABLE "public"."admin_users" TO "service_role";



GRANT ALL ON TABLE "public"."albums" TO "service_role";
GRANT SELECT ON TABLE "public"."albums" TO "anon";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."albums" TO "authenticated";



GRANT ALL ON TABLE "public"."artists" TO "service_role";
GRANT SELECT ON TABLE "public"."artists" TO "anon";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."artists" TO "authenticated";



GRANT ALL ON TABLE "public"."genres" TO "service_role";
GRANT SELECT ON TABLE "public"."genres" TO "anon";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."genres" TO "authenticated";



GRANT ALL ON TABLE "public"."listening_history_controls" TO "service_role";



GRANT ALL ON TABLE "public"."listening_history_deleted" TO "service_role";



GRANT ALL ON TABLE "public"."music_catalog_quota" TO "service_role";



GRANT ALL ON TABLE "public"."playlist_songs" TO "service_role";
GRANT SELECT ON TABLE "public"."playlist_songs" TO "authenticated";



GRANT ALL ON TABLE "public"."playlists" TO "service_role";
GRANT SELECT,DELETE ON TABLE "public"."playlists" TO "authenticated";



GRANT INSERT("name"),UPDATE("name") ON TABLE "public"."playlists" TO "authenticated";



GRANT INSERT("description"),UPDATE("description") ON TABLE "public"."playlists" TO "authenticated";



GRANT ALL ON TABLE "public"."song_genres" TO "service_role";
GRANT SELECT ON TABLE "public"."song_genres" TO "anon";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."song_genres" TO "authenticated";



ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";







