-- Run in the Supabase SQL Editor and save the ranking_admin_key from Results.
-- Running this file again generates a new key and invalidates the preceding key.
begin;

create schema if not exists math_escape_private;
revoke all on schema math_escape_private from public, anon, authenticated;

create table if not exists math_escape_private.ranking_admin (
  singleton boolean primary key default true check (singleton),
  key_hash bytea not null
);
revoke all on math_escape_private.ranking_admin from public, anon, authenticated;

create or replace function math_escape_private.require_ranking_admin(p_key text)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if p_key is null or p_key !~ '^[0-9a-f]{32}$' or not exists (
    select 1
    from math_escape_private.ranking_admin
    where singleton and key_hash = pg_catalog.sha256(pg_catalog.convert_to(p_key, 'UTF8'))
  ) then
    raise exception 'Invalid ranking management key' using errcode = '42501';
  end if;
end;
$$;

revoke all on function math_escape_private.require_ranking_admin(text) from public, anon, authenticated;

create or replace function public.list_math_escape_rankings_admin(p_key text, p_offset integer default 0)
returns table (
  rank bigint, run_id uuid, display_name text, total_seconds integer, created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform math_escape_private.require_ranking_admin(p_key);
  return query
    select rank() over (order by r.total_seconds), r.run_id, r.display_name, r.total_seconds, r.created_at
    from public.math_escape_rankings as r
    order by r.total_seconds, r.created_at, r.run_id
    limit 26 offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

create or replace function public.delete_math_escape_ranking(p_key text, p_run_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform math_escape_private.require_ranking_admin(p_key);
  delete from public.math_escape_rankings where run_id = p_run_id;
  return found;
end;
$$;

revoke all on function public.list_math_escape_rankings_admin(text, integer) from public;
revoke all on function public.delete_math_escape_ranking(text, uuid) from public;
grant execute on function public.list_math_escape_rankings_admin(text, integer) to anon, authenticated;
grant execute on function public.delete_math_escape_ranking(text, uuid) to anon, authenticated;

commit;

with new_key as materialized (
  select pg_catalog.replace(pg_catalog.gen_random_uuid()::text, '-', '') as ranking_admin_key
), saved as (
  insert into math_escape_private.ranking_admin (singleton, key_hash)
  select true, pg_catalog.sha256(pg_catalog.convert_to(ranking_admin_key, 'UTF8')) from new_key
  on conflict (singleton) do update set key_hash = excluded.key_hash
  returning singleton
)
select new_key.ranking_admin_key from new_key cross join saved;
