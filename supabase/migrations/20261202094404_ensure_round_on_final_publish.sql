CREATE OR REPLACE FUNCTION public.publish_race_final(p_event uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_comp uuid; v_scheme jsonb; v_round uuid; v_count integer; v_saved integer; v_timestamp timestamptz := now(); v_allow_ties boolean;
begin
 select ce.competition_id,c.scoring_scheme into v_comp,v_scheme from public.competition_events ce join public.competitions c on c.id=ce.competition_id where ce.id=p_event;
 if v_comp is null or not public.can_manage_competition(v_comp) then raise exception 'Not authorised to publish this event'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_event::text,0));
 if exists(select 1 from public.race_finalists where competition_event_id=p_event and published_at is not null) then raise exception 'Final already published'; end if;
 select count(*) into v_count from public.race_finalists where competition_event_id=p_event;
 if v_count=0 or exists(select 1 from public.race_finalists where competition_event_id=p_event and (status is null or (status='valid' and performance_value is null))) then raise exception 'Complete and save every Final result before publishing'; end if;
 if exists(select 1 from public.race_finalists f left join public.race_heat_results h on h.competition_event_id=f.competition_event_id and h.entry_id=f.entry_id where f.competition_event_id=p_event and (h.entry_id is null or h.performance_value is distinct from f.qualifying_time_ms or h.updated_at is distinct from f.heat_result_updated_at)) then raise exception 'Heat results changed; review Final before publishing'; end if;
 select id into v_round from public.event_rounds where competition_event_id=p_event and lower(name)='final' order by round_order limit 1;
 if v_round is null then
  insert into public.event_rounds(competition_event_id,name,round_order)
  select p_event,'Final',coalesce(max(round_order),0)+1 from public.event_rounds where competition_event_id=p_event
  returning id into v_round;
 end if;
 if exists(select 1 from public.event_results where round_id=v_round and published_at is not null) then raise exception 'Published results already exist for this Final'; end if;
 v_allow_ties:=coalesce((v_scheme->>'allow_ties')::boolean,true);
 with ranked as (
 select f.entry_id,f.status,f.performance_value,
 case when f.status='valid' then (case when v_allow_ties then rank() over (order by case when f.status='valid' then f.performance_value end asc nulls last) else row_number() over (order by case when f.status='valid' then f.performance_value end asc nulls last,f.lane_number) end)::integer end as place
 from public.race_finalists f where f.competition_event_id=p_event
 ), prepared as (
 select r.*,case when r.status='valid' then coalesce((v_scheme->'placing_points'->>(r.place-1))::numeric,0) else 0 end as score from ranked r
 )
 insert into public.event_results(round_id,entry_id,status,performance_value,placing_position,points,published_at,entered_by)
 select v_round,p.entry_id,p.status::public.result_status,p.performance_value,p.place,p.score,v_timestamp,auth.uid() from prepared p
 on conflict (round_id,entry_id) do update set status=excluded.status,performance_value=excluded.performance_value,placing_position=excluded.placing_position,points=excluded.points,published_at=excluded.published_at,entered_by=excluded.entered_by;
 update public.race_finalists set published_at=v_timestamp where competition_event_id=p_event;
 return v_count;
end $function$;
