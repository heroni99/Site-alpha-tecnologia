begin;
insert into alpha_private.permissions values
 ('orders.read','Consultar todas as ordens'), ('orders.assigned','Consultar ordens atribuídas'),
 ('orders.receive','Receber equipamentos e abrir ordens');
insert into alpha_private.role_permissions values
 ('attendant','orders.read'), ('attendant','orders.receive'), ('technician','orders.assigned');

create table alpha_private.device_categories (
 code text primary key, label text not null check (length(label) between 2 and 100)
);
insert into alpha_private.device_categories values
 ('notebook','Notebook'), ('pc','Computador'), ('gamer','PC Gamer'), ('macbook','MacBook'),
 ('console','Console'), ('controller','Controle de videogame'), ('phone','Smartphone'),
 ('tablet','Tablet'), ('gpu','Placa de vídeo'), ('atx','Fonte ATX'), ('headset','Headset'),
 ('keyboard','Teclado'), ('mouse','Mouse'), ('projector','Projetor'), ('ups','Nobreak'), ('other','Outro eletrônico');

create table alpha_private.devices (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references alpha_private.customers,
 category text not null references alpha_private.device_categories,
 brand text not null check (length(brand) between 1 and 100),
 model text not null check (length(model) between 1 and 120),
 serial text check (length(serial) <= 100),
 created_by uuid not null references alpha_private.staff,
 unique (id, customer_id)
);
create index alpha_devices_customer on alpha_private.devices(customer_id);

create table alpha_private.order_statuses (
 code text primary key, label text not null check (length(label) between 2 and 100)
);
insert into alpha_private.order_statuses values
 ('received','Equipamento recebido'), ('waiting_analysis','Aguardando análise técnica'),
 ('diagnosing','Em diagnóstico'), ('waiting_approval','Aguardando aprovação'),
 ('approved','Orçamento aprovado'), ('declined','Orçamento recusado'),
 ('waiting_parts','Aguardando peças'), ('repair','Em manutenção'), ('testing','Em testes'),
 ('ready','Pronto para retirada'), ('delivered','Entregue'), ('unrepairable','Sem reparo'),
 ('cancelled','Cancelado'), ('warranty_return','Retorno em garantia');

create sequence alpha_private.service_order_number;
create table alpha_private.service_orders (
 id uuid primary key default gen_random_uuid(),
 request_id uuid not null unique,
 number text not null unique,
 customer_id uuid not null references alpha_private.customers,
 device_id uuid not null,
 received_by uuid not null references alpha_private.staff,
 technician_id uuid references alpha_private.staff,
 status text not null default 'received' references alpha_private.order_statuses,
 reported_issue text not null check (length(reported_issue) between 2 and 2000),
 accessories text not null default '' check (length(accessories) <= 1000),
 condition_notes text not null default '' check (length(condition_notes) <= 2000),
 priority text not null default 'normal' check (priority in ('normal','high')),
 due_on date,
 received_at timestamptz not null default now(),
 foreign key (device_id,customer_id) references alpha_private.devices(id,customer_id)
);
create index alpha_orders_customer on alpha_private.service_orders(customer_id);
create index alpha_orders_device on alpha_private.service_orders(device_id,customer_id);
create index alpha_orders_technician on alpha_private.service_orders(technician_id,received_at desc);
create table alpha_private.order_events (
 id bigint generated always as identity primary key,
 order_id uuid not null references alpha_private.service_orders,
 actor_id uuid not null references alpha_private.staff,
 event text not null,
 before_value jsonb,
 after_value jsonb,
 occurred_at timestamptz not null default now()
);
create index alpha_order_events_order on alpha_private.order_events(order_id,id);

alter table alpha_private.device_categories enable row level security;
alter table alpha_private.devices enable row level security;
alter table alpha_private.order_statuses enable row level security;
alter table alpha_private.service_orders enable row level security;
alter table alpha_private.order_events enable row level security;
revoke all on alpha_private.device_categories, alpha_private.devices, alpha_private.order_statuses,
 alpha_private.service_orders, alpha_private.order_events from public,anon,authenticated;

create function alpha_private.can_read_order(assigned uuid)
returns boolean language sql stable set search_path=''
as $$
 select alpha_private.customer_permission('orders.read')
   or ((select auth.uid()) = assigned and alpha_private.customer_permission('orders.assigned'));
$$;

create function alpha_private.reception_options(customer uuid)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
begin
 if not alpha_private.customer_permission('orders.receive') or not alpha_private.customer_permission('customers.read') then
  raise insufficient_privilege;
 end if;
 return jsonb_build_object(
  'categories', coalesce((select jsonb_agg(to_jsonb(c) order by c.label) from alpha_private.device_categories c),'[]'),
  'devices', coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'brand',d.brand,'model',d.model) order by d.brand,d.model)
   from alpha_private.devices d where d.customer_id=customer),'[]')
 );
end $$;

create function alpha_private.receive_order(
 request_id uuid, customer uuid, existing_device uuid, device_category text, device_brand text,
 device_model text, device_serial text, issue text, accessories text, condition_notes text, priority text, due_on date
) returns uuid language plpgsql security definer set search_path=''
as $$
declare order_id uuid; target_device uuid := existing_device; serial_number text;
begin
 if not alpha_private.customer_permission('orders.receive') or not alpha_private.customer_permission('customers.read') then
  raise insufficient_privilege;
 end if;
 if request_id is null then raise invalid_parameter_value; end if;
 perform pg_advisory_xact_lock(hashtextextended(request_id::text,0));
 select o.id into order_id from alpha_private.service_orders o
  where o.request_id=receive_order.request_id and o.received_by=auth.uid() and o.customer_id=customer;
 if found then return order_id; end if;
 perform 1 from alpha_private.customers c where c.id=customer and c.archived_at is null for share;
 if not found then raise no_data_found; end if;
 if target_device is null then
  insert into alpha_private.devices(customer_id,category,brand,model,serial,created_by)
   values(customer,device_category,btrim(device_brand),btrim(device_model),nullif(btrim(device_serial),''),auth.uid())
   returning id into target_device;
 end if;
 serial_number := nextval('alpha_private.service_order_number')::text;
 insert into alpha_private.service_orders(
  request_id,number,customer_id,device_id,received_by,reported_issue,accessories,condition_notes,priority,due_on
 ) values(
  request_id,'ALPHA-'||to_char(now() at time zone 'America/Sao_Paulo','YYYY')||'-'||lpad(serial_number,greatest(6,length(serial_number)),'0'),
  customer,target_device,auth.uid(),btrim(issue),btrim(accessories),btrim(condition_notes),priority,due_on
 ) returning id into order_id;
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(order_id,auth.uid(),'received',jsonb_build_object('status','received'));
 return order_id;
end $$;

create function alpha_private.find_orders(search_text text, order_id uuid)
returns table(id uuid, number text, customer_name text, equipment text, status text, status_label text,
 priority text, due_on date, received_at timestamptz, issue text, accessories text, condition_notes text)
language sql stable security definer set search_path=''
as $$
 select o.id,o.number,c.display_name,concat_ws(' ',d.brand,d.model),s.code,s.label,o.priority,o.due_on,
  o.received_at,o.reported_issue,o.accessories,o.condition_notes
 from alpha_private.service_orders o
 join alpha_private.customers c on c.id=o.customer_id
 join alpha_private.devices d on d.id=o.device_id
 join alpha_private.order_statuses s on s.code=o.status
 where alpha_private.can_read_order(o.technician_id)
   and (order_id is null or o.id=order_id)
   and strpos(lower(concat_ws(' ',o.number,c.display_name,d.brand,d.model)),lower(left(coalesce(search_text,''),120)))>0
 order by o.received_at desc,o.id limit 100;
$$;

create function public.alpha_reception_options(customer uuid) returns jsonb
language sql stable set search_path='' as $$ select alpha_private.reception_options(customer); $$;
create function public.alpha_receive_order(
 request_id uuid, customer uuid, existing_device uuid, device_category text, device_brand text,
 device_model text, device_serial text, issue text, accessories text, condition_notes text, priority text,due_on date
) returns uuid language sql set search_path='' as $$ select alpha_private.receive_order($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12); $$;
create function public.alpha_find_orders(search_text text,order_id uuid)
returns table(id uuid, number text, customer_name text, equipment text,status text,status_label text,priority text,
 due_on date,received_at timestamptz,issue text,accessories text,condition_notes text)
language sql stable set search_path='' as $$ select * from alpha_private.find_orders($1,$2); $$;

revoke execute on function alpha_private.can_read_order(uuid),alpha_private.reception_options(uuid),
 alpha_private.receive_order(uuid,uuid,uuid,text,text,text,text,text,text,text,text,date),alpha_private.find_orders(text,uuid),
 public.alpha_reception_options(uuid),public.alpha_receive_order(uuid,uuid,uuid,text,text,text,text,text,text,text,text,date),
 public.alpha_find_orders(text,uuid) from public,anon,authenticated;
grant execute on function alpha_private.reception_options(uuid),
 alpha_private.receive_order(uuid,uuid,uuid,text,text,text,text,text,text,text,text,date),alpha_private.find_orders(text,uuid),
 public.alpha_reception_options(uuid),public.alpha_receive_order(uuid,uuid,uuid,text,text,text,text,text,text,text,text,date),
 public.alpha_find_orders(text,uuid) to authenticated;
commit;
