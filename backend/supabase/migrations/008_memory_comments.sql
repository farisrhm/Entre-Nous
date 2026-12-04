begin;
create table public.memory_comments (
 id uuid primary key,
 entry_key text not null references public.wedding_entries(key) on delete cascade,
 author_id uuid not null references auth.users(id) on delete cascade,
 body text not null check(char_length(body) between 1 and 2000 and body=btrim(body)),
 version integer not null default 1,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(entry_key like 'memory:%')
);
create index memory_comments_thread on public.memory_comments(entry_key,created_at desc,id);
alter table public.memory_comments enable row level security;
revoke all on public.memory_comments from public,anon,authenticated;
grant select on public.memory_comments to authenticated;
grant all on public.memory_comments to service_role;
create policy memory_comments_read on public.memory_comments for select to authenticated using(public.is_wedding_member());

create function public.save_memory_comment(p_id uuid,p_memory_id text,p_body text,p_version integer default 0) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); k text:='memory:'||p_memory_id; c public.memory_comments; content text:=btrim(p_body);
begin
 if actor is null or not public.is_wedding_member() then raise exception 'Accès refusé';end if;
 if p_id is null or p_memory_id is null or p_memory_id !~ '^[a-zA-Z0-9_-]{1,100}$' or p_version is null or p_version<0 then raise exception 'Commentaire invalide';end if;
 if content is null or content !~ '[^[:space:]]' or char_length(content)>2000 then raise exception 'Écris un commentaire de 1 à 2000 caractères';end if;
 perform pg_advisory_xact_lock(hashtextextended(k,0));
 if not exists(select 1 from public.wedding_entries where key=k and kind='memory') then raise exception 'Souvenir introuvable';end if;
 select * into c from public.memory_comments where id=p_id for update;
 if c.id is null then
  if p_version<>0 then raise exception 'Ce commentaire a été supprimé';end if;
  insert into public.memory_comments(id,entry_key,author_id,body) values(p_id,k,actor,content);
 else
  if c.author_id<>actor or c.entry_key<>k then raise exception 'Chacun modifie ses propres commentaires';end if;
  if c.body=content then return;end if;
  if c.version<>p_version then raise exception 'Ce commentaire a changé. Actualise avant de le modifier';end if;
  update public.memory_comments set body=content,version=version+1,updated_at=now() where id=p_id;
 end if;
end;$$;
create function public.delete_memory_comment(p_id uuid,p_memory_id text,p_version integer) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); k text:='memory:'||p_memory_id; c public.memory_comments;
begin
 if actor is null or not public.is_wedding_member() then raise exception 'Accès refusé';end if;
 perform pg_advisory_xact_lock(hashtextextended(k,0));
 select * into c from public.memory_comments where id=p_id for update;
 if c.id is null then return;end if;
 if c.author_id<>actor or c.entry_key is distinct from k then raise exception 'Chacun supprime ses propres commentaires';end if;
 if c.version is distinct from p_version then raise exception 'Ce commentaire a changé. Actualise avant de le supprimer';end if;
 delete from public.memory_comments where id=p_id;
end;$$;
revoke all on function public.save_memory_comment(uuid,text,text,integer),public.delete_memory_comment(uuid,text,integer) from public,anon;
grant execute on function public.save_memory_comment(uuid,text,text,integer),public.delete_memory_comment(uuid,text,integer) to authenticated;
commit;
