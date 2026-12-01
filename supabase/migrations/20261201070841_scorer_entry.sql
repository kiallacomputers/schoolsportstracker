create or replace function public.valid_school_scope_permissions(p text[])
returns boolean language sql immutable set search_path='' as $$
 select p is not null and p <@ array[
 'students.view','students.create','students.edit','houses.view','houses.create','houses.edit',
 'staff.view','competitions.view','competitions.create','competitions.edit','competitions.manage',
 'registrations.view','registrations.create','registrations.edit','race_day.view','race_day.manage',
 'race_day.enter_results','results.view','results.edit','results.publish','records.view',
 'records.export','records.manage','school_settings.manage','scorer.enter']::text[]
$$;

insert into public.school_access_scopes(school_id,name,description,permissions)
select id,'Scorer','Enter unpublished lane times and field measurements.',array['scorer.enter']
from public.schools on conflict(school_id,name) do nothing;

create function public.scorer_landing_school() returns uuid
language sql stable security definer set search_path='' as $$
 select a.school_id
 from public.school_staff_scope_assignments a
 join public.school_access_scopes s on s.id=a.scope_id and s.school_id=a.school_id
 join public.school_memberships m on m.school_id=a.school_id and m.user_id=a.user_id
 where a.user_id=auth.uid() and m.role='teacher' and 'scorer.enter'=any(s.permissions)
 and not public.is_platform_admin()
 and not exists(select 1 from public.school_memberships x where x.user_id=a.user_id and x.role='school_admin')
 order by a.school_id limit 1
$$;

create function public.scorer_events(p_school uuid)
returns table(competition_id uuid,competition_name text,event_id uuid,event_label text,measurement text)
language sql stable security definer set search_path='' as $$
 select c.id,c.name,e.id,concat_ws(' · ',d.name,nullif(e.age_group,''),nullif(e.division,'')),d.measurement::text
 from public.competitions c
 join public.competition_events e on e.competition_id=c.id
 join public.event_definitions d on d.id=e.event_definition_id
 where public.has_school_permission(p_school,'scorer.enter') and c.organiser_school_id=p_school
 and c.status='active' and (now() at time zone 'Australia/Melbourne')::date between c.starts_on and coalesce(c.ends_on,c.starts_on)
 and coalesce(e.scheduled_on,(now() at time zone 'Australia/Melbourne')::date)=(now() at time zone 'Australia/Melbourne')::date
 and d.measurement in ('time_ms','duration_ms','distance_mm')
 order by c.name,e.schedule_order nulls last,e.starts_at nulls last,d.name,e.id
$$;

create function public.scorer_entries(p_school uuid,p_event uuid)
returns table(kind text,round_id uuid,round_label text,lane integer,entry_id uuid,entrant text)
language sql stable security definer set search_path='' as $$
 with eligible as (select * from public.scorer_events(p_school) where event_id=p_event),
 targets as (
  select 'heat'::text kind,null::uuid round_id,'Heat '||a.heat_number round_label,a.lane_number lane,a.entry_id
  from public.race_heat_allocations a join eligible e on e.event_id=a.competition_event_id
  where e.measurement in ('time_ms','duration_ms')
    and not exists(select 1 from public.race_finalists f where f.competition_event_id=p_event)
  union all
  select 'final',null::uuid,'Final',f.lane_number,f.entry_id
  from public.race_finalists f join eligible e on e.event_id=f.competition_event_id
  where e.measurement in ('time_ms','duration_ms') and f.published_at is null
    and not exists(
     select 1 from public.race_finalists q
     left join public.race_heat_results h on h.competition_event_id=q.competition_event_id and h.entry_id=q.entry_id
     where q.competition_event_id=p_event and (
      h.updated_at is distinct from q.heat_result_updated_at
      or h.performance_value is distinct from q.qualifying_time_ms
     )
    )
  union all
  select case when e.measurement='distance_mm' then 'field' else 'round' end,r.id,r.name,null::integer,n.id
  from eligible e join public.event_rounds r on r.competition_event_id=e.event_id
  join public.event_entries n on n.competition_event_id=e.event_id
  where (e.measurement='distance_mm' or (
   not exists(select 1 from public.race_heat_allocations a where a.competition_event_id=p_event)
   and not exists(select 1 from public.race_finalists f where f.competition_event_id=p_event)
  )) and not exists(select 1 from public.event_results x where x.round_id=r.id and x.published_at is not null)
 )
 select t.kind,t.round_id,t.round_label,t.lane,t.entry_id,
 coalesce(nullif(n.team_name,''),(select string_agg(concat_ws(' ',s.given_name,s.family_name),', ' order by a.leg_order)
 from public.entry_participants a join public.students s on s.id=a.student_id where a.entry_id=n.id),'Competitor')
 from targets t join public.event_entries n on n.id=t.entry_id
 order by t.round_label,t.lane nulls last,6,t.entry_id
$$;

create function public.scorer_save(p_school uuid,p_event uuid,p_kind text,p_round uuid,p_entry uuid,p_lane integer,p_round_label text,p_value bigint,p_attempt integer default null)
returns void language plpgsql security definer set search_path='' as $$
declare saved bigint; saved_status text; best bigint;
begin
 if p_value is null or p_value<1 or p_value>86400000 then raise exception 'Enter a valid time or measurement'; end if;
 perform 1 from public.competitions c join public.competition_events e on e.competition_id=c.id
 where e.id=p_event and c.organiser_school_id=p_school and public.has_school_permission(p_school,'scorer.enter')
 for share of c;
 if not found then raise exception 'Score entry is unavailable' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_event::text,0));
 if not exists(select 1 from public.scorer_entries(p_school,p_event) t where t.kind=p_kind
 and t.round_id is not distinct from p_round and t.entry_id=p_entry
 and t.lane is not distinct from p_lane and t.round_label=p_round_label) then
  raise exception 'This entry is no longer available. Refresh the event.' using errcode='42501';
 end if;
 if p_kind='heat' then
  insert into public.race_heat_results(competition_event_id,entry_id,status,performance_value)
  values(p_event,p_entry,'valid',p_value) on conflict do nothing;
  select performance_value,status into saved,saved_status from public.race_heat_results where competition_event_id=p_event and entry_id=p_entry;
 elsif p_kind='final' then
  update public.race_finalists set status='valid',performance_value=p_value
  where competition_event_id=p_event and entry_id=p_entry and published_at is null and status is null and performance_value is null;
  select performance_value,status into saved,saved_status from public.race_finalists where competition_event_id=p_event and entry_id=p_entry and published_at is null;
 elsif p_kind='field' then
  if p_attempt is null or p_attempt not between 1 and 3 then raise exception 'Choose an attempt from 1 to 3'; end if;
  if exists(select 1 from public.event_results r where r.round_id=p_round and r.entry_id=p_entry and r.status<>'valid') then
   raise exception 'This competitor has a result status. Ask the results official to review it.';
  end if;
  insert into public.field_event_attempts(round_id,entry_id,attempt_number,status,distance_mm)
  values(p_round,p_entry,p_attempt,'valid',p_value) on conflict do nothing;
  select distance_mm,status::text into saved,saved_status from public.field_event_attempts
  where round_id=p_round and entry_id=p_entry and attempt_number=p_attempt;
  select max(distance_mm) into best from public.field_event_attempts
  where round_id=p_round and entry_id=p_entry and status='valid';
  insert into public.event_results(round_id,entry_id,status,performance_value)
  values(p_round,p_entry,'valid',best)
  on conflict(round_id,entry_id) do update set performance_value=greatest(public.event_results.performance_value,excluded.performance_value)
  where public.event_results.published_at is null and public.event_results.status='valid';
  if not found then raise exception 'Result is locked. Ask the results official to review it.'; end if;
 else
  insert into public.event_results(round_id,entry_id,status,performance_value)
  values(p_round,p_entry,'valid',p_value) on conflict do nothing;
  select performance_value,status::text into saved,saved_status from public.event_results
  where round_id=p_round and entry_id=p_entry and published_at is null;
 end if;
 if saved is distinct from p_value or saved_status is distinct from 'valid' then
  raise exception 'A different result is already recorded. Ask the results official to review it.';
 end if;
end;
$$;

revoke all on function public.scorer_landing_school(), public.scorer_events(uuid), public.scorer_entries(uuid,uuid), public.scorer_save(uuid,uuid,text,uuid,uuid,integer,text,bigint,integer) from public,anon;
grant execute on function public.scorer_landing_school(), public.scorer_events(uuid), public.scorer_entries(uuid,uuid), public.scorer_save(uuid,uuid,text,uuid,uuid,integer,text,bigint,integer) to authenticated;
