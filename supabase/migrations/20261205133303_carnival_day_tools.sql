create schema if not exists sst_private;
revoke all on schema sst_private from public;

create table sst_private.carnival_boards (
  competition_id uuid primary key references public.competitions(id) on delete cascade,
  share_code uuid not null unique default gen_random_uuid(),
  enabled boolean not null default false
);
create table sst_private.carnival_passes (
  competition_id uuid not null references public.competitions(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  bib_code uuid not null unique default gen_random_uuid(),
  family_code uuid unique,
  family_expires_at timestamptz,
  primary key (competition_id, student_id)
);
create table sst_private.carnival_marshalling (
  event_id uuid not null references public.competition_events(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  status text not null check (status in ('present','called','ready','absent')),
  updated_at timestamptz not null default now(),
  updated_by uuid not null,
  primary key (event_id, student_id)
);
create table sst_private.scorer_submission_receipts (
  user_id uuid not null,
  submission_id uuid not null,
  payload jsonb not null,
  submitted_at timestamptz not null default now(),
  primary key (user_id, submission_id)
);

alter table sst_private.carnival_boards enable row level security;
alter table sst_private.carnival_passes enable row level security;
alter table sst_private.carnival_marshalling enable row level security;
alter table sst_private.scorer_submission_receipts enable row level security;

create function sst_private.can_operate_carnival(p_competition uuid, p_manage boolean)
returns boolean language sql stable set search_path = '' as $$
  select auth.uid() is not null and exists (
    select 1 from public.competitions c where c.id=p_competition and
      (public.is_platform_admin() or public.has_school_permission(c.organiser_school_id,'race_day.manage')
       or (not p_manage and public.has_school_permission(c.organiser_school_id,'race_day.enter_results')))
  );
$$;

create function public.carnival_control(p_competition uuid, p_enabled boolean default null, p_rotate boolean default false)
returns jsonb language plpgsql security definer set search_path='' as $$
declare board sst_private.carnival_boards;
begin
  if not sst_private.can_operate_carnival(p_competition,true) then
    raise insufficient_privilege using message='Carnival management access is required.';
  end if;
  if p_enabled is not null then
    insert into sst_private.carnival_boards (competition_id,enabled)
    values (p_competition,p_enabled)
    on conflict (competition_id) do update
    set enabled=excluded.enabled,
        share_code=case when p_rotate then gen_random_uuid() else carnival_boards.share_code end
    returning * into board;
  else
    select * into board from sst_private.carnival_boards where competition_id=p_competition;
  end if;
  return jsonb_build_object('enabled',coalesce(board.enabled,false),'code',board.share_code);
end;
$$;

create function public.carnival_board(p_code uuid)
returns jsonb language sql stable security definer set search_path='' as $$
  select jsonb_build_object(
    'competition',c.name,
    'events',coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',e.id,'name',d.name,'group',e.age_group,'division',e.division,'day',e.scheduled_on,
        'time',e.starts_at,'venue',e.venue,'published',p.published
      ) order by e.scheduled_on nulls last,e.starts_at nulls last,e.schedule_order nulls last,e.id)
      from public.competition_events e join public.event_definitions d on d.id=e.event_definition_id
      left join lateral (
        select count(*) as published from public.event_rounds r
        join public.event_results x on x.round_id=r.id and x.published_at is not null
        where r.competition_event_id=e.id
      ) p on true
      where e.competition_id=c.id
    ),'[]'::jsonb),
    'houses',coalesce((
      select jsonb_agg(jsonb_build_object('id',h.id,'name',h.name,'points',t.total_points)
        order by t.total_points desc,h.name)
      from public.competition_house_totals t join public.school_houses h on h.id=t.house_id
      where t.competition_id=c.id
    ),'[]'::jsonb)
  )
  from sst_private.carnival_boards b join public.competitions c on c.id=b.competition_id
  where b.share_code=p_code and b.enabled and c.status in ('registration','active','completed');
$$;

create function public.carnival_family_view(p_code uuid)
returns jsonb language sql stable security definer set search_path='' as $$
  select jsonb_build_object('competition',c.name,'events',coalesce((
    select jsonb_agg(jsonb_build_object(
      'id',e.id,'name',d.name,'group',e.age_group,'division',e.division,
      'day',e.scheduled_on,'time',e.starts_at,'venue',e.venue,
      'marshalling',(select m.status from sst_private.carnival_marshalling m where m.event_id=e.id and m.student_id=a.student_id),
      'results',coalesce((select jsonb_agg(jsonb_build_object(
        'round',r.name,'status',x.status,'place',x.placing_position,
        'value',x.performance_value,'measurement',d.measurement
      ) order by r.round_order,r.id)
        from public.event_rounds r join public.event_results x on x.round_id=r.id
        where r.competition_event_id=e.id and x.entry_id=n.id and x.published_at is not null
      ),'[]'::jsonb)
    ) order by e.scheduled_on nulls last,e.starts_at nulls last,e.schedule_order nulls last,e.id,n.id)
    from public.entry_participants p
    join public.event_entries n on n.id=p.entry_id
    join public.competition_events e on e.id=n.competition_event_id and e.competition_id=c.id
    join public.event_definitions d on d.id=e.event_definition_id
    where p.student_id=a.student_id
  ),'[]'::jsonb))
  from sst_private.carnival_passes a
  join public.competitions c on c.id=a.competition_id
  join sst_private.carnival_boards b on b.competition_id=c.id and b.enabled
  join public.students s on s.id=a.student_id and s.is_active
  where a.family_code=p_code and a.family_expires_at>now()
    and c.status in ('registration','active','completed');
$$;

create function public.carnival_roster(p_event uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare competition uuid;
begin
  select competition_id into competition from public.competition_events where id=p_event;
  if not sst_private.can_operate_carnival(competition,false) then
    raise insufficient_privilege using message='Marshalling access is required.';
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
    'id',x.id,'name',x.name,'status',m.status,'updated',m.updated_at
  ) order by x.name,x.id),'[]'::jsonb)
    from (select distinct s.id, s.given_name || ' ' || s.family_name as name
      from public.event_entries en join public.entry_participants p on p.entry_id=en.id
      join public.students s on s.id=p.student_id and s.is_active
      where en.competition_event_id=p_event) x
    left join sst_private.carnival_marshalling m on m.event_id=p_event and m.student_id=x.id);
end;
$$;

create function public.carnival_pass(p_event uuid,p_student uuid,p_family text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare competition uuid; pass sst_private.carnival_passes;
begin
  select competition_id into competition from public.competition_events where id=p_event;
  if not sst_private.can_operate_carnival(competition,p_family is not null) then
    raise insufficient_privilege using message='You cannot issue this pass.';
  end if;
  if not exists(select 1 from public.event_entries en join public.entry_participants p on p.entry_id=en.id
    join public.students s on s.id=p.student_id and s.is_active
    where en.competition_event_id=p_event and p.student_id=p_student) then
    raise invalid_parameter_value using message='This student is not registered for this event.';
  end if;
  if p_family is not null and p_family not in ('issue','revoke') then
    raise invalid_parameter_value using message='Unknown family pass action.';
  end if;
  insert into sst_private.carnival_passes (competition_id,student_id)
  values (competition,p_student) on conflict do nothing;
  if p_family is not null then
    update sst_private.carnival_passes
      set family_code=case when p_family='issue' then gen_random_uuid() end,
          family_expires_at=case when p_family='issue' then now()+interval '7 days' end
      where competition_id=competition and student_id=p_student returning * into pass;
  else
    select * into pass from sst_private.carnival_passes where competition_id=competition and student_id=p_student;
  end if;
  return jsonb_build_object('bib',pass.bib_code,
    'family',case when p_family is not null then pass.family_code end,
    'expires',case when p_family is not null then pass.family_expires_at end);
end;
$$;

create function public.carnival_mark(p_event uuid,p_status text,p_student uuid default null,p_bib uuid default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare competition uuid; target uuid := p_student;
begin
  select e.competition_id into competition from public.competition_events e
    join public.competitions c on c.id=e.competition_id
    where e.id=p_event and c.status in ('registration','active');
  if not sst_private.can_operate_carnival(competition,false) then
    raise insufficient_privilege using message='Marshalling is unavailable for this event.';
  end if;
  if p_status is null or p_status not in ('present','called','ready','absent')
     or (p_student is null)=(p_bib is null) then
    raise invalid_parameter_value using message='Choose a student and a valid attendance status.';
  end if;
  if p_bib is not null then
    select student_id into target from sst_private.carnival_passes
      where competition_id=competition and bib_code=p_bib;
  end if;
  if not exists(select 1 from public.event_entries en join public.entry_participants p on p.entry_id=en.id
    join public.students s on s.id=p.student_id and s.is_active
    where en.competition_event_id=p_event and p.student_id=target) then
    raise invalid_parameter_value using message='That bib or student is not registered for this event.';
  end if;
  insert into sst_private.carnival_marshalling (event_id,student_id,status,updated_by)
  values(p_event,target,p_status,auth.uid())
  on conflict (event_id,student_id) do update set status=excluded.status,updated_by=excluded.updated_by,updated_at=now();
  return target;
end;
$$;

create function public.scorer_submit_once(p_submission uuid,p_school uuid,p_event uuid,p_kind text,p_round uuid,
  p_entry uuid,p_lane integer,p_round_label text,p_value bigint,p_attempt integer default null)
returns void language plpgsql security definer set search_path='' as $$
declare caller uuid:=auth.uid(); original jsonb; requested jsonb;
begin
  if caller is null or p_submission is null then raise insufficient_privilege; end if;
  requested:=jsonb_build_array(p_school,p_event,p_kind,p_round,p_entry,p_lane,p_round_label,p_value,p_attempt);
  insert into sst_private.scorer_submission_receipts (user_id,submission_id,payload)
  values (caller,p_submission,requested) on conflict do nothing;
  if not found then
    select payload into original from sst_private.scorer_submission_receipts
      where user_id=caller and submission_id=p_submission;
    if original is distinct from requested then
      raise invalid_parameter_value using message='The submission identifier does not match this result.';
    end if;
    return;
  end if;
  perform public.scorer_save(p_school,p_event,p_kind,p_round,p_entry,p_lane,p_round_label,p_value,p_attempt);
end;
$$;

revoke all on function public.carnival_control(uuid,boolean,boolean), public.carnival_roster(uuid),
 public.carnival_pass(uuid,uuid,text), public.carnival_mark(uuid,text,uuid,uuid),
 public.scorer_submit_once(uuid,uuid,uuid,text,uuid,uuid,integer,text,bigint,integer) from public,anon;
grant execute on function public.carnival_control(uuid,boolean,boolean), public.carnival_roster(uuid),
 public.carnival_pass(uuid,uuid,text), public.carnival_mark(uuid,text,uuid,uuid),
 public.scorer_submit_once(uuid,uuid,uuid,text,uuid,uuid,integer,text,bigint,integer) to authenticated;
revoke all on function public.carnival_board(uuid),public.carnival_family_view(uuid) from public;
grant execute on function public.carnival_board(uuid),public.carnival_family_view(uuid) to anon,authenticated;
