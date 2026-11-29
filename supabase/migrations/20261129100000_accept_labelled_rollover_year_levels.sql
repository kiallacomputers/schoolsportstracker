CREATE OR REPLACE FUNCTION public.school_rollover_students(p_school uuid, p_from_year integer)
 RETURNS TABLE(promoted_count integer, graduated_count integer, skipped_count integer, to_year integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_promoted integer := 0;
  v_graduated integer := 0;
  v_skipped integer := 0;
  v_to integer := p_from_year + 1;
begin
  if auth.uid() is null or not (public.is_school_admin(p_school) or public.is_platform_admin()) then
    raise exception 'Only a School Administrator or SuperAdmin can roll over students';
  end if;
  if p_from_year is null or p_from_year < 2000 or p_from_year >= 2200 then
    raise exception 'Invalid source school year';
  end if;
  -- Serialize rollovers for a school, including retries from multiple browser tabs.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(p_school::text), 1844);
  if exists (select 1 from public.student_enrolments se where se.school_id = p_school and se.school_year = v_to) then
    raise exception 'School year % already has student enrolments. Rollover cancelled to avoid overwriting data.', v_to;
  end if;
  if not exists (select 1 from public.student_enrolments se join public.students s on s.id=se.student_id and s.school_id=p_school
                 where se.school_id=p_school and se.school_year=p_from_year and s.is_active
                   and pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(se.year_level,'')), '^Year[[:space:]]+', '', 'i') ~ '^(7|8|9|10|11|12)$') then
    raise exception 'No active Year 7 to 12 students found for school year %', p_from_year;
  end if;
  -- Promote only active students in Years 7-11, preserving house assignment.
  insert into public.student_enrolments (student_id, school_id, school_year, year_level, house_id)
  select se.student_id, p_school, v_to, (pg_catalog.regexp_replace(pg_catalog.btrim(se.year_level), '^Year[[:space:]]+', '', 'i')::integer + 1)::text, se.house_id
  from public.student_enrolments se
  join public.students s on s.id=se.student_id and s.school_id=p_school and s.is_active
  where se.school_id=p_school and se.school_year=p_from_year
    and pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(se.year_level,'')), '^Year[[:space:]]+', '', 'i') ~ '^(7|8|9|10|11)$';
  get diagnostics v_promoted = row_count;
  -- Disable graduating Year 12 students; leave all historical enrolments untouched.
  update public.students s set is_active=false
  from public.student_enrolments se
  where se.student_id=s.id and se.school_id=p_school and s.school_id=p_school
    and se.school_year=p_from_year and s.is_active
    and pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(se.year_level,'')), '^Year[[:space:]]+', '', 'i') = '12';
  get diagnostics v_graduated = row_count;
  select count(*)::integer into v_skipped
  from public.student_enrolments se
  join public.students s on s.id=se.student_id and s.school_id=p_school
  where se.school_id=p_school and se.school_year=p_from_year
    and (not s.is_active and pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(se.year_level,'')), '^Year[[:space:]]+', '', 'i') <> '12'
      or pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(se.year_level,'')), '^Year[[:space:]]+', '', 'i') !~ '^(7|8|9|10|11|12)$');
  return query select v_promoted, v_graduated, v_skipped, v_to;
end;
$function$;
