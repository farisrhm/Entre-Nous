begin;
-- Keep existing movie identifiers and foreign keys unchanged. TV identifiers use
-- the negative namespace internally; TMDB requests always use abs(tmdb_id).
alter table public.cinema_movies drop constraint cinema_movies_tmdb_id_check;
alter table public.cinema_movies add constraint cinema_media_id_check check(tmdb_id<>0 and tmdb_id>-2147483648);
alter table public.cinema_movies add column media_type text generated always as (case when tmdb_id<0 then 'tv' else 'movie' end) stored;
alter table public.cinema_movies add column source_id integer generated always as (abs(tmdb_id)) stored;

alter table public.wedding_notification_preferences
 add column quiz boolean not null default true,
 add column cinema boolean not null default true,
 add column quiz_reminder boolean not null default false,
 add column cinema_reminder boolean not null default false,
 add column quiz_reminder_time text not null default '20:00' check(quiz_reminder_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
 add column cinema_reminder_time text not null default '20:30' check(cinema_reminder_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$');
alter table public.wedding_notification_queue
 add column activity_key text,
 add column actor_id uuid references auth.users(id) on delete cascade,
 add column activity_data jsonb not null default '{}',
 add constraint activity_unique unique(event,recipient_id,activity_key);
alter table public.wedding_notification_queue drop constraint wedding_notification_queue_event_check;
alter table public.wedding_notification_queue add constraint wedding_notification_queue_event_check check(event in
 ('thought','memory','dua','letter','letter_ready','voucher','sign','sign_reply','cinema_added','cinema_invite','cinema_match','quiz_turn','quiz_ready','quiz_reminder','cinema_reminder'));
alter table public.wedding_notification_queue drop constraint notification_source_check;
alter table public.wedding_notification_queue add constraint notification_source_check check(
 (activity_key is not null and actor_id is not null and entry_uuid is null and voucher_event_id is null and sign_id is null
 and event in ('cinema_added','cinema_invite','cinema_match','quiz_turn','quiz_ready','quiz_reminder','cinema_reminder')) or
 (activity_key is null and (
 (event in('sign','sign_reply') and sign_id is not null and entry_uuid is null and voucher_event_id is null) or
 (event='voucher' and voucher_event_id is not null and entry_uuid is null and sign_id is null) or
 (event in('thought','memory','dua','letter','letter_ready') and entry_uuid is not null and voucher_event_id is null and sign_id is null))));

create function public.wedding_enqueue_activity() returns trigger
language plpgsql security definer set search_path='' as $$
declare partner uuid; actor uuid; kind text; target text;
begin
 if (select count(*) from public.couple_members where couple_id='couple')<>2 then return new;end if;
 if tg_table_name='cinema_movies' then actor:=new.added_by;kind:='cinema_added';target:=new.tmdb_id::text;
 elsif tg_table_name='cinema_rounds' then
  if tg_op='INSERT' then actor:=new.started_by;kind:='cinema_invite';target:=new.id::text;
  elsif new.status='matched' and old.status<>'matched' then
   insert into public.wedding_notification_queue(event,actor_id,recipient_id,activity_key)
   select 'cinema_match',other.user_id,m.user_id,new.id::text from public.couple_members m
    join public.couple_members other on other.couple_id=m.couple_id and other.user_id<>m.user_id where m.couple_id='couple'
   on conflict do nothing;return new;
  else return new;end if;
 else
  if new.submitted_at is null then return new;end if;
  if tg_op='UPDATE' and old.submitted_at is not null then return new;end if;
  actor:=new.user_id;target:=new.day::text;
  select user_id into partner from public.couple_members where couple_id='couple' and user_id<>actor;
  kind:=case when exists(select 1 from public.daily_quiz_answers where day=new.day and user_id=partner and submitted_at is not null) then 'quiz_ready' else 'quiz_turn' end;
 end if;
 if not exists(select 1 from public.couple_members where couple_id='couple' and user_id=actor) then return new;end if;
 select user_id into partner from public.couple_members where couple_id='couple' and user_id<>actor;
 insert into public.wedding_notification_queue(event,actor_id,recipient_id,activity_key) values(kind,actor,partner,target) on conflict do nothing;
 return new;
end;$$;
revoke all on function public.wedding_enqueue_activity() from public,anon,authenticated;
create trigger cinema_added_outbox after insert on public.cinema_movies for each row execute function public.wedding_enqueue_activity();
create trigger cinema_round_outbox after insert or update on public.cinema_rounds for each row execute function public.wedding_enqueue_activity();
create trigger quiz_outbox after insert or update on public.daily_quiz_answers for each row execute function public.wedding_enqueue_activity();

-- Opt-in daily reminders. Exact Paris minute, no catch-up burst, one per local day.
create function public.wedding_schedule_activity_reminders() returns void
language plpgsql security definer set search_path='' as $$declare local_now timestamp:=now() at time zone 'Europe/Paris';begin
 insert into public.wedding_notification_queue(event,actor_id,recipient_id,activity_key,activity_data)
 select v.event,p.user_id,p.user_id,local_now::date::text,jsonb_build_object('time',v.at_time)
 from public.wedding_notification_preferences p join public.couple_members m on m.user_id=p.user_id and m.couple_id='couple'
 cross join lateral (values('quiz_reminder',p.quiz_reminder,p.quiz_reminder_time),('cinema_reminder',p.cinema_reminder,p.cinema_reminder_time)) v(event,enabled,at_time)
 where p.enabled and v.enabled and v.at_time=to_char(local_now,'HH24:MI')
 and (select count(*) from public.couple_members where couple_id='couple')=2
 and ((v.event='quiz_reminder' and exists(select 1 from public.daily_quiz_settings where starts_on<=local_now::date)
  and not exists(select 1 from public.daily_quiz_answers a where a.day=local_now::date and a.user_id=p.user_id and a.submitted_at is not null))
 or (v.event='cinema_reminder' and exists(select 1 from public.cinema_movies where watched_at is null)))
 on conflict do nothing;
end;$$;
revoke all on function public.wedding_schedule_activity_reminders() from public,anon,authenticated;

-- Resolve current content at delivery time: stale invites and completed quiz reminders disappear.
create function public.wedding_resolve_activity(p_job uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare q public.wedding_notification_queue; own_done boolean; other_done boolean; movie public.cinema_movies; r public.cinema_rounds; pref public.wedding_notification_preferences; k text;begin
 select * into q from public.wedding_notification_queue where id=p_job;
 if q.activity_key is null then return null;end if;
 if q.event like 'quiz_%' then
  if q.activity_key::date>(now() at time zone 'Europe/Paris')::date then return null;end if;
  select exists(select 1 from public.daily_quiz_answers where day=q.activity_key::date and user_id=q.recipient_id and submitted_at is not null) into own_done;
  select exists(select 1 from public.daily_quiz_answers where day=q.activity_key::date and user_id<>q.recipient_id and submitted_at is not null) into other_done;
  if (q.event in('quiz_turn','quiz_reminder') and own_done) or (q.event='quiz_turn' and not other_done) or (q.event='quiz_ready' and not(own_done and other_done)) then return null;end if;
  k:='quiz';
 elsif q.event='cinema_added' then
  select * into movie from public.cinema_movies where tmdb_id=q.activity_key::integer and added_by=q.actor_id;
  if movie.tmdb_id is null then return null;end if;k:='cinema';
 elsif q.event in ('cinema_invite','cinema_match') then
  select * into r from public.cinema_rounds where id=q.activity_key::uuid;
  if r.id is null or (q.event='cinema_invite' and (r.status<>'active' or r.started_by<>q.actor_id)) or (q.event='cinema_match' and r.status<>'matched') then return null;end if;k:='cinema';
 else k:='cinema';if not exists(select 1 from public.cinema_movies where watched_at is null) then return null;end if;
 end if;
 if q.event in('quiz_reminder','cinema_reminder') then
  select * into pref from public.wedding_notification_preferences where user_id=q.recipient_id;
  if q.activity_key<>(now() at time zone 'Europe/Paris')::date::text or now()-q.created_at>interval '20 minutes'
   or q.activity_data->>'time'<>(case when q.event='quiz_reminder' then pref.quiz_reminder_time else pref.cinema_reminder_time end) then return null;end if;
 end if;
 return jsonb_build_object('id',q.id,'entry_id',q.activity_key,'kind',k,'author_id',q.actor_id,
  'fields',jsonb_build_object('title',left(movie.metadata->>'title',150),'media_type',movie.media_type));
end;$$;
revoke all on function public.wedding_resolve_activity(uuid) from public,anon,authenticated;
grant execute on function public.wedding_resolve_activity(uuid) to service_role;
-- Run reminders before the normal dispatcher evaluates the queue.
create or replace function public.wedding_dispatch_tick() returns bigint
language plpgsql security definer set search_path='' as $$declare secret text;endpoint text;request_id bigint;begin
 perform public.wedding_schedule_activity_reminders();
 select decrypted_secret into secret from vault.decrypted_secrets where name='wedding_push_dispatch_secret' limit 1;
 select decrypted_secret into endpoint from vault.decrypted_secrets where name='wedding_push_dispatch_url' limit 1;
 if secret is null or endpoint is null then return null;end if;
 if not exists(select 1 from public.wedding_notification_queue where available_at<=now() and attempts<8 and (status='pending' or (status='processing' and locked_at<now()-interval '5 minutes'))) then return null;end if;
 select net.http_post(url:=endpoint,headers:=jsonb_build_object('Authorization','Bearer '||secret,'Content-Type','application/json'),body:='{}'::jsonb,timeout_milliseconds:=120000) into request_id;
 return request_id;
end;$$;
revoke all on function public.wedding_dispatch_tick() from public,anon,authenticated;
commit;
