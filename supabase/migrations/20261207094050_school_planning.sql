create table sst_private.district_nomination_lists (
  round_id uuid primary key references public.event_rounds on delete cascade,
  deadline date
);
create table sst_private.district_nominations (
  round_id uuid not null references sst_private.district_nomination_lists on delete cascade,
  entry_id uuid not null references public.event_entries on delete cascade,
  priority int not null check (priority > 0),
  seat text not null check (seat in ('qualifier','reserve','replaced')),
  response text not null default 'pending' check (response in ('pending','invited','consented','declined','withdrawn','submitted')),
  updated_at timestamptz not null default now(),
  updated_by uuid not null,
  primary key (round_id,entry_id)
);
alter table sst_private.district_nomination_lists enable row level security;
alter table sst_private.district_nominations enable row level security;

create function public.district_nominations(p_round uuid,p_action text default 'view',p_entries jsonb default null,
  p_deadline date default null,p_entry uuid default null,p_response text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare meet record; current_entry record; next_reserve uuid;
begin
 select c.id,c.organiser_school_id,e.id as event_id into meet
 from public.event_rounds r join public.competition_events e on e.id=r.competition_event_id
 join public.competitions c on c.id=e.competition_id
 where r.id=p_round and lower(trim(r.name))='final' for update of r;
 if not found or not sst_private.can_operate_carnival(meet.id,true) then raise insufficient_privilege; end if;

 case p_action
 when 'view' then null;
 when 'deadline' then
   insert into sst_private.district_nomination_lists values(p_round,p_deadline)
   on conflict(round_id) do update set deadline=excluded.deadline;
 when 'add' then
   if jsonb_typeof(p_entries) is distinct from 'array' or jsonb_array_length(p_entries) not between 1 and 300 then
     raise invalid_parameter_value using message='Select 1 to 300 published qualifiers and reserves.';
   end if;
   if exists(
     select 1 from jsonb_to_recordset(p_entries) n(entry_id uuid,seat text)
     where n.seat is null or n.seat not in ('qualifier','reserve') or not exists (
       select 1 from public.event_results x join public.event_entries en on en.id=x.entry_id
       where x.round_id=p_round and x.entry_id=n.entry_id and x.status='valid' and x.placing_position>0
         and x.published_at is not null and en.school_id=meet.organiser_school_id
         and en.competition_event_id=meet.event_id
     )
   ) then raise invalid_parameter_value using message='Only published, placed entries from the organising school can be tracked.'; end if;
   insert into sst_private.district_nomination_lists(round_id) values(p_round) on conflict do nothing;
   insert into sst_private.district_nominations(round_id,entry_id,priority,seat,updated_by)
   select p_round,n.entry_id,x.placing_position,n.seat,auth.uid()
   from jsonb_to_recordset(p_entries) n(entry_id uuid,seat text)
   join public.event_results x on x.round_id=p_round and x.entry_id=n.entry_id
   on conflict(round_id,entry_id) do nothing;
 when 'respond' then
   select n.seat,n.response into current_entry from sst_private.district_nominations n
   where n.round_id=p_round and n.entry_id=p_entry;
   if not found or p_response is null or p_response not in ('pending','invited','consented','declined','withdrawn','submitted')
     or (p_response='submitted' and (current_entry.seat<>'qualifier' or current_entry.response not in ('consented','submitted'))) then
     raise invalid_parameter_value using message='Record consent before marking a qualifier submitted.';
   end if;
   update sst_private.district_nominations n set response=p_response,updated_at=now(),updated_by=auth.uid()
   where n.round_id=p_round and n.entry_id=p_entry;
 when 'promote' then
   select n.entry_id into next_reserve from sst_private.district_nominations n
   where n.round_id=p_round and n.seat='reserve' and n.response not in ('declined','withdrawn')
     and exists(select 1 from public.event_results x where x.round_id=p_round and x.entry_id=n.entry_id
       and x.status='valid' and x.published_at is not null)
   order by n.priority,n.entry_id limit 1;
   if next_reserve is distinct from p_entry or next_reserve is null or not exists(
     select 1 from sst_private.district_nominations n
     where n.round_id=p_round and n.seat='qualifier' and n.response in ('declined','withdrawn')
   ) then raise invalid_parameter_value using message='A declined or withdrawn qualifier and the next eligible reserve are required.'; end if;
   update sst_private.district_nominations n set seat='replaced',updated_at=now(),updated_by=auth.uid() where n.round_id=p_round and n.seat='qualifier'
     and n.response in ('declined','withdrawn') and n.entry_id=(
       select a.entry_id from sst_private.district_nominations a where a.round_id=p_round
         and a.seat='qualifier' and a.response in ('declined','withdrawn') order by a.priority,a.entry_id limit 1
     );
   update sst_private.district_nominations n set seat='qualifier',
     response=case when n.response='consented' then 'consented' else 'pending' end,
     updated_at=now(),updated_by=auth.uid()
   where n.round_id=p_round and n.entry_id=next_reserve;
 else raise invalid_parameter_value;
 end case;

 return jsonb_build_object(
   'deadline',(select l.deadline from sst_private.district_nomination_lists l where l.round_id=p_round),
   'rows',coalesce((select jsonb_agg(jsonb_build_object('entry',n.entry_id,'seat',n.seat,
     'response',n.response,'place',n.priority) order by n.seat,n.priority,n.entry_id)
     from sst_private.district_nominations n where n.round_id=p_round),'[]'::jsonb)
 );
end $$;
revoke all on function public.district_nominations(uuid,text,jsonb,date,uuid,text) from public,anon,authenticated;
grant execute on function public.district_nominations(uuid,text,jsonb,date,uuid,text) to authenticated;

create function sst_private.student_progress_rows(p_student uuid,p_school uuid)
returns jsonb language sql stable set search_path='' as $$
 with performances as (
   select x.id,c.name as competition,c.id as competition_id,c.school_year as season,d.id as discipline,d.name,
     d.measurement::text as measurement,r.name as round,coalesce(e.scheduled_on,c.starts_on) as date,
     x.status::text as status,x.performance_value as value,x.placing_position as place,en.id as entry,e.is_team as team
   from public.entry_participants p join public.event_entries en on en.id=p.entry_id and en.school_id=p_school
   join public.event_results x on x.entry_id=en.id and x.published_at is not null
   join public.event_rounds r on r.id=x.round_id
   join public.competition_events e on e.id=en.competition_event_id and e.id=r.competition_event_id
   join public.event_definitions d on d.id=e.event_definition_id
   join public.competitions c on c.id=e.competition_id
   where p.student_id=p_student
   order by c.school_year desc,date desc nulls last,x.id limit 2000
 )
 select coalesce(jsonb_agg(to_jsonb(performances) order by season desc,date desc nulls last,id),'[]'::jsonb) from performances
$$;

create function public.school_student_progress(p_student uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select sst_private.student_progress_rows(s.id,s.school_id)
 from public.students s
 where s.id=p_student and auth.uid() is not null and
   (public.is_platform_admin() or public.has_school_permission(s.school_id,'students.view'))
$$;

create function public.student_portal_progress(p_session text)
returns jsonb language sql stable security definer set search_path='' as $$
 select sst_private.student_progress_rows(s.id,s.school_id)
 from student_portal_private.sessions session
 join public.students s on s.id=session.student_id and s.is_active and lower(trim(s.email))=session.email
 join public.schools school on school.id=s.school_id and school.deactivated_at is null
 where session.digest=p_session and session.expires_at>now()
$$;

alter table sst_private.carnival_passes add column progress_share_code uuid;

create function public.issue_family_progress_link(p_event uuid,p_student uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare issued jsonb;
begin
 issued:=public.carnival_pass(p_event,p_student,'issue');
 update sst_private.carnival_passes p set progress_share_code=p.family_code
 from public.competition_events e
 where e.id=p_event and e.competition_id=p.competition_id and p.student_id=p_student
   and p.family_code=(issued->>'family')::uuid;
 return issued;
end $$;
revoke all on function public.issue_family_progress_link(uuid,uuid) from public,anon,authenticated;
grant execute on function public.issue_family_progress_link(uuid,uuid) to authenticated;

create function public.family_student_progress(p_code uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select sst_private.student_progress_rows(s.id,s.school_id)
 from sst_private.carnival_passes p
 join sst_private.carnival_boards b on b.competition_id=p.competition_id and b.enabled
 join public.competitions c on c.id=p.competition_id and c.status in ('registration','active','completed')
 join public.students s on s.id=p.student_id and s.is_active
 join public.schools school on school.id=s.school_id and school.deactivated_at is null
 where p.family_code=p_code and p.progress_share_code=p_code and p.family_expires_at>now()
$$;
revoke all on function sst_private.student_progress_rows(uuid,uuid) from public,anon,authenticated;
revoke all on function public.school_student_progress(uuid),public.student_portal_progress(text),public.family_student_progress(uuid) from public,anon,authenticated;
grant execute on function public.school_student_progress(uuid) to authenticated;
grant execute on function public.student_portal_progress(text) to service_role;
grant execute on function public.family_student_progress(uuid) to anon,authenticated;

create function public.district_nomination_summary(p_competition uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not sst_private.can_operate_carnival(p_competition,true) then raise insufficient_privilege; end if;
 return (select coalesce(jsonb_agg(to_jsonb(summary) order by summary.deadline nulls last,summary.event,summary.round),'[]'::jsonb)
 from (
   select e.id, r.id as round, concat_ws(' / ',d.name,e.age_group,e.division) as event, l.deadline,
     count(n.entry_id) filter(where n.seat='qualifier') as qualifiers,
     count(n.entry_id) filter(where n.seat='reserve' and n.response not in ('withdrawn','declined')) as reserves,
     count(n.entry_id) filter(where n.seat='qualifier' and n.response in ('pending','invited')) as awaiting,
     count(n.entry_id) filter(where n.seat='qualifier' and n.response in ('declined','withdrawn')) as vacancies,
     count(n.entry_id) filter(where n.seat='qualifier' and n.response='submitted') as submitted
   from sst_private.district_nomination_lists l join public.event_rounds r on r.id=l.round_id
   join public.competition_events e on e.id=r.competition_event_id and e.competition_id=p_competition
   join public.event_definitions d on d.id=e.event_definition_id
   left join sst_private.district_nominations n on n.round_id=r.id
   group by e.id,r.id,d.name,l.deadline
 ) summary);
end $$;
revoke all on function public.district_nomination_summary(uuid) from public,anon,authenticated;
grant execute on function public.district_nomination_summary(uuid) to authenticated;
