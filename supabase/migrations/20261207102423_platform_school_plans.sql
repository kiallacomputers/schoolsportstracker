create table sst_private.school_plan_assignments (
  school_id uuid primary key references public.schools on delete cascade,
  plan text not null check (plan in ('core','plus','district')),
  complimentary boolean not null default false,
  expires_on date,
  updated_at timestamptz not null default now(),
  updated_by uuid
);

create table sst_private.school_plan_changes (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools on delete cascade,
  old_assignment jsonb,
  new_assignment jsonb not null,
  changed_by uuid,
  changed_at timestamptz not null default now()
);

create index school_plan_changes_history on sst_private.school_plan_changes(school_id,changed_at desc,id);
alter table sst_private.school_plan_assignments enable row level security;
alter table sst_private.school_plan_changes enable row level security;
revoke all on sst_private.school_plan_assignments,sst_private.school_plan_changes from public,anon,authenticated;

create function public.platform_school_plans(p_school uuid default null,p_plan text default null,
  p_complimentary boolean default false,p_expires_on date default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare previous sst_private.school_plan_assignments; updated sst_private.school_plan_assignments;
declare today date:=(now() at time zone 'Australia/Sydney')::date;
begin
  if auth.uid() is null or public.is_platform_admin() is not true then
    raise insufficient_privilege using message='Platform Administrator access is required.';
  end if;
  if p_plan is not null then
    if p_school is null or p_plan not in ('core','plus','district') or p_complimentary is null
       or p_expires_on<today then
      raise invalid_parameter_value using message='Select a school and plan, and use a current or future expiry date.';
    end if;
    perform 1 from public.schools where id=p_school and deactivated_at is null for update;
    if not found then
      raise invalid_parameter_value using message='Select an active school.';
    end if;
    select * into previous from sst_private.school_plan_assignments where school_id=p_school;
    if not found or (previous.plan,previous.complimentary,previous.expires_on)
        is distinct from (p_plan,p_complimentary,p_expires_on) then
      insert into sst_private.school_plan_assignments(school_id,plan,complimentary,expires_on,updated_by)
      values(p_school,p_plan,p_complimentary,p_expires_on,auth.uid())
      on conflict(school_id) do update set plan=excluded.plan,complimentary=excluded.complimentary,
        expires_on=excluded.expires_on,updated_at=now(),updated_by=excluded.updated_by
      returning * into updated;
      insert into sst_private.school_plan_changes(school_id,old_assignment,new_assignment,changed_by)
      values(p_school,case when previous.school_id is not null then to_jsonb(previous) end,to_jsonb(updated),auth.uid());
    end if;
  end if;

  return (select coalesce(jsonb_agg(jsonb_build_object(
    'school_id',s.id,'name',s.name,'code',s.code,'active',s.deactivated_at is null,
    'plan',coalesce(a.plan,'core'),'complimentary',coalesce(a.complimentary,false),
    'expires_on',a.expires_on,'updated_at',a.updated_at,
    'effective_plan',case when a.expires_on<today then 'core' else coalesce(a.plan,'core') end,
    'expired',coalesce(a.expires_on<today,false)
  ) order by s.name,s.id),'[]'::jsonb)
  from public.schools s left join sst_private.school_plan_assignments a on a.school_id=s.id
  where p_school is null or s.id=p_school);
end $$;
revoke all on function public.platform_school_plans(uuid,text,boolean,date) from public,anon,authenticated;
grant execute on function public.platform_school_plans(uuid,text,boolean,date) to authenticated;
