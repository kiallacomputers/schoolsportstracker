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

create policy school_admin_issue_submission on public.management_issues
  for insert to authenticated with check (
    school_id is not null and public.is_school_admin(school_id)
    and created_by = (select auth.uid()) and updated_by = (select auth.uid())
    and status = 'new' and priority = 'medium' and category in ('fault', 'improvement')
    and area = 'School submission' and coalesce(assigned_to, '') = ''
    and coalesce(resolution, '') = '' and resolved_at is null
    and length(btrim(title)) between 3 and 120
    and length(btrim(description)) between 10 and 4000
  );
