create schema if not exists student_portal_private;
revoke all on schema student_portal_private from public, anon, authenticated;

create table student_portal_private.codes (
  email text primary key,
  digest text not null,
  student_id uuid references public.students(id) on delete cascade,
  requested_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '10 minutes',
  attempts integer not null default 0
);

create table student_portal_private.sessions (
  digest text primary key,
  student_id uuid not null references public.students(id) on delete cascade,
  email text not null,
  expires_at timestamptz not null default now() + interval '8 hours'
);

create function public.student_portal_request(p_email text, p_digest text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  student uuid;
begin
  perform pg_advisory_xact_lock(hashtextextended('student_portal_requests', 0));
  delete from student_portal_private.codes where expires_at <= now();
  if (select count(*) from student_portal_private.codes where requested_at > now() - interval '1 minute') >= 60 then
    return false;
  end if;
  select (array_agg(s.id))[1] into student
  from public.students s join public.schools school on school.id = s.school_id
  where lower(trim(s.email)) = p_email and s.is_active and school.deactivated_at is null
  having count(*) = 1;

  insert into student_portal_private.codes as previous (email, digest, student_id)
  values (p_email, p_digest, student)
  on conflict (email) do update set
    digest = excluded.digest, student_id = excluded.student_id,
    requested_at = excluded.requested_at, expires_at = excluded.expires_at, attempts = 0
  where previous.requested_at <= now() - interval '1 minute';
  return found and student is not null;
end;
$$;

create function public.student_portal_verify(p_email text, p_digest text, p_session text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  challenge student_portal_private.codes%rowtype;
begin
  update student_portal_private.codes set attempts = attempts + 1
  where email = p_email and expires_at > now() and attempts < 5
  returning * into challenge;
  if not found or challenge.digest <> p_digest or challenge.student_id is null then
    return false;
  end if;
  update student_portal_private.codes set attempts = 5 where email = p_email;
  delete from student_portal_private.sessions where expires_at <= now();
  insert into student_portal_private.sessions (digest, student_id, email)
  values (p_session, challenge.student_id, p_email);
  return true;
end;
$$;

create function public.student_portal_data(p_session text, p_action text, p_event uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  student public.students%rowtype;
  target public.competition_events%rowtype;
  meet public.competitions%rowtype;
  enrolment public.student_enrolments%rowtype;
  entry uuid;
  profile jsonb;
  results jsonb;
  events jsonb;
begin
  if p_action = 'logout' then
    delete from student_portal_private.sessions where digest = p_session;
    return '{}'::jsonb;
  end if;

  select s.* into student
  from student_portal_private.sessions session
  join public.students s on s.id = session.student_id
  join public.schools school on school.id = s.school_id
  where session.digest = p_session and session.expires_at > now()
    and s.is_active and lower(trim(s.email)) = session.email and school.deactivated_at is null;
  if not found then return null; end if;

  if p_action in ('register', 'withdraw') then
    select * into target from public.competition_events where id = p_event;
    if not found or target.is_team then return jsonb_build_object('error', 'This event is unavailable for individual registration.'); end if;
    -- Serialize capacity and per-student limits for student submissions in this competition.
    select * into meet from public.competitions
    where id = target.competition_id and organiser_school_id = student.school_id
      and competition_type = 'intra_school' for update;
    if not found or meet.status <> 'registration'
      or coalesce(target.scheduled_on, meet.starts_on) is null
      or coalesce(target.scheduled_on, meet.starts_on) < (now() at time zone 'Australia/Melbourne')::date
      or meet.registration_opens_at > now() or meet.registration_closes_at <= now() then
      return jsonb_build_object('error', 'Registration is closed for this event.');
    end if;

    select e.id into entry from public.event_entries e
    join public.entry_participants p on p.entry_id = e.id
    where e.competition_event_id = target.id and e.school_id = student.school_id and p.student_id = student.id
    limit 1;
    if p_action = 'withdraw' and entry is not null then
      delete from public.entry_participants where entry_id = entry and student_id = student.id;
      delete from public.event_entries e where e.id = entry
        and not exists (select 1 from public.entry_participants p where p.entry_id = e.id);
    elsif p_action = 'register' and entry is null then
      select * into enrolment from public.student_enrolments
      where student_id = student.id and school_id = student.school_id and school_year = meet.school_year;
      if not found or student_portal_private.eligible(student, enrolment, target, meet) is not true then
        return jsonb_build_object('error', 'You are not eligible for this event.');
      end if;
      if target.max_participants is not null and
        (select count(*) from public.event_entries where competition_event_id = target.id) >= target.max_participants then
        return jsonb_build_object('error', 'This event is full.');
      end if;
      if meet.max_events_per_student is not null and meet.max_events_per_student > 0 and
        (select count(distinct e.competition_event_id) from public.entry_participants p
         join public.event_entries e on e.id = p.entry_id
         join public.competition_events ce on ce.id = e.competition_event_id
         where p.student_id = student.id and ce.competition_id = meet.id) >= meet.max_events_per_student then
        return jsonb_build_object('error', 'You have reached the registration limit for this competition.');
      end if;
      insert into public.event_entries (competition_event_id, school_id, house_id)
      values (target.id, student.school_id, enrolment.house_id) returning id into entry;
      insert into public.entry_participants (entry_id, student_id, leg_order) values (entry, student.id, 1);
    end if;
  end if;

  select jsonb_build_object('name', concat_ws(' ', student.given_name, student.family_name),
    'school', school.name, 'yearLevel', current_enrolment.year_level, 'house', h.name)
  into profile from public.schools school
  left join lateral (select e.year_level, e.house_id from public.student_enrolments e
    where e.student_id = student.id and e.school_id = school.id order by school_year desc limit 1) current_enrolment on true
  left join public.school_houses h on h.id = current_enrolment.house_id and h.school_id = school.id
  where school.id = student.school_id;

  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'competition', c.name, 'name', d.name,
    'round', rd.name, 'date', coalesce(e.scheduled_on, c.starts_on), 'measurement', d.measurement,
    'status', r.status, 'value', r.performance_value, 'place', r.placing_position)
    order by coalesce(e.scheduled_on, c.starts_on) desc nulls last, r.id), '[]'::jsonb)
  into results from public.entry_participants p
  join public.event_entries en on en.id = p.entry_id and en.school_id = student.school_id
  join public.event_results r on r.entry_id = en.id and r.published_at is not null
  join public.event_rounds rd on rd.id = r.round_id and rd.competition_event_id = en.competition_event_id
  join public.competition_events e on e.id = rd.competition_event_id
  join public.event_definitions d on d.id = e.event_definition_id
  join public.competitions c on c.id = e.competition_id
  where p.student_id = student.id;

  select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'competition', c.name, 'name', d.name,
    'date', coalesce(e.scheduled_on, c.starts_on), 'group', e.age_group, 'division', e.division,
    'registered', registration.is_registered, 'open', registration.is_open,
    'full', e.max_participants is not null and
      (select count(*) from public.event_entries en where en.competition_event_id = e.id) >= e.max_participants)
    order by coalesce(e.scheduled_on, c.starts_on), c.name, d.name, e.id), '[]'::jsonb)
  into events from public.competitions c
  join public.competition_events e on e.competition_id = c.id
  join public.event_definitions d on d.id = e.event_definition_id
  left join public.student_enrolments se on se.student_id = student.id and se.school_id = student.school_id and se.school_year = c.school_year
  cross join lateral (select
    exists(select 1 from public.event_entries en join public.entry_participants p on p.entry_id = en.id
      where en.competition_event_id = e.id and en.school_id = student.school_id and p.student_id = student.id) as is_registered,
    c.status = 'registration' and coalesce(c.registration_opens_at <= now(), true)
      and coalesce(c.registration_closes_at > now(), true) and not e.is_team as is_open) registration
  where c.organiser_school_id = student.school_id and c.competition_type = 'intra_school'
    and coalesce(e.scheduled_on, c.starts_on) >= (now() at time zone 'Australia/Melbourne')::date
    and (registration.is_registered or (registration.is_open and student_portal_private.eligible(student, se, e, c)));

  return jsonb_build_object('profile', profile, 'results', results, 'events', events);
end;
$$;

create function student_portal_private.eligible(
  student public.students, enrolment public.student_enrolments,
  event public.competition_events, meet public.competitions
)
returns boolean language sql stable set search_path = '' as $$
  select enrolment.house_id is not null
    and (event.min_age is null or student_age.years >= event.min_age)
    and (event.max_age is null or student_age.years <= event.max_age)
    and (coalesce(event.age_group, '') !~* '^Under [0-9]+$' or student_age.years < substring(event.age_group from '[0-9]+')::integer)
    and (coalesce(event.age_group, '') !~* '^Year [0-9]+$' or regexp_replace(enrolment.year_level, '^Year ', '', 'i') = substring(event.age_group from '[0-9]+'))
    and (coalesce(event.age_group, '') <> 'Prep' or enrolment.year_level in ('Prep', 'Foundation', '0'))
    and case lower(coalesce(event.division, ''))
      when 'boys' then lower(coalesce(nullif(student.sporting_division, ''), student.gender, '')) in ('boys', 'boy', 'male', 'm')
      when 'girls' then lower(coalesce(nullif(student.sporting_division, ''), student.gender, '')) in ('girls', 'girl', 'female', 'f')
      else true end
  from (select extract(year from age(
    case when meet.age_cutoff_mode = 'custom_date' and meet.age_cutoff_date is not null
      then meet.age_cutoff_date else make_date(meet.school_year, 12, 31) end,
    student.date_of_birth)) as years) student_age;
$$;

revoke all on function public.student_portal_request(text, text),
  public.student_portal_verify(text, text, text),
  public.student_portal_data(text, text, uuid) from public, anon, authenticated;
grant execute on function public.student_portal_request(text, text),
  public.student_portal_verify(text, text, text),
  public.student_portal_data(text, text, uuid) to service_role;
