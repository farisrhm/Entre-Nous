begin;
-- « L'instant de nous »: one shared photo moment a day, at a surprise time.
-- Times are drawn here once, and stay private until they come.
create table public.couple_moments (
 day date primary key,
 opens_at timestamptz not null
);
create table public.couple_moment_photos (
 day date not null references public.couple_moments(day) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 photo text not null,
 -- Shared by the original and its thumbnail: USER_UUID/IDENTIFIER.
 object_key text generated always as (split_part(substr(photo,length('storage:wedding-photos/')+1),'.',1)) stored unique,
 sent_at timestamptz not null default now(),
 primary key(day,user_id)
);
alter table public.couple_moments enable row level security;
alter table public.couple_moment_photos enable row level security;
-- No direct access: a pending time or a sealed photo must never leak.
revoke all on public.couple_moments,public.couple_moment_photos from public,anon,authenticated;
grant all on public.couple_moments,public.couple_moment_photos to service_role;

-- From the day after installation to the wedding, between 10:00 and 21:00 in Paris.
insert into public.couple_moments(day,opens_at)
select d::date,date_trunc('minute',(d::date+time '10:00'+random()*interval '11 hours') at time zone 'Europe/Paris')
from generate_series((now() at time zone 'Europe/Paris')::date+1,date '2027-01-23',interval '1 day') d;

create function public.current_moment() returns date
language sql stable security definer set search_path='' as $$
 select max(day) from public.couple_moments where opens_at<=now();
$$;
revoke all on function public.current_moment() from public,anon,authenticated;

-- The other's photo appears only once the caller has sent their own.
create function public.list_moments()
returns table(day date,opens_at timestamptz,mine text,theirs text,partner_sent boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 if not public.is_wedding_member() then raise exception 'Accès refusé'; end if;
 return query select m.day,m.opens_at,own.photo,
  case when own.photo is not null then other.photo end,other.photo is not null
 from public.couple_moments m
 left join public.couple_moment_photos own on own.day=m.day and own.user_id=auth.uid()
 left join public.couple_moment_photos other on other.day=m.day and other.user_id<>auth.uid()
 where m.opens_at<=now() order by m.day desc;
end; $$;

-- A moment stays open until the next one. A photo is final: sending twice changes nothing.
create function public.send_moment(p_day date,p_photo text) returns void
language plpgsql security definer set search_path='' as $$
declare partner uuid;
begin
 if not public.is_wedding_member() then raise exception 'Accès refusé'; end if;
 -- Serializes both partners, so exactly one of them completes the pair.
 perform 1 from public.couple_moments where day=p_day for update;
 if exists(select 1 from public.couple_moment_photos where day=p_day and user_id=auth.uid()) then return; end if;
 if p_day is distinct from public.current_moment() then raise exception 'Cet instant est terminé'; end if;
 if p_photo is null or p_photo !~ ('^storage:wedding-photos/'||auth.uid()::text||'/[0-9a-f]{32}\.(jpeg|png|webp)$')
  or not exists(select 1 from storage.objects where bucket_id='wedding-photos' and 'storage:wedding-photos/'||name=p_photo) then
  raise exception 'Photo invalide'; end if;
 insert into public.couple_moment_photos(day,user_id,photo) values(p_day,auth.uid(),p_photo);
 select user_id into partner from public.couple_moment_photos where day=p_day and user_id<>auth.uid();
 if partner is not null then
  insert into public.wedding_notification_queue(event,actor_id,recipient_id,activity_key)
  values('moment_ready',auth.uid(),partner,p_day::text) on conflict do nothing;
 end if;
end; $$;
revoke all on function public.list_moments(),public.send_moment(date,text) from public,anon;
grant execute on function public.list_moments(),public.send_moment(date,text) to authenticated;

-- The private bucket is readable by both members: seal the file itself too.
create function public.moment_photo_visible(p_name text) returns boolean
language sql stable security definer set search_path='' as $$
 select not exists(select 1 from public.couple_moment_photos p
  where p.object_key=split_part(p_name,'.',1) and p.user_id is distinct from auth.uid()
  and not exists(select 1 from public.couple_moment_photos own where own.day=p.day and own.user_id=auth.uid()));
$$;
revoke all on function public.moment_photo_visible(text) from public,anon;
grant execute on function public.moment_photo_visible(text) to authenticated;
create policy wedding_photos_moment_guard on storage.objects as restrictive for select to authenticated
using (bucket_id<>'wedding-photos' or public.moment_photo_visible(name));

-- Notifications, through the existing private queue.
alter table public.wedding_notification_preferences add column moment boolean not null default true;
alter table public.wedding_notification_queue drop constraint wedding_notification_queue_event_check;
alter table public.wedding_notification_queue add constraint wedding_notification_queue_event_check check(event in
 ('thought','memory','dua','letter','letter_ready','voucher','sign','sign_reply','cinema_added','cinema_invite','cinema_match','quiz_turn','quiz_ready','quiz_reminder','cinema_reminder','moment','moment_ready'));
alter table public.wedding_notification_queue drop constraint notification_source_check;
alter table public.wedding_notification_queue add constraint notification_source_check check(
 (activity_key is not null and actor_id is not null and entry_uuid is null and voucher_event_id is null and sign_id is null
 and event in ('cinema_added','cinema_invite','cinema_match','quiz_turn','quiz_ready','quiz_reminder','cinema_reminder','moment','moment_ready')) or
 (activity_key is null and (
 (event in('sign','sign_reply') and sign_id is not null and entry_uuid is null and voucher_event_id is null) or
 (event='voucher' and voucher_event_id is not null and entry_uuid is null and sign_id is null) or
 (event in('thought','memory','dua','letter','letter_ready') and entry_uuid is not null and voucher_event_id is null and sign_id is null))));

-- Both members are called at the same minute; no late burst after an outage.
create function public.wedding_schedule_moments() returns void
language sql security definer set search_path='' as $$
 insert into public.wedding_notification_queue(event,actor_id,recipient_id,activity_key)
 select 'moment',other.user_id,m.user_id,c.day::text
 from public.couple_moments c
 join public.couple_members m on m.couple_id='couple'
 join public.couple_members other on other.couple_id='couple' and other.user_id<>m.user_id
 where c.opens_at<=now() and c.opens_at>now()-interval '20 minutes'
 on conflict do nothing;
$$;
revoke all on function public.wedding_schedule_moments() from public,anon,authenticated;

-- Moments are resolved here; every other activity keeps its existing rules.
alter function public.wedding_resolve_activity(uuid) rename to wedding_resolve_other_activity;
create function public.wedding_resolve_activity(p_job uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare q public.wedding_notification_queue; sent integer; own boolean;
begin
 select * into q from public.wedding_notification_queue where id=p_job;
 if q.event is null or q.event not in('moment','moment_ready') then return public.wedding_resolve_other_activity(p_job); end if;
 select count(*),coalesce(bool_or(user_id=q.recipient_id),false) into sent,own
 from public.couple_moment_photos where day=q.activity_key::date;
 if (q.event='moment' and (own or q.activity_key::date is distinct from public.current_moment()))
  or (q.event='moment_ready' and sent<2) then return null; end if;
 return jsonb_build_object('id',q.id,'entry_id',q.activity_key,'kind','moment','author_id',q.actor_id,'fields','{}'::jsonb);
end; $$;
revoke all on function public.wedding_resolve_activity(uuid),public.wedding_resolve_other_activity(uuid) from public,anon,authenticated;
grant execute on function public.wedding_resolve_activity(uuid) to service_role;

create or replace function public.wedding_dispatch_tick() returns bigint
language plpgsql security definer set search_path='' as $$declare secret text;endpoint text;request_id bigint;begin
 perform public.wedding_schedule_activity_reminders();
 perform public.wedding_schedule_moments();
 select decrypted_secret into secret from vault.decrypted_secrets where name='wedding_push_dispatch_secret' limit 1;
 select decrypted_secret into endpoint from vault.decrypted_secrets where name='wedding_push_dispatch_url' limit 1;
 if secret is null or endpoint is null then return null;end if;
 if not exists(select 1 from public.wedding_notification_queue where available_at<=now() and attempts<8 and (status='pending' or (status='processing' and locked_at<now()-interval '5 minutes'))) then return null;end if;
 select net.http_post(url:=endpoint,headers:=jsonb_build_object('Authorization','Bearer '||secret,'Content-Type','application/json'),body:='{}'::jsonb,timeout_milliseconds:=120000) into request_id;
 return request_id;
end;$$;
revoke all on function public.wedding_dispatch_tick() from public,anon,authenticated;
commit;
