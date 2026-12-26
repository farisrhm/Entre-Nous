begin;
-- Remote content for the 30 calendar envelopes. No row = content built into the app.
create table public.calendar_surprises (
 day smallint primary key check(day between 1 and 30),
 title text not null check(char_length(btrim(title)) between 1 and 120),
 message text not null default '' check(char_length(message)<=4000),
 link text check(char_length(link)<=2000 and link ~ '^https://[^[:space:]/@?#]+\.[^[:space:]/@?#]+([/?#][^[:space:]]*)?$'),
 link_label text check(char_length(btrim(link_label)) between 1 and 40),
 photo text,
 updated_by uuid not null references auth.users(id),
 updated_at timestamptz not null default now(),
 check(btrim(message)<>'' or link is not null or photo is not null)
);
alter table public.calendar_surprises enable row level security;
revoke all on public.calendar_surprises from public,anon,authenticated;
grant select on public.calendar_surprises to authenticated;
grant all on public.calendar_surprises to service_role;

-- Only Faris prepares the envelopes.
create function public.is_surprise_author() returns boolean
language sql stable security definer set search_path='' as $$
 select public.is_wedding_member() and exists(select 1 from public.couple_members
  where couple_id='couple' and user_id=auth.uid() and lower(btrim(display_name))='faris');
$$;
revoke all on function public.is_surprise_author() from public,anon;
grant execute on function public.is_surprise_author() to authenticated;

-- Envelope 1 opens on 25 December 2026 at midnight in Paris, then one a day.
-- A locked envelope is never sent to the other member, even outside the app.
create policy calendar_surprises_read on public.calendar_surprises for select to authenticated
 using(public.is_wedding_member() and (public.is_surprise_author()
  or now()>=timestamptz '2026-12-24 23:00:00+00'+make_interval(hours=>24*(day-1))));

create function public.save_calendar_surprise(
 p_day integer,p_title text,p_message text,p_link text,p_link_label text,p_photo text
) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.is_surprise_author() then raise exception 'Accès refusé'; end if;
 if p_photo is not null and p_photo !~ ('^storage:wedding-photos/'||auth.uid()::text||'/[0-9a-f]{32}\.(jpeg|png|webp)$') then
  raise exception 'Photo invalide'; end if;
 insert into public.calendar_surprises(day,title,message,link,link_label,photo,updated_by)
 values(p_day,btrim(p_title),coalesce(btrim(p_message),''),p_link,p_link_label,p_photo,auth.uid())
 on conflict(day) do update set title=excluded.title,message=excluded.message,link=excluded.link,
  link_label=excluded.link_label,photo=excluded.photo,updated_by=excluded.updated_by,updated_at=now();
end; $$;
create function public.reset_calendar_surprise(p_day integer) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not public.is_surprise_author() then raise exception 'Accès refusé'; end if;
 delete from public.calendar_surprises where day=p_day;
end; $$;
revoke all on function public.save_calendar_surprise(integer,text,text,text,text,text),public.reset_calendar_surprise(integer) from public,anon;
grant execute on function public.save_calendar_surprise(integer,text,text,text,text,text),public.reset_calendar_surprise(integer) to authenticated;
commit;
