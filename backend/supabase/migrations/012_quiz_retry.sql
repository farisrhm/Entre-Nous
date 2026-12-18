begin;
-- Finalize an identical saved draft even when its acknowledgement was lost.
create or replace function public.daily_quiz_save(p_day date,p_answers jsonb,p_version integer,p_submit boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$declare old public.daily_quiz_answers; item jsonb;begin
 if auth.uid() is null or not public.is_wedding_member() then raise exception 'Accès refusé';end if;
 if p_day is null or p_version is null or p_version<0 or p_submit is null or p_answers is null or jsonb_typeof(p_answers)<>'array' or jsonb_array_length(p_answers)<>5 then raise exception 'Réponses invalides';end if;
 for item in select value from jsonb_array_elements(p_answers) loop
  if item<>'null'::jsonb and (jsonb_typeof(item)<>'number' or item::text !~ '^[0-3]$') then raise exception 'Choix invalide';end if;
  if p_submit and item='null'::jsonb then raise exception 'Réponds aux cinq questions avant de terminer';end if;
 end loop;
 perform public.daily_quiz_get(p_day);
 perform pg_advisory_xact_lock(hashtextextended('quiz:'||p_day::text,0));
 select * into old from public.daily_quiz_answers where day=p_day and user_id=auth.uid() for update;
 if old.user_id is not null then
  if old.answers=p_answers and (not p_submit or old.submitted_at is not null) then return public.daily_quiz_get(p_day);end if;
  if old.submitted_at is not null then raise exception 'Ton quiz est déjà terminé';end if;
  if old.version<>p_version and old.answers<>p_answers then raise exception 'Une progression plus récente existe sur un autre appareil';end if;
  update public.daily_quiz_answers set answers=p_answers,version=version+1,submitted_at=case when p_submit then now() else null end,updated_at=now() where day=p_day and user_id=auth.uid();
 else
  if p_version<>0 then raise exception 'Actualise ta progression';end if;
  insert into public.daily_quiz_answers(day,user_id,answers,submitted_at) values(p_day,auth.uid(),p_answers,case when p_submit then now() else null end);
 end if;
 return public.daily_quiz_get(p_day);
end;$$;
commit;
