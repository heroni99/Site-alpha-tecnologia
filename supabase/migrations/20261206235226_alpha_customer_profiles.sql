begin;
insert into alpha_private.permissions values ('customers.edit','Editar cadastro de clientes'),('customers.archive','Arquivar clientes');
insert into alpha_private.role_permissions values ('attendant','customers.edit');
alter table alpha_private.customers
 add column profile jsonb not null default '{}',
 add column revision integer not null default 0;
create table alpha_private.customer_audit (
 id bigint generated always as identity primary key,
 customer_id uuid not null references alpha_private.customers,
 actor uuid not null references alpha_private.staff,
 action text not null,
 changed_fields text[] not null,
 occurred_at timestamptz not null default now()
);
alter table alpha_private.customer_audit enable row level security;
revoke all on alpha_private.customer_audit from public,anon,authenticated;

create function alpha_private.customer_profile(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare c alpha_private.customers%rowtype;
begin
 if not alpha_private.customer_permission('customers.read') then raise insufficient_privilege; end if;
 select * into c from alpha_private.customers where id=target;
 if not found then return null; end if;
 return jsonb_build_object('name',c.display_name,'whatsapp',c.whatsapp,'revision',c.revision,
  'fields',c.profile,'archived',c.archived_at is not null,
  'can_edit',alpha_private.customer_permission('customers.edit') and c.archived_at is null,
  'can_archive',alpha_private.customer_permission('customers.archive') and c.archived_at is null,
  'device_count',(select count(*) from alpha_private.devices where customer_id=target),
  'order_count',(select count(*) from alpha_private.service_orders o where o.customer_id=target and alpha_private.can_read_order(o.technician_id)),
  'orders',(select coalesce(jsonb_agg(to_jsonb(s) order by s.received_at desc),'[]') from (
    select o.id,o.number,o.received_at from alpha_private.service_orders o where o.customer_id=target
    and alpha_private.can_read_order(o.technician_id) order by o.received_at desc limit 20
  ) s)
 );
end $$;

create function alpha_private.update_customer(target uuid,expected integer,action text,customer_name text,phone text,fields jsonb)
returns void language plpgsql security definer set search_path=''
as $$
declare c alpha_private.customers%rowtype; digits text; changed text[];
begin
 if not alpha_private.customer_permission('customers.read') then raise insufficient_privilege; end if;
 select * into c from alpha_private.customers where id=target for update;
 if not found or c.archived_at is not null then raise no_data_found; end if;
 if c.revision is distinct from expected then raise sqlstate 'PT409'; end if;
 if action='archive' then
  if not alpha_private.customer_permission('customers.archive') then raise insufficient_privilege; end if;
  if exists(select 1 from alpha_private.service_orders where customer_id=target
   and status not in ('delivered','cancelled','unrepairable','declined')) then
   raise sqlstate 'PT409' using message='Customer has open orders';
  end if;
  update alpha_private.customers set archived_at=now(),revision=revision+1 where id=target;
  changed:=array['archived_at'];
 elsif action='edit' then
  if not alpha_private.customer_permission('customers.edit') then raise insufficient_privilege; end if;
  if phone is null or length(phone)>40 or phone !~ '^[+0-9(). -]+$' or jsonb_typeof(fields) is distinct from 'object' then
   raise invalid_parameter_value;
  end if;
  digits:=regexp_replace(phone,'[^0-9]','','g');
  if phone not like '+%' and length(digits) between 10 and 11 then digits:='55'||digits; end if;
  if exists(select 1 from jsonb_each(fields) a
   where a.key not in ('type','cpf','cnpj','email','address','city','cep','company','notes','source','contact_preference','authorized_pickup')
    or jsonb_typeof(a.value)<>'string' or length(a.value #>> '{}')>case when a.key='notes' then 1000 else 240 end
    or (a.key='type' and (a.value #>> '{}') not in ('individual','company'))) then
   raise invalid_parameter_value;
  end if;
  select array(select key from (select jsonb_object_keys(c.profile||fields) as key) k
   where c.profile->key is distinct from fields->key) into changed;
  if c.display_name is distinct from btrim(customer_name) then changed:=array_append(changed,'name'); end if;
  if c.whatsapp is distinct from digits then changed:=array_append(changed,'whatsapp'); end if;
  if cardinality(changed)=0 then return; end if;
  update alpha_private.customers set display_name=btrim(customer_name),whatsapp=digits,profile=fields,revision=revision+1 where id=target;
 else raise invalid_parameter_value; end if;
 insert into alpha_private.customer_audit(customer_id,actor,action,changed_fields) values(target,auth.uid(),action,changed);
end $$;

create function public.alpha_customer_profile(target uuid) returns jsonb language sql stable set search_path=''
as $$ select alpha_private.customer_profile(target); $$;
create function public.alpha_update_customer(target uuid,expected integer,action text,customer_name text,phone text,fields jsonb)
returns void language sql set search_path='' as $$ select alpha_private.update_customer($1,$2,$3,$4,$5,$6); $$;
revoke execute on function alpha_private.customer_profile(uuid),alpha_private.update_customer(uuid,integer,text,text,text,jsonb),
 public.alpha_customer_profile(uuid),public.alpha_update_customer(uuid,integer,text,text,text,jsonb) from public,anon,authenticated;
grant execute on function alpha_private.customer_profile(uuid),alpha_private.update_customer(uuid,integer,text,text,text,jsonb),
 public.alpha_customer_profile(uuid),public.alpha_update_customer(uuid,integer,text,text,text,jsonb) to authenticated;
commit;
