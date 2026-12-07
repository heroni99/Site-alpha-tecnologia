begin;
-- Private ledger; no direct REST access. All commands validate a live staff session.
create or replace function alpha_private.customer_permission(permission text)
returns boolean language sql stable set search_path='' as $$
 select alpha_private.has_permission('panel.access') and alpha_private.has_permission(permission)
 and (not exists(select 1 from alpha_private.current_staff() where owner) or alpha_private.is_mfa_owner());
$$;
insert into alpha_private.permissions(code,label) values
 ('stock.read','Consultar estoque e custos'),('stock.manage','Movimentar estoque'),
 ('purchases.manage','Administrar fornecedores e compras'),('finance.read','Consultar financeiro'),
 ('finance.manage','Lançar e liquidar financeiro'),('finance.discount','Autorizar descontos financeiros'),
 ('warranty.manage','Administrar garantias'),('reports.read','Consultar indicadores empresariais');

create table alpha_private.business_entities(
 id uuid primary key default gen_random_uuid(),name text not null check(length(name) between 2 and 120),
 document text not null default '' check(length(document)<=30),active boolean not null default true
);
insert into alpha_private.business_entities(name) values ('Alpha Tecnologia');
create table alpha_private.business_audit(
 id bigint generated always as identity primary key,actor uuid not null references alpha_private.staff,
 action text not null,subject uuid,payload jsonb not null,occurred_at timestamptz not null default now()
);
create table alpha_private.business_requests(
 id uuid primary key,actor uuid not null,action text not null,payload jsonb not null,result uuid,
 created_at timestamptz not null default now()
);
create table alpha_private.suppliers(
 id uuid primary key default gen_random_uuid(),name text not null check(length(name) between 2 and 120),
 contact text not null default '' check(length(contact)<=500),notes text not null default '' check(length(notes)<=2000),
 source_url text not null default '' check(source_url='' or source_url ~ '^https://docs.google.com/spreadsheets/d/[a-zA-Z0-9_-]+'),
 active boolean not null default true,revision integer not null default 1
);
create table alpha_private.stock_items(
 id uuid primary key default gen_random_uuid(),sku text not null unique check(length(sku) between 1 and 60),
 name text not null check(length(name) between 2 and 160),kind text not null check(kind in ('part','product','consumable')),
 destination text not null check(destination in ('service','resale')),category text not null check(length(category)<=100),
 compatibility text not null default '' check(length(compatibility)<=2000),minimum integer not null default 0 check(minimum between 0 and 1000000),
 on_hand integer not null default 0 check(on_hand>=0),reserved integer not null default 0 check(reserved between 0 and on_hand),
 average_cost integer not null default 0 check(average_cost>=0),active boolean not null default true,revision integer not null default 1
);
create table alpha_private.supplier_prices(
 id uuid primary key default gen_random_uuid(),supplier_id uuid not null references alpha_private.suppliers,
 item_id uuid not null references alpha_private.stock_items,unit_cost integer not null check(unit_cost between 0 and 100000000),
 freight integer not null check(freight between 0 and 100000000),other_cost integer not null check(other_cost between 0 and 100000000),
 availability text not null check(availability in ('unknown','available','unavailable')),
 compatibility text not null check(length(compatibility)<=2000),quality text not null check(length(quality)<=200),
 source text not null check(length(source)<=500),observed_at timestamptz not null check(observed_at<=now()+interval '5 minutes'),
 recorded_at timestamptz not null default now(),actor uuid not null references alpha_private.staff
);
create index on alpha_private.supplier_prices(item_id,observed_at desc);
create table alpha_private.purchase_orders(
 id uuid primary key default gen_random_uuid(),supplier_id uuid not null references alpha_private.suppliers,
 entity_id uuid not null references alpha_private.business_entities,
 state text not null default 'draft' check(state in ('draft','ordered','partial','received','cancelled')),
 notes text not null default '' check(length(notes)<=2000),created_at timestamptz not null default now(),revision integer not null default 1
);
create table alpha_private.purchase_lines(
 id uuid primary key default gen_random_uuid(),purchase_id uuid not null references alpha_private.purchase_orders,
 item_id uuid not null references alpha_private.stock_items,quantity integer not null check(quantity between 1 and 1000000),
 received integer not null default 0 check(received between 0 and quantity),
 unit_cost integer not null check(unit_cost between 0 and 100000000),freight integer not null check(freight between 0 and 100000000),
 other_cost integer not null check(other_cost between 0 and 100000000)
);
create index on alpha_private.purchase_lines(purchase_id);
create table alpha_private.stock_reservations(
 order_id uuid references alpha_private.service_orders,item_id uuid references alpha_private.stock_items,
 quantity integer not null check(quantity>0),primary key(order_id,item_id)
);
create table alpha_private.stock_movements(
 id uuid primary key default gen_random_uuid(),request_id uuid not null unique references alpha_private.business_requests,
 item_id uuid not null references alpha_private.stock_items,order_id uuid references alpha_private.service_orders,
 purchase_line_id uuid references alpha_private.purchase_lines,return_of uuid references alpha_private.stock_movements,
 kind text not null check(kind in ('receipt','issue','return','adjustment','reserve','release')),
 quantity integer not null check(quantity<>0),unit_cost integer not null check(unit_cost>=0),
 reason text not null check(length(reason) between 3 and 500),actor uuid not null references alpha_private.staff,
 occurred_at timestamptz not null default now()
);
create index on alpha_private.stock_movements(order_id,occurred_at);
create index on alpha_private.stock_movements(item_id,occurred_at);
create index on alpha_private.stock_movements(return_of);

create function alpha_private.business_guard(permission text) returns void language plpgsql stable security definer set search_path='' as $$
begin if not alpha_private.customer_permission(permission) then raise insufficient_privilege; end if; end $$;
create function alpha_private.business_start(request_id uuid,command text,body jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare r alpha_private.business_requests;
begin
 if request_id is null or jsonb_typeof(body)<>'object' or octet_length(body::text)>50000 then raise invalid_parameter_value; end if;
 insert into alpha_private.business_requests(id,actor,action,payload) values(request_id,auth.uid(),command,body) on conflict do nothing;
 select * into r from alpha_private.business_requests where id=request_id for update;
 if r.actor<>auth.uid() or r.action<>command or r.payload<>body then raise sqlstate 'PT409' using message='Requisição reutilizada com outros dados'; end if;
 return r.result;
end $$;
create function alpha_private.business_finish(request_id uuid,result_id uuid,command text,body jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
begin
 update alpha_private.business_requests set result=result_id where id=request_id;
 insert into alpha_private.business_audit(actor,action,subject,payload) values(auth.uid(),command,result_id,body);
 return result_id;
end $$;

create function alpha_private.inventory_command(command text,body jsonb,request_id uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare target uuid:=nullif(body->>'id','')::uuid; result uuid; i alpha_private.stock_items;
 p alpha_private.purchase_orders; l alpha_private.purchase_lines; m alpha_private.stock_movements;
 qty integer; cost integer; available integer; used integer; ticket uuid:=nullif(body->>'order_id','')::uuid;
begin
 perform alpha_private.business_guard(case when command in ('supplier','price','purchase','line','order','cancel','receive') then 'purchases.manage' else 'stock.manage' end);
 result:=alpha_private.business_start(request_id,command,body); if result is not null then return result; end if;
 if command='supplier' then
  if target is null then
   insert into alpha_private.suppliers(name,contact,notes,source_url) values(btrim(body->>'name'),coalesce(body->>'contact',''),coalesce(body->>'notes',''),coalesce(body->>'source_url','')) returning id into target;
  else
   update alpha_private.suppliers set name=btrim(body->>'name'),contact=coalesce(body->>'contact',''),notes=coalesce(body->>'notes',''),source_url=coalesce(body->>'source_url',''),active=(body->>'active')::boolean,revision=revision+1
    where id=target and revision=(body->>'revision')::integer;
   if not found then raise sqlstate 'PT409' using message='Cadastro alterado; atualize a página'; end if;
  end if;
 elsif command='item' then
  if target is null then
   insert into alpha_private.stock_items(sku,name,kind,destination,category,compatibility,minimum) values(body->>'sku',btrim(body->>'name'),body->>'kind',body->>'destination',coalesce(body->>'category',''),coalesce(body->>'compatibility',''),(body->>'minimum')::integer) returning id into target;
  else
   update alpha_private.stock_items set sku=body->>'sku',name=btrim(body->>'name'),kind=body->>'kind',destination=body->>'destination',category=coalesce(body->>'category',''),compatibility=coalesce(body->>'compatibility',''),minimum=(body->>'minimum')::integer,active=(body->>'active')::boolean,revision=revision+1
   where id=target and revision=(body->>'revision')::integer;
   if not found then raise sqlstate 'PT409' using message='Cadastro alterado; atualize a página'; end if;
  end if;
 elsif command='price' then
  insert into alpha_private.supplier_prices(supplier_id,item_id,unit_cost,freight,other_cost,availability,compatibility,quality,source,observed_at,actor)
  values((body->>'supplier_id')::uuid,(body->>'item_id')::uuid,(body->>'unit_cost')::integer,(body->>'freight')::integer,(body->>'other_cost')::integer,body->>'availability',coalesce(body->>'compatibility',''),coalesce(body->>'quality',''),body->>'source',(body->>'observed_at')::timestamptz,auth.uid()) returning id into target;
 elsif command='purchase' then
  insert into alpha_private.purchase_orders(supplier_id,entity_id,notes) values((body->>'supplier_id')::uuid,(body->>'entity_id')::uuid,coalesce(body->>'notes','')) returning id into target;
 elsif command in ('line','order','cancel') then
  select * into strict p from alpha_private.purchase_orders where id=target for update;
  if p.revision<>(body->>'revision')::integer then raise sqlstate 'PT409' using message='Pedido alterado'; end if;
  if command='line' and p.state='draft' then
   insert into alpha_private.purchase_lines(purchase_id,item_id,quantity,unit_cost,freight,other_cost)
   values(target,(body->>'item_id')::uuid,(body->>'quantity')::integer,(body->>'unit_cost')::integer,(body->>'freight')::integer,(body->>'other_cost')::integer);
  elsif command='order' and p.state='draft' and exists(select 1 from alpha_private.purchase_lines where purchase_id=target) then
   update alpha_private.purchase_orders set state='ordered' where id=target;
  elsif command='cancel' and p.state in ('draft','ordered') then
   update alpha_private.purchase_orders set state='cancelled' where id=target;
  else raise invalid_parameter_value; end if;
  update alpha_private.purchase_orders set revision=revision+1 where id=target;
 elsif command in ('receipt','issue','return','adjustment','reserve','release','receive') then
  qty:=(body->>'quantity')::integer;
  if qty is null or qty=0 or abs(qty)>1000000 or (command<>'adjustment' and qty<0) then raise invalid_parameter_value; end if;
  if command='receive' then
   -- Lock parent before line so concurrent receipts cannot lose the aggregate state.
   select * into strict p from alpha_private.purchase_orders where id=(select purchase_id from alpha_private.purchase_lines where id=target) for update;
   select * into strict l from alpha_private.purchase_lines where id=target for update;
   if p.state not in ('ordered','partial') or l.received+qty>l.quantity then raise invalid_parameter_value; end if;
   update alpha_private.purchase_lines set received=received+qty where id=target;
   update alpha_private.purchase_orders set state=case when exists(select 1 from alpha_private.purchase_lines where purchase_id=p.id and received<quantity) then 'partial' else 'received' end,revision=revision+1 where id=p.id;
   cost:=l.unit_cost+l.freight+l.other_cost;
   select * into strict i from alpha_private.stock_items where id=l.item_id for update;
  else
   select * into strict i from alpha_private.stock_items where id=(body->>'item_id')::uuid for update;
   cost:=i.average_cost;
  end if;
  if not i.active then raise invalid_parameter_value; end if;
  if ticket is not null then perform 1 from alpha_private.service_orders where id=ticket for update; if not found then raise invalid_parameter_value; end if; end if;
  select coalesce((select quantity from alpha_private.stock_reservations where order_id=ticket and item_id=i.id),0) into used;
  if command='reserve' then
   if ticket is null or i.on_hand-i.reserved<qty then raise invalid_parameter_value; end if;
   insert into alpha_private.stock_reservations values(ticket,i.id,qty) on conflict(order_id,item_id) do update set quantity=alpha_private.stock_reservations.quantity+qty;
   update alpha_private.stock_items set reserved=reserved+qty where id=i.id;
  elsif command='release' then
   if ticket is null or used<qty then raise invalid_parameter_value; end if;
   delete from alpha_private.stock_reservations where order_id=ticket and item_id=i.id;
   if used>qty then insert into alpha_private.stock_reservations values(ticket,i.id,used-qty); end if;
   update alpha_private.stock_items set reserved=reserved-qty where id=i.id;
  elsif command='issue' then
   if i.on_hand-i.reserved+used<qty or (i.destination='service' and ticket is null) then raise invalid_parameter_value; end if;
   available:=least(used,qty);
   delete from alpha_private.stock_reservations where order_id=ticket and item_id=i.id;
   if used>available then insert into alpha_private.stock_reservations values(ticket,i.id,used-available); end if;
   update alpha_private.stock_items set on_hand=on_hand-qty,reserved=reserved-available where id=i.id;
  elsif command='return' then
   select * into strict m from alpha_private.stock_movements where id=(body->>'return_of')::uuid for update;
   if m.kind<>'issue' or m.item_id<>i.id or m.order_id is distinct from ticket then raise invalid_parameter_value; end if;
   if qty+coalesce((select sum(quantity) from alpha_private.stock_movements where return_of=m.id),0)>m.quantity then raise invalid_parameter_value; end if;
   cost:=m.unit_cost;
   update alpha_private.stock_items set average_cost=round((on_hand::numeric*average_cost+qty::numeric*cost)/(on_hand+qty)),on_hand=on_hand+qty where id=i.id;
  elsif command='adjustment' and qty<0 then
   if i.on_hand+qty<i.reserved then raise invalid_parameter_value; end if;
   update alpha_private.stock_items set on_hand=on_hand+qty where id=i.id;
  else
   if command<>'receive' then cost:=(body->>'unit_cost')::integer+(body->>'freight')::integer+(body->>'other_cost')::integer; end if;
   if cost is null or cost<0 then raise invalid_parameter_value; end if;
   update alpha_private.stock_items set average_cost=round((on_hand::numeric*average_cost+qty::numeric*cost)/(on_hand+qty)),on_hand=on_hand+qty where id=i.id;
  end if;
  insert into alpha_private.stock_movements(request_id,item_id,order_id,purchase_line_id,return_of,kind,quantity,unit_cost,reason,actor)
   values(request_id,i.id,ticket,l.id,case when command='return' then m.id end,case when command='receive' then 'receipt' else command end,qty,cost,body->>'reason',auth.uid()) returning id into target;
 else raise invalid_parameter_value; end if;
 return alpha_private.business_finish(request_id,target,command,body);
end $$;

create function alpha_private.inventory_data() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform alpha_private.business_guard('stock.read');
 return jsonb_build_object(
 'items',coalesce((select jsonb_agg(to_jsonb(i) order by name) from alpha_private.stock_items i),'[]'),
 'movements',coalesce((select jsonb_agg(to_jsonb(m) order by occurred_at desc) from (select * from alpha_private.stock_movements order by occurred_at desc limit 300) m),'[]'),
 'reservations',coalesce((select jsonb_agg(to_jsonb(r)) from alpha_private.stock_reservations r),'[]'),
 'orders',coalesce((select jsonb_agg(to_jsonb(o)) from (select id,number from alpha_private.service_orders order by received_at desc limit 300) o),'[]'),
 'can_manage',alpha_private.customer_permission('stock.manage'),
 'can_purchase',alpha_private.customer_permission('purchases.manage'),
 'entities',coalesce((select jsonb_agg(to_jsonb(e)) from alpha_private.business_entities e),'[]'),
 'suppliers',case when alpha_private.customer_permission('purchases.manage') then coalesce((select jsonb_agg(to_jsonb(s) order by name) from alpha_private.suppliers s),'[]') else '[]'::jsonb end,
 'prices',case when alpha_private.customer_permission('purchases.manage') then coalesce((select jsonb_agg(to_jsonb(s) order by observed_at desc) from (select * from alpha_private.supplier_prices order by observed_at desc limit 1000) s),'[]') else '[]'::jsonb end,
 'purchases',case when alpha_private.customer_permission('purchases.manage') then coalesce((select jsonb_agg(to_jsonb(p) order by created_at desc) from alpha_private.purchase_orders p),'[]') else '[]'::jsonb end,
 'lines',case when alpha_private.customer_permission('purchases.manage') then coalesce((select jsonb_agg(to_jsonb(l)) from alpha_private.purchase_lines l),'[]') else '[]'::jsonb end);
end $$;
create function public.alpha_inventory_data() returns jsonb language sql stable set search_path='' as $$ select alpha_private.inventory_data() $$;
create function public.alpha_inventory_command(command text,body jsonb,request_id uuid) returns uuid language sql set search_path='' as $$ select alpha_private.inventory_command(command,body,request_id) $$;

do $$ declare t text; begin
 foreach t in array array['business_entities','business_audit','business_requests','suppliers','stock_items','supplier_prices','purchase_orders','purchase_lines','stock_reservations','stock_movements'] loop
 execute format('alter table alpha_private.%I enable row level security',t);
 execute format('revoke all on alpha_private.%I from public,anon,authenticated',t);
 end loop;
end $$;
revoke all on function alpha_private.business_guard(text),alpha_private.business_start(uuid,text,jsonb),alpha_private.business_finish(uuid,uuid,text,jsonb),alpha_private.inventory_command(text,jsonb,uuid),alpha_private.inventory_data(),public.alpha_inventory_data(),public.alpha_inventory_command(text,jsonb,uuid) from public,anon,authenticated;
grant execute on function alpha_private.inventory_command(text,jsonb,uuid),alpha_private.inventory_data(),public.alpha_inventory_data(),public.alpha_inventory_command(text,jsonb,uuid) to authenticated;
commit;
