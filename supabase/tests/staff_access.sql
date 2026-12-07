-- Run against the migrated test database as postgres. All fixtures roll back.
begin;
-- Exercise the secure default and restore the temporary homologation policy on rollback.
update alpha_private.owner_access_policy set require_mfa=true;

insert into auth.users (id, email) values
  ('10000000-0000-4000-8000-000000000001', 'owner@example.invalid'),
  ('10000000-0000-4000-8000-000000000002', 'staff@example.invalid'),
  ('10000000-0000-4000-8000-000000000003', 'visitor@example.invalid');

insert into auth.sessions (id, user_id) values
  ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001'),
  ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000002'),
  ('20000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000003');

insert into alpha_private.staff (user_id, display_name, active, owner) values
  ('10000000-0000-4000-8000-000000000001', 'Owner', true, true),
  ('10000000-0000-4000-8000-000000000002', 'Staff', true, false);

set local role anon;
do $$
begin
  perform public.alpha_current_staff();
  raise exception 'Anonymous RPC unexpectedly executed';
exception when insufficient_privilege then null;
end $$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000003","session_id":"20000000-0000-4000-8000-000000000003"}';
do $$
begin
  if exists (select 1 from public.alpha_current_staff()) then
    raise exception 'A user without a staff profile gained access';
  end if;
end $$;

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000001","session_id":"20000000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$
begin
  if not exists (select 1 from public.alpha_current_staff() where owner)
    or not exists (
      select 1 from jsonb_array_elements(public.alpha_staff_directory()->'staff') employee
      where employee->>'id' = '10000000-0000-4000-8000-000000000002'
    ) then
    raise exception 'Owner access failed';
  end if;
  begin
    perform public.alpha_update_staff_access(auth.uid(), 0, false, '{}', '{}');
    raise exception 'Owner accounts can be changed through RPC';
  exception when sqlstate 'PT409' then null;
  end;
  perform public.alpha_update_staff_access(
    '10000000-0000-4000-8000-000000000002', 0, true, array['attendant', 'technician'], '{}'
  );
  begin
    perform public.alpha_update_staff_access(
      '10000000-0000-4000-8000-000000000002', 0, false, '{}', '{}'
    );
    raise exception 'Stale revision accepted';
  exception when sqlstate 'PT409' then null;
  end;
end $$;

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000002","session_id":"20000000-0000-4000-8000-000000000002"}';
do $$
begin
  if not exists (select 1 from public.alpha_current_staff() where not owner)
    or alpha_private.has_permission('finance.read') then
    raise exception 'Role access or default denial failed';
  end if;
  begin
    perform public.alpha_staff_directory();
    raise exception 'Staff accessed the owner directory';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.alpha_update_staff_access(auth.uid(), 1, true, '{}', '{"panel.access":true}');
    raise exception 'Staff changed access settings';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from alpha_private.staff_access_audit;
    raise exception 'Staff read the audit table';
  exception when insufficient_privilege then null;
  end;
end $$;

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000001","session_id":"20000000-0000-4000-8000-000000000001","aal":"aal2"}';
select public.alpha_update_staff_access(
  '10000000-0000-4000-8000-000000000002', 1, true, array['attendant', 'technician'], '{"panel.access":false}'
);

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000002","session_id":"20000000-0000-4000-8000-000000000002"}';
do $$
begin
  if exists (select 1 from public.alpha_current_staff()) then
    raise exception 'Individual denial did not override role grants';
  end if;
end $$;

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000001","session_id":"20000000-0000-4000-8000-000000000001","aal":"aal2"}';
select public.alpha_update_staff_access(
  '10000000-0000-4000-8000-000000000002', 2, false, '{}', '{"panel.access":true}'
);
select public.alpha_update_staff_access(
  '10000000-0000-4000-8000-000000000002', 3, true, '{}', '{"panel.access":true}'
);

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000002","session_id":"20000000-0000-4000-8000-000000000002"}';
do $$
begin
  if exists (select 1 from public.alpha_current_staff()) then
    raise exception 'Revoked session regained access after reactivation';
  end if;
end $$;

reset role;
insert into auth.sessions (id, user_id) values
  ('20000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000002');
set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000002","session_id":"20000000-0000-4000-8000-000000000004"}';
do $$
begin
  if not exists (select 1 from public.alpha_current_staff() where not owner) then
    raise exception 'Individual allow or new session failed';
  end if;
end $$;

reset role;
do $$
begin
  if (select count(*) from alpha_private.staff_access_audit where subject_id = '10000000-0000-4000-8000-000000000002') <> 4 then
    raise exception 'Access mutations were not audited';
  end if;
end $$;

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000001","session_id":"20000000-0000-4000-8000-000000000001","aal":"aal1"}';
do $$
begin
  perform public.alpha_staff_directory();
  raise exception 'An owner without MFA accessed the staff directory';
exception when insufficient_privilege then null;
end $$;

set local role service_role;
do $$
begin
  for attempt in 1..8 loop
    if not public.alpha_take_auth_attempt('login_account', repeat('a', 64)) then
      raise exception 'Rate limit rejected an allowed attempt';
    end if;
  end loop;
  if public.alpha_take_auth_attempt('login_account', repeat('a', 64)) then
    raise exception 'Rate limit allowed a ninth attempt';
  end if;
end $$;

set local role authenticated;
do $$
begin
  perform public.alpha_take_auth_attempt('login_account', repeat('a', 64));
  raise exception 'An authenticated user was allowed to write rate counters';
exception when insufficient_privilege then null;
end $$;
rollback;
