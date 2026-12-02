create function public.competition_record_certificates(p_competition uuid)
returns table(result_id uuid,student_id uuid,student_name text,student_email text,school_name text,
 competition_name text,event_name text,age_group text,division text,record_scope text,performance_value bigint,measurement text,achieved_on date)
language sql stable security definer set search_path='' as $$
 with authorised as (
  select c.id,c.name,c.organiser_school_id
  from public.competitions c
  where c.id=p_competition
    and (public.is_platform_admin() or public.is_school_admin(c.organiser_school_id))
 ), records as (
  select source_result_id,school_id,record_scope,performance_value,achieved_on from public.school_records
  union
  select source_result_id,school_id,record_scope,performance_value,achieved_on from public.school_record_history
 )
 select distinct x.id,s.id,trim(concat_ws(' ',s.given_name,s.family_name)),nullif(trim(s.email),''),
  sc.name,c.name,d.name,e.age_group,e.division,r.record_scope,x.performance_value,d.measurement,
  coalesce(r.achieved_on,e.scheduled_on,c_full.starts_on)
 from authorised c
 join public.competitions c_full on c_full.id=c.id
 join public.schools sc on sc.id=c.organiser_school_id
 join public.competition_events e on e.competition_id=c.id
 join public.event_definitions d on d.id=e.event_definition_id
 join public.event_rounds w on w.competition_event_id=e.id
 join public.event_results x on x.round_id=w.id and x.status='valid' and x.published_at is not null
 join records r on r.source_result_id=x.id and r.school_id=sc.id and r.performance_value=x.performance_value
 join public.entry_participants ep on ep.entry_id=x.entry_id
 join public.students s on s.id=ep.student_id and s.school_id=sc.id
 order by 7,8,9,3,1;
$$;
revoke all on function public.competition_record_certificates(uuid) from public,anon;
grant execute on function public.competition_record_certificates(uuid) to authenticated;
