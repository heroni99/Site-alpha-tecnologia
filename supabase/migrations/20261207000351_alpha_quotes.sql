begin;
insert into alpha_private.permissions values ('quotes.read','Consultar orçamentos da OS'),('quotes.write','Montar orçamento'),
 ('quotes.issue','Emitir orçamento formal'),('quotes.decide','Registrar decisão presencial');
insert into alpha_private.role_permissions values ('attendant','quotes.read'),('attendant','quotes.write'),
 ('attendant','quotes.issue'),('attendant','quotes.decide');

create table alpha_private.quotes (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references alpha_private.service_orders,
 version integer not null check(version>0),
 state text not null check(state in ('draft','issued','approved','declined','superseded')),
 terms text not null default '' check(length(terms)<=2000),
 warranty text not null default '' check(length(warranty)<=1000),
 deadline text not null default '' check(length(deadline)<=250),
 valid_until date,
 issued_at timestamptz,
 decision_at timestamptz,
 decision_channel text,
 authored_by uuid not null references alpha_private.staff,
 created_at timestamptz not null default now(),
 unique(order_id,version)
);
create unique index alpha_one_draft_per_order on alpha_private.quotes(order_id) where state='draft';
create unique index alpha_one_issued_per_order on alpha_private.quotes(order_id) where state='issued';
create table alpha_private.quote_items (
 id uuid primary key default gen_random_uuid(),
 quote_id uuid not null references alpha_private.quotes,
 request_id uuid not null,
 service_id uuid references alpha_private.service_catalog,
 description text not null check(length(description) between 2 and 200),
 quantity integer not null check(quantity between 1 and 100),
 unit_total integer not null check(unit_total between 1 and 100000000),
 unit_material integer not null default 0 check(unit_material between 0 and unit_total),
 rule_id uuid,
 rule_version integer,
 internal_inputs jsonb,
 created_at timestamptz not null default now(),
 unique(quote_id,request_id),
 foreign key(rule_id,rule_version) references alpha_private.pricing_rule_versions(rule_id,version)
);
create index alpha_quote_items_quote on alpha_private.quote_items(quote_id,created_at);
alter table alpha_private.quotes enable row level security;
alter table alpha_private.quote_items enable row level security;
revoke all on alpha_private.quotes,alpha_private.quote_items from public,anon,authenticated;

create function alpha_private.quote_projection(target uuid) returns jsonb
language sql stable set search_path=''
as $$
 select jsonb_build_object('id',q.id,'version',q.version,'state',q.state,'terms',q.terms,
  'warranty',q.warranty,'deadline',q.deadline,'valid_until',q.valid_until,'issued_at',q.issued_at,
  'total',coalesce((select sum(i.unit_total::bigint*i.quantity) from alpha_private.quote_items i where i.quote_id=q.id),0),
  'items',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'description',i.description,'quantity',i.quantity,
    'unit_total',i.unit_total,'unit_material',i.unit_material) order by i.created_at,i.id),'[]')
   from alpha_private.quote_items i where i.quote_id=q.id)
 ) from alpha_private.quotes q where q.id=target;
$$;

create function alpha_private.quotes_for_order(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
    or not alpha_private.customer_permission('quotes.read') then raise insufficient_privilege; end if;
 return jsonb_build_object('number',o.number,'status',o.status,
  'can_write',alpha_private.customer_permission('quotes.write'),
  'can_override',alpha_private.customer_permission('pricing.override'),
  'can_issue',alpha_private.customer_permission('quotes.issue'),
  'can_decide',alpha_private.customer_permission('quotes.decide'),
  'services',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'label',s.label) order by s.label),'[]')
   from alpha_private.service_catalog s join alpha_private.devices d on d.id=o.device_id
   where s.active and (s.category=d.category or s.category is null)),
  'versions',(select coalesce(jsonb_agg(alpha_private.quote_projection(q.id) order by q.version desc),'[]')
   from alpha_private.quotes q where q.order_id=target)
 );
end $$;

create function alpha_private.quote_action(target uuid,selected uuid,action text,details jsonb)
returns uuid language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; q alpha_private.quotes%rowtype; new_id uuid; d alpha_private.devices%rowtype;
 result jsonb; amount integer; material integer; unit_count integer; service uuid; service_label text; request_key uuid; approved_state text;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('quotes.read') then raise insufficient_privilege; end if;
 if action='draft' then
  if not alpha_private.customer_permission('quotes.write') or o.status not in ('diagnosing','waiting_approval','declined','approved')
   then raise insufficient_privilege; end if;
  select id into new_id from alpha_private.quotes where order_id=target and state='draft';
  if found then return new_id; end if;
  if selected is not null then
   select * into q from alpha_private.quotes where id=selected and order_id=target;
   if not found then raise no_data_found; end if;
  end if;
  insert into alpha_private.quotes(order_id,version,state,authored_by,terms,warranty,deadline)
  select target,coalesce(max(version),0)+1,'draft',auth.uid(),coalesce(q.terms,''),coalesce(q.warranty,''),coalesce(q.deadline,'')
  from alpha_private.quotes where order_id=target returning id into new_id;
  if q.id is not null then
   insert into alpha_private.quote_items(quote_id,request_id,service_id,description,quantity,unit_total,unit_material,rule_id,rule_version,internal_inputs)
   select new_id,gen_random_uuid(),service_id,description,quantity,unit_total,unit_material,rule_id,rule_version,internal_inputs
   from alpha_private.quote_items where quote_id=q.id;
  end if;
  return new_id;
 end if;
 select * into q from alpha_private.quotes where id=selected and order_id=target;
 if not found then raise no_data_found; end if;
 if action='add' then
  if q.state<>'draft' or not alpha_private.customer_permission('quotes.write') then raise insufficient_privilege; end if;
  request_key:=(details->>'request')::uuid;
  if exists(select 1 from alpha_private.quote_items where quote_id=q.id and request_id=request_key) then return q.id; end if;
  if (select count(*) from alpha_private.quote_items where quote_id=q.id)>=50 then raise invalid_parameter_value; end if;
  select * into strict d from alpha_private.devices where id=o.device_id;
  service:=(details->>'service')::uuid;
  select label into service_label from alpha_private.service_catalog where id=service and active and (category is null or category=d.category);
  if not found then raise invalid_parameter_value; end if;
  unit_count:=alpha_private.pricing_integer(details,'quantity',1,100);
  material:=alpha_private.pricing_integer(details,'material',0,100000000);
  if details ? 'override' then
   if not alpha_private.customer_permission('pricing.override') then raise insufficient_privilege; end if;
   if length(btrim(coalesce(details->>'override_reason',''))) not between 3 and 240 then raise invalid_parameter_value; end if;
   amount:=alpha_private.pricing_integer(details,'override',0,100000000);
  else
   result:=alpha_private.resolve_price(
    coalesce(details->'criteria','{}')||jsonb_build_object('service',service::text,'category',d.category,'brand',d.brand,'model',d.model),
    details->'costs');
   if result->>'reason'<>'matched' then
    if result->>'reason'='conflict' then raise sqlstate 'PT409' using message='Conflicting pricing rules'; end if;
    raise no_data_found using message='No matching pricing rule';
   end if;
   amount:=(result->>'amount')::integer;
  end if;
  insert into alpha_private.quote_items(quote_id,request_id,service_id,description,quantity,unit_total,unit_material,rule_id,rule_version,internal_inputs)
  values(q.id,request_key,service,service_label,unit_count,amount,material,
   (result->>'rule')::uuid,(result->>'version')::integer,jsonb_build_object('costs',details->'costs','manual_reason',details->>'override_reason'));
 elsif action='remove' then
  if q.state<>'draft' or not alpha_private.customer_permission('quotes.write') then raise insufficient_privilege; end if;
  delete from alpha_private.quote_items where quote_id=q.id and id=(details->>'item')::uuid;
 elsif action='issue' then
  if q.state<>'draft' or not alpha_private.customer_permission('quotes.issue')
   or o.status not in ('diagnosing','waiting_approval','declined','approved') then raise insufficient_privilege; end if;
  if not exists(select 1 from alpha_private.quote_items where quote_id=q.id)
   or length(btrim(coalesce(details->>'terms',''))) not between 2 and 2000
   or length(btrim(coalesce(details->>'deadline',''))) not between 2 and 250
   or length(btrim(coalesce(details->>'warranty',''))) not between 2 and 1000 then raise invalid_parameter_value; end if;
  update alpha_private.quotes set state='superseded' where order_id=target and state='issued';
  update alpha_private.quotes set state='issued',issued_at=now(),
   valid_until=(now() at time zone 'America/Sao_Paulo')::date+alpha_private.pricing_integer(details,'valid_days',10,365),
   terms=btrim(details->>'terms'),deadline=btrim(details->>'deadline'),warranty=btrim(details->>'warranty') where id=q.id;
  update alpha_private.service_orders set status='waiting_approval',revision=revision+1 where id=target;
  insert into alpha_private.order_events(order_id,actor_id,event,after_value)
  values(target,auth.uid(),'quote_issued',jsonb_build_object('label','Orçamento emitido','version',q.version,'quote',q.id));
 elsif action in ('approve','decline') then
  if not alpha_private.customer_permission('quotes.decide') then raise insufficient_privilege; end if;
  if q.state<>'issued' or o.status<>'waiting_approval' or q.valid_until<(now() at time zone 'America/Sao_Paulo')::date then raise sqlstate 'PT409'; end if;
  approved_state:=case when action='approve' then 'approved' else 'declined' end;
  update alpha_private.quotes set state=approved_state,decision_at=now(),decision_channel='in_person' where id=q.id;
  update alpha_private.service_orders set status=approved_state,revision=revision+1 where id=target;
  insert into alpha_private.order_events(order_id,actor_id,event,after_value)
  values(target,auth.uid(),'quote_decided',jsonb_build_object('label',case when action='approve' then 'Orçamento aprovado presencialmente' else 'Orçamento recusado presencialmente' end,'version',q.version,'quote',q.id));
 else raise invalid_parameter_value; end if;
 return q.id;
end $$;

insert into alpha_private.order_transitions values
 ('approved','waiting_parts','orders.progress',false),('approved','repair','orders.progress',false),
 ('waiting_parts','repair','orders.progress',false),('repair','testing','orders.progress',false),
 ('testing','repair','orders.progress',true),('testing','ready','orders.progress',false),
 ('waiting_approval','cancelled','orders.cancel',true),('declined','cancelled','orders.cancel',true);

create function public.alpha_quotes_for_order(target uuid) returns jsonb language sql stable set search_path=''
as $$ select alpha_private.quotes_for_order(target); $$;
create function public.alpha_quote_action(target uuid,selected uuid,action text,details jsonb) returns uuid
language sql set search_path='' as $$ select alpha_private.quote_action($1,$2,$3,$4); $$;
revoke execute on function alpha_private.quote_projection(uuid),alpha_private.quotes_for_order(uuid),alpha_private.quote_action(uuid,uuid,text,jsonb),
 public.alpha_quotes_for_order(uuid),public.alpha_quote_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function alpha_private.quotes_for_order(uuid),alpha_private.quote_action(uuid,uuid,text,jsonb),
 public.alpha_quotes_for_order(uuid),public.alpha_quote_action(uuid,uuid,text,jsonb) to authenticated;
commit;
