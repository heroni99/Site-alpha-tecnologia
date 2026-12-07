begin;
create table alpha_private.owner_access_policy (
 singleton boolean primary key default true check(singleton),
 require_mfa boolean not null default true
);
insert into alpha_private.owner_access_policy default values;
alter table alpha_private.owner_access_policy enable row level security;
revoke all on alpha_private.owner_access_policy from public,anon,authenticated;

create function alpha_private.owner_mfa_required() returns boolean
language plpgsql stable security definer set search_path=''
as $$
begin
 if not exists(select 1 from alpha_private.current_staff() where owner) then raise insufficient_privilege; end if;
 return coalesce((select require_mfa from alpha_private.owner_access_policy where singleton),true);
end $$;
create or replace function alpha_private.is_mfa_owner() returns boolean
language plpgsql stable security definer set search_path=''
as $$
begin
 if not exists(select 1 from alpha_private.current_staff() where owner) then return false; end if;
 return not alpha_private.owner_mfa_required() or coalesce(auth.jwt()->>'aal'='aal2',false);
end $$;
create function public.alpha_owner_mfa_required() returns boolean language sql stable set search_path=''
as $$ select alpha_private.owner_mfa_required(); $$;
revoke execute on function alpha_private.owner_mfa_required(),public.alpha_owner_mfa_required()
 from public,anon,authenticated;
grant execute on function alpha_private.owner_mfa_required(),public.alpha_owner_mfa_required() to authenticated;
commit;
