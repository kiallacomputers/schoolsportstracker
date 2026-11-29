create function public.import_school_students(p_school_id uuid, p_school_year integer, p_rows jsonb)
returns integer
language plpgsql
security invoker
set search_path = ''
as $$
declare
  item jsonb;
  student_id uuid;
  house_id uuid;
  imported_number text;
  line_number integer := 0;
begin
  if not coalesce(public.has_school_permission(p_school_id, 'students.create'), false) then
    raise exception 'Student creation permission is required' using errcode = '42501';
  end if;
  if p_school_year is null or p_school_year not between 2000 and 2100
     or jsonb_typeof(p_rows) is distinct from 'array' then
    raise exception 'Select a valid school year and CSV file';
  end if;
  if jsonb_array_length(p_rows) not between 1 and 2000 then
    raise exception 'Import between 1 and 2,000 students at a time';
  end if;

  for item in select value from jsonb_array_elements(p_rows) order by value->>'student_number'
  loop
    line_number := coalesce((item->>'line')::integer, 0);
    imported_number := nullif(btrim(item->>'student_number'), '');
    if imported_number is null or nullif(btrim(item->>'given_name'), '') is null
       or nullif(btrim(item->>'family_name'), '') is null or nullif(btrim(item->>'year_level'), '') is null then
      raise exception 'Line %: student number, names and year level are required', line_number;
    end if;

    house_id := null;
    if nullif(btrim(item->>'house'), '') is not null then
      select h.id into house_id from public.school_houses h
      where h.school_id = p_school_id and lower(h.name) = lower(btrim(item->>'house'));
      if house_id is null then
        raise exception 'Line %: house does not match a school house', line_number;
      end if;
    end if;

    insert into public.students(school_id, student_number, given_name, family_name, date_of_birth, email, gender, sporting_division)
    values (p_school_id, imported_number, btrim(item->>'given_name'), btrim(item->>'family_name'),
      nullif(btrim(item->>'date_of_birth'), '')::date, nullif(btrim(item->>'email'), ''),
      nullif(btrim(item->>'gender'), ''), nullif(btrim(item->>'sporting_division'), ''))
    on conflict (school_id, student_number) do nothing
    returning id into student_id;
    if student_id is null then
      raise exception 'Line %: student number already exists in this school', line_number;
    end if;

    insert into public.student_enrolments(school_id, student_id, school_year, year_level, house_id)
    values (p_school_id, student_id, p_school_year, btrim(item->>'year_level'), house_id);
  end loop;
  return jsonb_array_length(p_rows);
exception
  when invalid_datetime_format or datetime_field_overflow then
    raise exception 'Line %: invalid date of birth', line_number;
end;
$$;

revoke all on function public.import_school_students(uuid, integer, jsonb) from public, anon;
grant execute on function public.import_school_students(uuid, integer, jsonb) to authenticated;
