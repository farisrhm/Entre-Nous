begin;
-- The two home page photos, shared by the couple. No row = photos built into the app.
create table public.home_photos (
 spot text primary key check(spot in ('hero','bottom')),
 photo text not null,
 updated_by uuid not null references auth.users(id),
 updated_at timestamptz not null default now()
);
alter table public.home_photos enable row level security;
revoke all on public.home_photos from public,anon,authenticated;
grant select on public.home_photos to authenticated;
grant all on public.home_photos to service_role;
create policy home_photos_read on public.home_photos for select to authenticated
 using(public.is_wedding_member());

-- Either member may change a photo; null restores the built-in ones.
create function public.set_home_photo(p_spot text,p_photo text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not public.is_wedding_member() then raise exception 'Accès refusé'; end if;
 if p_spot is null or p_spot not in ('hero','bottom') then raise exception 'Emplacement invalide'; end if;
 if p_photo is null then delete from public.home_photos where spot=p_spot; return; end if;
 if p_photo !~ ('^storage:wedding-photos/'||auth.uid()::text||'/[0-9a-f]{32}\.(jpeg|png|webp)$')
  or not exists(select 1 from storage.objects where bucket_id='wedding-photos' and 'storage:wedding-photos/'||name=p_photo) then
  raise exception 'Photo invalide'; end if;
 insert into public.home_photos(spot,photo,updated_by) values(p_spot,p_photo,auth.uid())
 on conflict(spot) do update set photo=excluded.photo,updated_by=excluded.updated_by,updated_at=now();
end; $$;
revoke all on function public.set_home_photo(text,text) from public,anon;
grant execute on function public.set_home_photo(text,text) to authenticated;
commit;
