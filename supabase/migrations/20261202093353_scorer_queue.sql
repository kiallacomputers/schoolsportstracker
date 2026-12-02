create function public.scorer_queue(p_school uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object(
  'event',e.event_id,'label',e.event_label,'competition',e.competition_name,
  'scheduled',ce.starts_at,'kind',t.kind,'round',t.round_id,'roundLabel',t.round_label,
  'lane',t.lane,'entry',t.entry_id,'name',t.entrant,'attempt',attempt.number
 ) order by ce.starts_at nulls last,ce.schedule_order nulls last,e.event_id,
  coalesce(r.round_order,case when t.kind='heat' then substring(t.round_label from 6)::integer else 1 end),
  t.round_id,attempt.number,t.lane nulls last,t.entrant,t.entry_id),'[]'::jsonb)
 from public.scorer_events(p_school) e
 join public.competition_events ce on ce.id=e.event_id
 cross join lateral public.scorer_entries(p_school,e.event_id) t
 left join public.event_rounds r on r.id=t.round_id
 cross join lateral generate_series(1,case when t.kind='field' then 3 else 1 end) attempt(number)
 where case t.kind
  when 'field' then not exists (
   select 1 from public.field_event_attempts a where a.round_id=t.round_id and a.entry_id=t.entry_id and a.attempt_number=attempt.number
  ) and not exists (
   select 1 from public.event_results x where x.round_id=t.round_id and x.entry_id=t.entry_id and x.status<>'valid'
  )
  when 'heat' then not exists (
   select 1 from public.race_heat_results x where x.competition_event_id=e.event_id and x.entry_id=t.entry_id
   and (x.performance_value is not null or x.status<>'valid')
  )
  when 'final' then not exists (
   select 1 from public.race_finalists x where x.competition_event_id=e.event_id and x.entry_id=t.entry_id and x.status is not null
  )
  else not exists (
   select 1 from public.event_results x where x.round_id=t.round_id and x.entry_id=t.entry_id
   and (x.performance_value is not null or x.status<>'valid')
  )
 end
$$;
revoke all on function public.scorer_queue(uuid) from public,anon;
grant execute on function public.scorer_queue(uuid) to authenticated;
