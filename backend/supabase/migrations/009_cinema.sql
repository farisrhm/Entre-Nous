begin;
create table public.cinema_movies (
 tmdb_id integer primary key check(tmdb_id>0),
 metadata jsonb not null,
 added_by uuid not null references auth.users(id),
 added_at timestamptz not null default now(),
 watched_at timestamptz,
 refreshed_at timestamptz not null default now()
);
create table public.cinema_reviews (
 tmdb_id integer not null references public.cinema_movies(tmdb_id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 rating integer not null check(rating between 1 and 5),
 comment text not null default '' check(char_length(comment)<=1000),
 updated_at timestamptz not null default now(),
 primary key(tmdb_id,user_id)
);
create table public.cinema_rounds (
 id uuid primary key,
 started_by uuid not null references auth.users(id),
 movie_ids integer[] not null check(cardinality(movie_ids) between 1 and 500),
 status text not null default 'active' check(status in ('active','matched','closed')),
 selected_id integer references public.cinema_movies(tmdb_id) on delete set null,
 created_at timestamptz not null default now(),
 check(status<>'matched' or selected_id is not null)
);
create unique index cinema_one_active_round on public.cinema_rounds((true)) where status='active';
create table public.cinema_votes (
 round_id uuid not null references public.cinema_rounds(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 tmdb_id integer not null references public.cinema_movies(tmdb_id) on delete cascade,
 liked boolean not null,
 primary key(round_id,user_id,tmdb_id)
);
do $$declare t text;begin
 foreach t in array array['cinema_movies','cinema_reviews','cinema_rounds','cinema_votes'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select on public.%I to authenticated',t);
  execute format('grant all on public.%I to service_role',t);
  execute format('create policy cinema_read on public.%I for select to authenticated using(public.is_wedding_member())',t);
 end loop;
end;$$;

create function public.cinema_watch(p_movie integer,p_watched boolean) returns void
language plpgsql security definer set search_path='' as $$begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé';end if;
 if p_watched is null then raise exception 'Statut invalide';end if;
 perform pg_advisory_xact_lock(hashtextextended('cinema',0));
 update public.cinema_movies set watched_at=case when p_watched then coalesce(watched_at,now()) else null end where tmdb_id=p_movie;
 if not found then raise exception 'Film introuvable';end if;
 if p_watched then update public.cinema_rounds set status='closed' where status='active' and p_movie=any(movie_ids);end if;
end;$$;
create function public.cinema_review(p_movie integer,p_rating integer,p_comment text default '') returns void
language plpgsql security definer set search_path='' as $$begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé';end if;
 if p_rating is null or p_rating not between 1 and 5 or p_comment is null or char_length(p_comment)>1000 then raise exception 'Avis invalide';end if;
 perform pg_advisory_xact_lock(hashtextextended('cinema',0));
 if not exists(select 1 from public.cinema_movies where tmdb_id=p_movie and watched_at is not null) then raise exception 'Marquez ce film comme vu avant de le noter';end if;
 insert into public.cinema_reviews(tmdb_id,user_id,rating,comment) values(p_movie,auth.uid(),p_rating,btrim(p_comment))
 on conflict(tmdb_id,user_id) do update set rating=excluded.rating,comment=excluded.comment,updated_at=now();
end;$$;
create function public.cinema_start_round(p_id uuid,p_movies integer[]) returns uuid
language plpgsql security definer set search_path='' as $$declare rid uuid; ids integer[];begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé';end if;
 if (select count(*) from public.couple_members where couple_id='couple')<>2 then raise exception 'Deux partenaires sont nécessaires';end if;
 if p_id is null or p_movies is null or cardinality(p_movies) not between 1 and 500 then raise exception 'Choisissez des films';end if;
 perform pg_advisory_xact_lock(hashtextextended('cinema',0));
 select id into rid from public.cinema_rounds where id=p_id;
 if rid is not null then return rid;end if;
 select id into rid from public.cinema_rounds where status='active';
 if rid is not null then return rid;end if;
 select array_agg(tmdb_id order by added_at desc,tmdb_id) into ids from public.cinema_movies where tmdb_id=any(p_movies) and watched_at is null;
 if ids is null then raise exception 'Aucun film à voir dans cette sélection';end if;
 insert into public.cinema_rounds(id,started_by,movie_ids) values(p_id,auth.uid(),ids);
 return p_id;
end;$$;
create function public.cinema_vote(p_round uuid,p_movie integer,p_liked boolean) returns void
language plpgsql security definer set search_path='' as $$declare r public.cinema_rounds;begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé';end if;
 if p_liked is null then raise exception 'Choix invalide';end if;
 perform pg_advisory_xact_lock(hashtextextended('cinema',0));
 select * into r from public.cinema_rounds where id=p_round for update;
 if r.id is null or not p_movie=any(r.movie_ids) then raise exception 'Sélection introuvable';end if;
 -- A retry after the second vote matched must succeed without creating a round.
 if exists(select 1 from public.cinema_votes where round_id=p_round and user_id=auth.uid() and tmdb_id=p_movie and liked=p_liked) then return;end if;
 if r.status<>'active' then raise exception 'Ce choix est terminé. Actualise la sélection';end if;
 if not exists(select 1 from public.cinema_movies where tmdb_id=p_movie and watched_at is null) then raise exception 'Ce film a déjà été vu';end if;
 insert into public.cinema_votes(round_id,user_id,tmdb_id,liked) values(p_round,auth.uid(),p_movie,p_liked)
 on conflict(round_id,user_id,tmdb_id) do update set liked=excluded.liked;
 if (select count(*) from public.cinema_votes v join public.couple_members m on m.user_id=v.user_id and m.couple_id='couple' where v.round_id=p_round and v.tmdb_id=p_movie and v.liked)=2 then
  update public.cinema_rounds set status='matched',selected_id=p_movie where id=p_round;
 elsif (select count(*) from public.cinema_votes where round_id=p_round)=2*cardinality(r.movie_ids) then
  update public.cinema_rounds set status='closed' where id=p_round;
 end if;
end;$$;
create function public.cinema_close_round(p_round uuid) returns void
language plpgsql security definer set search_path='' as $$begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé';end if;
 perform pg_advisory_xact_lock(hashtextextended('cinema',0));
 update public.cinema_rounds set status='closed' where id=p_round and status='active';
end;$$;
revoke all on function public.cinema_watch(integer,boolean),public.cinema_review(integer,integer,text),public.cinema_start_round(uuid,integer[]),public.cinema_vote(uuid,integer,boolean),public.cinema_close_round(uuid) from public,anon;
grant execute on function public.cinema_watch(integer,boolean),public.cinema_review(integer,integer,text),public.cinema_start_round(uuid,integer[]),public.cinema_vote(uuid,integer,boolean),public.cinema_close_round(uuid) to authenticated;
commit;
