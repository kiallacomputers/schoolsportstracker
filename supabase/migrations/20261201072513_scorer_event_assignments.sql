create table public.scorer_event_assignments (
 event_id uuid not null references public.competition_events(id) on delete cascade,
 round_label text not null default '',
 lane integer not null default 0,
 user_id uuid not null references auth.users(id) on delete cascade,
 primary key (event_id,round_label,lane,user_id),
 check (lane between 0 and 12),
 check (round_label='' or (lane>0 and (round_label='Final' or round_label ~ '^Heat [1-9][0-9]*$')))
);

create unique index scorer_one_staff_per_lane
 on public.scorer_event_assignments(event_id,round_label,lane) where lane>0;
create index scorer_assignments_user_event on public.scorer_event_assignments(user_id,event_id);
alter table public.scorer_event_assignments enable row level security;
revoke all on public.scorer_event_assignments from public,anon,authenticated;

create function public.scorer_roster(p_school uuid,p_event uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare measurement text; lanes integer;
begin
 select d.measurement::text,coalesce(e.race_lanes,8) into measurement,lanes
 from public.competition_events e join public.competitions c on c.id=e.competition_id
 join public.event_definitions d on d.id=e.event_definition_id
 where e.id=p_event and c.organiser_school_id=p_school
 and (public.is_platform_admin() or public.is_school_admin(p_school));
 if not found then raise exception 'Event roster is unavailable' using errcode='42501'; end if;
 return jsonb_build_object(
  'measurement',measurement,
  'lanes',case when measurement in ('time_ms','duration_ms') then least(12,greatest(1,lanes)) else 0 end,
  'heats',coalesce((select jsonb_agg(distinct heat_number order by heat_number)
    from public.race_heat_allocations where competition_event_id=p_event),'[]'::jsonb),
  'staff',coalesce((
   select jsonb_agg(jsonb_build_object('id',m.user_id,'name',coalesce(nullif(p.display_name,''),u.email,m.user_id::text))
    order by coalesce(nullif(p.display_name,''),u.email,m.user_id::text),m.user_id)
   from public.school_memberships m left join public.profiles p on p.id=m.user_id
   join auth.users u on u.id=m.user_id
   where m.school_id=p_school and m.role='teacher' and exists(
    select 1 from public.school_staff_scope_assignments a join public.school_access_scopes s
      on s.id=a.scope_id and s.school_id=a.school_id
    where a.school_id=p_school and a.user_id=m.user_id and 'scorer.enter'=any(s.permissions)
   )
  ),'[]'::jsonb),
  'assignments',coalesce((select jsonb_agg(jsonb_build_object('round',a.round_label,'lane',a.lane,'user',a.user_id))
    from public.scorer_event_assignments a where a.event_id=p_event),'[]'::jsonb)
 );
end;
$$;

create function public.scorer_assign_slot(p_school uuid,p_event uuid,p_round text,p_lane integer,p_users uuid[],p_previous uuid[])
returns void language plpgsql security definer set search_path='' as $$
declare roster jsonb; current_users uuid[];
begin
 perform pg_advisory_xact_lock(hashtextextended(p_event::text,0));
 roster:=public.scorer_roster(p_school,p_event);
 if roster->>'measurement' not in ('time_ms','duration_ms','distance_mm')
 or p_lane is null or p_round is null or p_users is null or p_previous is null
 or p_lane<0 or p_lane>(roster->>'lanes')::integer
 or (p_lane=0 and p_round<>'')
 or (p_lane>0 and cardinality(p_users)>1)
 or (p_round<>'' and p_round<>'Final' and not exists(
  select 1 from jsonb_array_elements_text(roster->'heats') as h(number) where p_round='Heat '||h.number
 ))
 or exists(select 1 from unnest(p_users) as x(id) where not exists(
  select 1 from jsonb_array_elements(roster->'staff') as s(member) where s.member->>'id'=x.id::text
 )) then raise exception 'Choose an eligible scorer and a valid event or lane.'; end if;

 select coalesce(array_agg(user_id order by user_id),array[]::uuid[]) into current_users
 from public.scorer_event_assignments where event_id=p_event and round_label=p_round and lane=p_lane;
 if current_users is distinct from array(select id from unnest(p_previous) as previous(id) order by id) then
  raise exception 'This assignment changed. Refresh the roster before editing.';
 end if;
 delete from public.scorer_event_assignments where event_id=p_event and round_label=p_round and lane=p_lane
 and not (user_id=any(p_users));
 insert into public.scorer_event_assignments(event_id,round_label,lane,user_id)
 select p_event,p_round,p_lane,x.id from unnest(p_users) as x(id)
 on conflict do nothing;
end;
$$;

alter function public.scorer_events(uuid) rename to scorer_events_base;
alter function public.scorer_entries(uuid,uuid) rename to scorer_entries_base;
revoke all on function public.scorer_events_base(uuid),public.scorer_entries_base(uuid,uuid) from public,anon,authenticated;

create function public.scorer_events(p_school uuid)
returns table(competition_id uuid,competition_name text,event_id uuid,event_label text,measurement text)
language sql stable security definer set search_path='' as $$
 select e.* from public.scorer_events_base(p_school) e
 where public.is_platform_admin() or public.is_school_admin(p_school)
 or exists(select 1 from public.scorer_event_assignments a where a.event_id=e.event_id and a.user_id=auth.uid())
$$;

create function public.scorer_entries(p_school uuid,p_event uuid)
returns table(kind text,round_id uuid,round_label text,lane integer,entry_id uuid,entrant text)
language sql stable security definer set search_path='' as $$
 select t.* from public.scorer_entries_base(p_school,p_event) t
 where public.is_platform_admin() or public.is_school_admin(p_school)
 or exists(
  select 1 from public.scorer_event_assignments a
  where a.event_id=p_event and a.user_id=auth.uid()
  and (a.lane=coalesce(t.lane,0))
  and (a.round_label=t.round_label or (a.round_label='' and not exists(
   select 1 from public.scorer_event_assignments override
   where override.event_id=p_event and override.lane=t.lane and override.round_label=t.round_label
  )))
 )
$$;

revoke all on function public.scorer_events(uuid),public.scorer_entries(uuid,uuid),
 public.scorer_roster(uuid,uuid),public.scorer_assign_slot(uuid,uuid,text,integer,uuid[],uuid[]) from public,anon;
grant execute on function public.scorer_events(uuid),public.scorer_entries(uuid,uuid),
 public.scorer_roster(uuid,uuid),public.scorer_assign_slot(uuid,uuid,text,integer,uuid[],uuid[]) to authenticated;

create or replace function public.scorer_save(p_school uuid,p_event uuid,p_kind text,p_round uuid,p_entry uuid,p_lane integer,p_round_label text,p_value bigint,p_attempt integer default null)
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

create policy scorer_uses_assigned_entry on public.race_heat_results
 as restrictive for all to authenticated
 using ((select public.scorer_landing_school()) is null)
 with check ((select public.scorer_landing_school()) is null);

create policy scorer_uses_assigned_entry on public.race_finalists
 as restrictive for all to authenticated
 using ((select public.scorer_landing_school()) is null)
 with check ((select public.scorer_landing_school()) is null);

create policy scorer_uses_assigned_entry on public.event_results
 as restrictive for all to authenticated
 using ((select public.scorer_landing_school()) is null)
 with check ((select public.scorer_landing_school()) is null);

create policy scorer_uses_assigned_entry on public.field_event_attempts
 as restrictive for all to authenticated
 using ((select public.scorer_landing_school()) is null)
 with check ((select public.scorer_landing_school()) is null);
