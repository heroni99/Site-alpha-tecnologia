begin;

alter table alpha_private.staff_access_audit
  add column action text not null default 'access_updated';

create table alpha_private.rate_limits (
  operation text not null,
  fingerprint text not null,
  window_started timestamptz not null,
  attempts integer not null,
  primary key (operation, fingerprint)
);
alter table alpha_private.rate_limits enable row level security;
revoke all on alpha_private.rate_limits from public, anon, authenticated;

create function public.alpha_take_auth_attempt(operation text, fingerprint text)
returns boolean
language plpgsql security invoker set search_path = ''
as $$
declare
  attempts_now integer;
  window_size interval := interval '15 minutes';
begin
  if operation is null or operation not in ('login_ip', 'login_account', 'recovery', 'invite', 'password')
    or fingerprint is null or fingerprint !~ '^[a-f0-9]{64}$' then
    raise invalid_parameter_value;
  end if;
  insert into alpha_private.rate_limits as r
    values (operation, fingerprint, now(), 1)
    on conflict on constraint rate_limits_pkey do update
    set attempts = case when r.window_started <= now() - window_size then 1 else least(r.attempts + 1, 100) end,
      window_started = case when r.window_started <= now() - window_size then now() else r.window_started end
    returning attempts into attempts_now;
  return attempts_now <= case operation when 'login_ip' then 30 when 'invite' then 15 else 8 end;
end $$;
revoke execute on function public.alpha_take_auth_attempt(text, text) from public, anon, authenticated;
grant usage on schema alpha_private to service_role;
grant select, insert, update on alpha_private.rate_limits to service_role;
grant execute on function public.alpha_take_auth_attempt(text, text) to service_role;

create function alpha_private.is_mfa_owner()
returns boolean
language sql stable security invoker set search_path = ''
as $$
  select coalesce((select auth.jwt()->>'aal') = 'aal2', false)
    and exists (select 1 from alpha_private.current_staff() where owner);
$$;

alter function alpha_private.staff_directory() rename to staff_directory_unchecked;
alter function alpha_private.update_staff_access(uuid, integer, boolean, text[], jsonb)
  rename to update_staff_access_unchecked;
revoke execute on function alpha_private.staff_directory_unchecked(),
  alpha_private.update_staff_access_unchecked(uuid, integer, boolean, text[], jsonb) from authenticated;

create function alpha_private.staff_directory()
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
  return alpha_private.staff_directory_unchecked();
end $$;

create function alpha_private.update_staff_access(
  subject uuid, expected_revision integer, enabled boolean, assigned_roles text[], overrides jsonb
)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
  perform alpha_private.update_staff_access_unchecked(subject, expected_revision, enabled, assigned_roles, overrides);
end $$;

create function alpha_private.register_invited_staff(email_address text, full_name text)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  invited_id uuid;
begin
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
  select id into strict invited_id from auth.users
    where email = lower(email_address) and invited_at is not null and not is_sso_user;
  insert into alpha_private.staff (user_id, display_name)
    values (invited_id, btrim(full_name)) on conflict (user_id) do nothing;
  if found then
    insert into alpha_private.staff_access_audit (actor_id, subject_id, before_access, after_access, action)
      values (auth.uid(), invited_id, '{}'::jsonb, alpha_private.staff_access(invited_id), 'registered');
  elsif exists (select 1 from alpha_private.staff where user_id = invited_id and owner) then
    raise insufficient_privilege;
  end if;
  return invited_id;
end $$;

create function alpha_private.revoke_staff_sessions(subject uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
  perform 1 from alpha_private.staff where user_id = subject and not owner for update;
  if not found then raise insufficient_privilege; end if;
  delete from auth.sessions where user_id = subject;
  insert into alpha_private.staff_access_audit (actor_id, subject_id, before_access, after_access, action)
    values (auth.uid(), subject, '{}'::jsonb, '{}'::jsonb, 'sessions_revoked');
end $$;

create function alpha_private.staff_history()
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
  return coalesce((select jsonb_agg(to_jsonb(event) order by event.id desc) from (
    select a.id, a.action, a.recorded_at, actor.display_name as actor, subject.display_name as subject,
      a.before_access, a.after_access
    from alpha_private.staff_access_audit a
    join alpha_private.staff actor on actor.user_id = a.actor_id
    join alpha_private.staff subject on subject.user_id = a.subject_id
    order by a.id desc limit 100
  ) event), '[]'::jsonb);
end $$;

create or replace function public.alpha_staff_directory()
returns jsonb language sql stable set search_path = ''
as $$ select alpha_private.staff_directory(); $$;

create or replace function public.alpha_update_staff_access(
  subject uuid, expected_revision integer, enabled boolean, assigned_roles text[], overrides jsonb
)
returns void language sql set search_path = ''
as $$ select alpha_private.update_staff_access(subject, expected_revision, enabled, assigned_roles, overrides); $$;

create function public.alpha_register_invited_staff(email_address text, full_name text)
returns uuid language sql set search_path = ''
as $$ select alpha_private.register_invited_staff(email_address, full_name); $$;

create function public.alpha_revoke_staff_sessions(subject uuid)
returns void language sql set search_path = ''
as $$ select alpha_private.revoke_staff_sessions(subject); $$;

create function public.alpha_staff_history()
returns jsonb language sql stable set search_path = ''
as $$ select alpha_private.staff_history(); $$;

revoke execute on function alpha_private.is_mfa_owner(), alpha_private.staff_directory(),
  alpha_private.update_staff_access(uuid, integer, boolean, text[], jsonb),
  alpha_private.register_invited_staff(text, text), alpha_private.revoke_staff_sessions(uuid),
  alpha_private.staff_history(), public.alpha_register_invited_staff(text, text),
  public.alpha_revoke_staff_sessions(uuid), public.alpha_staff_history() from public, anon, authenticated;
grant execute on function alpha_private.staff_directory(),
  alpha_private.update_staff_access(uuid, integer, boolean, text[], jsonb),
  alpha_private.register_invited_staff(text, text), alpha_private.revoke_staff_sessions(uuid),
  alpha_private.staff_history(), public.alpha_register_invited_staff(text, text),
  public.alpha_revoke_staff_sessions(uuid), public.alpha_staff_history() to authenticated;

commit;
