create table sst_private.carnival_announcements (
  id uuid primary key default gen_random_uuid(),
  competition_id uuid not null references public.competitions on delete cascade,
  event_id uuid references public.competition_events on delete cascade,
  kind text not null check (kind in ('update','delay','venue','marshalling')),
  message text not null check (length(btrim(message)) between 1 and 240),
  created_at timestamptz not null default now(),
  created_by uuid not null,
  withdrawn_at timestamptz
);
create index carnival_announcements_active on sst_private.carnival_announcements(competition_id,created_at desc) where withdrawn_at is null;
alter table sst_private.carnival_announcements enable row level security;

create table sst_private.meet_result_corrections (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references public.event_rounds on delete cascade,
  reason text not null,
  changes jsonb not null,
  created_by uuid not null,
  created_at timestamptz not null default now()
);
create index meet_result_corrections_round on sst_private.meet_result_corrections(round_id,created_at desc);
alter table sst_private.meet_result_corrections enable row level security;

create function public.manage_carnival_announcements(p_competition uuid,p_event uuid default null,
 p_kind text default null,p_message text default null,p_withdraw uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if not sst_private.can_operate_carnival(p_competition,true) then raise insufficient_privilege; end if;
 if p_withdraw is not null then
  update sst_private.carnival_announcements set withdrawn_at=now()
   where id=p_withdraw and competition_id=p_competition and withdrawn_at is null;
 elsif p_message is not null then
  if not exists (select 1 from sst_private.carnival_boards b join public.competitions c on c.id=b.competition_id
    where b.competition_id=p_competition and b.enabled and c.status in ('registration','active')) then
   raise invalid_parameter_value using message='Enable the live scoreboard for an open competition first.';
  end if;
  if p_event is not null and not exists(select 1 from public.competition_events where id=p_event and competition_id=p_competition) then
   raise invalid_parameter_value using message='This event is not in the competition.';
  end if;
  insert into sst_private.carnival_announcements(competition_id,event_id,kind,message,created_by)
  values(p_competition,p_event,p_kind,btrim(p_message),auth.uid());
 end if;
 return (select coalesce(jsonb_agg(to_jsonb(a) order by a.created_at desc,a.id),'[]'::jsonb)
  from (select id,event_id,kind,message,created_at from sst_private.carnival_announcements
    where competition_id=p_competition and withdrawn_at is null order by created_at desc,id limit 50) a);
end $$;

create function public.carnival_announcements(p_code uuid,p_family boolean default false)
returns jsonb language sql stable security definer set search_path='' as $$
 with share as (
  select b.competition_id,null::uuid student_id from sst_private.carnival_boards b
  where not p_family and b.share_code=p_code and b.enabled
  union all
  select a.competition_id,a.student_id from sst_private.carnival_passes a
  join sst_private.carnival_boards b on b.competition_id=a.competition_id and b.enabled
  join public.students s on s.id=a.student_id and s.is_active
  where p_family and a.family_code=p_code and a.family_expires_at>now()
 )
 select coalesce(jsonb_agg(to_jsonb(a) order by a.created_at desc,a.id),'[]'::jsonb)
 from (select n.id,n.kind,n.message,n.created_at,d.name as event
  from share s join public.competitions c on c.id=s.competition_id and c.status in ('registration','active','completed')
  join sst_private.carnival_announcements n on n.competition_id=s.competition_id and n.withdrawn_at is null
  left join public.competition_events e on e.id=n.event_id
  left join public.event_definitions d on d.id=e.event_definition_id
  where not p_family or n.event_id is null or exists (
   select 1 from public.event_entries en join public.entry_participants p on p.entry_id=en.id
   where en.competition_event_id=n.event_id and p.student_id=s.student_id
  ) order by n.created_at desc,n.id limit 30) a;
$$;

create function public.import_meet_times(p_round uuid,p_rows jsonb)
returns integer language plpgsql security definer set search_path='' as $$
declare scope record; amount integer;
begin
 select e.id,e.competition_id,d.measurement::text as measurement,c.status::text as stage into scope
 from public.event_rounds r join public.competition_events e on e.id=r.competition_event_id
 join public.event_definitions d on d.id=e.event_definition_id join public.competitions c on c.id=e.competition_id
 where r.id=p_round for update of r;
 if not found or not sst_private.can_operate_carnival(scope.competition_id,true) then raise insufficient_privilege; end if;
 if scope.measurement not in ('time_ms','duration_ms') or scope.stage<>'active'
   or exists(select 1 from public.event_results where round_id=p_round and published_at is not null)
   or exists(select 1 from public.race_heat_allocations where competition_event_id=scope.id)
   or exists(select 1 from public.race_finalists where competition_event_id=scope.id) then
  raise invalid_parameter_value using message='Use an active timed event with an unpublished standard round and no allocated heats or finalists.';
 end if;
 if jsonb_typeof(p_rows) is distinct from 'array' then raise invalid_parameter_value; end if;
 amount:=jsonb_array_length(p_rows);
 if amount not between 1 and 500 then raise invalid_parameter_value using message='Import between 1 and 500 times.'; end if;
 if (select count(distinct entry_id) from jsonb_to_recordset(p_rows) as z(entry_id uuid,time_ms bigint))<>amount then
  raise invalid_parameter_value using message='Each entry must appear once.';
 end if;
 if exists(
  select 1 from jsonb_to_recordset(p_rows) z(entry_id uuid,time_ms bigint)
  left join public.event_entries en on en.id=z.entry_id and en.competition_event_id=scope.id
  left join public.event_results x on x.round_id=p_round and x.entry_id=z.entry_id
  where en.id is null or z.time_ms is null or z.time_ms not between 1 and 86400000 or x.id is not null
 ) then raise invalid_parameter_value using message='Some entries are unmatched, have invalid times or already have results.'; end if;
 insert into public.event_results(round_id,entry_id,status,performance_value,entered_by)
 select p_round,z.entry_id,'valid',z.time_ms,auth.uid() from jsonb_to_recordset(p_rows) z(entry_id uuid,time_ms bigint);
 return amount;
end $$;

create function public.meet_result_correction(p_round uuid,p_result uuid default null,p_value bigint default null,
 p_reason text default null,p_version text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare scope record; version text; changes jsonb; applying boolean:=p_version is not null;
begin
 select e.id,e.competition_id,e.is_team,d.measurement::text as measurement,c.competition_type::text as type,c.scoring_scheme as scheme
 into scope from public.event_rounds r join public.competition_events e on e.id=r.competition_event_id
 join public.event_definitions d on d.id=e.event_definition_id join public.competitions c on c.id=e.competition_id
 where r.id=p_round for update of r;
 if not found or not sst_private.can_operate_carnival(scope.competition_id,true) then raise insufficient_privilege; end if;
 if p_result is null then
  return (select coalesce(jsonb_agg(to_jsonb(a) order by a.created_at desc),'[]'::jsonb) from
   (select a.reason,a.changes,a.created_at,coalesce(nullif(p.display_name,''),a.created_by::text) as actor
    from sst_private.meet_result_corrections a left join public.profiles p on p.id=a.created_by
    where a.round_id=p_round order by a.created_at desc limit 20) a);
 end if;
 if p_value is null or p_value not between 1 and 86400000 then raise invalid_parameter_value using message='Enter a valid positive performance.'; end if;
 if scope.type<>'intra_school' or scope.measurement not in ('time_ms','duration_ms','distance_mm')
    or exists(select 1 from public.race_heat_allocations where competition_event_id=scope.id)
    or exists(select 1 from public.race_finalists where competition_event_id=scope.id)
    or exists(select 1 from public.field_event_attempts where round_id=p_round) then
  raise invalid_parameter_value using message='Corrections for rounds with heat, finalist or field-attempt records require separate review.';
 end if;
 perform 1 from public.event_results x where x.round_id=p_round order by x.id for update;
 if not exists(select 1 from public.event_results where id=p_result and round_id=p_round and published_at is not null
   and status='valid' and performance_value is distinct from p_value)
    or exists(select 1 from public.event_results where round_id=p_round and published_at is null) then
  raise invalid_parameter_value using message='Choose a changed performance from a fully published round.';
 end if;
 if exists(select 1 from public.school_records where source_result_id=p_result)
   or exists(select 1 from public.school_record_history where source_result_id=p_result) then
  raise invalid_parameter_value using message='This result is linked to a current or historical record. Review the record before correcting it.';
 end if;
 select md5(concat_ws('|',p_round,p_result,p_value,scope.scheme::text) || coalesce(jsonb_agg(to_jsonb(x) order by x.id)::text,'')) into version
 from public.event_results x where x.round_id=p_round;
 if applying and (version is distinct from p_version or coalesce(length(btrim(p_reason)),0) not between 8 and 500) then
  raise invalid_parameter_value using message='The round changed or the reason is incomplete. Preview the correction again.';
 end if;
 with ranked as (
  select x.id,x.entry_id,x.performance_value as before_value,x.placing_position as before_place,x.points as before_points,
    case when x.id=p_result then p_value else x.performance_value end as after_value,
    rank() over(order by case when scope.measurement in ('time_ms','duration_ms') then
      case when x.id=p_result then p_value else x.performance_value end
      else -(case when x.id=p_result then p_value else x.performance_value end) end)::integer as after_place
  from public.event_results x where x.round_id=p_round and x.status='valid'
 ), points as (
  select ranked.*,round(coalesce((scope.scheme->'placing_points'->>(after_place-1))::numeric,0) *
   case when scope.is_team then coalesce((scope.scheme->>'team_multiplier')::numeric,1) else 1 end,2) as after_points
  from ranked
 )
 select jsonb_agg(to_jsonb(points) order by after_place,id) into changes from points
 where before_value is distinct from after_value or before_place is distinct from after_place or before_points is distinct from after_points;
 if applying then
  update public.event_results x set performance_value=z.after_value,placing_position=z.after_place
  from jsonb_to_recordset(changes) z(id uuid,after_value bigint,after_place integer) where x.id=z.id;
  insert into sst_private.meet_result_corrections(round_id,reason,changes,created_by)
  values(p_round,btrim(p_reason),changes,auth.uid());
 end if;
 return jsonb_build_object('version',version,'changes',coalesce(changes,'[]'::jsonb));
end $$;

revoke all on function public.manage_carnival_announcements(uuid,uuid,text,text,uuid),public.import_meet_times(uuid,jsonb),
 public.meet_result_correction(uuid,uuid,bigint,text,text) from public,anon;
grant execute on function public.manage_carnival_announcements(uuid,uuid,text,text,uuid),public.import_meet_times(uuid,jsonb),
 public.meet_result_correction(uuid,uuid,bigint,text,text) to authenticated;
revoke all on function public.carnival_announcements(uuid,boolean) from public;
grant execute on function public.carnival_announcements(uuid,boolean) to anon,authenticated;
