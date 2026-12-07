begin;
create or replace function public.alpha_take_auth_attempt(operation text, fingerprint text)
returns boolean
language plpgsql security invoker set search_path = ''
as $$
declare
  attempts_now integer;
  window_size interval := interval '15 minutes';
begin
  if operation is null or operation not in ('login_ip', 'login_account', 'recovery', 'invite', 'password', 'tracking', 'tracking_code', 'tracking_decision')
    or fingerprint is null or fingerprint !~ '^[a-f0-9]{64}$' then
    raise invalid_parameter_value;
  end if;
  insert into alpha_private.rate_limits as r
    values (operation, fingerprint, now(), 1)
    on conflict on constraint rate_limits_pkey do update
    set attempts = case when r.window_started <= now() - window_size then 1 else least(r.attempts + 1, 100) end,
      window_started = case when r.window_started <= now() - window_size then now() else r.window_started end
    returning attempts into attempts_now;
  return attempts_now <= case operation when 'login_ip' then 30 when 'tracking' then 30 when 'tracking_decision' then 20 when 'invite' then 15 else 8 end;
end $$;
commit;
