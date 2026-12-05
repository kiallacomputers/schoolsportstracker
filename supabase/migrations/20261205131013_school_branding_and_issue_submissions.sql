create policy school_logo_workspace_read on storage.objects
  for select to authenticated using (
    bucket_id = 'school-logos' and exists (
      select 1 from public.schools s where s.logo_path = storage.objects.name
    )
  );

create policy school_logo_platform_upload on storage.objects
  for insert to authenticated with check (
    bucket_id = 'school-logos' and public.is_platform_admin()
    and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(png|jpg)$'
  );

alter table public.management_issues
  add column school_id uuid references public.schools(id) on delete set null;

create index management_issues_school_id_idx on public.management_issues(school_id)
  where school_id is not null;

create schema if not exists sst_private;
revoke all on schema sst_private from public;
grant usage on schema sst_private to authenticated;

create function sst_private.submit_school_issue(
  p_school_id uuid, p_title text, p_description text, p_category text
) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := auth.uid();
begin
  if caller_id is null or not public.is_school_admin(p_school_id) then
    raise insufficient_privilege using message = 'School administrator access is required.';
  end if;
  if p_category is null or p_category not in ('fault', 'improvement')
    or coalesce(length(btrim(p_title)), 0) not between 3 and 120
    or coalesce(length(btrim(p_description)), 0) not between 10 and 4000 then
    raise invalid_parameter_value using message = 'Enter a valid issue title, description and category.';
  end if;

  insert into public.management_issues
    (school_id, title, description, category, status, priority, area,
     assigned_to, resolution, created_by, updated_by)
  values
    (p_school_id, btrim(p_title), btrim(p_description), p_category, 'new', 'medium',
     'School submission', '', '', caller_id, caller_id);
end;
$$;

revoke all on function sst_private.submit_school_issue(uuid, text, text, text) from public, anon;
grant execute on function sst_private.submit_school_issue(uuid, text, text, text) to authenticated;

create function public.submit_school_issue(
  p_school_id uuid, p_title text, p_description text, p_category text
) returns void
language sql
security invoker
set search_path = ''
as $$
  select sst_private.submit_school_issue(p_school_id, p_title, p_description, p_category);
$$;

revoke all on function public.submit_school_issue(uuid, text, text, text) from public, anon;
grant execute on function public.submit_school_issue(uuid, text, text, text) to authenticated;
