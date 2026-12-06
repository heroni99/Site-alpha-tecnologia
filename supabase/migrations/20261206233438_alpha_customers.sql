begin;

insert into alpha_private.permissions (code,label)
values ('customers.read','Consultar clientes'), ('customers.create','Cadastrar clientes');
insert into alpha_private.role_permissions (role_code,permission_code)
values ('attendant','customers.read'), ('attendant','customers.create');

create table alpha_private.customers (
  id uuid primary key default gen_random_uuid(),
  display_name text not null check (length(btrim(display_name)) between 2 and 120),
  whatsapp text not null check (whatsapp ~ '^[1-9][0-9]{9,14}$'),
  created_at timestamptz not null default now(),
  created_by uuid not null references alpha_private.staff(user_id),
  archived_at timestamptz
);
create unique index alpha_customer_identity on alpha_private.customers
  (whatsapp, lower(display_name)) where archived_at is null;
alter table alpha_private.customers enable row level security;
revoke all on alpha_private.customers from public, anon, authenticated;

create function alpha_private.customer_permission(permission text)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select alpha_private.has_permission('panel.access')
    and alpha_private.has_permission(permission)
    and (not exists (select 1 from alpha_private.current_staff() where owner)
         or coalesce(auth.jwt()->>'aal' = 'aal2', false));
$$;

create function alpha_private.find_customers(search_text text)
returns table (id uuid, display_name text, whatsapp text)
language plpgsql stable security definer set search_path = ''
as $$
declare
  needle text := lower(left(btrim(coalesce(search_text, '')), 120));
  digits text := regexp_replace(needle, '[^0-9]', '', 'g');
begin
  if not alpha_private.customer_permission('customers.read') then raise insufficient_privilege; end if;
  return query select c.id, c.display_name, c.whatsapp
    from alpha_private.customers c
    where c.archived_at is null
      and (strpos(lower(c.display_name), needle) > 0
           or (length(digits) >= 4 and strpos(c.whatsapp, digits) > 0))
    order by lower(c.display_name), c.id limit 50;
end $$;

create function alpha_private.create_customer(customer_name text, phone text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  digits text;
  customer_id uuid;
begin
  if not alpha_private.customer_permission('customers.create') then raise insufficient_privilege; end if;
  if length(phone) > 40 or phone !~ '^[+0-9(). -]+$' then raise invalid_parameter_value; end if;
  digits := regexp_replace(phone, '[^0-9]', '', 'g');
  if phone not like '+%' and length(digits) between 10 and 11 then digits := '55' || digits; end if;
  insert into alpha_private.customers (display_name, whatsapp, created_by)
    values (btrim(customer_name), digits, auth.uid())
    returning id into customer_id;
  return customer_id;
end $$;

create function public.alpha_find_customers(search_text text)
returns table (id uuid, display_name text, whatsapp text)
language sql stable set search_path = ''
as $$ select * from alpha_private.find_customers(search_text); $$;

create function public.alpha_create_customer(customer_name text, phone text)
returns uuid language sql set search_path = ''
as $$ select alpha_private.create_customer(customer_name, phone); $$;

revoke execute on function alpha_private.customer_permission(text), alpha_private.find_customers(text),
  alpha_private.create_customer(text,text), public.alpha_find_customers(text),
  public.alpha_create_customer(text,text) from public, anon, authenticated;
grant execute on function alpha_private.find_customers(text), alpha_private.create_customer(text,text),
  public.alpha_find_customers(text), public.alpha_create_customer(text,text) to authenticated;

commit;
