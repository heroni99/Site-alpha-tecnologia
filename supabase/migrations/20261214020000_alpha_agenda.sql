begin;
insert into alpha_private.roles values ('seller','Vendedor');
insert into alpha_private.role_permissions
select 'seller',code from alpha_private.permissions where code in
 ('panel.access','customers.read','customers.create','orders.read','orders.receive','pricing.simulate');

-- Internal estimates, never an approved price or public offer.
create table alpha_private.service_estimates(
 service_id uuid primary key references alpha_private.service_catalog,
 cents integer not null check(cents between 0 and 100000000),
 days integer not null check(days between 0 and 365),
 minutes integer not null check(minutes between 1 and 1440),
 revision integer not null default 1,
 editor uuid not null references alpha_private.staff,
 updated_at timestamptz not null default now()
);
create table alpha_private.order_schedule(
 order_id uuid primary key references alpha_private.service_orders,
 service_id uuid references alpha_private.service_catalog,
 label text, cents integer, days integer, minutes integer,
 seller uuid references alpha_private.staff,
 delivery_time time
);
alter table alpha_private.service_estimates enable row level security;
alter table alpha_private.order_schedule enable row level security;
revoke all on alpha_private.service_estimates,alpha_private.order_schedule from public,anon,authenticated;
create index alpha_agenda_due on alpha_private.service_orders(due_on) where status not in ('delivered','cancelled','unrepairable','declined');

create function alpha_private.agenda(action text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 actor uuid:=auth.uid(); target uuid:=(payload->>'target')::uuid;
 sid uuid:=(payload->>'service')::uuid; seller_id uuid:=(payload->>'seller')::uuid;
 tech uuid:=(payload->>'technician')::uuid;
 day0 date:=(payload->>'start')::date; due date:=(payload->>'due_on')::date;
 clock_time time:=(payload->>'time')::time;
 request uuid:=(payload->>'request_id')::uuid;
 o alpha_private.service_orders; old_plan alpha_private.order_schedule;
 estimate alpha_private.service_estimates; catalog alpha_private.service_catalog;
 assignable boolean:=alpha_private.customer_permission('orders.assign');
 reception boolean:=alpha_private.customer_permission('orders.receive');
 manager boolean:=alpha_private.is_mfa_owner();
begin
 if actor is null or not coalesce(alpha_private.customer_permission('panel.access'),false) then raise insufficient_privilege;end if;
 if action='estimate' then
  if not coalesce(manager,false) then raise insufficient_privilege; end if;
  if sid is null then
   sid:=alpha_private.save_catalog_service(null,payload->>'label',payload->>'category',true);
  end if;
  perform 1 from alpha_private.service_catalog where id=sid and active for update;
  if not found then raise invalid_parameter_value;end if;
  select * into estimate from alpha_private.service_estimates where service_id=sid;
  if coalesce(estimate.revision,0) is distinct from (payload->>'revision')::integer then raise sqlstate 'PT409';end if;
  insert into alpha_private.service_estimates(service_id,cents,days,minutes,editor)
  values(sid,(payload->>'cents')::int,(payload->>'days')::int,(payload->>'minutes')::int,actor)
  on conflict(service_id) do update set cents=excluded.cents,days=excluded.days,minutes=excluded.minutes,
   editor=actor,revision=estimate.revision+1,updated_at=now();
  return jsonb_build_object('id',sid);
 elsif action='options' then
  if not coalesce(manager or reception or assignable,false) then raise insufficient_privilege;end if;
  return jsonb_build_object('manage',manager,'assign',assignable,
   'categories',(select jsonb_agg(to_jsonb(d) order by label) from alpha_private.device_categories d),
   'services',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'label',s.label,'category',s.category,
    'days',e.days,'cents',e.cents,'minutes',e.minutes,'revision',coalesce(e.revision,0)) order by s.label)
    from alpha_private.service_catalog s left join alpha_private.service_estimates e on e.service_id=s.id where s.active),'[]'),
   'people',coalesce((select jsonb_agg(jsonb_build_object('id',s.user_id,'name',s.display_name,'role',r.role_code) order by s.display_name)
    from alpha_private.staff s join alpha_private.staff_roles r using(user_id)
    where s.active and (r.role_code='seller' or (r.role_code='technician' and assignable))),'[]'));
 elsif action='list' then
  if not coalesce(alpha_private.customer_permission('orders.read') or alpha_private.customer_permission('orders.assigned'),false) then raise insufficient_privilege;end if;
  if day0 is null and target is null then raise invalid_parameter_value;end if;
  return jsonb_build_object('rows',coalesce((select jsonb_agg(to_jsonb(x) order by x.due_on,x.time,x.number) from (
   select a.id,a.number,a.due_on,a.status,st.label as status_label,a.revision,c.display_name as customer,
    concat_ws(' ',d.brand,d.model) equipment,t.display_name technician,a.technician_id,
    v.display_name seller,p.seller seller_id,p.service_id,p.label,p.days,p.minutes,p.cents,to_char(p.delivery_time,'HH24:MI') as time
   from alpha_private.service_orders a join alpha_private.customers c on c.id=a.customer_id
   join alpha_private.devices d on d.id=a.device_id join alpha_private.order_statuses st on st.code=a.status
   left join alpha_private.order_schedule p on p.order_id=a.id left join alpha_private.staff t on t.user_id=a.technician_id
   left join alpha_private.staff v on v.user_id=p.seller
   where alpha_private.can_read_order(a.technician_id) and
    (case when target is not null then a.id=target else a.status not in ('delivered','cancelled','unrepairable','declined')
      and (a.due_on between day0 and day0+6 or a.due_on is null or a.due_on<least(day0,(now() at time zone 'America/Sao_Paulo')::date)) end)
  ) x),'[]'));
 elsif action='receive' then
  if not coalesce(reception,false) or request is null then raise insufficient_privilege;end if;
  perform pg_advisory_xact_lock(hashtextextended(request::text,0));
  select a.id into target from alpha_private.service_orders a where a.request_id=request and a.received_by=actor and a.customer_id=(payload->>'customer')::uuid;
  if found then return jsonb_build_object('id',target);end if;
  target:=alpha_private.receive_order_configured(request,(payload->>'customer')::uuid,(payload->>'existing_device')::uuid,
   payload->>'device_category',payload->>'device_brand',payload->>'device_model',payload->>'device_serial',
   payload->>'issue',payload->>'accessories',payload->>'condition_notes',payload->>'priority',due,payload->'custom_values');
 elsif action='edit' then
  if not coalesce(assignable,false) then raise insufficient_privilege;end if;
 else raise invalid_parameter_value;end if;

 select * into strict o from alpha_private.service_orders where id=target for update;
 if action='edit' and not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege;end if;
 if o.status in ('delivered','cancelled','unrepairable','declined') or
  (action='edit' and o.revision is distinct from (payload->>'revision')::int) then raise sqlstate 'PT409';end if;
 select * into old_plan from alpha_private.order_schedule where order_id=target;
 if seller_id is not null and not exists(select 1 from alpha_private.staff s join alpha_private.staff_roles r using(user_id)
   where s.user_id=seller_id and s.active and r.role_code='seller') then raise invalid_parameter_value;end if;
 if tech is distinct from o.technician_id then
  perform alpha_private.change_order(target,o.revision,'assign',tech,'','');
 end if;
 if sid is not null then
  if sid=old_plan.service_id and action='edit' then
   catalog.label:=old_plan.label;estimate.days:=old_plan.days;estimate.cents:=old_plan.cents;estimate.minutes:=old_plan.minutes;
  else
   select * into strict catalog from alpha_private.service_catalog where id=sid and active for share;
   select * into strict estimate from alpha_private.service_estimates where service_id=sid for share;
   if estimate.revision is distinct from (payload->>'estimate_revision')::int then raise sqlstate 'PT409';end if;
   if catalog.category is not null and not exists(select 1 from alpha_private.devices where id=o.device_id and category=catalog.category) then raise invalid_parameter_value;end if;
  end if;
  due:=coalesce(due,(now() at time zone 'America/Sao_Paulo')::date+estimate.days);
 end if;
 if clock_time is not null and due is null then raise invalid_parameter_value;end if;
 insert into alpha_private.order_schedule values(target,sid,catalog.label,estimate.cents,estimate.days,estimate.minutes,seller_id,clock_time)
 on conflict(order_id) do update set service_id=excluded.service_id,label=excluded.label,cents=excluded.cents,
  days=excluded.days,minutes=excluded.minutes,seller=excluded.seller,delivery_time=excluded.delivery_time;
 update alpha_private.service_orders set due_on=due,revision=revision+1 where id=target;
 insert into alpha_private.order_events(order_id,actor_id,event,before_value,after_value) values
 (target,actor,'schedule',jsonb_build_object('due_on',o.due_on,'plan',to_jsonb(old_plan)),
  jsonb_build_object('label',coalesce(catalog.label,'Agenda'),'due_on',due,'time',clock_time,'seller',seller_id,'service',sid));
 return jsonb_build_object('id',target);
end $$;
create function public.alpha_agenda(action text,payload jsonb) returns jsonb language sql security invoker set search_path=''
as $$select alpha_private.agenda($1,$2)$$;
revoke all on function public.alpha_agenda(text,jsonb),alpha_private.agenda(text,jsonb) from public,anon,authenticated;
grant execute on function public.alpha_agenda(text,jsonb),alpha_private.agenda(text,jsonb) to authenticated;
commit;
