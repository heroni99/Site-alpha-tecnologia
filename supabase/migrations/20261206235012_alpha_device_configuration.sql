begin;
create table alpha_private.device_field_definitions (
 id uuid primary key default gen_random_uuid(),
 category text not null references alpha_private.device_categories,
 label text not null check(length(label) between 2 and 90),
 kind text not null check(kind in ('text','number')),
 active boolean not null default true,
 unique(category,label)
);
create table alpha_private.device_field_values (
 device_id uuid references alpha_private.devices,
 field_id uuid references alpha_private.device_field_definitions,
 label text not null,
 value text not null check(length(value) between 1 and 200),
 primary key(device_id,field_id)
);
create table alpha_private.device_configuration_audit (
 id bigint generated always as identity primary key,
 actor uuid not null references alpha_private.staff,
 action text not null,
 snapshot jsonb not null,
 recorded_at timestamptz not null default now()
);
alter table alpha_private.device_field_definitions enable row level security;
alter table alpha_private.device_field_values enable row level security;
alter table alpha_private.device_configuration_audit enable row level security;
revoke all on alpha_private.device_field_definitions,alpha_private.device_field_values,
 alpha_private.device_configuration_audit from public,anon,authenticated;

insert into alpha_private.device_field_definitions(category,label,kind)
select code,f.item,'text' from alpha_private.device_categories cross join unnest(array['Processador','Memória RAM','Armazenamento']) as f(item)
where code in ('notebook','pc','gamer','macbook');
insert into alpha_private.device_field_definitions(category,label,kind)
values ('controller','Revisão da placa','text'),('controller','Tipo de analógico','text'),('console','Armazenamento','text');

create function alpha_private.device_fields_catalog() returns jsonb
language sql stable set search_path=''
as $$
 select coalesce(jsonb_agg(to_jsonb(c) order by c.label),'[]') from (
  select d.code,d.label,coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'label',f.label,'kind',f.kind,'active',f.active)
   order by f.label) from alpha_private.device_field_definitions f where f.category=d.code),'[]') as fields
  from alpha_private.device_categories d
 ) c;
$$;

create function alpha_private.manage_device_configuration(action text,target_category text,field_label text,field_kind text,field_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
declare snapshot jsonb;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 if action='category' then
  if target_category !~ '^[a-z][a-z0-9_-]{1,39}$' then raise invalid_parameter_value; end if;
  insert into alpha_private.device_categories values(target_category,btrim(field_label));
  insert into alpha_private.checklist_templates(category,version,items,created_by)
  values(target_category,1,array['Estado físico','Liga','Conectores','Acessórios'],auth.uid());
  snapshot:=jsonb_build_object('category',target_category,'label',btrim(field_label));
 elsif action='field' then
  with changed as (
   insert into alpha_private.device_field_definitions(category,label,kind)
   values(target_category,btrim(field_label),field_kind) returning *
  ) select to_jsonb(changed) into snapshot from changed;
 elsif action='toggle' then
  with changed as (
   update alpha_private.device_field_definitions set active=not active
   where id=field_id and category=target_category returning *
  ) select to_jsonb(changed) into snapshot from changed;
  if snapshot is null then raise no_data_found; end if;
 else raise invalid_parameter_value; end if;
 insert into alpha_private.device_configuration_audit(actor,action,snapshot) values(auth.uid(),action,snapshot);
end $$;

create function alpha_private.reception_fields() returns jsonb language plpgsql stable security definer set search_path=''
as $$
begin
 if not alpha_private.customer_permission('orders.receive') then raise insufficient_privilege; end if;
 return alpha_private.device_fields_catalog();
end $$;

create function alpha_private.receive_order_configured(
 request_id uuid, customer uuid, existing_device uuid, device_category text, device_brand text,
 device_model text, device_serial text, issue text, accessories text, condition_notes text, priority text, due_on date,
 custom_values jsonb
) returns uuid language plpgsql security definer set search_path=''
as $$
declare order_id uuid; is_retry boolean; target_device uuid;
begin
 if not alpha_private.customer_permission('orders.receive') then raise insufficient_privilege; end if;
 if request_id is null then raise invalid_parameter_value; end if;
 perform pg_advisory_xact_lock(hashtextextended(request_id::text,0));
 select exists(select 1 from alpha_private.service_orders o where o.request_id=receive_order_configured.request_id) into is_retry;
 if not is_retry then
  if jsonb_typeof(custom_values) is distinct from 'object' then raise invalid_parameter_value; end if;
  if existing_device is not null and custom_values<>'{}'::jsonb then raise invalid_parameter_value; end if;
  if exists(select 1 from jsonb_each(custom_values) entry
   left join alpha_private.device_field_definitions f on f.id::text=entry.key and f.category=device_category and f.active
   where f.id is null or jsonb_typeof(entry.value)<>'string' or length(btrim(entry.value #>> '{}')) not between 1 and 200
    or (f.kind='number' and (entry.value #>> '{}') !~ '^-?[0-9]{1,12}([.,][0-9]{1,6})?$')) then
   raise invalid_parameter_value;
  end if;
 end if;
 order_id:=alpha_private.receive_order(request_id,customer,existing_device,device_category,device_brand,
 device_model,device_serial,issue,accessories,condition_notes,priority,due_on);
 if not is_retry and existing_device is null then
  select device_id into target_device from alpha_private.service_orders where id=order_id;
  insert into alpha_private.device_field_values(device_id,field_id,label,value)
  select target_device,f.id,f.label,btrim(entry.value) from jsonb_each_text(custom_values) entry
  join alpha_private.device_field_definitions f on f.id::text=entry.key;
 end if;
 return order_id;
end $$;

create function alpha_private.order_device_fields(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('label',label,'value',value) order by label),'[]')
 from alpha_private.device_field_values where device_id=o.device_id);
end $$;

create function public.alpha_reception_fields() returns jsonb language sql stable set search_path=''
as $$ select alpha_private.reception_fields(); $$;
create function public.alpha_manage_device_configuration(action text,target_category text,field_label text,field_kind text,field_id uuid)
returns void language sql set search_path='' as $$ select alpha_private.manage_device_configuration($1,$2,$3,$4,$5); $$;
create function public.alpha_receive_order_configured(
 request_id uuid, customer uuid, existing_device uuid, device_category text, device_brand text, device_model text,
 device_serial text, issue text, accessories text, condition_notes text, priority text,due_on date,custom_values jsonb
) returns uuid language sql set search_path='' as $$ select alpha_private.receive_order_configured($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13); $$;
create function public.alpha_order_device_fields(target uuid) returns jsonb language sql stable set search_path=''
as $$ select alpha_private.order_device_fields(target); $$;
revoke execute on function alpha_private.device_fields_catalog(),alpha_private.reception_fields(),
 alpha_private.manage_device_configuration(text,text,text,text,uuid),alpha_private.order_device_fields(uuid),
 alpha_private.receive_order_configured(uuid,uuid,uuid,text,text,text,text,text,text,text,text,date,jsonb),
 public.alpha_reception_fields(), public.alpha_manage_device_configuration(text,text,text,text,uuid),
 public.alpha_order_device_fields(uuid), public.alpha_receive_order_configured(uuid,uuid,uuid,text,text,text,text,text,text,text,text,date,jsonb)
 from public,anon,authenticated;
grant execute on function alpha_private.reception_fields(),
 alpha_private.manage_device_configuration(text,text,text,text,uuid),alpha_private.order_device_fields(uuid),
 alpha_private.receive_order_configured(uuid,uuid,uuid,text,text,text,text,text,text,text,text,date,jsonb),
 public.alpha_reception_fields(), public.alpha_manage_device_configuration(text,text,text,text,uuid),
 public.alpha_order_device_fields(uuid), public.alpha_receive_order_configured(uuid,uuid,uuid,text,text,text,text,text,text,text,text,date,jsonb)
 to authenticated;
commit;
