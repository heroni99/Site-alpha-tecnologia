create table alpha_private.order_trash (
 order_id uuid primary key references alpha_private.service_orders,
 removed_by uuid not null references alpha_private.staff,
 expires timestamptz not null default (now()+interval '720 hours'),
 blocked boolean not null default false
);
alter table alpha_private.order_trash enable row level security;
revoke all on alpha_private.order_trash from public,anon,authenticated;
create index order_trash_due on alpha_private.order_trash(expires) where not blocked;

create or replace function alpha_private.order_board(search_text text,filter_status text,filter_priority text,only_overdue boolean)
returns jsonb language sql stable security definer set search_path='' as $$
 with visible as (
  select o.id,o.revision,t.expires,t.blocked,o.number,c.display_name as customer_name,concat_ws(' ',d.brand,d.model) as equipment,
   s.code as status,s.label as status_label,s.color,s.sort_order,o.priority,o.due_on,o.received_at,
   (o.due_on < (now() at time zone 'America/Sao_Paulo')::date
    and o.status not in ('delivered','cancelled','unrepairable','declined')) as overdue
  from alpha_private.service_orders o
  left join alpha_private.order_trash t on t.order_id=o.id
  join alpha_private.customers c on c.id=o.customer_id
  join alpha_private.devices d on d.id=o.device_id
  join alpha_private.order_statuses s on s.code=o.status
  where alpha_private.can_read_order(o.technician_id)
   and case when filter_status='__trash' then t.order_id is not null and (select alpha_private.is_mfa_owner()) else t.order_id is null and (coalesce(filter_status,'')='' or o.status=filter_status) end
   and (coalesce(filter_priority,'')='' or o.priority=filter_priority)
   and strpos(lower(concat_ws(' ',o.number,c.display_name,d.brand,d.model)),lower(left(coalesce(search_text,''),120)))>0
 ), page as (
  select * from visible where not coalesce(only_overdue,false) or overdue order by received_at desc,id limit 100
 )
 select jsonb_build_object(
  'trash_enabled',true,'rows',(select coalesce(jsonb_agg(to_jsonb(p) order by p.received_at desc,p.id),'[]') from page p),
  'statuses',(select coalesce(jsonb_agg(jsonb_build_object('code',code,'label',label) order by sort_order,label),'[]')
   from alpha_private.order_statuses)
 );
$$;

create function alpha_private.order_action(target uuid,operation text,expected integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare o alpha_private.service_orders; c alpha_private.customers; t alpha_private.order_trash;
begin
 if operation in ('clone','contact') then
   select * into o from alpha_private.service_orders where id=target;
   if o.id is null or alpha_private.can_read_order(o.technician_id) is not true
     or alpha_private.customer_permission('customers.read') is not true
     or exists(select 1 from alpha_private.order_trash where order_id=target) then raise insufficient_privilege;end if;
   select * into c from alpha_private.customers where id=o.customer_id and archived_at is null;
   if c.id is null then raise insufficient_privilege;end if;
   if operation='contact' then return jsonb_build_object('number',o.number,'phone',c.whatsapp);end if;
   if alpha_private.customer_permission('orders.receive') is not true then raise insufficient_privilege;end if;
   return jsonb_build_object('number',o.number,'customer',o.customer_id,'device',o.device_id,'priority',o.priority,
    'issue',o.reported_issue,'condition',o.condition_notes,'accessories',o.accessories,'months',o.warranty_months);
 end if;
 if alpha_private.is_mfa_owner() is not true then raise insufficient_privilege;end if;
 select * into o from alpha_private.service_orders where id=target for update;
 if o.id is null or o.revision is distinct from expected or alpha_private.can_read_order(o.technician_id) is not true then raise sqlstate 'PT409';end if;
 select * into t from alpha_private.order_trash where order_id=target;
 if operation='trash' and t.order_id is null then
   update alpha_private.order_tracking set revoked_at=now() where order_id=target and revoked_at is null;
   insert into alpha_private.order_trash(order_id,removed_by) values(target,auth.uid());
 elsif operation='restore' and t.order_id is not null and (t.expires>now() or t.blocked) then
   delete from alpha_private.order_trash where order_id=target;
 else raise sqlstate 'PT409';end if;
 update alpha_private.service_orders set revision=revision+1 where id=target;
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(target,auth.uid(),operation,jsonb_build_object('label',case operation when 'trash' then 'Movida para a lixeira' else 'Restaurada' end));
 return '{}'::jsonb;
end $$;
create function public.alpha_order_action(target uuid,operation text,expected integer)
returns jsonb language sql security invoker set search_path='' as $$ select alpha_private.order_action($1,$2,$3) $$;
revoke all on function public.alpha_order_action(uuid,text,integer),alpha_private.order_action(uuid,text,integer) from public,anon,authenticated;
grant execute on function public.alpha_order_action(uuid,text,integer),alpha_private.order_action(uuid,text,integer) to authenticated;

create function alpha_private.guard_trashed_tracking() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.revoked_at is null and exists(select 1 from alpha_private.order_trash where order_id=new.order_id) then raise sqlstate 'PT409';end if;
 return new;
end $$;
revoke all on function alpha_private.guard_trashed_tracking() from public,anon,authenticated;
create trigger guard_trashed_tracking before insert or update on alpha_private.order_tracking for each row execute function alpha_private.guard_trashed_tracking();

-- Cada OS tem uma subtransação. Qualquer vínculo externo impede a exclusão inteira.
create function alpha_private.purge_order_trash() returns integer language plpgsql security invoker set search_path='' as $$
declare item uuid; total integer:=0;
begin
 for item in select o.id from alpha_private.service_orders o join alpha_private.order_trash t on o.id=t.order_id
  where not t.blocked and t.expires<=now() order by t.expires limit 50 for update of o,t skip locked
 loop
  begin
   delete from alpha_private.order_tracking where order_id=item and revoked_at is not null;
   delete from alpha_private.intake_plans where order_id=item;
   delete from alpha_private.order_schedule where order_id=item;
   delete from alpha_private.order_checklists where order_id=item;
   delete from alpha_private.order_events where order_id=item;
   delete from alpha_private.order_trash where order_id=item;
   delete from alpha_private.service_orders where id=item;
   if not found then raise exception 'OS ausente';end if;
   total:=total+1;
  exception when foreign_key_violation then
   update alpha_private.order_trash set blocked=true where order_id=item;
  end;
 end loop;
 return total;
end $$;
revoke all on function alpha_private.purge_order_trash() from public,anon,authenticated,service_role;
create extension if not exists pg_cron;
select cron.schedule('alpha-order-trash-30d','7 * * * *','select alpha_private.purge_order_trash()');
