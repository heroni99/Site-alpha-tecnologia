begin;
insert into alpha_private.permissions values ('orders.deliver','Registrar retirada de equipamentos');
insert into alpha_private.role_permissions values ('attendant','orders.deliver');
create table alpha_private.order_pickups (
 order_id uuid primary key references alpha_private.service_orders,
 recipient text not null check(length(recipient) between 2 and 120),
 recipient_type text not null check(recipient_type in ('customer','authorized')),
 recorded_by uuid not null references alpha_private.staff,
 recorded_at timestamptz not null default now()
);
alter table alpha_private.order_pickups enable row level security;
revoke all on alpha_private.order_pickups from public,anon,authenticated;

create function alpha_private.pickup_options(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('orders.deliver') or o.status<>'ready' then raise insufficient_privilege; end if;
 return (select jsonb_build_object(
  'revision',o.revision,'customer',c.display_name,
  'authorized',coalesce((select jsonb_agg(name order by name) from (
   select distinct btrim(x) name from regexp_split_to_table(coalesce(c.profile->>'authorized_pickup',''),'[\n\r]+') x
   where length(btrim(x)) between 2 and 120
  ) v),'[]')
 ) from alpha_private.customers c where id=o.customer_id);
end $$;

create function alpha_private.record_pickup(target uuid,expected integer,recipient_type text,recipient_name text,verified boolean)
returns void language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; c alpha_private.customers%rowtype; recipient text;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
   or not alpha_private.customer_permission('orders.deliver') then raise insufficient_privilege; end if;
 if o.revision is distinct from expected or o.status<>'ready' then raise sqlstate 'PT409'; end if;
 if verified is distinct from true then raise invalid_parameter_value; end if;
 select * into strict c from alpha_private.customers where id=o.customer_id for share;
 if recipient_type='customer' then recipient:=c.display_name;
 elsif recipient_type='authorized' then
  select btrim(x) into recipient from regexp_split_to_table(coalesce(c.profile->>'authorized_pickup',''),'[\n\r]+') x
  where lower(btrim(x))=lower(btrim(recipient_name)) and length(btrim(x)) between 2 and 120 limit 1;
  if not found then raise insufficient_privilege; end if;
 else raise invalid_parameter_value; end if;
 insert into alpha_private.order_pickups(order_id,recipient,recipient_type,recorded_by)
 values(target,recipient,recipient_type,auth.uid());
 update alpha_private.service_orders set status='delivered',revision=revision+1 where id=target;
 insert into alpha_private.order_events(order_id,actor_id,event,before_value,after_value)
 values(target,auth.uid(),'pickup',jsonb_build_object('status',o.status),jsonb_build_object(
  'label','Equipamento entregue','status','delivered','recipient',recipient,'recipient_type',recipient_type));
end $$;

create function public.alpha_pickup_options(target uuid) returns jsonb language sql stable set search_path=''
as $$ select alpha_private.pickup_options(target); $$;
create function public.alpha_record_pickup(target uuid,expected integer,recipient_type text,recipient_name text,verified boolean)
returns void language sql set search_path='' as $$ select alpha_private.record_pickup($1,$2,$3,$4,$5); $$;
revoke execute on function alpha_private.pickup_options(uuid),alpha_private.record_pickup(uuid,integer,text,text,boolean),
 public.alpha_pickup_options(uuid),public.alpha_record_pickup(uuid,integer,text,text,boolean) from public,anon,authenticated;
grant execute on function alpha_private.pickup_options(uuid),alpha_private.record_pickup(uuid,integer,text,text,boolean),
 public.alpha_pickup_options(uuid),public.alpha_record_pickup(uuid,integer,text,text,boolean) to authenticated;
commit;
