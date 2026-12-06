begin;

create schema alpha_private;
revoke all on schema alpha_private from public, anon, authenticated;
grant usage on schema alpha_private to authenticated;

create table alpha_private.staff (
  user_id uuid primary key references auth.users(id) on delete restrict,
  display_name text not null check (length(btrim(display_name)) between 1 and 120),
  active boolean not null default false,
  owner boolean not null default false,
  revision integer not null default 0
);

create table alpha_private.permissions (
  code text primary key,
  label text not null
);

create table alpha_private.roles (
  code text primary key,
  label text not null
);

create table alpha_private.role_permissions (
  role_code text references alpha_private.roles,
  permission_code text references alpha_private.permissions,
  primary key (role_code, permission_code)
);

create table alpha_private.staff_roles (
  user_id uuid references alpha_private.staff,
  role_code text references alpha_private.roles,
  primary key (user_id, role_code)
);

create table alpha_private.staff_permissions (
  user_id uuid references alpha_private.staff,
  permission_code text references alpha_private.permissions,
  allowed boolean not null,
  primary key (user_id, permission_code)
);

create table alpha_private.staff_access_audit (
  id bigint generated always as identity primary key,
  actor_id uuid not null references alpha_private.staff,
  subject_id uuid not null references alpha_private.staff,
  before_access jsonb not null,
  after_access jsonb not null,
  recorded_at timestamptz not null default now()
);

alter table alpha_private.staff enable row level security;
alter table alpha_private.permissions enable row level security;
alter table alpha_private.roles enable row level security;
alter table alpha_private.role_permissions enable row level security;
alter table alpha_private.staff_roles enable row level security;
alter table alpha_private.staff_permissions enable row level security;
alter table alpha_private.staff_access_audit enable row level security;
revoke all on all tables in schema alpha_private from public, anon, authenticated;

insert into alpha_private.roles values ('attendant', 'Atendente'), ('technician', 'Técnico');
insert into alpha_private.permissions values ('panel.access', 'Acessar o painel interno');

insert into alpha_private.role_permissions
select code, 'panel.access' from alpha_private.roles;

-- Used by server checks and future RLS policies. Individual denial takes precedence.
create function alpha_private.has_permission(requested text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from alpha_private.staff s
    join alpha_private.permissions p on p.code = requested
    where s.user_id = (select auth.uid()) and s.active
      and exists (
        select 1 from auth.sessions session
        where session.user_id = s.user_id
          and session.id = (select nullif(auth.jwt()->>'session_id', '')::uuid)
          and (session.not_after is null or session.not_after > now())
      )
      and (
        s.owner or coalesce(
          (select sp.allowed from alpha_private.staff_permissions sp
           where sp.user_id = s.user_id and sp.permission_code = p.code),
          exists (
            select 1 from alpha_private.staff_roles sr
            join alpha_private.role_permissions rp using (role_code)
            where sr.user_id = s.user_id and rp.permission_code = p.code
          )
        )
      )
  );
$$;

create function alpha_private.current_staff()
returns table (display_name text, owner boolean)
language sql stable security definer set search_path = ''
as $$
  select s.display_name, s.owner from alpha_private.staff s
  where s.user_id = (select auth.uid())
    and (select alpha_private.has_permission('panel.access'));
$$;

create function alpha_private.staff_access(subject uuid)
returns jsonb
language sql stable set search_path = ''
as $$
  select jsonb_build_object(
    'active', s.active,
    'roles', coalesce((select jsonb_agg(role_code order by role_code)
      from alpha_private.staff_roles where user_id = s.user_id), '[]'::jsonb),
    'permissions', coalesce((select jsonb_object_agg(permission_code, allowed)
      from alpha_private.staff_permissions where user_id = s.user_id), '{}'::jsonb)
  )
  from alpha_private.staff s where s.user_id = subject;
$$;

create function alpha_private.staff_directory()
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not exists (select 1 from alpha_private.current_staff() where owner) then
    raise insufficient_privilege;
  end if;
  return jsonb_build_object(
    'staff', coalesce((
      select jsonb_agg(
        jsonb_build_object('id', s.user_id, 'name', s.display_name, 'revision', s.revision)
        || alpha_private.staff_access(s.user_id) order by s.display_name, s.user_id
      )
      from alpha_private.staff s where not s.owner
    ), '[]'::jsonb),
    'roles', (select jsonb_agg(to_jsonb(r) order by r.label) from alpha_private.roles r),
    'permissions', (select jsonb_agg(to_jsonb(p) order by p.label) from alpha_private.permissions p)
  );
end;
$$;

create function alpha_private.update_staff_access(
  subject uuid, expected_revision integer, enabled boolean, assigned_roles text[], overrides jsonb
)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  previous jsonb;
  updated jsonb;
begin
  if not exists (select 1 from alpha_private.current_staff() where owner) then
    raise insufficient_privilege;
  end if;

  if enabled is null or assigned_roles is null or overrides is null
    or jsonb_typeof(overrides) <> 'object' then
    raise invalid_parameter_value;
  end if;

  if exists (
    select 1 from jsonb_each(overrides) item
    left join alpha_private.permissions p on p.code = item.key
    where p.code is null or jsonb_typeof(item.value) <> 'boolean'
  ) then
    raise invalid_parameter_value;
  end if;

  perform 1 from alpha_private.staff
  where user_id = subject and not owner and revision = expected_revision
  for update;
  if not found then
    raise sqlstate 'PT409' using message = 'Staff access changed or unavailable';
  end if;

  previous := alpha_private.staff_access(subject);
  update alpha_private.staff set active = enabled, revision = revision + 1 where user_id = subject;
  delete from alpha_private.staff_roles where user_id = subject;
  insert into alpha_private.staff_roles
    select distinct subject, role_code from unnest(assigned_roles) as role_code;
  delete from alpha_private.staff_permissions where user_id = subject;
  insert into alpha_private.staff_permissions
    select subject, key, value::boolean from jsonb_each(overrides);
  updated := alpha_private.staff_access(subject);

  if previous is distinct from updated then
    insert into alpha_private.staff_access_audit (actor_id, subject_id, before_access, after_access)
      values ((select auth.uid()), subject, previous, updated);
  end if;

  -- A disabled account must sign in again even after a later reactivation.
  if not enabled then
    delete from auth.sessions where user_id = subject;
  end if;
end;
$$;

-- The Data API exposes only these SECURITY INVOKER functions.
create function public.alpha_current_staff()
returns table (display_name text, owner boolean)
language sql stable set search_path = ''
as $$ select * from alpha_private.current_staff(); $$;

create function public.alpha_staff_directory()
returns jsonb
language sql stable set search_path = ''
as $$ select alpha_private.staff_directory(); $$;

create function public.alpha_update_staff_access(
  subject uuid, expected_revision integer, enabled boolean, assigned_roles text[], overrides jsonb
)
returns void
language sql set search_path = ''
as $$
  select alpha_private.update_staff_access(subject, expected_revision, enabled, assigned_roles, overrides);
$$;

revoke execute on all functions in schema alpha_private from public, anon, authenticated;
revoke execute on function public.alpha_current_staff(), public.alpha_staff_directory(),
  public.alpha_update_staff_access(uuid, integer, boolean, text[], jsonb) from public, anon, authenticated;

grant execute on function alpha_private.has_permission(text), alpha_private.current_staff(),
  alpha_private.staff_directory(), alpha_private.update_staff_access(uuid, integer, boolean, text[], jsonb),
  public.alpha_current_staff(), public.alpha_staff_directory(),
  public.alpha_update_staff_access(uuid, integer, boolean, text[], jsonb) to authenticated;

commit;
