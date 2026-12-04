-- Run in the Supabase SQL Editor or apply with Supabase migrations.
-- The fixed window is per verified Firebase identity, not per client-supplied UID.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.symptom_summary_limits (
  identity_hash text primary key check (identity_hash ~ '^[0-9a-f]{64}$'),
  window_started_at timestamptz not null,
  requests integer not null check (requests between 1 and 10)
);
revoke all on private.symptom_summary_limits from public, anon, authenticated;
alter table private.symptom_summary_limits enable row level security;

create or replace function public.consume_symptom_summary_limit(p_identity text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  accepted boolean;
begin
  if p_identity is null or p_identity !~ '^[0-9a-f]{64}$' then
    raise exception 'Invalid identity';
  end if;

  insert into private.symptom_summary_limits as limits (identity_hash, window_started_at, requests)
  values (p_identity, pg_catalog.clock_timestamp(), 1)
  on conflict (identity_hash) do update
    set window_started_at = case
          when limits.window_started_at <= pg_catalog.clock_timestamp() - interval '1 hour'
          then pg_catalog.clock_timestamp() else limits.window_started_at end,
        requests = case
          when limits.window_started_at <= pg_catalog.clock_timestamp() - interval '1 hour'
          then 1 else limits.requests + 1 end
    where limits.window_started_at <= pg_catalog.clock_timestamp() - interval '1 hour'
       or limits.requests < 10
  returning true into accepted;

  return coalesce(accepted, false);
end;
$$;
revoke all on function public.consume_symptom_summary_limit(text) from public, anon, authenticated;
grant execute on function public.consume_symptom_summary_limit(text) to service_role;
