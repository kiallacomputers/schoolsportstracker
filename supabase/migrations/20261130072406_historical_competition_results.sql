create table public.historical_competition_results (
  school_id uuid not null references public.schools(id) on delete cascade,
  source_competition_id text not null check (source_competition_id ~ '^[0-9]{1,20}$'),
  name text not null check (length(btrim(name)) between 1 and 150),
  results jsonb not null check (
    case when jsonb_typeof(results) = 'array'
      then jsonb_array_length(results) between 1 and 20000
      else false
    end and octet_length(results::text) <= 8000000
  ),
  imported_at timestamptz not null default now(),
  primary key (school_id, source_competition_id)
);

alter table public.historical_competition_results enable row level security;
revoke all on public.historical_competition_results from public, anon, authenticated;
grant select, insert on public.historical_competition_results to authenticated;

create policy historical_results_read on public.historical_competition_results
  for select to authenticated using (
    public.is_platform_admin() or exists (
      select 1 from public.school_memberships m
      where m.school_id = historical_competition_results.school_id
        and m.user_id = auth.uid() and m.role = 'school_admin'
    )
  );
create policy historical_results_import on public.historical_competition_results
  for insert to authenticated with check (
    public.is_platform_admin() or exists (
      select 1 from public.school_memberships m
      where m.school_id = historical_competition_results.school_id
        and m.user_id = auth.uid() and m.role = 'school_admin'
    )
  );
