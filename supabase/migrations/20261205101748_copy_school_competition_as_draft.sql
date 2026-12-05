create function public.copy_school_competition(
  p_school_id uuid,
  p_source_id uuid,
  p_name text,
  p_school_year integer,
  p_starts_on date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  source public.competitions%rowtype;
  source_start date;
  draft_id uuid;
begin
  if (select auth.uid()) is null
    or public.has_school_permission(p_school_id, 'competitions.create') is not true
    or public.has_school_permission(p_school_id, 'competitions.manage') is not true then
    raise exception 'Not authorised to copy competitions' using errcode = '42501';
  end if;

  select * into source
  from public.competitions
  where id = p_source_id and organiser_school_id = p_school_id and competition_type = 'intra_school';
  if not found then
    raise exception 'School competition unavailable' using errcode = '42501';
  end if;
  if p_school_year is null or p_school_year not between 2000 and 2100 then
    raise exception 'Enter a school year between 2000 and 2100' using errcode = '22023';
  end if;

  select coalesce(source.starts_on, min(e.scheduled_on)) into source_start
  from public.competition_events e where e.competition_id = source.id;

  draft_id := public.create_school_competition(
    p_school_id, p_name, source.sport_id, p_school_year, p_starts_on
  );

  update public.competitions
  set ends_on = case
        when source.ends_on >= source_start then p_starts_on + (source.ends_on - source_start)
      end,
      scoring_scheme = source.scoring_scheme,
      age_cutoff_mode = source.age_cutoff_mode,
      age_cutoff_date = (source.age_cutoff_date + make_interval(years => p_school_year - source.school_year))::date,
      heat_entry_mode = source.heat_entry_mode,
      max_events_per_student = source.max_events_per_student,
      default_race_lanes = source.default_race_lanes,
      default_event_capacity = source.default_event_capacity,
      scoring_format = source.scoring_format,
      grouping_mode = source.grouping_mode
  where id = draft_id;

  insert into public.competition_age_groups (competition_id, name, min_age, max_age)
  select draft_id, name, min_age, max_age
  from public.competition_age_groups where competition_id = source.id;

  insert into public.competition_divisions (competition_id, name)
  select draft_id, name
  from public.competition_divisions where competition_id = source.id;

  insert into public.competition_events (
    competition_id, event_definition_id, age_group, division, is_team,
    min_age, max_age, max_participants, race_lanes, race_max_heats, race_qualification,
    points_scheme, scheduled_on, starts_at, venue, schedule_order, duration_minutes
  )
  select draft_id, event_definition_id, age_group, division, is_team,
    min_age, max_age, max_participants, race_lanes, race_max_heats, race_qualification,
    points_scheme, p_starts_on + (scheduled_on - source_start), starts_at, venue, schedule_order, duration_minutes
  from public.competition_events where competition_id = source.id;

  return draft_id;
end;
$$;

revoke all on function public.copy_school_competition(uuid, uuid, text, integer, date) from public, anon;
grant execute on function public.copy_school_competition(uuid, uuid, text, integer, date) to authenticated;
