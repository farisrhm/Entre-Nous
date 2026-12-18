begin;
-- TMDB prohibits caching API content for over six months. Keep the couple's own
-- reviews/status/IDs, but purge stale catalogue metadata after 150 days.
create function public.cinema_expire_metadata() returns void
language sql security definer set search_path='' as $$
 update public.cinema_movies set metadata='{}'::jsonb where refreshed_at<now()-interval '150 days' and metadata<>'{}'::jsonb;
$$;
revoke all on function public.cinema_expire_metadata() from public,anon,authenticated;
select cron.schedule('cinema-cache-expiry','15 3 * * *','select public.cinema_expire_metadata();');
commit;
