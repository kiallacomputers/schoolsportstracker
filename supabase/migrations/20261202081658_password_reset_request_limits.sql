create table public.password_reset_requests (
 email_hash text not null,
 requested_at timestamptz not null default now()
);
alter table public.password_reset_requests enable row level security;
revoke all on public.password_reset_requests from public, anon, authenticated;
create index password_reset_requests_time on public.password_reset_requests(requested_at);

create function public.reserve_password_reset(p_email text) returns boolean
language plpgsql security definer set search_path='' as $$
declare hashed text := encode(sha256(convert_to(lower(trim(p_email)), 'UTF8')), 'hex');
begin
 perform pg_advisory_xact_lock(hashtextextended('password reset requests',0));
 delete from public.password_reset_requests where requested_at <= now() - interval '1 hour';
 if (select count(*) from public.password_reset_requests) >= 40
 or exists(select 1 from public.password_reset_requests where email_hash=hashed and requested_at > now() - interval '5 minutes')
 then return false; end if;
 insert into public.password_reset_requests(email_hash) values(hashed);
 return true;
end;
$$;
revoke all on function public.reserve_password_reset(text) from public, anon, authenticated;
grant execute on function public.reserve_password_reset(text) to service_role;
