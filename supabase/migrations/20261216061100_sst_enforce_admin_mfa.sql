-- Apply only after the MFA enrolment page is deployed.
create or replace function sst_security.check_request() returns void
language plpgsql stable security definer set search_path='' as $$
declare
 path text := coalesce(current_setting('request.path', true),'');
 uid uuid := auth.uid();
begin
 if current_setting('role',true) <> 'authenticated' then return; end if;
 if uid is null then raise insufficient_privilege using message='Sign in required'; end if;
 if path='/rpc/sst_admin_mfa_required' then return; end if;
 if sst_security.admin_needs_mfa() then
   raise insufficient_privilege using message='Administrator MFA required';
 end if;
 if path like '/rpc/%' and path not in (
 '/rpc/is_platform_admin','/rpc/is_school_member','/rpc/is_school_admin','/rpc/has_school_permission',
 '/rpc/scorer_landing_school','/rpc/accept_platform_admin_invitation','/rpc/accept_school_admin_invitation',
 '/rpc/accept_school_staff_invitation','/rpc/staff_invitation_details','/rpc/submit_staff_request',
 '/rpc/submit_student_account_request','/rpc/staff_signup_school','/rpc/school_for_signup_email',
 '/rpc/public_student_competitions_for_email','/rpc/public_student_registration_competitions',
 '/rpc/my_available_student_events','/rpc/register_my_student_event','/rpc/withdraw_my_student_event',
 '/rpc/carnival_announcements','/rpc/carnival_board','/rpc/carnival_family_view','/rpc/family_student_progress')
 and not exists(select from public.platform_admins where user_id=uid)
 and not exists(select from public.school_memberships m join public.schools s on s.id=m.school_id
 where m.user_id=uid and m.role in ('teacher','school_admin') and s.deactivated_at is null)
 and not exists(select from public.competition_staff where user_id=uid) then
   raise insufficient_privilege using message='Active staff membership required';
 end if;
end $$;
revoke all on function sst_security.check_request() from public;
grant usage on schema sst_security to anon,service_role,authenticator;
grant execute on function sst_security.check_request() to anon,authenticated,service_role,authenticator;
do $$ begin
 if exists(select from pg_db_role_setting,unnest(setconfig) c where c like 'pgrst.db_pre_request=%' and c<>'pgrst.db_pre_request=sst_security.check_request') then
 raise exception 'Existing request hook must be preserved'; end if;
end $$;
alter role authenticator set pgrst.db_pre_request='sst_security.check_request';
create policy sst_admin_mfa_storage on storage.objects as restrictive for all to authenticated
 using ((select not sst_security.admin_needs_mfa()))
 with check ((select not sst_security.admin_needs_mfa()));
notify pgrst,'reload config';
