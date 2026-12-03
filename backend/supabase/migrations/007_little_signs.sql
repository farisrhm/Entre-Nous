begin;
create table public.little_signs (
 id uuid primary key,
 sender_id uuid not null references auth.users(id),
 recipient_id uuid not null references auth.users(id),
 gesture jsonb not null,
 reply jsonb,
 created_at timestamptz not null default now(),
 replied_at timestamptz,
 check(sender_id<>recipient_id),
 check((reply is null)=(replied_at is null))
);
create index little_signs_created on public.little_signs(created_at desc,id);
create table public.little_sign_favorites (
 sign_id uuid references public.little_signs(id) on delete cascade,
 user_id uuid references auth.users(id) on delete cascade,
 primary key(sign_id,user_id)
);
alter table public.little_signs enable row level security;
alter table public.little_sign_favorites enable row level security;
revoke all on public.little_signs,public.little_sign_favorites from public,anon,authenticated;
grant select on public.little_signs,public.little_sign_favorites to authenticated;
grant all on public.little_signs,public.little_sign_favorites to service_role;
create policy signs_read on public.little_signs for select to authenticated
 using(public.is_wedding_member() and auth.uid() in(sender_id,recipient_id));
create policy signs_favorites_read on public.little_sign_favorites for select to authenticated
 using(user_id=auth.uid() and exists(select 1 from public.little_signs s where s.id=sign_id));

-- Fixed square coordinates and absolute milliseconds, including inter-stroke pauses.
create function public.validate_little_gesture(g jsonb) returns void
language plpgsql set search_path='' as $$
declare stroke jsonb; point jsonb; previous numeric:=-1; n integer:=0; x numeric; y numeric; t numeric;
begin
 if g is null or jsonb_typeof(g)<>'object' or g->>'version' is distinct from '1'
   or jsonb_typeof(g->'strokes') is distinct from 'array' or octet_length(g::text)>240000 then raise exception 'Tracé invalide'; end if;
 if jsonb_array_length(g->'strokes') not between 1 and 80 then raise exception 'Nombre de traits invalide'; end if;
 for stroke in select value from jsonb_array_elements(g->'strokes') loop
  if jsonb_typeof(stroke)<>'array' or jsonb_array_length(stroke)<1 then raise exception 'Trait vide'; end if;
  for point in select value from jsonb_array_elements(stroke) loop
   if jsonb_typeof(point)<>'array' or jsonb_array_length(point)<>3 or
      jsonb_typeof(point->0)<>'number' or jsonb_typeof(point->1)<>'number' or jsonb_typeof(point->2)<>'number' then raise exception 'Point invalide'; end if;
   x:=(point->>0)::numeric;y:=(point->>1)::numeric;t:=(point->>2)::numeric;
   if x<0 or x>1 or y<0 or y>1 or t<0 or t>120000 or t<>trunc(t) or t<previous then raise exception 'Coordonnées ou temps invalides'; end if;
   if n=0 and t<>0 then raise exception 'Le tracé doit commencer à zéro'; end if;
   n:=n+1;previous:=t;
   if n>6000 then raise exception 'Tracé trop long'; end if;
  end loop;
 end loop;
end; $$;
revoke all on function public.validate_little_gesture(jsonb) from public,anon,authenticated;

create function public.send_little_sign(p_id uuid,p_gesture jsonb,p_reply boolean default false) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); partner uuid; s public.little_signs;
begin
 if actor is null or not public.is_wedding_member() then raise exception 'Accès refusé'; end if;
 if p_id is null or p_reply is null then raise exception 'Signe invalide'; end if;
 if (select count(*) from public.couple_members where couple_id='couple')<>2 then raise exception 'Espace incomplet'; end if;
 select user_id into partner from public.couple_members where couple_id='couple' and user_id<>actor;
 perform public.validate_little_gesture(p_gesture);
 perform pg_advisory_xact_lock(hashtextextended('little-sign:'||p_id::text,0));
 select * into s from public.little_signs where id=p_id;
 if p_reply then
  if s.id is null or s.recipient_id<>actor or s.sender_id<>partner then raise exception 'Réponse non autorisée'; end if;
  if s.reply is not null then
   if s.reply=p_gesture then return; end if;
   raise exception 'Cette réponse a déjà été envoyée';
  end if;
  update public.little_signs set reply=p_gesture,replied_at=now() where id=p_id;
 else
  if s.id is not null then
   if s.sender_id=actor and s.recipient_id=partner and s.gesture=p_gesture then return; end if;
   raise exception 'Ce signe est déjà scellé';
  end if;
  insert into public.little_signs(id,sender_id,recipient_id,gesture) values(p_id,actor,partner,p_gesture);
 end if;
end; $$;
create function public.favorite_little_sign(p_id uuid,p_favorite boolean) returns void
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.is_wedding_member() or not exists(
 select 1 from public.little_signs where id=p_id and auth.uid() in(sender_id,recipient_id)) then raise exception 'Accès refusé'; end if;
 if p_favorite then insert into public.little_sign_favorites values(p_id,auth.uid()) on conflict do nothing;
 else delete from public.little_sign_favorites where sign_id=p_id and user_id=auth.uid();end if;
end; $$;
revoke all on function public.send_little_sign(uuid,jsonb,boolean),public.favorite_little_sign(uuid,boolean) from public,anon;
grant execute on function public.send_little_sign(uuid,jsonb,boolean),public.favorite_little_sign(uuid,boolean) to authenticated;

alter table public.wedding_notification_preferences add column sign boolean not null default true;
alter table public.wedding_notification_queue add column sign_id uuid references public.little_signs(id) on delete cascade;
alter table public.wedding_notification_queue add constraint sign_event_unique unique(sign_id,event);
alter table public.wedding_notification_queue drop constraint wedding_notification_queue_event_check;
alter table public.wedding_notification_queue add constraint wedding_notification_queue_event_check
 check(event in ('thought','memory','dua','letter','letter_ready','voucher','sign','sign_reply'));
alter table public.wedding_notification_queue drop constraint notification_source_check;
alter table public.wedding_notification_queue add constraint notification_source_check check(
 (event in('sign','sign_reply') and sign_id is not null and entry_uuid is null and voucher_event_id is null) or
 (event='voucher' and sign_id is null and voucher_event_id is not null and entry_uuid is null) or
 (event not in('sign','sign_reply','voucher') and sign_id is null and entry_uuid is not null and voucher_event_id is null));
create function public.enqueue_little_sign() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_op='INSERT' then
 insert into public.wedding_notification_queue(recipient_id,event,sign_id) values(new.recipient_id,'sign',new.id);
 elsif old.reply is null and new.reply is not null then
 insert into public.wedding_notification_queue(recipient_id,event,sign_id) values(new.sender_id,'sign_reply',new.id);
 end if;
 return new;
end; $$;
revoke all on function public.enqueue_little_sign() from public,anon,authenticated;
create trigger little_sign_outbox after insert or update on public.little_signs for each row execute function public.enqueue_little_sign();
commit;
