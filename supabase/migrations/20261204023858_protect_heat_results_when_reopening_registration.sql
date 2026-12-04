create or replace function public.guard_competition_registration_rollback()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.status::text = 'active' and new.status::text = 'registration' then
    if not public.is_platform_admin() then
      raise exception 'Only a Platform Admin can reopen registration';
    end if;

    if exists (
      select 1
      from public.competition_events event
      join public.event_rounds round on round.competition_event_id = event.id
      join public.event_results result on result.round_id = round.id
      where event.competition_id = new.id
    ) or exists (
      select 1
      from public.competition_events event
      join public.race_heat_results result on result.competition_event_id = event.id
      where event.competition_id = new.id
    ) or exists (
      select 1
      from public.competition_events event
      join public.race_finalists finalist on finalist.competition_event_id = event.id
      where event.competition_id = new.id
        and (finalist.status is not null or finalist.performance_value is not null)
    ) then
      raise exception 'Competition has results. Returning to registration is blocked';
    end if;
  end if;

  return new;
end;
$$;
