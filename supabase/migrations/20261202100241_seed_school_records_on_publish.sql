create or replace function public.sst_publish_record_check()
returns trigger language plpgsql security definer set search_path='' as $$
declare
 event_info record;
 baseline public.school_records%rowtype;
 best record;
 scope text;
 lower_is_better boolean;
 improved boolean := false;
begin
 if new.published_at is null or new.status::text<>'valid' or coalesce(new.performance_value,0)<=0 then return new; end if;

 select e.id,e.event_definition_id,c.organiser_school_id as school_id,c.competition_type,
        coalesce(e.scheduled_on,c.starts_on) as achieved_on,coalesce(e.age_group,'') as age_group,
        coalesce(e.division,'') as division,d.measurement
 into event_info
 from public.event_rounds w
 join public.competition_events e on e.id=w.competition_event_id
 join public.competitions c on c.id=e.competition_id
 join public.event_definitions d on d.id=e.event_definition_id
 where w.id=new.round_id;
 if not found or event_info.measurement not in ('time_ms','duration_ms','distance_mm') then return new; end if;

 scope:=case when event_info.competition_type='inter_school' then 'ISR' else 'SR' end;
 lower_is_better:=event_info.measurement in ('time_ms','duration_ms');
 perform pg_advisory_xact_lock(hashtextextended(concat_ws('|','school-record',event_info.school_id,
  event_info.event_definition_id,event_info.age_group,event_info.division,scope),0));

 select * into baseline from public.school_records
 where school_id=event_info.school_id and event_definition_id=event_info.event_definition_id
 and age_group=event_info.age_group and division=event_info.division and record_scope=scope for update;
 if not found and scope='ISR' then return new; end if;

 select res.id,res.performance_value,coalesce(nullif(en.team_name,''),(select string_agg(
   trim(concat_ws(' ',s.given_name,s.family_name)),', ' order by ep.leg_order,s.id)
   from public.entry_participants ep join public.students s on s.id=ep.student_id where ep.entry_id=en.id
  ),'Unknown participant') as holder_name
 into best
 from public.event_results res
 join public.event_rounds w on w.id=res.round_id
 join public.event_entries en on en.id=res.entry_id
 where w.competition_event_id=event_info.id and res.published_at is not null and res.status::text='valid' and res.performance_value>0
 order by case when lower_is_better then res.performance_value end asc,
          case when not lower_is_better then res.performance_value end desc,res.id
 limit 1;
 if not found then return new; end if;

 if baseline.id is null then
  insert into public.school_records(school_id,event_definition_id,age_group,division,record_scope,holder_name,performance_value,achieved_on,source_result_id)
  values(event_info.school_id,event_info.event_definition_id,event_info.age_group,event_info.division,scope,
         best.holder_name,best.performance_value,event_info.achieved_on,best.id)
  on conflict do nothing;
  improved:=found;
 elsif (lower_is_better and best.performance_value<baseline.performance_value)
    or (not lower_is_better and best.performance_value>baseline.performance_value) then
  insert into public.school_record_history(school_id,event_definition_id,age_group,division,record_scope,holder_name,performance_value,achieved_on,source_result_id)
  values(baseline.school_id,baseline.event_definition_id,baseline.age_group,baseline.division,scope,baseline.holder_name,
         baseline.performance_value,baseline.achieved_on,baseline.source_result_id);
  update public.school_records set performance_value=best.performance_value,holder_name=best.holder_name,
   achieved_on=event_info.achieved_on,source_result_id=best.id,updated_at=now() where id=baseline.id;
  improved:=true;
 end if;

 if improved or (best.performance_value=baseline.performance_value and exists(
  select 1 from public.event_results res join public.event_rounds w on w.id=res.round_id
  where res.id=baseline.source_result_id and w.competition_event_id=event_info.id
 )) then
  update public.event_results res set record_badge=case
   when res.published_at is not null and res.status::text='valid' and res.performance_value=best.performance_value then scope else null end
  from public.event_rounds w
  where res.round_id=w.id and w.competition_event_id=event_info.id
  and res.record_badge is distinct from case
   when res.published_at is not null and res.status::text='valid' and res.performance_value=best.performance_value then scope else null end;
 end if;
 return new;
end
$$;
