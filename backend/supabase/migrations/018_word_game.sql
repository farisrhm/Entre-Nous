begin;
-- « Le mot mystère » : l'un cache un mot, l'autre le retrouve lettre par lettre.
-- Peut être relancé sans danger. Nécessite 015_daily_moments.sql.
create table if not exists public.word_games (
 id uuid primary key,
 author_id uuid not null references auth.users(id) on delete cascade,
 guesser_id uuid not null references auth.users(id) on delete cascade,
 word text not null check(char_length(word) between 2 and 40),
 hint text check(char_length(hint) between 1 and 80),
 -- Lettres proposées, sans accent, dans l'ordre : « EAS ».
 letters text not null default '' check(letters ~ '^[A-Z]*$'),
 status text not null default 'playing' check(status in ('playing','won','lost')),
 created_at timestamptz not null default now(),
 finished_at timestamptz,
 check(author_id<>guesser_id),
 check((status='playing')=(finished_at is null))
);
-- Un seul mot en attente par auteur ; chacun peut en cacher un à l'autre en même temps.
create unique index if not exists word_games_one_open on public.word_games(author_id) where status='playing';
create index if not exists word_games_recent on public.word_games(created_at desc);
alter table public.word_games enable row level security;
-- Aucun accès direct : le mot ne sort que par les fonctions ci-dessous, une fois la partie finie.
revoke all on public.word_games from public,anon,authenticated;
grant all on public.word_games to service_role;

-- « cœur » se joue C O E U R : une case par lettre à trouver.
create or replace function public.word_game_spell(p text) returns text
language sql immutable set search_path='' as $$
 select replace(replace(replace(replace(p,'œ','oe'),'Œ','OE'),'æ','ae'),'Æ','AE');
$$;
-- É, è, ê… comptent comme E.
create or replace function public.word_game_fold(p text) returns text
language sql immutable set search_path='' as $$
 select upper(translate(public.word_game_spell(p),
  'àâäáãåçèéêëìíîïñòóôöõùúûüýÿÀÂÄÁÃÅÇÈÉÊËÌÍÎÏÑÒÓÔÖÕÙÚÛÜÝŸ',
  'aaaaaaceeeeiiiinooooouuuuyyAAAAAACEEEEIIIINOOOOOUUUUYY'));
$$;
create or replace function public.word_game_mistakes(p_word text,p_letters text) returns integer
language sql immutable set search_path='' as $$
 select count(*)::integer from regexp_split_to_table(p_letters,'') l
 where l<>'' and strpos(public.word_game_fold(p_word),l)=0;
$$;

-- Ce que la personne connectée a le droit de voir, et rien de plus.
create or replace function public.word_game_view(p_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',g.id,'mine',g.author_id=auth.uid(),
  'author',a.display_name,'guesser',b.display_name,'hint',g.hint,'status',g.status,
  'letters',g.letters,'mistakes',public.word_game_mistakes(g.word,g.letters),
  'created_at',g.created_at,'finished_at',g.finished_at,
  'word',case when shown.all_of_it then g.word end,
  'cells',(select jsonb_agg(case when shown.all_of_it or f.l !~ '^[A-Z]$' or strpos(g.letters,f.l)>0 then c end order by n)
   from regexp_split_to_table(public.word_game_spell(g.word),'') with ordinality x(c,n)
   cross join lateral (select public.word_game_fold(c) l) f))
 from public.word_games g
 cross join lateral (select g.status<>'playing' or g.author_id=auth.uid() all_of_it) shown
 join public.couple_members a on a.couple_id='couple' and a.user_id=g.author_id
 join public.couple_members b on b.couple_id='couple' and b.user_id=g.guesser_id
 where g.id=p_id and auth.uid() in (g.author_id,g.guesser_id);
$$;

create or replace function public.word_game_get(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v jsonb;
begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé'; end if;
 v:=public.word_game_view(p_id);
 if v is null then raise exception 'Cette partie n’existe plus'; end if;
 return v;
end; $$;

-- Les parties en cours d'abord, puis les dernières terminées.
create or replace function public.word_game_list() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé'; end if;
 return coalesce((select jsonb_agg(v order by n) from (
  select public.word_game_view(id) v,row_number() over(order by status<>'playing',created_at desc) n
  from public.word_games where auth.uid() in (author_id,guesser_id)
  order by n limit 40) games where v is not null),'[]'::jsonb);
end; $$;

-- p_id vient du téléphone : renvoyer la même demande après une coupure ne crée rien en double.
create or replace function public.word_game_create(p_id uuid,p_word text,p_hint text default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare w text; h text; folded text; partner uuid;
begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé'; end if;
 if p_id is null then raise exception 'Partie invalide'; end if;
 perform pg_advisory_xact_lock(hashtextextended('word_game:'||auth.uid()::text,0));
 if exists(select 1 from public.word_games where id=p_id and author_id=auth.uid()) then return public.word_game_view(p_id); end if;
 w:=btrim(regexp_replace(translate(normalize(coalesce(p_word,''),NFC),'‐‑–—','----'),'\s+',' ','g'));
 h:=nullif(btrim(regexp_replace(normalize(coalesce(p_hint,''),NFC),'\s+',' ','g')),'');
 folded:=public.word_game_fold(w);
 if char_length(w)>40 then raise exception 'Choisis un mot de 40 caractères maximum'; end if;
 if folded !~ '^[-A-Z0-9 ''’‘.,!?:&]*$' then raise exception 'Utilise seulement des lettres, des chiffres et une ponctuation simple'; end if;
 if char_length(regexp_replace(folded,'[^A-Z]','','g'))<2 then raise exception 'Il faut au moins deux lettres à deviner'; end if;
 if char_length(h)>80 then raise exception 'Choisis un indice de 80 caractères maximum'; end if;
 if exists(select 1 from public.word_games where author_id=auth.uid() and status='playing') then
  raise exception 'Ton mot précédent attend encore d’être trouvé'; end if;
 select user_id into partner from public.couple_members where couple_id='couple' and user_id<>auth.uid();
 insert into public.word_games(id,author_id,guesser_id,word,hint) values(p_id,auth.uid(),partner,w,h);
 insert into public.wedding_notification_queue(event,actor_id,recipient_id,activity_key)
 values('word_game',auth.uid(),partner,p_id::text) on conflict do nothing;
 return public.word_game_view(p_id);
end; $$;

-- Sept pétales, sept erreurs. Une lettre déjà proposée ne coûte rien.
create or replace function public.word_game_guess(p_id uuid,p_letter text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare g public.word_games; l text; result text:='playing';
begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé'; end if;
 select * into g from public.word_games where id=p_id and guesser_id=auth.uid() for update;
 if g.id is null then raise exception 'Cette partie n’existe plus'; end if;
 l:=public.word_game_fold(normalize(coalesce(p_letter,''),NFC));
 if l !~ '^[A-Z]$' then raise exception 'Choisis une seule lettre'; end if;
 if g.status<>'playing' or strpos(g.letters,l)>0 then return public.word_game_view(p_id); end if;
 g.letters:=g.letters||l;
 if translate(public.word_game_fold(g.word),g.letters,'') !~ '[A-Z]' then result:='won';
 elsif public.word_game_mistakes(g.word,g.letters)>=7 then result:='lost'; end if;
 update public.word_games set letters=g.letters,status=result,
  finished_at=case when result<>'playing' then now() end where id=p_id;
 if result<>'playing' then
  insert into public.wedding_notification_queue(event,actor_id,recipient_id,activity_key)
  values('word_game_done',auth.uid(),g.author_id,p_id::text) on conflict do nothing;
 end if;
 return public.word_game_view(p_id);
end; $$;

revoke all on function public.word_game_spell(text),public.word_game_fold(text),public.word_game_mistakes(text,text),
 public.word_game_view(uuid),public.word_game_get(uuid),public.word_game_list(),
 public.word_game_create(uuid,text,text),public.word_game_guess(uuid,text) from public,anon,authenticated;
grant execute on function public.word_game_get(uuid),public.word_game_list(),
 public.word_game_create(uuid,text,text),public.word_game_guess(uuid,text) to authenticated;

-- Notifications, par la file privée existante.
alter table public.wedding_notification_preferences add column if not exists word_game boolean not null default true;
alter table public.wedding_notification_queue drop constraint if exists wedding_notification_queue_event_check;
alter table public.wedding_notification_queue add constraint wedding_notification_queue_event_check check(event in
 ('thought','memory','dua','letter','letter_ready','voucher','sign','sign_reply','cinema_added','cinema_invite','cinema_match','quiz_turn','quiz_ready','quiz_reminder','cinema_reminder','moment','moment_ready','word_game','word_game_done'));
alter table public.wedding_notification_queue drop constraint if exists notification_source_check;
alter table public.wedding_notification_queue add constraint notification_source_check check(
 (activity_key is not null and actor_id is not null and entry_uuid is null and voucher_event_id is null and sign_id is null
 and event in ('cinema_added','cinema_invite','cinema_match','quiz_turn','quiz_ready','quiz_reminder','cinema_reminder','moment','moment_ready','word_game','word_game_done')) or
 (activity_key is null and (
 (event in('sign','sign_reply') and sign_id is not null and entry_uuid is null and voucher_event_id is null) or
 (event='voucher' and voucher_event_id is not null and entry_uuid is null and sign_id is null) or
 (event in('thought','memory','dua','letter','letter_ready') and entry_uuid is not null and voucher_event_id is null and sign_id is null))));

-- Même fonction qu'en 015, avec le mot mystère en plus. Le mot ne part jamais vers la notification.
create or replace function public.wedding_resolve_activity(p_job uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare q public.wedding_notification_queue; g public.word_games; sent integer; own boolean;
begin
 select * into q from public.wedding_notification_queue where id=p_job;
 if q.event in('word_game','word_game_done') then
  select * into g from public.word_games where id=q.activity_key::uuid;
  -- Inutile d'inviter quelqu'un qui a déjà commencé.
  if g.id is null or (q.event='word_game' and (g.status<>'playing' or g.letters<>''))
   or (q.event='word_game_done' and g.status='playing') then return null; end if;
  return jsonb_build_object('id',q.id,'entry_id',q.activity_key,'kind','word_game','author_id',q.actor_id,
   'fields',case when q.event='word_game_done' then jsonb_build_object('won',g.status='won') else '{}'::jsonb end);
 end if;
 if q.event is null or q.event not in('moment','moment_ready') then return public.wedding_resolve_other_activity(p_job); end if;
 select count(*),coalesce(bool_or(user_id=q.recipient_id),false) into sent,own
 from public.couple_moment_photos where day=q.activity_key::date;
 if (q.event='moment' and (own or q.activity_key::date is distinct from public.current_moment()))
  or (q.event='moment_ready' and sent<2) then return null; end if;
 return jsonb_build_object('id',q.id,'entry_id',q.activity_key,'kind','moment','author_id',q.actor_id,'fields','{}'::jsonb);
end; $$;
revoke all on function public.wedding_resolve_activity(uuid) from public,anon,authenticated;
grant execute on function public.wedding_resolve_activity(uuid) to service_role;
commit;
