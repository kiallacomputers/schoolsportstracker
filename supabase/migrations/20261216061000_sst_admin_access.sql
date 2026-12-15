-- Preserve the four share-code readers and public signup lookups.
do $$
declare fn record;
begin
 for fn in select oid::regprocedure as sig, prorettype in ('trigger'::regtype,'event_trigger'::regtype) as internal
 from pg_proc where pronamespace='public'::regnamespace and prosecdef and prokind='f'
 and (has_function_privilege('anon',oid,'execute') or has_function_privilege('authenticated',oid,'execute'))
 and proname not in ('carnival_announcements','carnival_board','carnival_family_view','family_student_progress',
 'school_for_signup_email','staff_signup_school','public_student_competitions_for_email','public_student_registration_competitions')
 loop
  if has_function_privilege('authenticated',fn.sig,'execute') and not fn.internal then
   execute format('grant execute on function %s to authenticated',fn.sig);
  end if;
  if has_function_privilege('service_role',fn.sig,'execute') then
   execute format('grant execute on function %s to service_role',fn.sig);
  end if;
  execute format('revoke execute on function %s from public,anon',fn.sig);
  if fn.internal then execute format('revoke execute on function %s from authenticated',fn.sig); end if;
 end loop;
end $$;

create schema if not exists sst_security;
revoke all on schema sst_security from public,anon;
grant usage on schema sst_security to authenticated;
create or replace function sst_security.admin_needs_mfa() returns boolean
language sql stable security definer set search_path='' as $$
 select coalesce(auth.jwt()->>'aal','') <> 'aal2' and (
 exists(select from public.platform_admins where user_id=auth.uid()) or
 exists(select from public.school_memberships where user_id=auth.uid() and role='school_admin'))
$$;
revoke all on function sst_security.admin_needs_mfa() from public,anon;
grant execute on function sst_security.admin_needs_mfa() to authenticated;

create or replace function public.sst_admin_mfa_required() returns boolean
language sql stable security invoker set search_path='' as $$
 select sst_security.admin_needs_mfa()
$$;
revoke all on function public.sst_admin_mfa_required() from public,anon;
grant execute on function public.sst_admin_mfa_required() to authenticated;
notify pgrst,'reload schema';
