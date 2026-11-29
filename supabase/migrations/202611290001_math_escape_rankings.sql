begin;

create table if not exists public.math_escape_rankings (
  run_id uuid primary key,
  display_name text not null check (char_length(display_name) between 1 and 24),
  elapsed_seconds integer not null check (elapsed_seconds between 0 and 31536000),
  penalty_seconds integer not null check (penalty_seconds between 0 and 31536000),
  total_seconds integer generated always as (elapsed_seconds + penalty_seconds) stored,
  created_at timestamptz not null default now()
);

alter table public.math_escape_rankings enable row level security;
revoke all on public.math_escape_rankings from public, anon, authenticated;
create index if not exists math_escape_rankings_order
  on public.math_escape_rankings (total_seconds, created_at, run_id);

create or replace function public.submit_math_escape_ranking(
  p_run_id uuid, p_name text, p_elapsed integer, p_penalty integer
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_name is null or pg_catalog.char_length(pg_catalog.btrim(p_name)) not between 1 and 24
     or p_name ~ '[[:cntrl:]]' then
    raise exception 'Invalid display name' using errcode = '22023';
  end if;

  insert into public.math_escape_rankings (run_id, display_name, elapsed_seconds, penalty_seconds)
  values (p_run_id, pg_catalog.btrim(p_name), p_elapsed, p_penalty)
  on conflict (run_id) do nothing;
end;
$$;

create or replace function public.list_math_escape_rankings(p_offset integer default 0)
returns table (rank bigint, display_name text, total_seconds integer)
language sql
stable
security definer
set search_path = ''
as $$
  select rank() over (order by r.total_seconds), r.display_name, r.total_seconds
  from public.math_escape_rankings as r
  order by r.total_seconds, r.created_at, r.run_id
  limit 26 offset greatest(coalesce(p_offset, 0), 0)
$$;

revoke all on function public.submit_math_escape_ranking(uuid, text, integer, integer) from public;
revoke all on function public.list_math_escape_rankings(integer) from public;
grant execute on function public.submit_math_escape_ranking(uuid, text, integer, integer) to anon, authenticated;
grant execute on function public.list_math_escape_rankings(integer) to anon, authenticated;

commit;
