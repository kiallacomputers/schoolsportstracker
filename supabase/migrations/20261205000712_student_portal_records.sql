create function public.student_portal_records(p_session text)
returns jsonb language sql stable security definer set search_path = '' as $$
  with student as (
    select s.id, s.school_id
    from student_portal_private.sessions session
    join public.students s on s.id = session.student_id
    join public.schools school on school.id = s.school_id
    where session.digest = p_session and session.expires_at > now()
      and s.is_active and lower(trim(s.email)) = session.email and school.deactivated_at is null
  ), record_rows as (
    select r.id, r.school_id, r.event_definition_id, r.age_group, r.division, r.record_scope,
      r.holder_name, r.performance_value, r.achieved_on, r.source_result_id, null::timestamptz as superseded_at
    from public.school_records r join student s on s.school_id = r.school_id
    union all
    select r.id, r.school_id, r.event_definition_id, r.age_group, r.division, r.record_scope,
      r.holder_name, r.performance_value, r.achieved_on, r.source_result_id, r.superseded_at
    from public.school_record_history r join student s on s.school_id = r.school_id
  ), timeline as (
    select r.*,
      lead(holder_name) over record_order as next_holder,
      lead(performance_value) over record_order as next_value,
      lead(achieved_on) over record_order as next_date
    from record_rows r
    window record_order as (
      partition by school_id, event_definition_id, age_group, division, record_scope
      order by superseded_at nulls last, id
    )
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', r.id, 'name', d.name, 'group', r.age_group, 'division', r.division,
    'scope', r.record_scope, 'measurement', d.measurement, 'value', r.performance_value,
    'date', r.achieved_on, 'current', r.superseded_at is null,
    'replacement', case when r.next_value is not null then jsonb_build_object(
      'holder', r.next_holder, 'value', r.next_value, 'date', r.next_date,
      'beaten', case when d.measurement::text in ('time_ms', 'duration_ms')
        then r.next_value < r.performance_value else r.next_value > r.performance_value end
    ) end
  ) order by (r.superseded_at is not null), d.name, r.age_group, r.division, r.achieved_on desc nulls last, r.id), '[]'::jsonb)
  from timeline r
  join public.event_definitions d on d.id = r.event_definition_id
  join public.event_results result on result.id = r.source_result_id and result.published_at is not null
  join public.event_entries entry on entry.id = result.entry_id and entry.school_id = r.school_id
  where exists (
    select 1 from public.entry_participants participant join student s on s.id = participant.student_id
    where participant.entry_id = entry.id
  );
$$;

revoke all on function public.student_portal_records(text) from public, anon, authenticated;
grant execute on function public.student_portal_records(text) to service_role;
