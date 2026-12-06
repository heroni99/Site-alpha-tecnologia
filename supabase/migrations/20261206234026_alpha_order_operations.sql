begin;
insert into alpha_private.permissions values
 ('orders.assign','Atribuir técnico'), ('orders.progress','Atualizar andamento de ordens'),
 ('orders.cancel','Cancelar ordens'), ('orders.reopen','Reabrir ordens canceladas ou sem reparo');
insert into alpha_private.role_permissions values
 ('attendant','orders.assign'), ('attendant','orders.progress'), ('technician','orders.progress');
alter table alpha_private.service_orders add column revision integer not null default 0;

create table alpha_private.order_transitions (
 previous text references alpha_private.order_statuses,
 next text references alpha_private.order_statuses,
 permission text not null references alpha_private.permissions,
 reason_required boolean not null default false,
 primary key(previous,next)
);
insert into alpha_private.order_transitions values
 ('received','waiting_analysis','orders.progress',false),
 ('waiting_analysis','diagnosing','orders.progress',false),
 ('diagnosing','waiting_analysis','orders.progress',false),
 ('diagnosing','unrepairable','orders.progress',true),
 ('received','cancelled','orders.cancel',true),
 ('waiting_analysis','cancelled','orders.cancel',true),
 ('diagnosing','cancelled','orders.cancel',true),
 ('cancelled','waiting_analysis','orders.reopen',true),
 ('unrepairable','waiting_analysis','orders.reopen',true);
alter table alpha_private.order_transitions enable row level security;
revoke all on alpha_private.order_transitions from public,anon,authenticated;

create function alpha_private.order_operations(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; assignable boolean;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 assignable := o.status not in ('delivered','cancelled','unrepairable') and alpha_private.customer_permission('orders.assign');
 return jsonb_build_object(
  'revision',o.revision,'assigned',o.technician_id,'can_assign',assignable,
  'technicians',case when assignable then (select coalesce(jsonb_agg(jsonb_build_object('id',s.user_id,'name',s.display_name)
   order by s.display_name),'[]') from alpha_private.staff s join alpha_private.staff_roles r using(user_id)
   where s.active and r.role_code='technician') else '[]'::jsonb end,
  'transitions',(select coalesce(jsonb_agg(jsonb_build_object('code',t.next,'label',s.label,'reason_required',t.reason_required)
   order by s.label),'[]') from alpha_private.order_transitions t join alpha_private.order_statuses s on s.code=t.next
   where t.previous=o.status and alpha_private.customer_permission(t.permission)),
  'history',(select coalesce(jsonb_agg(to_jsonb(h) order by h.id desc),'[]') from (
   select e.id,e.event,e.occurred_at,a.display_name as actor,e.after_value
   from alpha_private.order_events e join alpha_private.staff a on a.user_id=e.actor_id
   where e.order_id=target order by e.id desc limit 100
  ) h)
 );
end $$;

create function alpha_private.change_order(
 target uuid, expected integer, operation text, technician uuid, next_status text, reason text
) returns void language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; rule alpha_private.order_transitions%rowtype; before_data jsonb; after_data jsonb;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 if o.revision is distinct from expected then
  raise sqlstate 'PT409' using message='Order revision changed';
 end if;
 if operation='assign' then
  if not alpha_private.customer_permission('orders.assign') or o.status in ('delivered','cancelled','unrepairable') then
   raise insufficient_privilege;
  end if;
  if technician is not null and not exists(
   select 1 from alpha_private.staff s join alpha_private.staff_roles r using(user_id)
   where s.user_id=technician and s.active and r.role_code='technician'
  ) then raise invalid_parameter_value; end if;
  if o.technician_id is not distinct from technician then return; end if;
  before_data := jsonb_build_object('technician',o.technician_id);
  after_data := jsonb_build_object('technician',technician,'label',coalesce((
   select display_name from alpha_private.staff where user_id=technician
  ),'Sem técnico atribuído'));
  update alpha_private.service_orders set technician_id=technician,revision=revision+1 where id=target;
 elsif operation='status' then
  select * into rule from alpha_private.order_transitions where previous=o.status and next=next_status;
  if not found or not alpha_private.customer_permission(rule.permission) then raise insufficient_privilege; end if;
  if length(coalesce(reason,''))>500 or (rule.reason_required and length(btrim(coalesce(reason,'')))<3) then
   raise invalid_parameter_value;
  end if;
  before_data := jsonb_build_object('status',o.status);
  after_data := jsonb_build_object('status',next_status,'reason',nullif(btrim(reason),''),'label',(
   select label from alpha_private.order_statuses where code=next_status
  ));
  update alpha_private.service_orders set status=next_status,revision=revision+1 where id=target;
 else raise invalid_parameter_value;
 end if;
 insert into alpha_private.order_events(order_id,actor_id,event,before_value,after_value)
 values(target,auth.uid(),operation,before_data,after_data);
end $$;

create function public.alpha_order_operations(target uuid) returns jsonb language sql stable set search_path=''
as $$ select alpha_private.order_operations(target); $$;
create function public.alpha_change_order(target uuid,expected integer,operation text,technician uuid,next_status text,reason text)
returns void language sql set search_path='' as $$ select alpha_private.change_order($1,$2,$3,$4,$5,$6); $$;
revoke execute on function alpha_private.order_operations(uuid),alpha_private.change_order(uuid,integer,text,uuid,text,text),
 public.alpha_order_operations(uuid),public.alpha_change_order(uuid,integer,text,uuid,text,text) from public,anon,authenticated;
grant execute on function alpha_private.order_operations(uuid),alpha_private.change_order(uuid,integer,text,uuid,text,text),
 public.alpha_order_operations(uuid),public.alpha_change_order(uuid,integer,text,uuid,text,text) to authenticated;
commit;
