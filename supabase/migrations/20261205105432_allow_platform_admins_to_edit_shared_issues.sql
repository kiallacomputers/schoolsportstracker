alter policy v3_management_issues_update on public.management_issues
  using (public.is_platform_admin())
  with check (public.is_platform_admin() and updated_by = auth.uid());
